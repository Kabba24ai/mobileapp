//
//  CapturedMediaNotice.swift
//  RentnKing — Sync Core (Foundation only)
//
//  Customer-site bounce fix (2026-11-13): the Photo/Video screen must never make
//  media this phone saved look missing just because it is still on its way to
//  Kabba. The grid shows the server's copy plus files the Sync Engine still
//  holds; a file Kabba has acknowledged is removed from the phone, so until the
//  screen's order copy is refreshed the grid can be empty for a line whose video
//  WAS captured. This is the ONE line under each equipment heading that says
//  where that line's captured media stands, from the durable operations:
//
//      Video saved on this phone · uploads automatically   (recorded, made smaller, checked)
//      Uploading video · 43%                                (syncing)
//      Video sent · Kabba is checking it                    (all of it left; no answer yet)
//      Video stored in Kabba                                (synced: Kabba read its copy back and it
//                                                            is this file; not yet in this copy)
//      Video received by Kabba                              (the same from a Kabba that does not say
//                                                            what it stored)
//      Video saved on this phone · office review needed     (needs attention)
//      The video is not complete · record it again          (2026-12-20: broken, so still needed)
//      The earlier video does not count for this machine…   (2026-12-19: saved, but a video is
//                                                            still needed — say why, never "received")
//
//  Videos outrank photos (Delivery requires a video), healthy work outranks
//  parked work, and nothing is shown when the screen's copy already holds the
//  media or nothing was captured. Never claims more than the records say.
//

import Foundation

struct CapturedMediaNotice: Equatable {

    enum Stage: Equatable {
        /// Durably on this phone, waiting for (or in) an upload.
        case savedOnPhone
        /// Kabba refused it terminally; the driver's work stands, the office reconciles.
        case needsAttention
        /// On its way: how much has left this phone, in percent.
        case uploading(percent: Int)
        /// Kabba acknowledged it; the screen's order copy just predates it.
        case receivedByKabba
        /// And confirmed by checksum that its stored copy is this file (MediaIntegrity).
        case storedInKabba
        /// The file is broken: it counts for nothing and has to be taken again.
        case takeAgain
        /// A video is saved, but it was recorded for another machine or an earlier checklist.
        case notForThisMachine
    }

    let stage: Stage
    let isVideo: Bool
    /// Delivery: photos are saved and the video is still missing.
    var videoStillNeeded = false

    /// Something a person has to do, as opposed to work that is on its way or done.
    var isWarning: Bool { [.needsAttention, .takeAgain, .notForThisMachine].contains(stage) }

    var text: String {
        videoStillNeeded && !isVideo && stage != .takeAgain ? "\(savedText) · a delivery video is still needed" : savedText
    }

    private var savedText: String {
        let noun = isVideo ? "Video" : "Photo"
        switch stage {
        case .notForThisMachine: return "The earlier video does not count for this machine · record this one"
        case .savedOnPhone:    return "\(noun) saved on this phone · uploads automatically"
        case .uploading(100):  return "\(noun) sent · Kabba is checking it"
        case .uploading(let percent): return "Uploading \(noun.lowercased()) · \(percent)%"
        case .needsAttention:  return "\(noun) saved on this phone · office review needed"
        case .receivedByKabba: return "\(noun) received by Kabba"
        case .storedInKabba:   return "\(noun) stored in Kabba"
        case .takeAgain:       return isVideo ? "The video is not complete · record it again" : "The photo is damaged · take it again"
        }
    }

    /// The notice for ONE order product on ONE leg, or nil when there is nothing to say.
    /// - `serverCopyHasVideo` / `serverCopyHasMedia`: what the screen's order copy already shows
    ///   for this line (its delivery or pickup media items).
    /// - `deliveryVideoMet`: the ONE delivery-video requirement as the app judges it for this line;
    ///   nil = not judged (Return, or no checklist known on this phone).
    /// - `progress`: how much of a running upload has left the phone, 0…1 (nil = not running).
    static func notice(operations: [SyncOperation],
                       orderUniqueId: String,
                       orderProductUniqueId: String,
                       kind: MediaKind,
                       serverCopyHasVideo: Bool,
                       serverCopyHasMedia: Bool,
                       deliveryVideoMet: Bool? = nil,
                       progress: (String) -> Double? = { _ in nil }) -> CapturedMediaNotice? {
        guard kind != .license, !orderUniqueId.isEmpty, !orderProductUniqueId.isEmpty else { return nil }

        let captured = operations.filter { op in
            op.type == kind.operationType
                && op.identity.orderUniqueId == orderUniqueId
                && op.identity.orderProductUniqueId == orderProductUniqueId
                && EffectiveFieldState.countsAsDurableEvidence(op.state)
        }
        guard !captured.isEmpty else { return nil }

        func isVideo(_ op: SyncOperation) -> Bool { op.assets.contains { $0.mimeType.hasPrefix("video/") } }

        let videoStillNeeded = kind == .delivery && deliveryVideoMet == false
        let videos = captured.filter(isVideo)
        if !videos.isEmpty, videos.allSatisfy(MediaIntegrity.isBroken), deliveryVideoMet != true, !serverCopyHasVideo {
            return CapturedMediaNotice(stage: .takeAgain, isVideo: true)
        }
        if videoStillNeeded, !videos.isEmpty {
            return CapturedMediaNotice(stage: .notForThisMachine, isVideo: true)
        }

        // Videos first: on Delivery the video is the requirement; a photo beside it changes nothing.
        for videoPass in [true, false] {
            let all = captured.filter { isVideo($0) == videoPass }
            let pass = all.filter { !MediaIntegrity.isBroken($0) }
            if pass.isEmpty, !videoPass, !all.isEmpty, !serverCopyHasMedia {
                return CapturedMediaNotice(stage: .takeAgain, isVideo: false, videoStillNeeded: videoStillNeeded)
            }
            guard !pass.isEmpty else { continue }
            if let part = pass.filter({ $0.state == .syncing }).compactMap({ progress($0.id) }).first {
                return CapturedMediaNotice(stage: .uploading(percent: Int((min(1, max(0, part)) * 100).rounded(.down))), isVideo: videoPass, videoStillNeeded: videoStillNeeded)
            }
            if pass.contains(where: { $0.state == .pending || $0.state == .syncing }) {
                return CapturedMediaNotice(stage: .savedOnPhone, isVideo: videoPass, videoStillNeeded: videoStillNeeded)
            }
            if pass.contains(where: { $0.state == .needsAttention }) {
                return CapturedMediaNotice(stage: .needsAttention, isVideo: videoPass, videoStillNeeded: videoStillNeeded)
            }
            // Only synced records remain: say so only while the screen's copy cannot show them.
            let copyShowsIt = videoPass ? serverCopyHasVideo : serverCopyHasMedia
            let sent = pass.filter { $0.state == .synced }
            if !sent.isEmpty, !copyShowsIt {
                return CapturedMediaNotice(stage: sent.allSatisfy(MediaIntegrity.isVerified) ? .storedInKabba : .receivedByKabba, isVideo: videoPass, videoStillNeeded: videoStillNeeded)
            }
            if videoPass { return nil } // the copy already shows the video — photos add nothing to say
        }
        return nil
    }
}
