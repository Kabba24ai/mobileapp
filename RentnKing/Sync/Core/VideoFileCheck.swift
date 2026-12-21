//
//  VideoFileCheck.swift
//  RentnKing — Sync Core (Foundation only)
//
//  Whether a MOV or MP4 file is all there (2026-12-20).
//
//  Such a file is a row of boxes, each starting with its own size: one holds the
//  pictures and sound (mdat), one the index to them with the length of the video
//  (moov). A file that lost its end still opens, shows its full length and plays
//  until the pictures run out. Its length therefore proves nothing; adding up the
//  boxes does. Kabba applies the same rule to a file that arrives
//  (VideoContainer.php), so the two never disagree about one file.
//
//  Reads only the headers and the index, whatever the size of the video.
//

import Foundation

enum VideoFileCheck {

    enum Result: Equatable {
        case complete(seconds: Double?)
        /// `missing` says what is gone, for the log. Never shown to the employee.
        case incomplete(missing: String)
        /// Not a MOV or MP4 this check can read. Never a reason to refuse a file.
        case unknown

        var isIncomplete: Bool { if case .incomplete = self { return true } else { return false } }
        var seconds: Double? { if case .complete(let seconds) = self { return seconds } else { return nil } }
    }

    private static let firstBoxes: Set<String> = ["ftyp", "moov", "mdat", "wide", "free", "skip", "pnot"]
    /// The index of an hour of video is a few MB.
    private static let largestIndex: UInt64 = 64 * 1024 * 1024

    static func inspect(_ url: URL) -> Result {
        guard let file = try? FileHandle(forReadingFrom: url), let size = try? file.seekToEnd() else { return .unknown }
        defer { try? file.close() }
        guard size > 0 else { return .incomplete(missing: "everything") }

        func bytes(at offset: UInt64, _ count: Int) -> [UInt8] {
            guard (try? file.seek(toOffset: offset)) != nil else { return [] }
            return [UInt8]((try? file.read(upToCount: count)) ?? Data())
        }

        var at: UInt64 = 0
        var index: Index?
        var media: UInt64?
        var inPieces = false, isFirst = true
        while at + 8 <= size {
            let head = bytes(at: at, 16)
            guard let box = Box(head, at: 0, room: size - at) else { return .unknown }
            if isFirst, !firstBoxes.contains(box.type) { return .unknown }
            isFirst = false
            // Bytes after the last real box: a camera may leave some there.
            guard box.size >= box.header, box.isNamed else { break }
            switch box.type {
            case "mdat": media = (media ?? 0) + box.size - box.header
            case "moof": inPieces = true
            case "moov" where at + box.size <= size:
                guard box.size - box.header <= largestIndex else { return .unknown }
                let data = bytes(at: at + box.header, Int(box.size - box.header))
                guard data.count == Int(box.size - box.header) else { return .unknown }
                var found = Index()
                found.read(data, 0, data.count)
                index = found
            default: break
            }
            let (next, tooFar) = at.addingReportingOverflow(box.size)
            if tooFar { return .incomplete(missing: "the end") }
            at = next
        }

        if at > size { return .incomplete(missing: "the end") }
        guard let index else { return .incomplete(missing: "the index") }
        if !inPieces, index.sampleBytes > 0 {
            guard let media, index.lastChunkAt < size, index.sampleBytes <= media else { return .incomplete(missing: "pictures") }
        }
        return .complete(seconds: index.seconds)
    }

    // MARK: The pieces of the file

    private struct Box {
        let type: String
        let size: UInt64
        let header: UInt64

        init?(_ data: [UInt8], at offset: Int, room: UInt64) {
            guard offset + 8 <= data.count else { return nil }
            let short = VideoFileCheck.number(data, offset, 4)
            type = String(decoding: data[(offset + 4)..<(offset + 8)], as: UTF8.self)
            isNamed = data[(offset + 4)..<(offset + 8)].allSatisfy { (0x20...0x7E).contains($0) || $0 == 0xA9 }
            switch short {
            case 1 where offset + 16 <= data.count: size = VideoFileCheck.number(data, offset + 8, 8); header = 16
            case 0: size = room; header = 8          // to the end of the file
            default: size = short; header = 8
            }
        }

        let isNamed: Bool
    }

    private static func number(_ data: [UInt8], _ at: Int, _ width: Int) -> UInt64 {
        guard at >= 0, at + width <= data.count else { return 0 }
        return data[at..<(at + width)].reduce(0) { $0 << 8 | UInt64($1) }
    }

    /// What the index says: the length, and how many bytes of pictures and sound it names.
    private struct Index {
        var seconds: Double?
        var sampleBytes: UInt64 = 0
        var lastChunkAt: UInt64 = 0

        mutating func read(_ data: [UInt8], _ start: Int, _ end: Int) {
            var at = start
            while at + 8 <= end, let box = Box(data, at: at, room: UInt64(end - at)), box.size >= box.header, box.size <= UInt64(end - at) {
                let body = at + Int(box.header), stop = at + Int(box.size)
                switch box.type {
                case "trak", "mdia", "minf", "stbl": read(data, body, stop)
                case "mvhd": length(data, body, stop)
                case "stsz": samples(data, body, stop)
                case "stco": chunks(data, body, stop, width: 4)
                case "co64": chunks(data, body, stop, width: 8)
                default: break
                }
                at = stop
            }
        }

        private mutating func length(_ data: [UInt8], _ at: Int, _ end: Int) {
            let wide = at < end && data[at] == 1
            guard at + (wide ? 32 : 20) <= end else { return }
            let scale = number(data, at + (wide ? 20 : 12), 4), duration = number(data, at + (wide ? 24 : 16), wide ? 8 : 4)
            if scale > 0 { seconds = Double(duration) / Double(scale) }
        }

        private mutating func samples(_ data: [UInt8], _ at: Int, _ end: Int) {
            // A size for all of them at once: old sound tracks count moments there, not bytes.
            guard at + 12 <= end, number(data, at + 4, 4) == 0 else { return }
            let count = min(Int(number(data, at + 8, 4)), (end - at - 12) / 4)
            for i in 0..<count { sampleBytes += number(data, at + 12 + i * 4, 4) }
        }

        private mutating func chunks(_ data: [UInt8], _ at: Int, _ end: Int, width: Int) {
            guard at + 8 <= end else { return }
            let count = min(Int(number(data, at + 4, 4)), (end - at - 8) / width)
            for i in 0..<count { lastChunkAt = max(lastChunkAt, number(data, at + 8 + i * width, width)) }
        }
    }
}
