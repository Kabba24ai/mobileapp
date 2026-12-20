import Foundation
import XCTest
#if canImport(KabbaSyncCore)
@testable import KabbaSyncCore
#endif

/// A video leaves this phone only when Kabba holds the same, complete file (2026-12-20). The cut
/// videos in Fixtures/videos are the ones the server is tested with: each opens, shows its full
/// length, and stops early.
final class MediaIntegrityTests: XCTestCase {

    private let product = "ORD-SCH-7701"
    private let whole = "index-last.mov"
    private let cut = "cut-in-the-pictures.mov"
    private var dir: URL!
    private var client: FakeSyncHTTPClient!

    override func setUp() {
        super.setUp()
        dir = Fixtures.tempDirectory()
        client = FakeSyncHTTPClient()                     // offline unless a test says otherwise
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    // MARK: Builders

    private func sample(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/videos/\(name)")
    }

    /// The same folder again = the app opened again.
    private func engine() throws -> SyncEngine {
        let store = try FileSyncOperationStore(rootDirectory: dir)
        return SyncEngine(store: store, httpClient: client,
                          handlers: MediaKind.allCases.map { MediaUploadSyncHandler(kind: $0, hasSession: { true }, assetsDirectory: { store.assetsDirectory }) },
                          policy: SyncRetryPolicy(backoffSchedule: [0.05]))
    }

    @discardableResult
    private func record(_ engine: SyncEngine, _ name: String, kind: MediaKind = .delivery, mime: String = "video/quicktime") throws -> SyncOperation {
        let taken = dir.appendingPathComponent(UUID().uuidString + "-" + name)
        try FileManager.default.copyItem(at: sample(name), to: taken)
        let asset = try SyncAssetWriter.importFile(at: taken, in: engine.store.assetsDirectory, scope: product, fieldName: "media", mimeType: mime)
        return try MediaOperationBuilder.enqueue(MediaCapture(kind: kind, orderUniqueId: "ORD-7701", orderProductUniqueId: product, asset: asset), into: engine)
    }

    private func stored(_ media: [String: Any]) -> SyncHTTPResult {
        Fixtures.ok(["success": true, "request_id": "r", "data": ["order_media_unique_id": "ORD-MED-1", "media": media]])
    }

    private func facts(_ name: String) throws -> (bytes: Int, sha: String) {
        let data = try Data(contentsOf: sample(name))
        return (data.count, MediaIntegrity.sha256(of: data))
    }

    private func now(_ engine: SyncEngine, _ op: SyncOperation) throws -> SyncOperation { try XCTUnwrap(engine.operation(id: op.id)) }
    private func onPhone(_ engine: SyncEngine, _ op: SyncOperation) -> Bool { SyncAssetWriter.exists(op.assets[0], in: engine.store.assetsDirectory) }

    private func met(_ engine: SyncEngine) -> Bool {
        MediaRequirementPolicy.deliveryVideoSatisfied(serverHasVideoForCycle: false, operations: engine.snapshot(), orderProductUniqueId: product,
                                                      activeExecutionId: nil, orderHasVideo: false)
    }

    private func tile(_ engine: SyncEngine, _ leg: ChecklistLeg = .delivery) -> RequirementStatus? {
        LegCompletionEvaluator.evaluate(leg: leg, inputs: LegCompletionInputs(orderUniqueId: "ORD-7701", orderProductUniqueId: product, orderProductUniqueIds: [product]),
                                        operations: engine.snapshot()).status(leg == .delivery ? .deliveryMedia : .returnMedia)
    }

    private func line(_ engine: SyncEngine, kind: MediaKind = .delivery, progress: Double? = nil) -> String? {
        CapturedMediaNotice.notice(operations: engine.snapshot(), orderUniqueId: "ORD-7701", orderProductUniqueId: product, kind: kind,
                                   serverCopyHasVideo: false, serverCopyHasMedia: false, progress: { _ in progress })?.text
    }

    // MARK: Is the file all there?

    func testAWholeVideoIsToldFromACutOne() {
        for name in ["index-last.mov", "index-first.mp4", "no-sound.mov"] {
            XCTAssertEqual(VideoFileCheck.inspect(sample(name)).seconds ?? 0, 2, accuracy: 0.1, name)
        }
        for name in ["cut-index-first.mp4", "cut-in-the-pictures.mov", "cut-before-the-index.mov"] {
            XCTAssertTrue(VideoFileCheck.inspect(sample(name)).isIncomplete, name)
        }
    }

    func testEveryCutIsFound() throws {
        for name in ["index-last.mov", "index-first.mp4", "no-sound.mov"] {
            let data = try Data(contentsOf: sample(name))
            for length in stride(from: 0, to: data.count, by: 97) {
                let part = dir.appendingPathComponent("part.mov")
                try data.prefix(length).write(to: part)
                let result = VideoFileCheck.inspect(part)
                // Less than one box says nothing about the format; the checksum covers that.
                XCTAssertTrue(result.isIncomplete || (length < 8 && result == .unknown), "\(name) cut at \(length) of \(data.count): \(result)")
            }
        }
    }

    func testAnotherFormatIsNeverCalledCut() throws {
        let other = dir.appendingPathComponent("a.webm")
        try Data([0x1A, 0x45, 0xDF, 0xA3] + [UInt8](repeating: 9, count: 400)).write(to: other)
        XCTAssertEqual(VideoFileCheck.inspect(other), .unknown)
        XCTAssertEqual(VideoFileCheck.inspect(dir.appendingPathComponent("not there.mov")), .unknown)
    }

    // MARK: Sending

    func testTheSizeAndChecksumGoAlongAndTheFileLeavesOnlyWhenKabbaHasTheSameOne() throws {
        let video = try facts(whole)
        client.enqueue(stored(["byte_size": video.bytes, "sha256": video.sha, "storage_verified": true]))
        let phone = try engine()
        let op = try record(phone, whole)
        waitUntil { (try? self.now(phone, op).state) == .synced }

        XCTAssertEqual(client.recorded[0].jsonBody?["byte_size"]?.intValue, video.bytes)
        XCTAssertEqual(client.recorded[0].jsonBody?["sha256"]?.stringValue, video.sha)
        XCTAssertFalse(onPhone(phone, op))
        XCTAssertTrue(MediaIntegrity.isVerified(try now(phone, op)))
        XCTAssertEqual(line(phone), "Video stored in Kabba")
    }

    func testAnOlderKabbaThatOnlyNamesTheSizeStillWorksAndIsNotCalledStored() throws {
        let phone = try engine()
        client.enqueue(stored(["byte_size": try facts(whole).bytes]), stored([:]))
        let first = try record(phone, whole), second = try record(phone, whole)
        waitUntil { (try? self.now(phone, first).state) == .synced && (try? self.now(phone, second).state) == .synced }
        XCTAssertFalse(onPhone(phone, first))
        XCTAssertFalse(MediaIntegrity.isVerified(try now(phone, first)))
        XCTAssertEqual(line(phone), "Video received by Kabba")
    }

    func testSuccessForAnotherFileIsNoSuccess() throws {
        let video = try facts(whole)
        for answer in [["byte_size": 408_533, "sha256": String(repeating: "a", count: 64)], ["byte_size": video.bytes - 1]] as [[String: Any]] {
            let phone = try engine()
            client.enqueue(stored(answer))
            let op = try record(phone, whole)
            waitUntil { (try? self.now(phone, op).state) == .needsAttention }

            XCTAssertTrue(onPhone(phone, op), "the only whole copy stays")
            XCTAssertFalse(met(phone), "it does not count as the delivery video")
            let review = SyncRejectionCatalog.explain(try now(phone, op))
            XCTAssertEqual(review.headline, "Kabba has a different copy")
            XCTAssertEqual(SyncKabbaKnowledge.of(try now(phone, op)), .uncertain)
            try phone.remove(operationId: op.id)
        }
    }

    func testAFileThatBrokeOnTheWayIsSentAgainByItselfAndSavedOnce() throws {
        let video = try facts(whole)
        client.enqueue(Fixtures.failure(500, code: "MEDIA_UPLOAD_FAILED", retryable: true), .failure(APIError.transport(.connectionLost)),
                       stored(["byte_size": video.bytes, "sha256": video.sha]))
        let phone = try engine()
        let op = try record(phone, whole)
        waitUntil { (try? self.now(phone, op).state) == .synced }
        XCTAssertEqual(Set(client.recorded.map(\.operationId)), [op.id])
        XCTAssertEqual(Set(client.recorded.compactMap { $0.jsonBody?["client_media_id"]?.stringValue }).count, 1)
        XCTAssertEqual(client.recorded.count, 3)
    }

    // MARK: A broken file is no evidence

    func testACutVideoIsNotSentAndDoesNotCount() throws {
        let phone = try engine()
        let op = try record(phone, cut)
        waitUntil { (try? self.now(phone, op).state) == .needsAttention }

        XCTAssertEqual(client.requestCount, 0)
        XCTAssertTrue(onPhone(phone, op), "what there is stays until a person removes it")
        XCTAssertFalse(met(phone))
        XCTAssertEqual(tile(phone), .incomplete)
        XCTAssertEqual(line(phone), "The video is not complete · record it again")
        XCTAssertEqual(SyncRejectionCatalog.explain(try now(phone, op)).headline, "This video is not complete")

        // Trying again does not make it whole, and does not make it count.
        phone.retryNow(operationId: op.id)
        waitUntil { (try? self.now(phone, op).attempts.attemptCount) == 2 }
        XCTAssertFalse(met(phone))

        try record(phone, whole)                          // recorded again, no connection
        XCTAssertTrue(met(phone))
        XCTAssertEqual(tile(phone), .satisfied)
        XCTAssertEqual(line(phone), "Video saved on this phone · uploads automatically")
        XCTAssertTrue(onPhone(phone, op))
    }

    func testAVideoKabbaCallsIncompleteDoesNotCountEither() throws {
        client.enqueue(Fixtures.failure(422, code: "MEDIA_INCOMPLETE", retryable: false, message: "This video is not complete."))
        let phone = try engine()
        let op = try record(phone, whole, kind: .pickup)
        waitUntil { (try? self.now(phone, op).state) == .needsAttention }
        XCTAssertEqual(tile(phone, .return), .incomplete)
        XCTAssertTrue(onPhone(phone, op))
        XCTAssertTrue(SyncRejectionCatalog.officeSees(try now(phone, op)), "the office's list has it too")
    }

    /// Refused for a reason of the order, the file itself is fine: the driver did the work and is
    /// not asked again (docs/checklist-media/REFUSED_UPLOADS.md).
    func testAnyOtherRefusalStillCountsAsTheDriversWork() throws {
        for code in ["MEDIA_ASSOCIATION_INVALID", "ORDER_NOT_FOUND", "MEDIA_TYPE_INVALID"] {
            client.enqueue(Fixtures.failure(422, code: code, retryable: false))
            let phone = try engine()
            let op = try record(phone, whole)
            waitUntil { (try? self.now(phone, op).state) == .needsAttention }
            XCTAssertTrue(met(phone), code)
            XCTAssertEqual(tile(phone), .satisfiedNeedsAttention(operationId: op.id), code)
            XCTAssertEqual(line(phone), "Video saved on this phone · office review needed", code)
            try phone.remove(operationId: op.id)
        }
    }

    func testAFileThatChangedOrIsGoneIsNotSent() throws {
        let phone = try engine()
        let op = try record(phone, whole)                 // no connection: it waits
        waitUntil { self.client.requestCount > 0 }
        let file = SyncAssetWriter.url(of: op.assets[0], in: phone.store.assetsDirectory)
        for (break_, code) in [({ try Data(contentsOf: file).dropLast(10).write(to: file) }, MediaIntegrity.changed),
                               ({ try FileManager.default.removeItem(at: file) }, MediaIntegrity.missing)] as [(() throws -> Void, String)] {
            try break_()
            let sent = client.requestCount
            phone.retryNow(operationId: op.id)
            waitUntil(code) { (try? self.now(phone, op).attempts.lastErrorCode) == code }
            XCTAssertEqual(client.requestCount, sent)
            XCTAssertFalse(met(phone))
        }
    }

    /// Kabba 1.0.33 did not write a checksum down. Its waiting videos are sent like any other.
    func testARecordFromTheVersionBeforeIsSentToo() throws {
        let video = try facts(whole)
        let earlier = try FileSyncOperationStore(rootDirectory: dir)
        var asset = try SyncAssetWriter.importFile(at: sample(whole), in: earlier.assetsDirectory, scope: product, fieldName: "media", mimeType: "video/quicktime", copy: true)
        asset.sha256 = nil
        client.enqueue(stored(["byte_size": video.bytes, "sha256": video.sha]))
        let phone = try engine()
        let op = try MediaOperationBuilder.enqueue(MediaCapture(kind: .delivery, orderUniqueId: "ORD-7701", orderProductUniqueId: product, asset: asset), into: phone)
        waitUntil { (try? self.now(phone, op).state) == .synced }
        XCTAssertEqual(client.recorded[0].jsonBody?["sha256"]?.stringValue, video.sha)
        XCTAssertFalse(onPhone(phone, op))
    }

    // MARK: The stages a person sees

    func testTheLineSaysHowFarTheVideoIs() throws {
        client.latency = 30                               // the upload is running
        let phone = try engine()
        let op = try record(phone, whole)
        waitUntil { (try? self.now(phone, op).state) == .syncing }
        XCTAssertEqual(line(phone), "Video saved on this phone · uploads automatically")
        XCTAssertEqual(line(phone, progress: 0.437), "Uploading video · 43%")
        XCTAssertEqual(line(phone, progress: 0.999), "Uploading video · 99%")
        XCTAssertEqual(line(phone, progress: 1), "Video sent · Kabba is checking it")
        XCTAssertEqual(line(phone, kind: .pickup), nil)
    }

    func testADamagedPhotoIsAskedForAgain() throws {
        let phone = try engine()
        let op = try record(phone, whole, kind: .pickup, mime: "image/jpeg")
        waitUntil { self.client.requestCount > 0 }
        try FileManager.default.removeItem(at: SyncAssetWriter.url(of: op.assets[0], in: phone.store.assetsDirectory))
        phone.retryNow(operationId: op.id)
        waitUntil { (try? self.now(phone, op).state) == .needsAttention }
        XCTAssertEqual(line(phone, kind: .pickup), "The photo is damaged · take it again")
        XCTAssertEqual(tile(phone, .return), .incomplete)
    }

    // MARK: Keeping the file

    func testTheRecordIsMarkedSentBeforeItsFileGoes() throws {
        let video = try facts(whole)
        client.latency = 0.2
        client.enqueue(stored(["byte_size": video.bytes, "sha256": video.sha]))
        let phone = try engine()
        let op = try record(phone, whole)
        // The record cannot be written any more: the phone does not know for sure that it was sent.
        let records = dir.appendingPathComponent("operations")
        waitUntil { self.client.requestCount == 1 }
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: records.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: records.path) }
        waitUntil { (try? self.now(phone, op).state) == .synced }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertTrue(onPhone(phone, op))
    }

    func testTheChecksumOfALargeFileIsTheOneEverybodyElseGets() throws {
        let file = dir.appendingPathComponent("large")
        let data = Data((0..<3_200_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try data.write(to: file)
        XCTAssertEqual(MediaIntegrity.sha256(of: file), MediaIntegrity.sha256(of: data))
        XCTAssertEqual(MediaIntegrity.sha256(of: Data("abc".utf8)), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertNil(MediaIntegrity.sha256(of: dir.appendingPathComponent("nothing")))
    }
}
