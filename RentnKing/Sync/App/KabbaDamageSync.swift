//
//  KabbaDamageSync.swift
//  RentnKing — Sync App layer
//
//  What the Damages screens use to save damage work on this phone (Equipment Damage Management,
//  2026-12-18). Every enqueue returns after the record and its files are safely stored here; the
//  one Sync Engine sends them, now or later. A thrown error means nothing was saved.
//
//  The operations, their rules and their wording live in Sync/Core/DamageOperations.swift and
//  Sync/Core/DamageSyncPresentation.swift.
//

import Foundation

enum KabbaDamageSync {

    enum Failure: LocalizedError, Equatable {
        case engineUnavailable
        case notSignedIn
        case fileUnreadable

        var errorDescription: String? {
            switch self {
            case .engineUnavailable: return "This phone could not save it. Close the app, open it again and try once more."
            case .notSignedIn:       return "Sign in first. Then save it again."
            case .fileUnreadable:    return "This phone could not read the photo or video. Take it again."
            }
        }
    }

    /// Posted on the main queue whenever something `items` reports may have changed.
    /// userInfo: ["equipmentUniqueId": String], absent when it concerns every machine.
    static let didChange = Notification.Name("ai.kabba.sync.damageChanged")

    /// Kabba refuses a larger preview picture, and makes its own when there is none.
    static let maxThumbnailBytes = 1_000_000

    /// What this needs from the app. Tests put their own here.
    struct Environment {
        var engine: SyncEngine
        var tenantKey: String?
        var userId: String?
        var progress: (String) -> Double? = { _ in nil }
    }

    static var environment: () -> Environment? = {
        guard let engine = KabbaSync.engine else { return nil }
        return Environment(engine: engine, tenantKey: KabbaTenantScope.currentKey, userId: UserDefaults.standard.user?.id,
                           progress: { SyncBackgroundUploader.shared.progress(of: $0) })
    }

    // MARK: Saving

    /// A new damage report, or an observation on an existing one (`draft.findingId`).
    /// Returns its client_report_id: the parent for its photos, videos and parts.
    static func enqueueReport(_ draft: DamageReportDraft) throws -> String {
        let (env, origin) = try ready()
        return try DamageOperation.enqueueReport(draft, origin: origin, into: env.engine).id
    }

    /// A part somebody found at the machine. Returns its client_part_id.
    static func enqueuePart(_ draft: DamagePartDraft) throws -> String {
        let (env, origin) = try ready()
        return try DamageOperation.enqueuePart(draft, origin: origin, into: env.engine).id
    }

    /// Copies the file into protected storage and queues it. The file at `fileURL` is left where
    /// it is: it belongs to the caller. Returns its client_media_id.
    static func enqueueMedia(fileURL: URL, isVideo: Bool, purpose: String, caption: String?, capturedAt: Date, thumbnailJPEG: Data?,
                             width: Int?, height: Int?, durationSeconds: Double?, parent: DamageMediaParent,
                             equipmentUniqueId: String, equipmentId: Int) throws -> String {
        let (env, origin) = try ready()
        let directory = env.engine.store.assetsDirectory
        let scope = "damage-" + equipmentUniqueId

        let file: SyncAsset
        do {
            file = try SyncAssetWriter.importFile(at: fileURL, in: directory, scope: scope, fieldName: DamageOperation.fileField,
                                                  mimeType: DamageOperation.mimeType(fileExtension: fileURL.pathExtension, isVideo: isVideo), copy: true)
        } catch {
            throw Failure.fileUnreadable
        }
        var thumbnail: SyncAsset?
        do {
            guard (file.byteCount ?? 0) > 0 else { throw Failure.fileUnreadable }
            if let data = thumbnailJPEG, !data.isEmpty, data.count <= maxThumbnailBytes {
                thumbnail = try SyncAssetWriter.store(data, in: directory, scope: scope, fieldName: DamageOperation.thumbnailField,
                                                      mimeType: "image/jpeg", fileExtension: "jpg")
            }
            let capture = DamageMediaCapture(equipmentUniqueId: equipmentUniqueId, equipmentId: equipmentId, parent: parent, isVideo: isVideo,
                                             purpose: purpose, caption: caption, capturedAt: capturedAt,
                                             width: width, height: height, durationSeconds: durationSeconds,
                                             capturedByUserId: origin.capturedBy, file: file, thumbnail: thumbnail)
            try DamageOperation.enqueueMedia(capture, origin: origin, into: env.engine)
            return file.clientMediaId
        } catch {
            // Nothing was queued, so nothing may stay behind. The caller still has its file.
            [file, thumbnail].compactMap { $0 }.forEach { SyncAssetWriter.remove($0, in: directory) }
            throw error
        }
    }

    // MARK: Reading

    /// Every report, file and part of one machine this phone still knows about, oldest first.
    static func items(forEquipmentUniqueId unit: String) -> [DamageSyncItem] {
        guard let env = environment(), let tenant = env.tenantKey else { return [] }
        return DamageSyncOverview.items(forEquipmentUniqueId: unit, operations: env.engine.snapshot(), tenantKey: tenant,
                                        pause: env.engine.pause, assetsDirectory: env.engine.store.assetsDirectory, progress: env.progress)
    }

    /// 1.0.35: one report from this phone and Kabba's answer to it (the service-ticket hand-off).
    static func operation(_ operationId: String) -> SyncOperation? { environment()?.engine.operation(id: operationId) }

    // MARK: A person decides (operationId: DamageSyncItem.operationId)

    static func tryAgain(operationId: String) {
        environment()?.engine.retryNow(operationId: operationId)
    }

    /// Moves a file or part that Kabba does not have to another report (`needsAnotherReport`).
    static func attach(operationId: String, to parent: DamageMediaParent) throws {
        let (env, _) = try ready()
        try DamageOperation.attach(operationId, to: parent, in: env.engine)
    }

    /// Sends a corrected report in place of one Kabba refused. Its photos, videos and parts move
    /// to the new one. Returns the new client_report_id.
    static func replaceReport(_ clientReportId: String, with draft: DamageReportDraft) throws -> String {
        let (env, origin) = try ready()
        let new = try DamageOperation.replaceReport(clientReportId, with: draft, origin: origin, in: env.engine)
        announce(draft.equipmentUniqueId)
        return new.id
    }

    /// Deletes one record from this phone, with its own file. What belongs to it stays.
    static func remove(operationId: String) throws {
        let (env, _) = try ready()
        try KabbaSync.removeRecord(operationId, engine: env.engine)
    }

    // MARK: Work that waited for something outside this phone

    /// Call when Kabba has just answered that Damage Management is on (GET options → 200):
    /// what was refused while it was off is sent now.
    static func moduleIsOn() { resume(after: "DAMAGE_MANAGEMENT_OFF") }

    /// Signed in: what was recorded for this company while another one was signed in is sent now.
    static func sessionDidStart() { resume(after: DamageOperationGuard.otherCompany) }

    private static func resume(after code: String) {
        guard let env = environment(), let tenant = env.tenantKey else { return }
        for op in env.engine.snapshot() where DamageOperation.isDamage(op.type) && op.state == .needsAttention
            && op.attempts.lastErrorCode == code && op.tenantKey == tenant {
            env.engine.retryNow(operationId: op.id)
        }
    }

    // MARK: Telling the screens

    static func operationChanged(_ op: SyncOperation) {
        guard DamageOperation.isDamage(op.type) else { return }
        announce(op.identity.equipmentUniqueId)
    }

    static func transferProgressed(_ operationId: String) {
        guard let op = environment()?.engine.operation(id: operationId) else { return }
        operationChanged(op)
    }

    private static func announce(_ unit: String?) {
        let post = { NotificationCenter.default.post(name: didChange, object: nil, userInfo: unit.map { ["equipmentUniqueId": $0] }) }
        if Thread.isMainThread { post() } else { DispatchQueue.main.async(execute: post) }
    }

    private static func ready() throws -> (Environment, DamageOperation.Origin) {
        guard let env = environment() else { throw Failure.engineUnavailable }
        guard let tenant = env.tenantKey, let user = DamageOperation.clean(env.userId) else { throw Failure.notSignedIn }
        return (env, DamageOperation.Origin(tenantKey: tenant, capturedBy: user))
    }
}
