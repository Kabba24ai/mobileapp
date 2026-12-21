//
//  KabbaSync.swift
//  RentnKing — Sync App layer (UIKit + BackgroundTasks)
//
//  Bootstraps the ONE Sync Engine for the app, wires its triggers, and bridges
//  its events to NotificationCenter on the main queue for the UI.
//
//  Triggers (the queue on disk is the truth; each of these only calls kick()):
//   • app launch (bootstrap)                  • app became active
//   • connectivity restored (AppDelegate)     • a new operation was enqueued
//   • BGAppRefreshTask (opportunistic)        • login completed (sessionDidStart)
//
//  Dispatch offline (Phase 3): the same launch / app-active moments also ask the
//  one Dispatch reconciliation coordinator (DispatchOfflineSync) to repair the
//  durable Dispatch working set. It never polls.
//

import UIKit
import BackgroundTasks

extension Notification.Name {
    /// userInfo: ["operationId": String, "state": String]
    static let kabbaSyncOperationChanged = Notification.Name("ai.kabba.sync.operationChanged")
    static let kabbaSyncQueueChanged     = Notification.Name("ai.kabba.sync.queueChanged")
    /// A photo or video got further on its way to Kabba. At most once per percent.
    static let kabbaUploadProgressed     = Notification.Name("ai.kabba.sync.uploadProgressed")
    /// userInfo: ["pause": String]
    static let kabbaSyncPauseChanged     = Notification.Name("ai.kabba.sync.pauseChanged")
}

enum KabbaSync {

    static let backgroundRefreshIdentifier = "com.RentnKingNew.app.sync.refresh"

    private(set) static var engine: SyncEngine?
    private(set) static var client: KabbaAPIClient?
    private(set) static var installation: InstallationIdentity?
    private(set) static var contextStore: ChecklistContextStore?
    private(set) static var checklistContexts: ChecklistContextClient?
    /// Dispatch offline Phase 5: the orders' frozen Terms agreements this phone holds (per company).
    private(set) static var termsAgreements: TermsAgreementStore?
    /// Next Stop (2026-10-18): the driver's shop stop — local workflow state, never a queued operation.
    private(set) static var nextStop: NextStopStore?
    /// MOBILE-QUALITY-01: a content-free trace of records a person removed from the queue (30 days).
    private(set) static var removedRecords: SyncRemovedRecordLog?

    private static var observers: [NSObjectProtocol] = []
    private static var sessionExpiredHandler: (() -> Void)?

    static var isReady: Bool { engine != nil }

    /// Idempotent. Call from application(_:didFinishLaunchingWithOptions:) — BGTask
    /// registration must happen before the app finishes launching.
    static func bootstrap(baseURL: @escaping () -> URL?,
                          accessToken: @escaping () -> String?,
                          language: @escaping () -> String,
                          legacyMigrations: [() -> Void] = [],
                          onSessionExpired: (() -> Void)? = nil) {
        guard engine == nil else { return }

        do {
            let root = try FileSyncOperationStore.defaultRootDirectory()
            let store = try FileSyncOperationStore(rootDirectory: root)
            let installation = InstallationIdentity(directory: root)

            let configuration = KabbaAPIClientConfiguration(
                baseURL: baseURL,
                accessToken: accessToken,
                language: language,
                metadata: { MobileClientMetadata.current(installation: installation) }
            )
            let client = KabbaAPIClient.configure(configuration)

            let assets: () -> URL? = { store.assetsDirectory }
            let hasSession: () -> Bool = { accessToken().map { !$0.isEmpty } ?? false && baseURL() != nil }
            client.assetsDirectory = store.assetsDirectory
            let engine = SyncEngine(store: store,
                                    httpClient: client,
                                    handlers: [
                                        DriverChecklistSyncHandler(hasSession: hasSession),
                                        // Phase 3 — canonical checklist contract
                                        ChecklistCompleteSyncHandler(leg: .delivery, hasSession: hasSession),
                                        ChecklistCompleteSyncHandler(leg: .return, hasSession: hasSession),
                                        ChecklistPrepareSyncHandler(leg: .delivery, hasSession: hasSession),
                                        ChecklistPrepareSyncHandler(leg: .return, hasSession: hasSession),
                                        LegacyChecklistSubmitSyncHandler(hasSession: hasSession),
                                        FulfillmentInputsSyncHandler(hasSession: hasSession),
                                        // Local-first T&C — durable evidence of a signed Terms & Conditions
                                        TermsAcceptSyncHandler(hasSession: hasSession),
                                        // Dispatch offline Phase 5 — a signature captured on this phone
                                        TermsSignSyncHandler(hasSession: hasSession),
                                        // (queue_line.mark_staged retired 2026-09 — staging is the
                                        //  Delivery Checklist's Save: delivery_checklist.prepare + mark_staged)
                                        // Pre-departure preparation lifecycle (2026-09) — the yard
                                        // substitutes the physical unit, or restarts a saved
                                        // non-final checklist. Both discard a preparation cycle.
                                        EquipmentSubstitutionSyncHandler(hasSession: hasSession),
                                        ChecklistRestartSyncHandler(leg: .delivery, hasSession: hasSession),
                                        ChecklistRestartSyncHandler(leg: .return, hasSession: hasSession),
                                        // Assembly Review (2026-09-14) — availability confirmations
                                        // per order product (grouping is derived server-side).
                                        AvailabilitySyncHandler(hasSession: hasSession),
                                        // Phase 6A — Manual Dispatch status transitions (Dispatch parity)
                                        ManualDispatchSyncHandler(hasSession: hasSession),
                                        // 2026-11 — one item of a manual task picked up / delivered
                                        ManualDispatchItemProgressSyncHandler(hasSession: hasSession),
                                        // Next Stop route events (2026-10-20) — the driver's answers
                                        // as route evidence for Driver Efficiency (record-only).
                                        NextStopRouteEventSyncHandler(hasSession: hasSession),
                                        MediaUploadSyncHandler(kind: .delivery, hasSession: hasSession, assetsDirectory: assets),
                                        ConfirmDeliveryVideoSyncHandler(hasSession: hasSession),
                                        MediaUploadSyncHandler(kind: .pickup, hasSession: hasSession, assetsDirectory: assets),
                                        MediaUploadSyncHandler(kind: .license, hasSession: hasSession, assetsDirectory: assets),
                                    ] + DamageSyncHandler.all(hasSession: hasSession,   // Equipment Damage Management (2026-12-18)
                                                              currentTenantKey: { KabbaTenantScope.currentKey },
                                                              senderId: { UserDefaults.standard.user?.id },
                                                              assetsDirectory: assets))

            // Per company (Dispatch offline Phase 4, Amendment B): the login api_url's tenant key.
            let contextStore = try ChecklistContextStore(rootDirectory: root, tenantKey: { KabbaTenantScope.currentKey })
            KabbaSync.contextStore = contextStore
            KabbaSync.checklistContexts = ChecklistContextClient(client: client, store: contextStore)
            KabbaSync.termsAgreements = try? TermsAgreementStore(rootDirectory: root, tenantKey: { KabbaTenantScope.currentKey })

            // Next Stop (2026-10-18): where the driver said they are heading when
            // the next stop is not a Dispatch mission — the shop. Beside the other
            // tenant-scoped stores, but with NO Sync Engine handler: it is local
            // workflow state the driver resumes, not work the server reconciles.
            // Per company AND signed-in driver: on a shared phone a trip is never another driver's.
            let nextStop = try? NextStopStore(rootDirectory: root, tenantKey: {
                NextStopStore.scopeKey(tenant: KabbaTenantScope.currentKey, driverId: UserDefaults.standard.user?.id)
            })
            KabbaSync.nextStop = nextStop
            if let nextStop = nextStop { NextStopCoordinator.configure(store: nextStop) }

            // Dispatch offline (Phase 3): the company-wide durable Dispatch working set.
            DispatchOfflineSync.configure(rootDirectory: root, client: client, baseURL: baseURL, accessToken: accessToken)

            engine.logger = { line in
                #if DEBUG
                print(line)
                #endif
            }
            engine.eventHandler = { event in
                DispatchQueue.main.async { publish(event) }
            }

            KabbaSync.engine = engine
            KabbaSync.client = client
            KabbaSync.installation = installation
            KabbaSync.removedRecords = SyncRemovedRecordLog(directory: root)
            KabbaSync.sessionExpiredHandler = onSessionExpired

            // Phase 5 — session record, update-required gate, and the install id the share
            // extension puts on its own requests. The gate may pause the engine BEFORE the
            // first drain when a persisted 426 verdict still applies to this build.
            KabbaSession.configure(rootDirectory: root)
            KabbaUpdateGate.shared.configure(rootDirectory: root, engine: engine)
            KabbaSharedClientHeaders.publishInstallationId(installation.identifier())

            // Old MMKV queues → durable operations. Runs once per launch; each migration clears its source.
            legacyMigrations.forEach { $0() }

            registerBackgroundRefresh()
            observeLifecycle()
            engine.pruneSynced()
            // P10 (2026-09-29): a parked Available the office moved past is retired as soon as this
            // phone holds the line's new unit — including records parked by an earlier build.
            StaleAvailabilityReconciler.schedule(reason: "launch")

            // Phase 4 — background transfers. Results that arrive after a relaunch go straight to
            // the engine; operations whose upload task is STILL alive are held so the launch kick
            // cannot re-send them. The first drain waits for that answer (a few ms) — a missed
            // hold would only cost a duplicate request the server converges anyway.
            let uploader = SyncBackgroundUploader.shared
            uploader.configure(rootDirectory: root)
            uploader.externalCompletion = { operationId, result in
                engine.completeExternalTransfer(operationId: operationId, result: result)
            }
            uploader.progressChanged = { operationId, _ in
                KabbaDamageSync.transferProgressed(operationId)
                DispatchQueue.main.async { NotificationCenter.default.post(name: .kabbaUploadProgressed, object: nil) }
            }
            uploader.restore { inFlight in
                inFlight.forEach { engine.holdForExternalTransfer(operationId: $0) }
                engine.kick(reason: "launch")
            }

            DispatchOfflineSync.trigger(.launch)
        } catch {
            // The engine stays nil; legacy code paths keep working exactly as before.
            #if DEBUG
            print("[sync] bootstrap failed: \(error)")
            #endif
        }
    }

    // MARK: - Triggers

    static func kick(_ reason: String, ignoreBackoff: Bool = false) {
        engine?.kick(reason: reason, ignoreBackoff: ignoreBackoff)
    }

    /// Settings → Sync "Sync Now": one pass, then what it did (on main). nil = no engine.
    static func syncNow(_ reason: String, completion: @escaping (SyncPassReport?) -> Void) {
        guard let engine = engine else { completion(nil); return }
        engine.syncNow(reason: reason) { report in
            DispatchQueue.main.async { completion(report) }
        }
    }

    /// A person removed ONE record from the queue after reviewing it (Settings → Sync).
    /// Deletes the record and its own files; keeps a content-free trace of who removed what.
    @discardableResult
    static func removeRecord(_ operationId: String,
                             engine: SyncEngine? = KabbaSync.engine,
                             log: SyncRemovedRecordLog? = KabbaSync.removedRecords,
                             reason: String? = nil) throws -> SyncRemovedRecord {
        guard let engine = engine else { throw SyncEngineError.unknownOperation(operationId) }
        let removed = try engine.remove(operationId: operationId)
        let user = UserDefaults.standard.user
        let trace = SyncRemovedRecord.of(removed, removedAt: Date(), byUserId: user?.id, byName: user?.full_name, reason: reason)
        try? log?.append(trace)   // the trace never blocks the person's decision
        NotificationCenter.default.post(name: .kabbaSyncQueueChanged, object: nil)
        KabbaDamageSync.operationChanged(removed)
        return trace
    }

    /// Login succeeded: lift an authentication pause and drain what accumulated while signed out.
    static func sessionDidStart() {
        engine?.authenticationRestored()
        // The tenant exists from here on: judge any Available parked before sign-in (P10).
        StaleAvailabilityReconciler.schedule(reason: "login")
        KabbaDamageSync.sessionDidStart()
    }

    /// Explicit logout: stop sending (operations stay stored for the next session).
    static func sessionDidEnd() {
        engine?.authenticationLost()
        KabbaSession.end()
    }

    /// The server's non-blocking update advice from the most recent response (policy headers).
    static var updateAdvice: UpdateAdvice? { client?.latestUpdateAdvice }

    // MARK: - Background refresh (opportunistic; the queue never depends on it)

    private static func registerBackgroundRefresh() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: backgroundRefreshIdentifier, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handleBackgroundRefresh(refresh)
        }
    }

    static func scheduleBackgroundRefresh() {
        guard let engine = engine, engine.summary().outstanding > 0 else { return }
        let request = BGAppRefreshTaskRequest(identifier: backgroundRefreshIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            #if DEBUG
            print("[sync] background refresh not scheduled: \(error)")
            #endif
        }
    }

    private static func handleBackgroundRefresh(_ task: BGAppRefreshTask) {
        scheduleBackgroundRefresh()
        guard let engine = engine else {
            task.setTaskCompleted(success: false)
            return
        }

        var finished = false
        let finish: (Bool) -> Void = { success in
            guard !finished else { return }
            finished = true
            task.setTaskCompleted(success: success)
        }
        task.expirationHandler = { finish(false) }

        engine.kick(reason: "background refresh", ignoreBackoff: true)

        // Poll briefly; the system gives us ~30 s. Whatever did not finish stays queued.
        let deadline = Date().addingTimeInterval(25)
        func check() {
            let summary = engine.summary()
            if summary.outstanding == 0 || summary.pause != .none || Date() >= deadline {
                finish(summary.outstanding == 0)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { check() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { check() }
    }

    // MARK: - Lifecycle + auth

    private static func observeLifecycle() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            kick("didBecomeActive")
            DispatchOfflineSync.trigger(.foreground)
        })
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            scheduleBackgroundRefresh()
        })
        observers.append(center.addObserver(forName: .kabbaAuthenticationExpired, object: nil, queue: .main) { _ in
            engine?.authenticationLost()
            sessionExpiredHandler?()
        })
        // Phase 5 — 426 from either network layer: persist the verdict, pause, show Update Required.
        observers.append(center.addObserver(forName: .kabbaAppUpdateRequired, object: nil, queue: .main) { note in
            KabbaUpdateGate.shared.handle(policyBody: note.userInfo?["policy"] as? Data,
                                          requestId: note.userInfo?["request_id"] as? String)
        })
        // Phase 5 — sliding expiry echoed by the server keeps the local session record honest.
        observers.append(center.addObserver(forName: .kabbaSessionExpiryChanged, object: nil, queue: .main) { note in
            KabbaSession.noteServerContact(expiresAtHeader: note.userInfo?["expires_at"] as? String)
        })
    }

    // MARK: - Event bridging

    private static func publish(_ event: SyncEngineEvent) {
        let center = NotificationCenter.default
        switch event {
        case .operationChanged(let op):
            center.post(name: .kabbaSyncOperationChanged, object: nil,
                        userInfo: ["operationId": op.id, "state": op.state.rawValue])
            center.post(name: .kabbaSyncQueueChanged, object: nil)
            KabbaDamageSync.operationChanged(op)
            // A QUEUE_ASSIGNMENT_CHANGED rejection just parked an Available: judge it now against
            // the unit this phone already holds (the package usually refreshed first).
            if StaleAvailabilityReconciler.concerns(op) { StaleAvailabilityReconciler.schedule(reason: "rejection \(op.id.prefix(8))") }
        case .pauseChanged(let pause):
            center.post(name: .kabbaSyncPauseChanged, object: nil, userInfo: ["pause": pause.rawValue])
            center.post(name: KabbaDamageSync.didChange, object: nil)
            center.post(name: .kabbaSyncQueueChanged, object: nil)
        case .drainFinished:
            center.post(name: .kabbaSyncQueueChanged, object: nil)
        }
    }
}
