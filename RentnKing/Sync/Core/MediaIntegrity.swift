//
//  MediaIntegrity.swift
//  RentnKing — Sync Core (Foundation only)
//
//  A photo or video leaves this phone only when Kabba holds the same file
//  (2026-12-20).
//
//  The phone knows the size and the checksum of what it saved. It sends both
//  along; Kabba refuses a file that arrived differently, stores it, reads it
//  back, and answers with the size and checksum of the stored copy. Only when
//  they are the phone's own does the record count as sent and the local file go.
//  A Kabba from before this answers with the size alone, and that is compared.
//
//  A file that turns out to be broken — cut in the recording, gone from the
//  phone, different in Kabba — is no evidence. It never stands for a required
//  photo or video, unlike work Kabba refused for a reason of the order
//  (docs/checklist-media/REFUSED_UPLOADS.md).
//

import CryptoKit
import Foundation

enum MediaIntegrity {

    /// Kabba's word for a video that stops before its end.
    static let incomplete = "MEDIA_INCOMPLETE"
    /// The file is not on this phone any more.
    static let missing = "FILE_NOT_ON_PHONE"
    /// The file on this phone is not the one that was saved.
    static let changed = "FILE_CHANGED_ON_PHONE"
    /// Kabba answered "stored" and described another file.
    static let notTheSame = "KABBA_COPY_DIFFERS"

    static let brokenFileCodes: Set<String> = [incomplete, missing, changed, notTheSame]

    /// The record's file is broken: whatever state the record is in, the work still has to be done.
    static func isBroken(_ op: SyncOperation) -> Bool {
        op.state != .synced && op.state != .superseded && op.attempts.lastErrorCode.map(brokenFileCodes.contains) == true
    }

    /// Of the whole file, in pieces, so that a long video is never in memory. Nil when it cannot be read to its end.
    static func sha256(of url: URL) -> String? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        var hash = SHA256()
        var atEnd = false
        do {
            while !atEnd {
                try autoreleasepool {
                    let piece = try file.read(upToCount: 1 << 20) ?? Data()
                    atEnd = piece.isEmpty
                    hash.update(data: piece)
                }
            }
        } catch { return nil }
        return text(hash.finalize())
    }

    static func sha256(of data: Data) -> String { text(SHA256.hash(data: data)) }

    private static func text(_ digest: SHA256.Digest) -> String { digest.map { String(format: "%02x", $0) }.joined() }

    static func byteCount(of url: URL) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
    }

    /// A file that came from Kabba, compared with what Kabba says about it (nil = Kabba did not say).
    static func isWhole(_ file: URL, byteSize: Int64?, sha256 theirs: String?) -> Bool {
        if let byteSize, byteSize > 0, byteCount(of: file) != byteSize { return false }
        if let theirs, !theirs.isEmpty { return sha256(of: file) == theirs.lowercased() }
        return true
    }

    // MARK: Before it is sent

    /// What goes along with the file. Throws when there is no whole file to send, so that the
    /// record is shown to a person instead of being sent again and again.
    static func facts(of asset: SyncAsset, in assetsDirectory: URL) throws -> [String: JSONValue] {
        let url = SyncAssetWriter.url(of: asset, in: assetsDirectory)
        guard let size = byteCount(of: url) else {
            throw SyncHandlerError.parked(code: missing, message: "The \(noun(asset)) is not on this phone any more. Take it again.")
        }
        // Not readable right now (a phone that was not unlocked since it started): the transfer says so itself.
        let sum = sha256(of: url)
        if asset.byteCount.map({ $0 != size }) == true || (sum != nil && asset.sha256 != nil && asset.sha256 != sum) {
            throw SyncHandlerError.parked(code: changed, message: "The \(noun(asset)) on this phone is damaged. Take it again.")
        }
        if isVideo(asset), VideoFileCheck.inspect(url).isIncomplete {
            throw SyncHandlerError.parked(code: incomplete, message: "This video is not complete: part of the recording is missing. Record it again.")
        }
        var facts: [String: JSONValue] = ["byte_size": .number(Double(size))]
        facts["sha256"] = sum.map(JSONValue.string)
        return facts
    }

    /// The request with the size and checksum of its file.
    static func describing(_ request: SyncHTTPRequest, fileOf operation: SyncOperation, in assetsDirectory: URL?) throws -> SyncHTTPRequest {
        guard let assetsDirectory, let asset = operation.assets.first, let body = request.jsonBody?.objectValue else { return request }
        var request = request
        request.jsonBody = .object(body.merging(try facts(of: asset, in: assetsDirectory)) { _, new in new })
        return request
    }

    private static func isVideo(_ asset: SyncAsset) -> Bool { asset.mimeType.hasPrefix("video/") }
    private static func noun(_ asset: SyncAsset) -> String { isVideo(asset) ? "video" : "photo" }

    // MARK: After Kabba answered

    /// How sure Kabba's answer makes us.
    enum Stored: Equatable {
        /// Kabba read its stored copy back, and it is this file.
        case verified
        /// Kabba says it has a file of this size (a Kabba from before the checksum), or nothing about it.
        case accepted
        /// Kabba described another file.
        case different
    }

    /// `described`: the part of the answer about the file (`data.media`), with `byte_size` and `sha256`.
    static func compare(_ described: JSONValue?, with asset: SyncAsset, in assetsDirectory: URL) -> Stored {
        guard let described else { return .accepted }
        let url = SyncAssetWriter.url(of: asset, in: assetsDirectory)
        if let theirs = described["sha256"]?.stringValue, !theirs.isEmpty,
           let ours = asset.sha256 ?? sha256(of: url) {
            return theirs.lowercased() == ours ? .verified : .different
        }
        if let theirs = described["byte_size"]?.intValue, let ours = asset.byteCount ?? byteCount(of: url) {
            return Int64(theirs) == ours ? .accepted : .different
        }
        return .accepted
    }

    /// The acknowledgment of a file, or the reason it does not count as one. Checked before the local file goes.
    static func confirmed(_ outcome: SyncOutcome, for operation: SyncOperation, in assetsDirectory: URL?) -> SyncOutcome {
        guard case .acknowledged(let ack) = outcome, let asset = operation.assets.first, let assetsDirectory,
              compare(ack.data?["media"], with: asset, in: assetsDirectory) == .different else { return outcome }
        return .failed(APIError(kind: .invalidRequest, code: notTheSame,
                                message: "Kabba's copy of this \(noun(asset)) is not the same as the one on this phone. The \(noun(asset)) stays on this phone. Take it again and call the office.",
                                requestId: ack.requestId))
    }

    /// What to tell the person whose file is broken. Nil for any other code.
    static func explain(code: String, takeAgain: String) -> SyncRejectionExplanation? {
        switch code {
        case incomplete:
            return .init(headline: "This video is not complete",
                         detail: "Part of the recording is missing, so Kabba does not have it. What is there stays on this phone.",
                         advice: "Record the video again \(takeAgain). Then remove this one.",
                         retryMayHelp: false)
        case missing:
            return .init(headline: "The file is not on this phone",
                         detail: "The photo or video for this record is gone, so it cannot be sent.",
                         advice: "Check whether Kabba has it. If not, take it again \(takeAgain). Then remove this one.",
                         retryMayHelp: false)
        case changed:
            return .init(headline: "The file on this phone is damaged",
                         detail: "It is not the same file any more as the one that was saved, so it was not sent.",
                         advice: "Take it again \(takeAgain). Then remove this one.",
                         retryMayHelp: false)
        case notTheSame:
            return .init(headline: "Kabba has a different copy",
                         detail: "Kabba answered that it has this file, but its copy is not the same as yours. Yours stays on this phone.",
                         advice: "Take it again \(takeAgain) and tell the office. Keep this one until the office has checked it.",
                         retryMayHelp: false)
        default:
            return nil
        }
    }

    /// Whether Kabba confirmed the stored copy of a finished upload by its checksum.
    static func isVerified(_ op: SyncOperation) -> Bool {
        guard op.state == .synced, let ours = op.assets.first?.sha256, let data = op.acknowledgment?.data else { return false }
        return data["media"]?["sha256"]?.stringValue?.lowercased() == ours
    }
}
