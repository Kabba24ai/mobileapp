//
//  DamageOperations.swift
//  RentnKing — Sync Core (Foundation only)
//
//  Equipment Damage Management on the Sync Engine (2026-12-18). Three kinds of record, all
//  about a MACHINE, never about an order:
//
//    damage_report.create   → POST damage-management/units/{unit}/observations   (JSON)
//    damage_part.create     → POST damage-management/units/{unit}/parts          (JSON)
//    damage_media.upload    → POST damage-management/units/{unit}/media          (one file)
//
//  Ids. The phone names everything it creates: client_report_id, client_part_id and
//  client_media_id are generated once, at capture, and never change. A report's and a part's
//  operation id IS its client id, so whatever belongs to it can name it and wait for it.
//
//  Waiting. A photo of a report is not sent until Kabba has that report (dependsOn). It holds
//  nobody else back while it waits (its own ordering lane), and a video travels beside the
//  queue, so a long upload never delays the next report.
//
//  Who and where. Every record carries the employee who captured it (`captured_by`) and the
//  company it was captured for. It is never sent to another company (DamageOperationGuard).
//

import Foundation

// MARK: - What a person captured

/// New damage, or (findingId set) one more observation of damage Kabba already has.
struct DamageReportDraft: Equatable {
    var equipmentUniqueId: String
    var equipmentId: Int
    /// The Rental Ready checklist question, nil = "Other / unknown".
    var questionId: Int?
    /// Its wording when it was chosen: kept when the question is gone before this arrives.
    var questionLabel: String?
    var summary: String
    /// "unknown" | "stop_use" | "cosmetic"
    var observedImpact: String
    var findingId: Int?
    /// Why there is no photo or video. nil = files follow.
    var evidenceExceptionReason: String?
    /// Information only: it never changes the machine's hours.
    var hourReading: Double?
    /// Information only: it never moves the machine.
    var locationNote: String?
    /// nil = the employee signed in when it is saved.
    var capturedByUserId: String?
    var capturedAt: Date
    /// 1.0.35: none | assess | service_ticket. Kept on the damage; it creates nothing.
    var repairAssessment: String?

    init(equipmentUniqueId: String, equipmentId: Int, questionId: Int? = nil, questionLabel: String? = nil,
         summary: String, observedImpact: String, findingId: Int? = nil, evidenceExceptionReason: String? = nil,
         hourReading: Double? = nil, locationNote: String? = nil, capturedByUserId: String? = nil, capturedAt: Date = Date(),
         repairAssessment: String? = nil) {
        self.equipmentUniqueId = equipmentUniqueId
        self.equipmentId = equipmentId
        self.questionId = questionId
        self.questionLabel = questionLabel
        self.summary = summary
        self.observedImpact = observedImpact
        self.findingId = findingId
        self.evidenceExceptionReason = evidenceExceptionReason
        self.hourReading = hourReading
        self.locationNote = locationNote
        self.capturedByUserId = capturedByUserId
        self.capturedAt = capturedAt
        self.repairAssessment = repairAssessment
    }
}

/// A part somebody needs, documented at the machine. It orders nothing. New parts only:
/// changing a part that is already on Kabba is done online.
struct DamagePartDraft: Equatable {
    var equipmentUniqueId: String
    var equipmentId: Int
    /// The damage it is for: one Kabba has …
    var findingId: Int?
    /// … or a report from this phone. At most one of the two; neither = the machine only.
    var clientReportId: String?
    /// Required, even a guess.
    var workingName: String
    var partNumber: String?
    /// "unknown" | "tentative" | "verified" (verified needs a part number)
    var partNumberConfidence: String?
    var locationOnMachine: String?
    var quantity: Double?
    var dimensions: String?
    var fitmentNotes: String?
    var serviceTicketPartId: Int?
    /// nil = the employee signed in when it is saved.
    var capturedByUserId: String?
    var capturedAt: Date

    init(equipmentUniqueId: String, equipmentId: Int, findingId: Int? = nil, clientReportId: String? = nil,
         workingName: String, partNumber: String? = nil, partNumberConfidence: String? = nil,
         locationOnMachine: String? = nil, quantity: Double? = nil, dimensions: String? = nil, fitmentNotes: String? = nil,
         serviceTicketPartId: Int? = nil, capturedByUserId: String? = nil, capturedAt: Date = Date()) {
        self.equipmentUniqueId = equipmentUniqueId
        self.equipmentId = equipmentId
        self.findingId = findingId
        self.clientReportId = clientReportId
        self.workingName = workingName
        self.partNumber = partNumber
        self.partNumberConfidence = partNumberConfidence
        self.locationOnMachine = locationOnMachine
        self.quantity = quantity
        self.dimensions = dimensions
        self.fitmentNotes = fitmentNotes
        self.serviceTicketPartId = serviceTicketPartId
        self.capturedByUserId = capturedByUserId
        self.capturedAt = capturedAt
    }
}

/// What a photo or video belongs to.
enum DamageMediaParent: Equatable {
    /// A report made on this phone, whether or not Kabba has it yet.
    case report(clientReportId: String)
    /// Damage Kabba already has.
    case finding(id: Int, observationId: Int?)
    /// A part documented on this phone, whether or not Kabba has it yet.
    case part(clientPartId: String)
    /// A part Kabba already has.
    case existingPart(id: Int)
    /// The machine only.
    case equipment

    /// The record on this phone that has to arrive first.
    var clientId: String? {
        switch self {
        case .report(let id), .part(let id): return id
        case .finding, .existingPart, .equipment: return nil
        }
    }
}

/// One captured file. The files are already in the protected assets directory.
struct DamageMediaCapture: Equatable {
    var equipmentUniqueId: String
    var equipmentId: Int
    var parent: DamageMediaParent
    var isVideo: Bool
    /// DamageMediaPurpose on the server: damage, wide, close_up, part_label …
    var purpose: String
    var caption: String?
    var capturedAt: Date
    var width: Int?
    var height: Int?
    var durationSeconds: Double?
    var capturedByUserId: String?
    /// The file itself; its clientMediaId IS the capture's identity.
    var file: SyncAsset
    var thumbnail: SyncAsset?
}

// MARK: - Building the operations

enum DamageOperation {

    static let reportType = "damage_report.create"
    static let mediaType = "damage_media.upload"
    static let partType = "damage_part.create"

    static let types: Set<String> = [reportType, mediaType, partType]
    static func isDamage(_ type: String) -> Bool { types.contains(type) }

    /// Kabba answers these while the report or part a file names has not arrived (409, retryable).
    static let parentNotReceived: Set<String> = ["REPORT_NOT_RECEIVED", "PART_NOT_RECEIVED"]

    static let fileField = "file"
    static let thumbnailField = "thumbnail"

    enum Problem: Error, Equatable {
        case missing(String)
    }

    /// Who captured it and for which company: the two facts every damage record keeps.
    struct Origin: Equatable {
        var tenantKey: String
        var capturedBy: String?
    }

    // MARK: Report

    static func reportPayload(_ draft: DamageReportDraft, clientReportId: String, capturedBy: String?) -> JSONValue {
        var body: [String: JSONValue] = [
            "client_report_id": .string(clientReportId),
            "note": .string(clean(draft.summary) ?? ""),
            "occurred_at": .string(KabbaISO8601.string(from: draft.capturedAt)),
            "captured_at": .string(KabbaISO8601.string(from: draft.capturedAt)),
        ]
        body["observed_impact"] = clean(draft.observedImpact).map(JSONValue.string)
        body["finding_id"] = draft.findingId.map(number)
        body["question_id"] = draft.questionId.map(number)
        body["question_label"] = clean(draft.questionLabel).map(JSONValue.string)
        if let reason = clean(draft.evidenceExceptionReason) {
            body["evidence_exception_reason"] = .string(reason)
        } else {
            body["media_to_follow"] = .bool(true)
        }
        body["hour_reading"] = draft.hourReading.map(JSONValue.number)
        body["location_note"] = clean(draft.locationNote).map(JSONValue.string)
        body["captured_by"] = clean(draft.capturedByUserId ?? capturedBy).map(JSONValue.string)
        body["repair_assessment"] = clean(draft.repairAssessment).map(JSONValue.string)
        return .object(body)
    }

    @discardableResult
    static func enqueueReport(_ draft: DamageReportDraft, origin: Origin, into engine: SyncEngine,
                              clientReportId: String = newClientId()) throws -> SyncOperation {
        guard clean(draft.equipmentUniqueId) != nil else { throw Problem.missing("equipment") }
        guard clean(draft.summary) != nil else { throw Problem.missing("description") }
        return try engine.enqueue(type: reportType,
                                  payload: reportPayload(draft, clientReportId: clientReportId, capturedBy: origin.capturedBy),
                                  identity: SyncBusinessIdentity(equipmentUniqueId: draft.equipmentUniqueId,
                                                                 employeeId: draft.capturedByUserId ?? origin.capturedBy),
                                  capturedAt: draft.capturedAt,
                                  displayTitle: (draft.findingId == nil ? "Damage report" : "Damage observation") + " · " + short(draft.summary),
                                  operationId: clientReportId,
                                  // Reports about one machine go in capture order, and never wait behind order work.
                                  local: SyncLocalFacts(tenantKey: origin.tenantKey, orderingLane: "damage|" + draft.equipmentUniqueId))
    }

    // MARK: Part

    static func partPayload(_ draft: DamagePartDraft, clientPartId: String, capturedBy: String?) -> JSONValue {
        var body: [String: JSONValue] = [
            "client_part_id": .string(clientPartId),
            "idempotency_key": .string(clientPartId),
            "working_name": .string(clean(draft.workingName) ?? ""),
            "captured_at": .string(KabbaISO8601.string(from: draft.capturedAt)),
        ]
        body["finding_id"] = draft.findingId.map(number)
        if draft.findingId == nil { body["client_report_id"] = clean(draft.clientReportId).map(JSONValue.string) }
        body["part_number"] = clean(draft.partNumber).map(JSONValue.string)
        body["part_number_confidence"] = clean(draft.partNumberConfidence).map(JSONValue.string)
        body["location_on_machine"] = clean(draft.locationOnMachine).map(JSONValue.string)
        body["quantity"] = draft.quantity.map(JSONValue.number)
        body["dimensions"] = clean(draft.dimensions).map(JSONValue.string)
        body["fitment_notes"] = clean(draft.fitmentNotes).map(JSONValue.string)
        body["service_ticket_part_id"] = draft.serviceTicketPartId.map(number)
        body["captured_by"] = clean(draft.capturedByUserId ?? capturedBy).map(JSONValue.string)
        return .object(body)
    }

    @discardableResult
    static func enqueuePart(_ draft: DamagePartDraft, origin: Origin, into engine: SyncEngine,
                            clientPartId: String = newClientId()) throws -> SyncOperation {
        guard clean(draft.equipmentUniqueId) != nil else { throw Problem.missing("equipment") }
        guard clean(draft.workingName) != nil else { throw Problem.missing("part name") }
        return try engine.enqueue(type: partType,
                                  payload: partPayload(draft, clientPartId: clientPartId, capturedBy: origin.capturedBy),
                                  identity: SyncBusinessIdentity(equipmentUniqueId: draft.equipmentUniqueId,
                                                                 employeeId: draft.capturedByUserId ?? origin.capturedBy),
                                  capturedAt: draft.capturedAt,
                                  displayTitle: "Part · " + short(draft.workingName),
                                  operationId: clientPartId,
                                  local: SyncLocalFacts(dependsOn: dependency(on: draft.findingId == nil ? draft.clientReportId : nil, in: engine),
                                                        tenantKey: origin.tenantKey, orderingLane: clientPartId))
    }

    // MARK: Photo / video

    static func mediaPayload(_ capture: DamageMediaCapture) -> JSONValue {
        var body: [String: JSONValue] = [
            "client_media_id": .string(capture.file.clientMediaId),
            "purpose": .string(capture.purpose),
            "captured_at": .string(KabbaISO8601.string(from: capture.capturedAt)),
        ]
        body["caption"] = clean(capture.caption).map(JSONValue.string)
        body["width"] = capture.width.map(number)
        body["height"] = capture.height.map(number)
        body["duration_seconds"] = capture.durationSeconds.map(JSONValue.number)
        body["captured_by"] = clean(capture.capturedByUserId).map(JSONValue.string)
        return .object(body.merging(parentFields(capture.parent)) { _, new in new })
    }

    static func parentFields(_ parent: DamageMediaParent) -> [String: JSONValue] {
        switch parent {
        case .report(let id):                  return ["client_report_id": .string(id)]
        case .part(let id):                    return ["client_part_id": .string(id)]
        case .existingPart(let id):            return ["part_id": number(id)]
        case .finding(let id, let observation):
            var fields = ["finding_id": number(id)]
            fields["observation_id"] = observation.map(number)
            return fields
        case .equipment:                       return [:]
        }
    }

    static let parentKeys = ["client_report_id", "client_part_id", "part_id", "finding_id", "observation_id"]

    @discardableResult
    static func enqueueMedia(_ capture: DamageMediaCapture, origin: Origin, into engine: SyncEngine,
                             operationId: String = newClientId()) throws -> SyncOperation {
        guard clean(capture.equipmentUniqueId) != nil else { throw Problem.missing("equipment") }
        var capture = capture
        if clean(capture.capturedByUserId) == nil { capture.capturedByUserId = origin.capturedBy }
        return try engine.enqueue(type: mediaType,
                                  payload: mediaPayload(capture),
                                  identity: SyncBusinessIdentity(equipmentUniqueId: capture.equipmentUniqueId, employeeId: capture.capturedByUserId),
                                  capturedAt: capture.capturedAt,
                                  assets: [capture.file] + (capture.thumbnail.map { [$0] } ?? []),
                                  displayTitle: mediaTitle(isVideo: capture.isVideo, parent: capture.parent, purpose: capture.purpose),
                                  operationId: operationId,
                                  local: SyncLocalFacts(dependsOn: dependency(on: capture.parent.clientId, in: engine),
                                                        tenantKey: origin.tenantKey, orderingLane: operationId))
    }

    static func mediaTitle(isVideo: Bool, parent: DamageMediaParent, purpose: String) -> String {
        let noun = isVideo ? "video" : "photo"
        switch parent {
        case .part, .existingPart: return "Part \(noun)"
        case .report, .finding, .equipment: return purpose.hasPrefix("part_") ? "Part \(noun)" : "Damage \(noun)"
        }
    }

    // MARK: Moving a file to another report

    /// Gives a file or a part that is still on this phone another parent (its report was removed,
    /// refused, or the person chose the wrong one). It keeps its own id and its file.
    static func attach(_ operationId: String, to parent: DamageMediaParent, in engine: SyncEngine) throws {
        let dependsOn = dependency(on: parent.clientId, in: engine)
        try engine.reassign(operationId: operationId) { op in
            guard var body = op.payload.objectValue else { throw Problem.missing("record") }
            switch (op.type, parent) {
            case (mediaType, _):
                parentKeys.forEach { body[$0] = nil }
                op.displayTitle = mediaTitle(isVideo: op.assets.first?.mimeType.hasPrefix("video/") == true, parent: parent,
                                             purpose: body["purpose"]?.stringValue ?? "")
            case (partType, .report), (partType, .finding(_, nil)):
                body["client_report_id"] = nil
                body["finding_id"] = nil
            default:
                throw Problem.missing("report")
            }
            op.payload = .object(body.merging(parentFields(parent)) { _, new in new })
            op.local?.dependsOn = dependsOn
        }
    }

    /// Everything that waits for `clientReportId` on this phone moves to another report, then the
    /// refused report itself goes. In that order, so a crash in between loses nothing.
    static func replaceReport(_ clientReportId: String, with draft: DamageReportDraft, origin: Origin, in engine: SyncEngine) throws -> SyncOperation {
        guard let old = engine.operation(id: clientReportId), old.type == reportType, old.state == .needsAttention else {
            throw Problem.missing("refused report")
        }
        let new = try enqueueReport(draft, origin: origin, into: engine)
        for op in engine.snapshot() where !op.isTerminal && op.payload["client_report_id"]?.stringValue == clientReportId && op.id != clientReportId {
            try attach(op.id, to: .report(clientReportId: new.id), in: engine)
        }
        try engine.remove(operationId: clientReportId)
        return new
    }

    /// Files and parts on this phone that belong to the report or part `clientId`, oldest first.
    static func belonging(to clientId: String, in operations: [SyncOperation]) -> [SyncOperation] {
        operations.filter { op in
            guard isDamage(op.type), op.id != clientId else { return false }
            return op.payload["client_report_id"]?.stringValue == clientId || op.payload["client_part_id"]?.stringValue == clientId
        }
    }

    // MARK: Helpers

    static func mimeType(fileExtension: String, isVideo: Bool) -> String {
        switch fileExtension.lowercased() {
        case "mov", "qt":     return "video/quicktime"
        case "mp4":           return "video/mp4"
        case "m4v":           return "video/x-m4v"
        case "png":           return "image/png"
        case "heic":          return "image/heic"
        case "jpg", "jpeg":   return "image/jpeg"
        default:              return isVideo ? "video/mp4" : "image/jpeg"
        }
    }

    static func newClientId() -> String { UUID().uuidString.lowercased() }

    /// Waits only for a record this phone still holds. One it no longer holds was accepted by
    /// Kabba long ago (a finished report is kept while anything waits for it).
    private static func dependency(on clientId: String?, in engine: SyncEngine) -> [String] {
        guard let id = clean(clientId), engine.operation(id: id) != nil else { return [] }
        return [id]
    }

    private static func number(_ value: Int) -> JSONValue { .number(Double(value)) }

    static func clean(_ text: String?) -> String? {
        guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    private static func short(_ text: String) -> String {
        let line = (clean(text) ?? "").components(separatedBy: .newlines).joined(separator: " ")
        return line.count > 60 ? String(line.prefix(60)) + "…" : line
    }
}

// MARK: - Requests

enum DamageRequestFactory {

    static func path(_ operation: SyncOperation) throws -> String {
        guard let unit = DamageOperation.clean(operation.identity.equipmentUniqueId),
              let encoded = unit.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.~"))) else {
            throw SyncHandlerError.invalidPayload("The damage record does not name its machine")
        }
        let resource: String
        switch operation.type {
        case DamageOperation.reportType: resource = "observations"
        case DamageOperation.partType:   resource = "parts"
        default:                         resource = "media"
        }
        return "damage-management/units/\(encoded)/\(resource)"
    }

    /// `senderId`: who is signed in now. Kabba keeps an operation id for the account that first
    /// used it and refuses it from another one, so a record another employee sends gets its own
    /// operation id. What makes it the same record is its client id, which never changes.
    static func request(for operation: SyncOperation, senderId: String?) throws -> SyncHTTPRequest {
        guard let payload = operation.payloadToSend.objectValue else {
            throw SyncHandlerError.invalidPayload("The damage record cannot be read")
        }
        let endpoint = try path(operation)
        if operation.type == DamageOperation.mediaType {
            guard payload["client_media_id"]?.stringValue?.isEmpty == false, operation.assets.contains(where: { $0.fieldName == DamageOperation.fileField }) else {
                throw SyncHandlerError.invalidPayload("The photo or video has no file")
            }
        }
        return SyncHTTPRequest(method: "POST",
                               path: endpoint,
                               headers: ["X-Operation-Id": ledgerId(operation, senderId: senderId)],
                               jsonBody: .object(payload),
                               operationId: operation.id,
                               attachments: operation.type == DamageOperation.mediaType ? operation.assets : [],
                               prefersBackgroundTransfer: operation.type == DamageOperation.mediaType,
                               tenantKey: operation.tenantKey)
    }

    static func ledgerId(_ operation: SyncOperation, senderId: String?) -> String {
        guard let sender = DamageOperation.clean(senderId), let captured = operation.identity.employeeId, sender != captured else { return operation.id }
        let safe = sender.unicodeScalars.filter { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-") }
        return String((operation.id + "-by-" + String(String.UnicodeScalarView(safe))).prefix(64))
    }
}

/// Damage captured for one company is never sent to another one.
enum DamageOperationGuard {
    static let otherCompany = "OTHER_COMPANY"
    static let message = "This was recorded for another company than the one you are signed in to now."

    static func check(_ operation: SyncOperation, currentTenantKey: String?) throws {
        guard let current = currentTenantKey else { throw SyncHandlerError.notAuthenticated("No company selected") }
        guard let recordedFor = operation.tenantKey, recordedFor == current else {
            throw SyncHandlerError.parked(code: otherCompany, message: message)
        }
    }
}

// MARK: - The handler

struct DamageSyncHandler: SyncOperationHandler {
    let operationType: String
    let hasSession: () -> Bool
    let currentTenantKey: () -> String?
    let senderId: () -> String?
    /// Where the files are. Nil in tests without files: nothing is checked then.
    var assetsDirectory: () -> URL? = { nil }

    /// "The report has not arrived" is worth retrying, but not for ever: the report may have been
    /// removed on Kabba. After this many answers (about two hours) a person decides.
    static let attemptsBeforeAPersonDecides = 12

    var removesAssetsAfterAcknowledgment: Bool { true }

    /// A video can take minutes: it travels beside the queue, one at a time.
    func transfersBesideQueue(_ operation: SyncOperation) -> Bool {
        operation.type == DamageOperation.mediaType && operation.assets.first?.mimeType.hasPrefix("video/") == true
    }

    func makeRequest(for operation: SyncOperation) throws -> SyncHTTPRequest {
        guard hasSession() else { throw SyncHandlerError.notAuthenticated("No active session") }
        try DamageOperationGuard.check(operation, currentTenantKey: currentTenantKey())
        return try MediaIntegrity.describing(DamageRequestFactory.request(for: operation, senderId: senderId()), fileOf: operation, in: assetsDirectory())
    }

    func interpret(_ response: SyncHTTPResponse, for operation: SyncOperation, now: Date) -> SyncOutcome {
        let outcome = MediaIntegrity.confirmed(SyncResponseInterpreter.interpret(response, now: now), for: operation, in: assetsDirectory())
        guard case .failed(let error) = outcome, waitsAlone(after: error), operation.attempts.lastErrorCode == error.code,
              operation.attempts.attemptCount >= Self.attemptsBeforeAPersonDecides else { return outcome }
        return .failed(APIError(kind: error.kind, statusCode: error.statusCode, code: error.code, message: error.message,
                                requestId: error.requestId, serverRetryable: false, details: error.details))
    }

    func waitsAlone(after error: APIError) -> Bool {
        DamageOperation.parentNotReceived.contains(error.code ?? "")
    }

    static func all(hasSession: @escaping () -> Bool, currentTenantKey: @escaping () -> String?, senderId: @escaping () -> String?,
                    assetsDirectory: @escaping () -> URL? = { nil }) -> [SyncOperationHandler] {
        [DamageOperation.reportType, DamageOperation.partType, DamageOperation.mediaType].map {
            DamageSyncHandler(operationType: $0, hasSession: hasSession, currentTenantKey: currentTenantKey, senderId: senderId, assetsDirectory: assetsDirectory)
        }
    }
}
