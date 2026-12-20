//
//  DamageSyncPresentation.swift
//  RentnKing — Sync Core (Foundation only)
//
//  What an employee reads about damage records that are still on this phone (2026-12-18):
//
//    • DamageRejectionCatalog — why Kabba refused one, in plain words, and what to do. Used by
//      Settings → Sync and by the Damages screens, so both say the same thing. These records
//      have no order, so nothing here sends anybody to one.
//    • DamageSyncItem — the state of every report, photo, video and part of one machine.
//      "Received" only after Kabba said so.
//
//  Pure: built from operation snapshots.
//

import Foundation

// MARK: - Why it was refused

enum DamageRejectionCatalog {

    static func explain(_ op: SyncOperation) -> SyncRejectionExplanation {
        explain(type: op.type, code: op.attempts.lastErrorCode, statusCode: op.attempts.lastStatusCode,
                serverMessage: op.attempts.lastErrorMessage, isObservation: op.payload["finding_id"] != nil)
    }

    static func explain(type: String, code rawCode: String?, statusCode: Int?, serverMessage: String?, isObservation: Bool = false) -> SyncRejectionExplanation {
        let code = rawCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        let isFile = type == DamageOperation.mediaType
        let isPart = type == DamageOperation.partType
        let it = isFile ? "file" : (isPart ? "part" : "report")
        let kept = "Nothing was lost: it is still saved on this phone."

        // A server in front of Kabba answers "too large" without Kabba's own code.
        if statusCode == 413 {
            return .init(headline: isFile ? "The file is too large" : "The \(it) is too large",
                         detail: "This company's Kabba does not accept a file of this size. \(kept)",
                         advice: isFile ? "Record a shorter video or take a new photo, then remove this one." : "Shorten the description and report it again, then remove this one.",
                         retryMayHelp: false)
        }

        if let broken = MediaIntegrity.explain(code: code, takeAgain: "and add it to the same damage") { return broken }

        switch code {
        case "DAMAGE_MANAGEMENT_OFF":
            return .init(headline: "Damage Management is switched off",
                         detail: "The office has switched Damage Management off in Kabba. \(kept)",
                         advice: "Tell the office about the damage. When it is switched on again, this is sent by itself the next time you open Equipment, or tap Try Again.",
                         retryMayHelp: true)
        case "FINDING_CLOSED":
            return .init(headline: "This damage is already closed",
                         detail: "Someone closed this damage in Kabba before your \(it) arrived. \(kept)",
                         advice: isFile ? "If the machine is damaged now, report it as new damage and add this file to it."
                                        : "If the machine is damaged now, report it as new damage. Then remove this one.",
                         retryMayHelp: false)
        case "DUPLICATE_CONFLICT", "OPERATION_ID_CONFLICT":
            return .init(headline: "Kabba already has a different \(it) with this ID",
                         detail: "A \(it) with the same ID but other details arrived earlier, so Kabba did not change it. \(kept)",
                         advice: "Open the machine in Damages and check what Kabba has. If something is missing, add it there. Then remove this one.",
                         retryMayHelp: false)
        case "FILE_REFUSED":
            return .init(headline: "Kabba could not use this file",
                         detail: words(serverMessage) ?? "The file is damaged, too large, or not a photo or video.",
                         advice: "Take the photo or video again and add it to the same damage. Then remove this one.",
                         retryMayHelp: false)
        case "WRONG_UNIT":
            return .init(headline: "This belongs to a different machine",
                         detail: (words(serverMessage) ?? "The damage or part it names is on another machine.") + " " + kept,
                         advice: isFile ? "Add the file to the right damage. If this is the wrong machine, remove it and report on the right one."
                                        : "Report it again on the right machine. Then remove this one.",
                         retryMayHelp: false)
        case "REPORT_NOT_RECEIVED":
            return .init(headline: "Kabba does not have the report for this \(it)",
                         detail: "The damage report it belongs to has not arrived in Kabba. \(kept)",
                         advice: isFile ? "Check the report in this list and send it first. Or add this file to another report of the same machine."
                                        : "Check the report in this list and send it first, then tap Try Again.",
                         retryMayHelp: true)
        case "PART_NOT_RECEIVED":
            return .init(headline: "Kabba does not have the part for this file",
                         detail: "The part it belongs to has not arrived in Kabba. \(kept)",
                         advice: "Check the part in this list and send it first, then tap Try Again.",
                         retryMayHelp: true)
        case SyncEngine.dependencyRemoved:
            return .init(headline: "The report or part for this \(it) was removed",
                         detail: "It was removed from this phone before Kabba confirmed it, so this \(it) has nothing to belong to. \(kept)",
                         advice: isFile ? "Open the machine in Damages and add the file to another report, or remove it."
                                        : "Add the part again on the machine in Damages. Then remove this one.",
                         retryMayHelp: false)
        case DamageOperationGuard.otherCompany:
            return .init(headline: "Recorded for another company",
                         detail: "You were signed in to another company when this was recorded, so it was not sent to this one. \(kept)",
                         advice: "Sign in to the company it was recorded for. It is then sent by itself.",
                         retryMayHelp: true)
        case "UNAUTHENTICATED":
            return .init(headline: "Sign in to send this",
                         detail: "Nobody was signed in when this phone tried to send it. \(kept)",
                         advice: "Sign in. It is then sent by itself.",
                         retryMayHelp: true)
        case "FORBIDDEN":
            return .init(headline: isFile ? "This account may not add photos or videos of damage" : "This account may not report damage",
                         detail: "Kabba refused it for the person who was signed in when it was sent. \(kept)",
                         advice: "Ask the office to check your access, or let the person who recorded it sign in. Then tap Try Again.",
                         retryMayHelp: true)
        case "STALE_RECORD":
            return .init(headline: "Someone changed this in the meantime",
                         detail: "Kabba has newer information than this phone had. \(kept)",
                         advice: "Open the machine in Damages and check what Kabba has. Add what is missing there, then remove this one.",
                         retryMayHelp: false)
        case "NOT_FOUND", "EQUIPMENT_NOT_FOUND":
            return .init(headline: "Kabba could not find the machine or the damage",
                         detail: "It was deleted in Kabba, or this company's Kabba does not have Damage Management yet. \(kept)",
                         advice: "Tell the office about the damage. Tap Try Again when Damages is available for this machine.",
                         retryMayHelp: true)
        case "VALIDATION_FAILED" where isFile:
            return .init(headline: "The file did not arrive",
                         detail: "It did not arrive completely, or it is larger than this company's Kabba accepts. \(kept)",
                         advice: "Tap Try Again with a good connection. If that does not help, take a shorter video or a new photo.",
                         retryMayHelp: true)
        case "VALIDATION_FAILED", "INVALID", "EVIDENCE_REQUIRED":
            return .init(headline: "Something in the \(it) was not accepted",
                         detail: (words(serverMessage).flatMap { $0 == "Validation failed." ? nil : $0 } ?? "A detail is missing or not valid.") + " " + kept,
                         advice: isPart ? "Add the part again on the machine in Damages. Then remove this one."
                                        : "Report it again on the same machine. The photos and videos can move to the new report.",
                         retryMayHelp: false)
        default:
            if statusCode == nil {
                return .init(headline: "This phone could not send the \(it)",
                             detail: "It could not be prepared for Kabba. \(kept)",
                             advice: "Update the app if an update is available, then tap Try Again. Do not remove it before the office knows about the damage.",
                             retryMayHelp: true)
            }
            return .init(headline: "Kabba did not accept the \(it)",
                         detail: words(serverMessage) ?? "Kabba gave no reason.",
                         advice: "Open the machine in Damages and check what Kabba has. Add what is missing there, then remove this one.",
                         retryMayHelp: false)
        }
    }

    /// On My Way refused because the machine is on hold for damage (Dispatch, 409 DAMAGE_HOLD).
    static func dispatchHold(serverMessage: String?) -> SyncRejectionExplanation {
        .init(headline: "This machine is on hold for damage",
              detail: words(serverMessage) ?? "The machine has open damage that was known before you pressed On My Way.",
              advice: "Do not take this machine. Call the office: they can release it or give you another one. Tap Try Again only after they have done that.",
              retryMayHelp: true)
    }

    /// What this phone loses when a person removes the record.
    static func removalConsequence(_ op: SyncOperation) -> String {
        switch op.type {
        case DamageOperation.reportType:
            return "The damage report will be deleted from this phone. Photos, videos and parts that belong to it stay here: add them to another report, or remove them one by one."
        case DamageOperation.partType:
            return "The part will be deleted from this phone. Its photos and videos stay here: add them to another report or part, or remove them one by one."
        default:
            return "The file will be deleted from this phone."
        }
    }

    private static func words(_ message: String?) -> String? {
        guard let text = SyncDiagnostics.sanitize(message), !text.hasPrefix("<") else { return nil }
        return text
    }
}

// MARK: - The state of one machine's records

struct DamageSyncItem: Equatable, Identifiable {

    enum Kind: String, Equatable { case report, observation, photo, video, part }

    enum Status: Equatable {
        /// Saved on this phone, not sent yet.
        case waiting
        /// Being sent: 0…1.
        case uploading(Double)
        /// The last try failed; it is tried again by itself.
        case failed(String)
        /// A person has to decide. It is not sent again by itself.
        case needsAttention(String)
        /// Kabba confirmed it.
        case received
        /// And confirmed by checksum that its stored copy is this file.
        case stored
    }

    /// client_report_id, client_media_id or client_part_id.
    let id: String
    /// For Try Again, remove and attach.
    let operationId: String
    let kind: Kind
    let status: Status
    let title: String
    let equipmentUniqueId: String
    let capturedAt: Date
    let capturedByUserId: String?

    /// What it belongs to.
    let clientReportId: String?
    let findingId: Int?
    let observationId: Int?
    let clientPartId: String?
    let partId: Int?

    let purpose: String?
    let caption: String?
    /// The copies on this phone: nil once Kabba has the file.
    let fileURL: URL?
    let thumbnailURL: URL?

    /// Kabba's own ids, once received. A file carries those of its report while this phone still
    /// has that report's answer.
    let receivedFindingId: Int?
    let receivedObservationId: Int?
    let receivedPartId: Int?
    /// The `id` of the file in Kabba's answers, to recognize it in the unit's list.
    let receivedMediaId: String?

    /// A file that needs another report: its own was refused or removed, or its damage is closed.
    let needsAnotherReport: Bool

    var isReceived: Bool { status == .received || status == .stored }
}

enum DamageSyncOverview {

    /// Codes after which a file can be saved by giving it another report.
    private static let anotherReportHelps: Set<String> = [SyncEngine.dependencyRemoved, "FINDING_CLOSED", "WRONG_UNIT", "REPORT_NOT_RECEIVED", "PART_NOT_RECEIVED", "NOT_FOUND"]

    /// One machine's records of the signed-in company, oldest capture first.
    static func items(forEquipmentUniqueId unit: String, operations: [SyncOperation], tenantKey: String?,
                      pause: SyncPause = .none, assetsDirectory: URL? = nil, progress: (String) -> Double? = { _ in nil }) -> [DamageSyncItem] {
        let byId = Dictionary(operations.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return operations
            .filter { DamageOperation.isDamage($0.type) && $0.identity.equipmentUniqueId == unit && $0.tenantKey == tenantKey }
            .sorted { $0.capturedAt == $1.capturedAt ? SyncEngine.queueOrder($0, $1) : $0.capturedAt < $1.capturedAt }
            .map { item($0, byId: byId, pause: pause, assetsDirectory: assetsDirectory, progress: progress) }
    }

    private static func item(_ op: SyncOperation, byId: [String: SyncOperation], pause: SyncPause, assetsDirectory: URL?, progress: (String) -> Double?) -> DamageSyncItem {
        let body = op.payload
        let file = op.assets.first { $0.fieldName == DamageOperation.fileField }
        let thumbnail = op.assets.first { $0.fieldName == DamageOperation.thumbnailField }
        let data = op.acknowledgment?.data
        let reportData = op.state == .synced ? body["client_report_id"]?.stringValue.flatMap { byId[$0] }?.acknowledgment?.data : nil
        let partData = op.state == .synced ? body["client_part_id"]?.stringValue.flatMap { byId[$0] }?.acknowledgment?.data : nil
        let parent = refusedParent(of: op, byId: byId)

        let kind: DamageSyncItem.Kind
        switch op.type {
        case DamageOperation.reportType: kind = body["finding_id"] == nil ? .report : .observation
        case DamageOperation.partType:   kind = .part
        default:                         kind = file?.mimeType.hasPrefix("video/") == true ? .video : .photo
        }
        let clientId: String? = {
            switch kind {
            case .report, .observation: return body["client_report_id"]?.stringValue
            case .part:                 return body["client_part_id"]?.stringValue
            case .photo, .video:        return file?.clientMediaId
            }
        }()
        let url = { (asset: SyncAsset?) -> URL? in
            guard let asset = asset, let directory = assetsDirectory, SyncAssetWriter.exists(asset, in: directory) else { return nil }
            return SyncAssetWriter.url(of: asset, in: directory)
        }
        let refusedItself = op.state == .needsAttention && anotherReportHelps.contains(op.attempts.lastErrorCode ?? "")

        return DamageSyncItem(
            id: clientId ?? op.id, operationId: op.id, kind: kind,
            status: status(of: op, refusedParent: parent, pause: pause, progress: progress),
            title: op.displayTitle ?? op.type,
            equipmentUniqueId: op.identity.equipmentUniqueId ?? "",
            capturedAt: op.capturedAt, capturedByUserId: body["captured_by"]?.stringValue,
            clientReportId: body["client_report_id"]?.stringValue,
            findingId: body["finding_id"]?.intValue, observationId: body["observation_id"]?.intValue,
            clientPartId: body["client_part_id"]?.stringValue, partId: body["part_id"]?.intValue,
            purpose: body["purpose"]?.stringValue, caption: body["caption"]?.stringValue,
            fileURL: url(file), thumbnailURL: url(thumbnail),
            receivedFindingId: data?["finding_id"]?.intValue ?? reportData?["finding_id"]?.intValue,
            receivedObservationId: data?["observation_id"]?.intValue ?? reportData?["observation_id"]?.intValue,
            receivedPartId: data?["part_id"]?.intValue ?? partData?["part_id"]?.intValue,
            receivedMediaId: data?["media"]?["id"]?.stringValue,
            needsAnotherReport: (kind == .photo || kind == .video) && (refusedItself || (parent != nil && op.state != .synced)))
    }

    /// The record that keeps `op` from being sent: its report, its part, or the report of its part.
    static func refusedParent(of op: SyncOperation, byId: [String: SyncOperation]) -> SyncOperation? {
        for parent in op.dependsOn.compactMap({ byId[$0] }) where parent.state != .synced {
            if parent.state == .needsAttention { return parent }
            if let above = refusedParent(of: parent, byId: byId) { return above }
        }
        return nil
    }

    static func status(of op: SyncOperation, refusedParent: SyncOperation?, pause: SyncPause, progress: (String) -> Double?) -> DamageSyncItem.Status {
        switch op.state {
        case .synced:
            return MediaIntegrity.isVerified(op) ? .stored : .received
        case .superseded:
            return .needsAttention("This record was retired.")   // no damage record ever is
        case .syncing:
            // The phone's uploader waits for a connection by itself: until it has sent something,
            // a file is waiting, not uploading.
            guard let sent = progress(op.id) else { return op.type == DamageOperation.mediaType ? .waiting : .uploading(0) }
            return .uploading(min(1, max(0, sent)))
        case .needsAttention:
            let why = DamageRejectionCatalog.explain(op)
            return .needsAttention(why.headline + ". " + why.advice)
        case .pending:
            if let parent = refusedParent {
                let why = DamageRejectionCatalog.explain(parent)
                return .needsAttention("\(parent.type == DamageOperation.partType ? "Its part" : "Its report") was not sent: \(why.headline).")
            }
            if pause == .authentication { return .failed("Sign in to send this. It is saved on this phone.") }
            if pause == .appUpdate { return .failed("Update the app to send this. It is saved on this phone.") }
            if DamageOperation.parentNotReceived.contains(op.attempts.lastErrorCode ?? "") { return .waiting }
            switch SyncRecordProblem.of(op) {
            case .waitingForConnection: return .failed("No connection to Kabba. It is sent by itself when there is one.")
            case .temporaryFailure:     return .failed("Kabba is not available right now. It is tried again by itself.")
            case .paused, .waiting, .none, .rejected, .parkedOnPhone: return .waiting
            }
        }
    }
}
