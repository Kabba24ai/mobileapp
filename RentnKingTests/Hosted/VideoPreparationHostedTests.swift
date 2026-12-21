//
//  VideoPreparationHostedTests.swift
//  RentnKingHostedTests — a recording is made smaller without losing any of it (2026-12-20)
//
//  Real videos, written and read by this device: short ones, one minute, two minutes, upright,
//  with and without sound. The pictures are plain colors.
//

import AVFoundation
import XCTest
@testable import RentnKing

final class VideoPreparationHostedTests: XCTestCase {

    private var folder: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("VideoPreparation-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
        super.tearDown()
    }

    /// The samples are files on the Mac. A real iPhone cannot read them, so the tests that need them are skipped there.
    private func sample(_ name: String) throws -> URL {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("KabbaSyncCore/Fixtures/videos/\(name)")
        #if !targetEnvironment(simulator)
        throw XCTSkip("\(name) is on the Mac only")
        #else
        return url
        #endif
    }

    /// A video of this length with ten pictures a second.
    private func record(_ seconds: Int, upright: Bool = false) throws -> URL {
        let url = folder.appendingPathComponent(UUID().uuidString + ".mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let width = 640, height = 360
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
        if upright { input.transform = CGAffineTransform(rotationAngle: .pi / 2) }
        let pictures = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for n in 0..<(seconds * 10) {
            while !input.isReadyForMoreMediaData { RunLoop.current.run(until: Date().addingTimeInterval(0.002)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, try XCTUnwrap(pictures.pixelBufferPool), &buffer)
            let picture = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(picture, [])
            memset(CVPixelBufferGetBaseAddress(picture)!, Int32(n % 251), CVPixelBufferGetDataSize(picture))
            CVPixelBufferUnlockBaseAddress(picture, [])
            XCTAssertTrue(pictures.append(picture, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: 10)))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        let finished = expectation(description: "written")
        writer.finishWriting { finished.fulfill() }
        wait(for: [finished], timeout: 30)
        XCTAssertEqual(writer.status, .completed)
        return url
    }

    private func prepare(_ original: URL, as type: AVFileType = .mov) throws -> (Result<Double, VideoPreparation.Problem>, URL) {
        let target = folder.appendingPathComponent(UUID().uuidString + (type == .mov ? ".mov" : ".mp4"))
        let ready = expectation(description: "prepared")
        var result: Result<Double, VideoPreparation.Problem>?
        VideoPreparation.prepare(original, as: type, to: target) { result = $0; ready.fulfill() }
        wait(for: [ready], timeout: 120)
        return (try XCTUnwrap(result), target)
    }

    func testAllOfAVideoIsKeptWhateverItsLength() throws {
        for (seconds, upright, type) in [(5, false, AVFileType.mov), (30, true, .mp4), (62, false, .mov), (125, true, .mp4)] {
            let original = try record(seconds, upright: upright)
            let before = MediaIntegrity.sha256(of: original)
            let (result, copy) = try prepare(original, as: type)
            XCTAssertEqual(try result.get(), Double(seconds), accuracy: 0.2)
            XCTAssertEqual(AVURLAsset(url: copy).duration.seconds, Double(seconds), accuracy: 0.6)
            XCTAssertTrue(VideoPreparation.isWhole(copy, seconds: Double(seconds)), "\(seconds) s")
            XCTAssertEqual(MediaIntegrity.sha256(of: original), before, "the recording is left alone")
            let track = try XCTUnwrap(AVURLAsset(url: copy).tracks(withMediaType: .video).first)
            XCTAssertEqual(abs(track.preferredTransform.b) > 0.5, upright, "it is still the right way up")
        }
    }

    func testSoundIsKeptAndNoSoundIsFine() throws {
        let (withSound, spoken) = try prepare(try sample("index-last.mov"))
        XCTAssertNoThrow(try withSound.get())
        XCTAssertEqual(AVURLAsset(url: spoken).tracks(withMediaType: .audio).count, 1)
        let (silent, copy) = try prepare(try sample("no-sound.mov"))
        XCTAssertNoThrow(try silent.get())
        XCTAssertEqual(AVURLAsset(url: copy).tracks(withMediaType: .audio).count, 0)
    }

    func testACutRecordingIsRefusedAndStays() throws {
        for name in ["cut-in-the-pictures.mov", "cut-index-first.mp4", "cut-before-the-index.mov"] {
            let original = folder.appendingPathComponent(name)
            try FileManager.default.copyItem(at: try sample(name), to: original)
            let (result, copy) = try prepare(original)
            XCTAssertEqual(result, .failure(.originalIncomplete), name)
            XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path), name)
            XCTAssertTrue(FileManager.default.fileExists(atPath: original.path), name)
        }
        XCTAssertFalse(VideoPreparation.Problem.originalIncomplete.mayWorkAgain)
        XCTAssertTrue(VideoPreparation.Problem.notFinished.mayWorkAgain)
    }

    func testSomethingElseIsNotAVideo() throws {
        let note = folder.appendingPathComponent("note.mov")
        try Data("not a video".utf8).write(to: note)
        XCTAssertEqual(try prepare(note).0, .failure(.unreadable))
    }

    /// An export that says it is finished is compared with the recording.
    func testACopyThatStopsEarlyIsNotWhole() throws {
        let short = try record(4), long = try record(12)
        XCTAssertTrue(VideoPreparation.isWhole(long, seconds: 12))
        XCTAssertFalse(VideoPreparation.isWhole(short, seconds: 12), "four seconds of a longer recording")
        let cut = folder.appendingPathComponent("cut.mov")
        let data = try Data(contentsOf: long)
        try data.prefix(data.count * 2 / 3).write(to: cut)
        XCTAssertFalse(VideoPreparation.isWhole(cut, seconds: 12))
        XCTAssertFalse(VideoPreparation.isWhole(folder.appendingPathComponent("nothing.mov"), seconds: 12))
    }
}
