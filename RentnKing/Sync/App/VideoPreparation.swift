//
//  VideoPreparation.swift
//  RentnKing — Sync App layer
//
//  The one way a recorded or chosen video is made ready for Kabba (2026-12-20): it is made
//  smaller, and the smaller copy is checked before anything else may happen to the original.
//
//  An export that "completed" is not proof. The copy has to be a whole file, as long as the
//  original, and readable to its last picture. Until then the original is the recording, and it
//  stays. Deleting it is up to the caller, after the copy is safe in the sync queue.
//
//  Used by the order screen (delivery and return) and by Damages (damage and parts).
//

import AVFoundation
import UIKit

enum VideoPreparation {

    enum Problem: LocalizedError, Equatable {
        /// The original itself stops before its end. Trying again changes nothing.
        case originalIncomplete
        /// Not a video this phone can open.
        case unreadable
        /// The copy did not come out right. The original is still there.
        case notFinished

        var errorDescription: String? {
            switch self {
            case .originalIncomplete: return "This video is not complete: part of the recording is missing. Record it again or choose another one."
            case .unreadable: return "This phone could not read the video. Record it again or choose another one."
            case .notFinished: return "The video could not be prepared completely. Your recording is still on this phone. Please try again and keep Kabba open."
            }
        }

        /// Whether the same original may come out right the next time.
        var mayWorkAgain: Bool { self == .notFinished }
    }

    /// How far the copy may be from the original: the last picture can fall just before the end.
    private static let tolerance: Double = 0.6

    /// Makes `target` from `original`. Never changes or removes the original, and leaves no
    /// target behind when it fails. `done` gets the length in seconds, on any queue.
    static func prepare(_ original: URL, as type: AVFileType, to target: URL, done: @escaping (Result<Double, Problem>) -> Void) {
        guard !VideoFileCheck.inspect(original).isIncomplete else { return done(.failure(.originalIncomplete)) }
        let asset = AVURLAsset(url: original)
        guard let length = length(of: asset), let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality) else {
            return done(.failure(.unreadable))
        }
        try? FileManager.default.removeItem(at: target)
        export.outputURL = target
        export.outputFileType = type
        export.shouldOptimizeForNetworkUse = true
        // Somebody who locks the phone or takes a call right after recording: iOS lets this finish.
        let time = MoreTime()
        export.exportAsynchronously {
            let problem: Problem? = export.status == .completed && isWhole(target, seconds: length) ? nil : .notFinished
            if problem != nil { try? FileManager.default.removeItem(at: target) }
            time.end()
            done(problem.map(Result.failure) ?? .success(length))
        }
    }

    /// The copy is a whole file, lasts as long as the original, and can be read to its end.
    static func isWhole(_ file: URL, seconds: Double) -> Bool {
        guard case .complete = VideoFileCheck.inspect(file) else { return false }
        let asset = AVURLAsset(url: file)
        guard let shown = length(of: asset), abs(shown - seconds) <= tolerance, let last = lastPicture(of: asset) else { return false }
        return last >= seconds - tolerance
    }

    private static func length(of asset: AVURLAsset) -> Double? {
        guard let track = asset.tracks(withMediaType: .video).first else { return nil }
        let seconds = track.timeRange.duration.seconds
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }

    /// Where the last picture ends, from reading every one of them (not decoding: that takes a
    /// fraction of a second for a minute of video). Nil when reading breaks off.
    private static func lastPicture(of asset: AVURLAsset) -> Double? {
        guard let track = asset.tracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else { return nil }
        let pictures = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        pictures.alwaysCopiesSampleData = false
        guard reader.canAdd(pictures) else { return nil }
        reader.add(pictures)
        guard reader.startReading() else { return nil }
        var last = 0.0
        while autoreleasepool(invoking: {
            guard let sample = pictures.copyNextSampleBuffer() else { return false }
            let at = CMSampleBufferGetOutputPresentationTimeStamp(sample), lasts = CMSampleBufferGetOutputDuration(sample)
            if at.isNumeric { last = max(last, at.seconds + (lasts.isNumeric ? lasts.seconds : 0)) }
            return true
        }) {}
        return reader.status == .completed ? last : nil
    }

    /// Time to finish after the app leaves the screen.
    private final class MoreTime {
        private var id = UIBackgroundTaskIdentifier.invalid

        init() {
            let begin = { self.id = UIApplication.shared.beginBackgroundTask(withName: "Preparing a video") { self.end() } }
            if Thread.isMainThread { begin() } else { DispatchQueue.main.async(execute: begin) }
        }

        func end() {
            DispatchQueue.main.async {
                guard self.id != .invalid else { return }
                UIApplication.shared.endBackgroundTask(self.id)
                self.id = .invalid
            }
        }
    }
}
