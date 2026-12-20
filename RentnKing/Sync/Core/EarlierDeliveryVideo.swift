//
//  EarlierDeliveryVideo.swift
//  RentnKing — Sync Core (Foundation only)
//
//  The delivery video that had to be recorded twice (2026-12-19). In the yard
//  the employee often films first and picks the machine that is really going on
//  Assembly Review a moment later. A video belongs to one machine's checklist
//  cycle, so after that pick it stayed with the machine Kabba had before, the
//  completed checklist found no video, and the app went back to the media
//  screen although the right video was safely saved.
//
//  Neither the phone nor Kabba can see which machine a video shows, and a video
//  of one machine must never stand for another. The person can tell: before the
//  app asks for a video it asks ONCE whether the earlier one shows the machine
//  now on the line. "Yes" is a durable operation like every other piece of field
//  work (`delivery_media.confirm_unit`): it counts at once, also offline, and
//  Kabba moves the same file to the current cycle. "No", a photo, a failed
//  upload, a restarted checklist or an earlier finished delivery change nothing:
//  the video is required as before.
//

import Foundation

/// A delivery video of the order line that does not count for the current machine yet.
/// Decoded from the checklist context's `server_state.earlier_delivery_videos`.
struct EarlierDeliveryVideo: Codable, Equatable {
    /// Kabba's id of the stored file; nil while only this phone knows the video.
    var orderMediaUniqueId: String?
    /// The phone's id of the file; nil for one that no app uploaded.
    var clientMediaId: String?
    var capturedAt: String?
    /// The machine the video is filed under now; nil = none.
    var equipmentUniqueId: String?
    var equipmentName: String?

    enum CodingKeys: String, CodingKey {
        case orderMediaUniqueId = "order_media_unique_id", clientMediaId = "client_media_id"
        case capturedAt = "captured_at", equipmentUniqueId = "equipment_unique_id", equipmentName = "equipment_name"
    }

    var capturedDate: Date? { capturedAt.flatMap(KabbaISO8601.date(from:)) }

    func isSameFile(as other: EarlierDeliveryVideo) -> Bool {
        func same(_ a: String?, _ b: String?) -> Bool { !(a ?? "").isEmpty && a == b }
        return same(clientMediaId, other.clientMediaId) || same(orderMediaUniqueId, other.orderMediaUniqueId)
    }
}

enum EarlierDeliveryVideos {

    /// The video to ask about for the context's machine, or nil when there is nothing to ask:
    /// the requirement is met, no machine is known, no such video exists, the person's answer
    /// for it was refused by Kabba, or this Kabba does not know the question yet (key absent).
    static func offered(context: ChecklistContext?, operations: [SyncOperation]) -> EarlierDeliveryVideo? {
        guard let context, context.leg == .delivery, context.equipment.hasUnit, !context.executionId.isEmpty,
              !context.serverState.isReturned,
              let listed = context.serverState.earlierDeliveryVideos else { return nil }
        let product = context.identity.orderProductUniqueId
        guard !product.isEmpty,
              !MediaRequirementPolicy.deliveryVideoSatisfied(serverHasVideoForCycle: context.serverState.deliveryVideoPresent == true,
                                                             operations: operations, orderProductUniqueId: product,
                                                             activeExecutionId: context.executionId,
                                                             activeEquipmentUniqueId: context.equipment.equipmentUniqueId,
                                                             orderHasVideo: false) else { return nil }

        let onThisLine = operations.filter { $0.identity.orderProductUniqueId == product }
        let usableFrom = usableFrom(onThisLine, activeExecutionId: context.executionId)
        let refused = onThisLine
            .filter { $0.type == EffectiveFieldState.deliveryVideoConfirmType && $0.state == .needsAttention
                && $0.identity.checklistExecutionId == context.executionId }
            .map(video(named:))

        var candidates = listed.filter { video in
            guard let usableFrom, let captured = video.capturedDate else { return true }
            return captured > usableFrom
        }
        for op in onThisLine where isSavedVideo(op) && (usableFrom.map { op.queuedAt > $0 } ?? true)
            && !kabbaAlreadyDecided(op, in: context) {
            let own = EarlierDeliveryVideo(clientMediaId: op.assets.first?.clientMediaId,
                                           capturedAt: KabbaISO8601.string(from: op.capturedAt))
            if !candidates.contains(where: { $0.isSameFile(as: own) }) { candidates.append(own) }
        }

        return candidates
            .filter { candidate in !refused.contains { $0.isSameFile(as: candidate) } }
            .max { ($0.capturedDate ?? .distantPast) < ($1.capturedDate ?? .distantPast) }
    }

    /// A delivery video this phone saved and Kabba has not refused. A refused upload is a failed
    /// one: Kabba does not have the file, so it can never be used for another machine.
    private static func isSavedVideo(_ op: SyncOperation) -> Bool {
        op.type == EffectiveFieldState.deliveryMediaType
            && [.pending, .syncing, .synced].contains(op.state) && !MediaIntegrity.isBroken(op)
            && op.assets.contains { $0.mimeType.hasPrefix("video/") }
    }

    /// Kabba had the file when it wrote this context, so its own list is the word on it. Both
    /// times are Kabba's clock; a minute covers an upload and a context answered side by side.
    private static func kabbaAlreadyDecided(_ op: SyncOperation, in context: ChecklistContext) -> Bool {
        guard op.state == .synced, let received = op.acknowledgment?.serverReceivedAt,
              let written = KabbaISO8601.date(from: context.serverTime) else { return false }
        return received < written.addingTimeInterval(-60)
    }

    /// Nothing recorded before this phone started the checklist over, or finished an earlier
    /// delivery of the line, may be used again.
    private static func usableFrom(_ onThisLine: [SyncOperation], activeExecutionId: String) -> Date? {
        onThisLine.filter { op in
            guard EffectiveFieldState.countsAsDurableEvidence(op.state) else { return false }
            if op.type == EffectiveFieldState.deliveryRestartType { return true }
            let cycle = op.identity.checklistExecutionId ?? ""
            return op.type == EffectiveFieldState.deliveryCompleteType && !cycle.isEmpty && cycle != activeExecutionId
        }.map(\.queuedAt).max()
    }

    fileprivate static func video(named op: SyncOperation) -> EarlierDeliveryVideo {
        EarlierDeliveryVideo(orderMediaUniqueId: op.payload["order_media_unique_id"]?.stringValue,
                             clientMediaId: op.payload["client_media_id"]?.stringValue)
    }

    // MARK: The question

    struct Question: Equatable {
        let title: String
        let message: String
        let yes: String
        let no: String
    }

    static func question(about video: EarlierDeliveryVideo, context: ChecklistContext, now: Date = Date(),
                         calendar: Calendar = .current, locale: Locale = .current) -> Question {
        // With its ID, as Assembly Review shows it: machines of one kind often share a name, and
        // the one in the video may be the other "Track Loader" (2026-12-20).
        let unit = EquipmentIdentity.line(name: context.equipment.equipmentName, displayId: context.equipment.equipmentCode)
        let machine = unit.isEmpty ? "this machine" : unit
        var recorded = "A delivery video was recorded"
        if let date = video.capturedDate {
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.locale = locale
            formatter.dateStyle = calendar.isDate(date, inSameDayAs: now) ? .none : .medium
            formatter.timeStyle = .short
            recorded += (formatter.dateStyle == .none ? " at " : " on ") + formatter.string(from: date)
        }
        return Question(title: "Use the video you already have?",
                        message: "\(recorded), before \(machine) was chosen for this order. Does that video show \(machine)?",
                        yes: "Yes, use that video",
                        no: "No, record a new video")
    }
}

// MARK: - The person's "yes" as a durable operation

enum EarlierDeliveryVideoOperation {

    static let path = "orders/media/confirm-unit"

    /// Records that `video` shows the context's machine. Names the cycle, so it counts for this
    /// machine only: after another switch or a restart it stands for nothing.
    @discardableResult
    static func enqueue(_ video: EarlierDeliveryVideo, context: ChecklistContext, into engine: SyncEngine,
                        capturedAt: Date = Date()) throws -> SyncOperation {
        let unit = context.equipment.equipmentUniqueId ?? ""
        var body: [String: JSONValue] = [
            "order_product_unique_id": .string(context.identity.orderProductUniqueId),
            "equipment_unique_id": .string(unit),
        ]
        if let id = video.clientMediaId, !id.isEmpty { body["client_media_id"] = .string(id) }
        else { body["order_media_unique_id"] = .string(video.orderMediaUniqueId ?? "") }
        let name = EquipmentIdentity.line(name: context.equipment.equipmentName, displayId: context.equipment.equipmentCode)
        return try engine.enqueue(type: EffectiveFieldState.deliveryVideoConfirmType,
                                  payload: .object(body),
                                  identity: SyncBusinessIdentity(orderUniqueId: context.identity.orderUniqueId,
                                                                 orderProductUniqueId: context.identity.orderProductUniqueId,
                                                                 equipmentUniqueId: unit,
                                                                 checklistExecutionId: context.executionId),
                                  capturedAt: capturedAt,
                                  displayTitle: name.isEmpty ? "Delivery video confirmed" : "Delivery video confirmed · \(name)")
    }

    static func request(for operation: SyncOperation) throws -> SyncHTTPRequest {
        guard var body = operation.payload.objectValue,
              body["order_product_unique_id"]?.stringValue?.isEmpty == false,
              body["equipment_unique_id"]?.stringValue?.isEmpty == false,
              ["client_media_id", "order_media_unique_id"].contains(where: { body[$0]?.stringValue?.isEmpty == false }) else {
            throw SyncHandlerError.invalidPayload("The confirmation is missing its order item, machine or video")
        }
        body["operation_id"] = .string(operation.id)
        body["captured_at"] = .string(KabbaISO8601.string(from: operation.capturedAt))
        return SyncHTTPRequest(method: "POST", path: path, headers: ["X-Operation-Id": operation.id],
                               jsonBody: .object(body), operationId: operation.id)
    }

    /// Sync Status: why Kabba refused a confirmation, in words about the video. nil for every other
    /// record and reason (SyncRejectionCatalog explains those).
    static func explanation(of operation: SyncOperation) -> SyncRejectionExplanation? {
        guard operation.type == EffectiveFieldState.deliveryVideoConfirmType,
              ["EQUIPMENT_ASSIGNMENT_CONFLICT", "MEDIA_ASSOCIATION_INVALID", MediaIntegrity.incomplete].contains(operation.attempts.lastErrorCode ?? "") else { return nil }
        return .init(headline: "The earlier video could not be used",
                     detail: "The machine on the order changed again, the checklist was started over, or Kabba does not have all of that video.",
                     advice: "Record a delivery video of the machine that is on the order now, then remove this copy.",
                     retryMayHelp: false)
    }
}
