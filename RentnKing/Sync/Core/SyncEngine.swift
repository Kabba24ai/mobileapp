//
//  SyncEngine.swift
//  RentnKing — Sync Core (Foundation only)
//
//  The canonical offline synchronization subsystem.
//
//  Invariants:
//   • enqueue() returns only after the operation is durably on disk — the UI
//     may say "Saved" the moment it returns.
//   • Every operation carries an operation_id generated ONCE; retries, app
//     restarts and reboots reuse it, so Laravel executes each operation once.
//   • Retry exhaustion never destroys data. Temporary failures back off and
//     retry forever; permanent rejections park the operation as Needs
//     Attention with its payload, files and timestamps intact; only an explicit
//     person-initiated discard removes a record.
//   • A 401 pauses sending until authentication is restored; a 426 pauses
//     until the app is updated. Operations stay stored either way.
//   • The store is the truth. Triggers (app active, connectivity, timers,
//     background refresh) only call kick(); a missed trigger is harmless
//     because the next launch reloads the queue and drains it.
//
//  All state is confined to one serial queue; public reads hop onto it.
//

import Foundation

enum SyncEngineEvent: Equatable {
    case operationChanged(SyncOperation)
    case pauseChanged(SyncPause)
    /// A drain pass ended (queue empty, paused, or waiting for backoff).
    case drainFinished
}

enum SyncEngineError: Error, Equatable {
    case unknownOperation(String)
    case payloadMustBeObject
    case calledOnEngineQueue
    /// remove(): only a record that has NOT reached Kabba and is not being sent right now
    /// (Needs Attention or Pending) may be removed by a person.
    case notRemovable(String, SyncState)
    /// reassign(): Kabba already has the record, or it is being sent right now.
    case notChangeable(String, SyncState)
}

final class SyncEngine {

    /// The code on a record whose report / part was removed from this phone before Kabba had it.
    static let dependencyRemoved = "DEPENDENCY_REMOVED"

    let store: SyncOperationStore
    let httpClient: SyncHTTPClient
    let policy: SyncRetryPolicy

    /// Invoked on the engine queue. App layer hops to main and re-posts as needed.
    var eventHandler: ((SyncEngineEvent) -> Void)?
    /// Sanitized diagnostic lines ("[sync] driver_checklist.update 3F… → synced"). Never payloads.
    var logger: ((String) -> Void)?

    private var handlers: [String: SyncOperationHandler] = [:]
    private var operations: [String: SyncOperation] = [:]
    private var _pause: SyncPause = .none
    private var draining = false
    private var retryTimer: DispatchWorkItem?
    /// The last queue time handed out (see nextQueuedAt).
    private var lastQueuedAt = Date.distantPast
    /// Sync Now callers waiting for the current pass to end (see syncNow).
    private var passWaiters: [(before: [String: SyncState], completion: (SyncPassReport) -> Void)] = []

    private let clock: () -> Date
    private let queue: DispatchQueue
    private let queueKey = DispatchSpecificKey<Bool>()

    init(store: SyncOperationStore,
         httpClient: SyncHTTPClient,
         handlers: [SyncOperationHandler] = [],
         policy: SyncRetryPolicy = .default,
         clock: @escaping () -> Date = { Date() },
         queueLabel: String = "ai.kabba.sync.engine") {
        self.store = store
        self.httpClient = httpClient
        self.policy = policy
        self.clock = clock
        self.queue = DispatchQueue(label: queueLabel, qos: .utility)
        self.queue.setSpecific(key: queueKey, value: true)
        for handler in handlers {
            self.handlers[handler.operationType] = handler
        }
        loadFromStore()
    }

    // MARK: - Registration

    func register(_ handler: SyncOperationHandler) {
        onQueueSync { handlers[handler.operationType] = handler }
    }

    // MARK: - Public API

    /// Durably records a new operation and schedules a sync attempt. Returns after the
    /// record is on disk. Must not be called from the engine queue.
    @discardableResult
    func enqueue(type: String,
                 payload: JSONValue,
                 identity: SyncBusinessIdentity = SyncBusinessIdentity(),
                 capturedAt: Date,
                 assets: [SyncAsset] = [],
                 displayTitle: String? = nil,
                 operationId: String = UUID().uuidString,
                 local: SyncLocalFacts? = nil) throws -> SyncOperation {
        guard case .object = payload else { throw SyncEngineError.payloadMustBeObject }
        guard !isOnQueue else { throw SyncEngineError.calledOnEngineQueue }

        let operation: SyncOperation = try queue.sync {
            let operation = SyncOperation(id: operationId,
                                          type: type,
                                          capturedAt: capturedAt,
                                          queuedAt: nextQueuedAt(),
                                          identity: identity,
                                          payload: local == nil ? payload : SyncOperation.payload(payload, with: local),
                                          assets: assets,
                                          displayTitle: displayTitle)
            try store.save(operation)              // durable BEFORE we return
            operations[operation.id] = operation
            return operation
        }
        log("queued \(operation.type) \(short(operation.id))")
        emit(.operationChanged(operation))
        kick(reason: "enqueue")
        return operation
    }

    /// Ask the engine to drain now. `ignoreBackoff` clears retry gates first — use it for
    /// real-world triggers (connectivity restored, app became active), not for timers.
    func kick(reason: String, ignoreBackoff: Bool = false) {
        queue.async { [weak self] in
            guard let self = self else { return }
            if ignoreBackoff {
                for (id, var op) in self.operations where op.state == .pending && op.attempts.nextAttemptAt != nil {
                    op.attempts.nextAttemptAt = nil
                    self.operations[id] = op
                    self.persistQuietly(op)
                }
            }
            self.log("kick (\(reason))")
            self.drain()
        }
    }

    /// Retires a parked operation the world moved past (StaleAvailabilityRetirement decides
    /// when). Only a Needs Attention record can be superseded — never a pending one (it may
    /// still land) nor a synced one (history of something Laravel accepted). The record stays
    /// on disk with its payload, attempts and the server's verdict; it is never sent again.
    func supersede(operationId: String, with supersession: SyncSupersession) {
        queue.async { [weak self] in
            guard let self = self, var op = self.operations[operationId], op.state == .needsAttention else { return }
            op.state = .superseded
            op.supersession = supersession
            op.attentionReason = nil
            op.attempts.nextAttemptAt = nil
            self.operations[operationId] = op
            self.persistQuietly(op)
            self.emit(.operationChanged(op))
            self.log("superseded \(op.type) \(self.short(operationId)) — \(supersession.reason), now \(supersession.supersededByEquipmentUniqueId)")
        }
    }

    /// A person chose to retry a Needs Attention operation (or force a pending one).
    func retryNow(operationId: String) {
        queue.async { [weak self] in
            guard let self = self, var op = self.operations[operationId] else { return }
            guard op.state == .needsAttention || op.state == .pending else { return }
            op.state = .pending
            op.attentionReason = nil
            op.assignmentChange = nil          // the next answer speaks for itself
            op.attempts.nextAttemptAt = nil
            self.operations[operationId] = op
            self.persistQuietly(op)
            self.emit(.operationChanged(op))
            self.log("retry requested \(self.short(operationId))")
            self.drain()
        }
    }

    /// A person corrected what a record that has not reached Kabba belongs to (a photo moved to
    /// another report). The record keeps its id, its files and its capture time, and is sent again.
    func reassign(operationId: String, change: (inout SyncOperation) throws -> Void) throws {
        let changed: SyncOperation = try onQueueSync {
            guard var op = operations[operationId] else { throw SyncEngineError.unknownOperation(operationId) }
            guard op.state == .needsAttention || op.state == .pending else { throw SyncEngineError.notChangeable(operationId, op.state) }
            try change(&op)
            op.state = .pending
            op.attentionReason = nil
            op.attempts = SyncAttemptRecord()
            try store.save(op)
            operations[operationId] = op
            return op
        }
        log("reassigned \(changed.type) \(short(operationId))")
        emit(.operationChanged(changed))
        kick(reason: "reassigned")
    }

    /// Sync Now (MOBILE-QUALITY-01, item 02): clears retry gates like a real-world trigger,
    /// drains, and reports what THIS pass did once it ends — sent, refused, still waiting
    /// (and why), and what needs a person. Parked (Needs Attention) records are never
    /// resent here: a permanent rejection is retried only by a person's Try Again.
    /// `completion` runs on the engine queue; callers hop to main themselves.
    func syncNow(reason: String, completion: @escaping (SyncPassReport) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let before = self.operations.mapValues(\.state)
            for (id, var op) in self.operations where op.state == .pending && op.attempts.nextAttemptAt != nil {
                op.attempts.nextAttemptAt = nil
                self.operations[id] = op
                self.persistQuietly(op)
            }
            self.passWaiters.append((before: before, completion: completion))
            self.log("sync now (\(reason))")
            // A pass already running answers this caller when it ends; otherwise start one.
            self.drain()
        }
    }

    /// Explicit, person-initiated removal of ONE record from the active queue (Settings → Sync
    /// review). Only a record Kabba never accepted and that is not in flight — Needs Attention
    /// or Pending — qualifies; synced and superseded records are history, and a record being
    /// sent right now could still land. Deletes the record and the files only it carried, and
    /// returns what was removed so the caller can keep a content-free trace of it.
    @discardableResult
    func remove(operationId: String) throws -> SyncOperation {
        let removed: SyncOperation = try onQueueSync {
            guard let op = operations[operationId] else { throw SyncEngineError.unknownOperation(operationId) }
            guard op.state == .needsAttention || op.state == .pending else {
                throw SyncEngineError.notRemovable(operationId, op.state)
            }
            try deleteRecord(op)
            log("removed by a person \(op.type) \(short(operationId)) (was \(op.state.rawValue))")
            parkOrphans()
            return op
        }
        return removed
    }

    /// Explicit, person-initiated removal. The ONLY path that deletes an un-synced operation —
    /// and, with it, the files it carried (a discarded photo is not evidence anyone wants kept).
    func discard(operationId: String) throws {
        try onQueueSync {
            guard let op = operations[operationId] else { throw SyncEngineError.unknownOperation(operationId) }
            try deleteRecord(op)
            log("discarded \(short(operationId))")
            parkOrphans()
        }
    }

    /// Deletes one record and the files ONLY it references: a file another retained record
    /// still points at stays (removing one record never damages another). Engine queue only.
    private func deleteRecord(_ op: SyncOperation) throws {
        let referencedElsewhere = Set(operations.values
            .filter { $0.id != op.id }
            .flatMap { $0.assets.map(\.relativePath) })
        try store.delete(id: op.id)
        operations[op.id] = nil
        for asset in op.assets where !referencedElsewhere.contains(asset.relativePath) {
            SyncAssetWriter.remove(asset, in: store.assetsDirectory)
        }
    }

    // MARK: - External (background URLSession) transfers

    /// The app's background uploader found THIS operation's request still in flight at
    /// launch. Keep it out of the drain loop (state `.syncing`) until the transfer reports
    /// back through completeExternalTransfer — re-sending now would race the live task.
    func holdForExternalTransfer(operationId: String) {
        queue.async { [weak self] in
            guard let self = self, var op = self.operations[operationId], op.state == .pending else { return }
            op.state = .syncing
            self.operations[op.id] = op
            self.persistQuietly(op)
            self.emit(.operationChanged(op))
            self.log("held for background transfer \(self.short(op.id))")
        }
    }

    /// A background transfer that outlived the process (or the hold above) finished.
    /// Records the result exactly like an in-process response would.
    func completeExternalTransfer(operationId: String, result: SyncHTTPResult) {
        queue.async { [weak self] in
            guard let self = self else { return }
            guard let op = self.operations[operationId] else { return }
            guard let handler = self.handlers[op.type] else {
                var failed = op
                self.applyFailure(&failed, APIError.invalidRequest("No handler for operation type \(op.type)"), now: self.clock())
                self.operations[failed.id] = failed
                self.persistQuietly(failed)
                self.emit(.operationChanged(failed))
                return
            }
            self.handle(result, operationId: operationId, handler: handler, fromDrain: false)
        }
    }

    /// The background uploader lost track of a held operation (task gone, no result).
    /// Back to pending so the drain loop re-sends it — idempotency makes that safe.
    func releaseExternalHold(operationId: String) {
        queue.async { [weak self] in
            guard let self = self, var op = self.operations[operationId], op.state == .syncing else { return }
            op.state = .pending
            op.attempts.nextAttemptAt = nil
            self.operations[op.id] = op
            self.persistQuietly(op)
            self.emit(.operationChanged(op))
            self.drain()
        }
    }

    func authenticationLost() {
        queue.async { [weak self] in self?.setPause(.authentication) }
    }

    func authenticationRestored() {
        queue.async { [weak self] in
            guard let self = self else { return }
            if self._pause == .authentication { self.setPause(.none) }
            for (id, var op) in self.operations where op.state == .pending {
                op.attempts.nextAttemptAt = nil
                self.operations[id] = op
                self.persistQuietly(op)
            }
            self.drain()
        }
    }

    func appUpdated() {
        queue.async { [weak self] in
            guard let self = self else { return }
            if self._pause == .appUpdate { self.setPause(.none) }
            self.drain()
        }
    }

    /// Phase 5: a 426 verdict persisted from an earlier launch (or delivered by a legacy
    /// network path) still applies to this build → nothing is sent until appUpdated().
    /// Operations, assets and identities are untouched.
    func appUpdateRequired() {
        queue.async { [weak self] in self?.setPause(.appUpdate) }
    }

    var pause: SyncPause { onQueueSync { _pause } }

    func snapshot() -> [SyncOperation] {
        onQueueSync { operations.values.sorted(by: Self.queueOrder) }
    }

    /// Queue times are strictly increasing, at least two milliseconds apart (MOBILE-QUALITY-01):
    /// records are stored with millisecond times, and several enqueues can land in the same
    /// millisecond — after a relaunch they tied and could be sent out of capture order. The
    /// nudge is never more than the enqueues in one burst; capturedAt (the real moment the
    /// work was done) is never touched. Engine queue only.
    private func nextQueuedAt() -> Date {
        let now = clock()
        // 2 ms, not 1: stored with millisecond precision, two values must never format alike.
        let next = max(now, lastQueuedAt.addingTimeInterval(0.002))
        lastQueuedAt = next
        return next
    }

    /// Capture order: when it was queued, then — for records stored before queue times kept
    /// milliseconds — when it was captured, then its id, so the order never depends on how a
    /// dictionary happens to iterate after a relaunch.
    static func queueOrder(_ a: SyncOperation, _ b: SyncOperation) -> Bool {
        if a.queuedAt != b.queuedAt { return a.queuedAt < b.queuedAt }
        if a.capturedAt != b.capturedAt { return a.capturedAt < b.capturedAt }
        return a.id < b.id
    }

    func operation(id: String) -> SyncOperation? {
        onQueueSync { operations[id] }
    }

    func summary() -> SyncSummary {
        onQueueSync { SyncDiagnostics.summary(of: Array(operations.values), pause: _pause) }
    }

    func diagnostics() -> [SyncDiagnosticEntry] {
        onQueueSync { SyncDiagnostics.entries(Array(operations.values)) }
    }

    /// Removes acknowledged operations older than the retention window — and retired
    /// (superseded) ones by the same window from their retirement, so history on the
    /// phone has one lifetime. Never touches pending / needs-attention records. A pruned
    /// record's leftover files (e.g. the signature of a synced checklist, which the media
    /// cleanup never covered) go with it unless another retained record still uses them —
    /// nothing can reach a file once its record is gone.
    func pruneSynced(now: Date? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let cutoff = (now ?? self.clock()).addingTimeInterval(-self.policy.syncedRetention)
            // A finished report is kept while anything on this phone still belongs to it.
            let stillNeeded = Set(self.operations.values.filter { !$0.isTerminal }.flatMap(\.dependsOn))
            for (_, op) in self.operations where !stillNeeded.contains(op.id) {
                let settledAt: Date?
                switch op.state {
                case .synced:     settledAt = op.acknowledgment?.acknowledgedAt
                case .superseded: settledAt = op.supersession?.resolvedAt
                case .pending, .syncing, .needsAttention: continue
                }
                if let settledAt, settledAt < cutoff {
                    try? self.deleteRecord(op)
                }
            }
        }
    }

    // MARK: - Drain loop (engine queue only)

    private func drain() {
        guard !draining else { return }
        guard _pause == .none else { emit(.drainFinished); return }

        parkOrphans()
        let now = clock()
        guard var op = nextEligible(now: now) else {
            emit(.drainFinished)
            scheduleRetryTimer()
            return
        }

        guard let handler = handlers[op.type] else {
            var failed = op
            applyFailure(&failed, APIError.invalidRequest("No handler for operation type \(op.type)"), now: now)
            persistQuietly(failed)
            operations[failed.id] = failed
            emit(.operationChanged(failed))
            drain()
            return
        }

        draining = true
        op.state = .syncing
        op.attempts.attemptCount += 1
        op.attempts.lastAttemptedAt = now
        operations[op.id] = op
        persistQuietly(op)
        emit(.operationChanged(op))

        let request: SyncHTTPRequest
        do {
            request = try handler.makeRequest(for: op)
        } catch let error as SyncHandlerError {
            switch error {
            case .notAuthenticated(let why):
                // No session → keep the operation, pause everything until login.
                op.state = .pending
                op.attempts.lastErrorMessage = why
                op.attempts.lastDisposition = .waitForAuthentication
                operations[op.id] = op
                persistQuietly(op)
                emit(.operationChanged(op))
                draining = false
                setPause(.authentication)
                emit(.drainFinished)
            case .invalidPayload(let why):
                applyFailure(&op, APIError.invalidRequest(why), now: now)
                operations[op.id] = op
                persistQuietly(op)
                emit(.operationChanged(op))
                draining = false
                drain()
            case .parked(let code, let message):
                applyFailure(&op, APIError(kind: .invalidRequest, code: code, message: message), now: now)
                operations[op.id] = op
                persistQuietly(op)
                emit(.operationChanged(op))
                draining = false
                drain()
            }
            return
        } catch {
            applyFailure(&op, APIError.invalidRequest(error.localizedDescription), now: now)
            operations[op.id] = op
            persistQuietly(op)
            emit(.operationChanged(op))
            draining = false
            drain()
            return
        }

        // Phase 5: a migrated workflow must never reach a retired route. Park it visibly.
        if DeprecatedMobileEndpoints.isDeprecated(request) && !handler.mayUseDeprecatedEndpoint {
            applyFailure(&op, APIError.invalidRequest("This operation targets a retired API route (\(DeprecatedMobileEndpoints.normalized(request.path))). The app must use the canonical route."), now: now)
            operations[op.id] = op
            persistQuietly(op)
            emit(.operationChanged(op))
            draining = false
            drain()
            return
        }

        let operationId = op.id
        log("sending \(op.type) \(short(operationId)) attempt \(op.attempts.attemptCount)")

        let beside = handler.transfersBesideQueue(op)
        httpClient.perform(request) { [weak self] result in
            guard let self = self else { return }
            self.queue.async {
                self.handle(result, operationId: operationId, handler: handler, fromDrain: !beside)
            }
        }
        if beside {
            // A long video runs on its own: the queue goes on with the next record meanwhile.
            draining = false
            drain()
        }
    }

    /// `fromDrain` = this result belongs to the request the drain loop is waiting on; an
    /// external (background-session) completion must never clear the drain flag.
    private func handle(_ result: SyncHTTPResult, operationId: String, handler: SyncOperationHandler, fromDrain: Bool) {
        guard var op = operations[operationId] else {
            // Discarded while in flight — nothing to record.
            if fromDrain { draining = false }
            queue.async { [weak self] in self?.drain() }
            return
        }

        let now = clock()
        var continueDraining = true
        var confirmedFiles: [SyncAsset] = []

        switch result {
        case .failure(let error):
            continueDraining = applyFailure(&op, error, now: now)

        case .response(let response):
            switch handler.interpret(response, for: op, now: now) {
            case .acknowledged(let ack):
                op.state = .synced
                op.acknowledgment = ack
                op.attentionReason = nil
                op.attempts.nextAttemptAt = nil
                op.attempts.lastStatusCode = ack.statusCode
                op.attempts.lastRequestId = ack.requestId
                op.attempts.lastErrorCode = nil
                op.attempts.lastErrorMessage = nil
                op.attempts.lastTransportFailure = nil
                op.attempts.lastDisposition = nil
                // Local evidence is eligible for cleanup ONLY now — the server confirmed it.
                for index in op.assets.indices { op.assets[index].acknowledgedAt = now }
                if handler.removesAssetsAfterAcknowledgment { confirmedFiles = op.assets }
                log("synced \(op.type) \(short(op.id))\(ack.replayed ? " (replayed)" : "")\(handler.removesAssetsAfterAcknowledgment && !op.assets.isEmpty ? " · local file removed" : "")")
            case .failed(let error):
                continueDraining = applyFailure(&op, error, now: now) || handler.waitsAlone(after: error)
            }
        }

        operations[op.id] = op
        // "Sent" is on disk before the file goes. The other way round, a phone that stops in
        // between would hold an unsent record without its file.
        if persistQuietly(op) { confirmedFiles.forEach { SyncAssetWriter.remove($0, in: store.assetsDirectory) } }
        emit(.operationChanged(op))

        // The pass this result belongs to is over BEFORE .drainFinished, so Sync Now callers are
        // answered only when a pass really ends — never by a background upload completing while
        // a pass is still sending (that result leaves `draining` as it is).
        if fromDrain { draining = false }
        if continueDraining {
            queue.async { [weak self] in self?.drain() }
        } else {
            emit(.drainFinished)
            scheduleRetryTimer()
        }
    }

    /// Records the failure on the operation and returns whether the drain should move on
    /// to the next operation (true) or stop and wait (false).
    @discardableResult
    private func applyFailure(_ op: inout SyncOperation, _ error: APIError, now: Date) -> Bool {
        op.attempts.lastStatusCode = error.statusCode
        op.attempts.lastErrorCode = error.code
        op.attempts.lastErrorMessage = error.message
        op.attempts.lastRequestId = error.requestId
        op.attempts.lastTransportFailure = error.transport

        let disposition = error.disposition
        op.attempts.lastDisposition = disposition

        switch disposition {
        case .retry:
            // Temporary: keep it and back off. When nobody can be reached, or Kabba asks for a
            // pause, STOP this pass: hammering the next one helps nobody. When Kabba answered
            // and failed on THIS record, the pass goes on: the oldest record is tried first,
            // so one that keeps failing would hold back every other record on the phone
            // (2026-12-19). Later steps of the same item still wait behind it.
            op.state = .pending
            op.attempts.nextAttemptAt = now.addingTimeInterval(policy.delay(afterAttempt: op.attempts.attemptCount))
            log("retry later \(op.type) \(short(op.id)) — \(error.code ?? error.transport?.rawValue ?? "transport")")
            return error.concernsOnlyThisRequest

        case .waitForAuthentication:
            op.state = .pending
            op.attempts.nextAttemptAt = nil
            setPause(.authentication)
            log("paused for authentication after \(short(op.id))")
            return false

        case .waitForAppUpdate:
            op.state = .pending
            op.attempts.nextAttemptAt = nil
            setPause(.appUpdate)
            log("paused for app update after \(short(op.id))")
            return false

        case .needsAttention:
            // Permanent: park it with everything intact; the queue keeps moving.
            op.state = .needsAttention
            op.attempts.nextAttemptAt = nil
            op.attentionReason = attentionReason(for: error)
            // QUEUE_ASSIGNMENT_CHANGED names the machine the line has now: keep that verdict on the
            // record so the decision can be retired once this phone holds the same machine
            // (StaleAvailabilityRetirement, P10 2026-09-29). Any other rejection records nothing.
            op.assignmentChange = SyncAssignmentChange(error: error, now: now)
            log("needs attention \(op.type) \(short(op.id)) — \(error.code ?? "HTTP \(error.statusCode ?? 0)")")
            return true
        }
    }

    private func attentionReason(for error: APIError) -> String {
        var reason = error.employeeMessage
        if let code = error.code, !reason.contains(code) {
            reason += " (\(code))"
        }
        if let first = error.validationErrors.values.first?.first {
            reason += " — \(first)"
        }
        return reason
    }

    /// An operation about a file the background uploader still has in hand (an upload that outlived
    /// the app) waits for it: Kabba would refuse it for good because it does not have the file yet.
    /// The finished upload drains the queue again.
    private func waitsForItsFile(_ op: SyncOperation) -> Bool {
        guard op.assets.isEmpty, let file = op.payload["client_media_id"]?.stringValue, !file.isEmpty else { return false }
        return operations.values.contains { $0.state == .syncing && $0.assets.contains { $0.clientMediaId == file } }
    }

    /// Earliest pending operation whose backoff gate has opened. Operations sharing an
    /// ordering key (same order product, etc.) are only ever sent in capture order.
    private func nextEligible(now: Date) -> SyncOperation? {
        let pending = operations.values
            .filter { $0.state == .pending }
            .sorted(by: Self.queueOrder)

        var seenKeys = Set<String>()
        for op in pending {
            if isHeld(op) { continue }     // and it holds nobody else back
            let key = op.orderingKey
            let firstForKey = !seenKeys.contains(key)
            seenKeys.insert(key)
            guard firstForKey else { continue }
            if let gate = op.attempts.nextAttemptAt, gate > now { continue }
            if waitsForItsFile(op) { continue }
            return op
        }
        return nil
    }

    /// Not sendable whatever its backoff says: what it belongs to has not reached Kabba, or
    /// another transfer is already running beside the queue.
    private func isHeld(_ op: SyncOperation) -> Bool {
        if op.dependsOn.contains(where: { operations[$0]?.state != .synced }) { return true }
        guard handlers[op.type]?.transfersBesideQueue(op) == true else { return false }
        return operations.values.contains { $0.state == .syncing && handlers[$0.type]?.transfersBesideQueue($0) == true }
    }

    /// A record whose report or part is gone from this phone (a person removed it, or its file
    /// could not be read) can never be sent as it is. It is parked for a person, with its files.
    /// A finished report never goes first: pruneSynced keeps it while anything waits for it.
    private func parkOrphans() {
        for (id, var op) in operations where op.state == .pending {
            guard op.dependsOn.contains(where: { operations[$0] == nil }) else { continue }
            applyFailure(&op, APIError(kind: .invalidRequest, code: Self.dependencyRemoved,
                                       message: "The record this belongs to was removed from this phone."), now: clock())
            operations[id] = op
            persistQuietly(op)
            emit(.operationChanged(op))
        }
    }

    private func scheduleRetryTimer() {
        retryTimer?.cancel()
        retryTimer = nil
        guard _pause == .none else { return }

        let now = clock()
        let gates = operations.values
            .filter { $0.state == .pending && !isHeld($0) }
            .compactMap { $0.attempts.nextAttemptAt }
        guard let earliest = gates.min() else { return }

        let delay = max(0.05, earliest.timeIntervalSince(now))
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.retryTimer = nil
            self.log("retry timer fired")
            self.drain()
        }
        retryTimer = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    // MARK: - Persistence / bootstrap

    private func loadFromStore() {
        queue.sync {
            let loaded = (try? store.loadAll()) ?? []
            let now = clock()
            for var op in loaded {
                // A record still marked `.syncing` at launch was interrupted mid-request (the
                // process that owned it is gone). Re-sending is safe thanks to the operation id,
                // so it goes straight back to pending. `policy.staleSyncingTimeout` is only
                // consulted for the diagnostic line — the reset is unconditional.
                if op.state == .syncing {
                    let age = op.attempts.lastAttemptedAt.map { now.timeIntervalSince($0) } ?? .infinity
                    log("recovering interrupted \(op.type) \(short(op.id)) (age \(Int(age.isFinite ? age : 0))s, stale after \(Int(policy.staleSyncingTimeout))s)")
                    op.state = .pending
                    op.attempts.nextAttemptAt = nil
                    persistQuietly(op)
                }
                operations[op.id] = op
                lastQueuedAt = max(lastQueuedAt, op.queuedAt)
            }
            log("loaded \(operations.count) operation(s) from store")
        }
    }

    @discardableResult
    private func persistQuietly(_ op: SyncOperation) -> Bool {
        do {
            try store.save(op)
            return true
        } catch {
            log("persist failed for \(short(op.id)): \(error.localizedDescription)")
            return false
        }
    }

    private func setPause(_ pause: SyncPause) {
        guard _pause != pause else { return }
        _pause = pause
        emit(.pauseChanged(pause))
    }

    // MARK: - Utilities

    private var isOnQueue: Bool { DispatchQueue.getSpecific(key: queueKey) == true }

    private func onQueueSync<T>(_ body: () throws -> T) rethrows -> T {
        if isOnQueue { return try body() }
        return try queue.sync(execute: body)
    }

    private func emit(_ event: SyncEngineEvent) {
        eventHandler?(event)
        if event == .drainFinished, isOnQueue, !draining { answerPassWaiters() }
    }

    /// A pass ended: every Sync Now caller learns what it did.
    private func answerPassWaiters() {
        guard !passWaiters.isEmpty else { return }
        let waiters = passWaiters
        passWaiters = []
        let after = Array(operations.values)
        for waiter in waiters {
            waiter.completion(SyncPassReport.make(before: waiter.before, after: after, pause: _pause))
        }
    }

    private func log(_ line: String) {
        logger?("[sync] " + line)
    }

    private func short(_ id: String) -> String {
        String(id.prefix(8))
    }
}
