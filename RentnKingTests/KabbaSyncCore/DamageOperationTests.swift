//
//  DamageOperationTests.swift
//  KabbaSyncCoreTests — offline damage reporting (Equipment Damage Management, 2026-12-18)
//
//  The engine and the damage operations against a small imitation of Kabba's damage routes that
//  follows the contract: one record per client id, 409 REPORT_NOT_RECEIVED for a file whose
//  report has not arrived, 409 DUPLICATE_CONFLICT for the same id with other details.
//

import XCTest
#if canImport(KabbaSyncCore)
@testable import KabbaSyncCore
#endif

/// Kabba's side. `online = false` is airplane mode. `hold` keeps requests open until `finish`.
final class FakeDamageKabba: SyncHTTPClient {
    private let lock = NSLock()
    private var _recorded: [SyncHTTPRequest] = []
    private var _online = true
    private var _override: ((SyncHTTPRequest) -> SyncHTTPResult?)?
    private var _hold: ((SyncHTTPRequest) -> Bool)?
    private var held: [(SyncHTTPRequest, (SyncHTTPResult) -> Void)] = []
    private var stored: [String: JSONValue] = [:]

    var recorded: [SyncHTTPRequest] { lock.withLock { _recorded } }
    var online: Bool { get { lock.withLock { _online } } set { lock.withLock { _online = newValue } } }
    /// An answer that is not the normal one; nil = answer normally.
    var override: ((SyncHTTPRequest) -> SyncHTTPResult?)? { get { lock.withLock { _override } } set { lock.withLock { _override = newValue } } }
    var hold: ((SyncHTTPRequest) -> Bool)? { get { lock.withLock { _hold } } set { lock.withLock { _hold = newValue } } }
    var storedIds: Set<String> { lock.withLock { Set(stored.keys) } }

    func perform(_ request: SyncHTTPRequest, completion: @escaping (SyncHTTPResult) -> Void) {
        let result: SyncHTTPResult? = lock.withLock {
            _recorded.append(request)
            guard _online else { return .failure(APIError.transport(.offline, description: "airplane mode")) }
            if _hold?(request) == true { held.append((request, completion)); return nil }
            return _override?(request) ?? answer(request)
        }
        if let result = result { completion(result) }
    }

    /// Ends every transfer that was kept open, normally or with `result`.
    func finish(with result: SyncHTTPResult? = nil) {
        let (waiting, results): ([(SyncHTTPRequest, (SyncHTTPResult) -> Void)], [SyncHTTPResult]) = lock.withLock {
            let waiting = held
            held = []
            return (waiting, waiting.map { result ?? answer($0.0) })
        }
        for (index, item) in waiting.enumerated() { item.1(results[index]) }
    }

    private func answer(_ request: SyncHTTPRequest) -> SyncHTTPResult {
        let body = request.jsonBody ?? .null
        let isMedia = request.path.hasSuffix("/media")
        let key = isMedia ? "client_media_id" : (request.path.hasSuffix("/parts") ? "client_part_id" : "client_report_id")
        guard let id = body[key]?.stringValue else { return Fixtures.failure(422, code: "VALIDATION_FAILED", retryable: false) }
        if key != "client_report_id", let report = body["client_report_id"]?.stringValue, stored[report] == nil {
            return Fixtures.failure(409, code: "REPORT_NOT_RECEIVED", retryable: true)
        }
        if isMedia, let part = body["client_part_id"]?.stringValue, stored[part] == nil {
            return Fixtures.failure(409, code: "PART_NOT_RECEIVED", retryable: true)
        }
        if let known = stored[id], known != body { return Fixtures.failure(409, code: "DUPLICATE_CONFLICT", retryable: false) }
        let replay = stored[id] != nil
        stored[id] = body
        let data: [String: Any] = isMedia ? ["media": ["id": "MED-7", "media_id": 7], "replayed": replay]
            : (key == "client_part_id" ? ["part_id": 63, "version": 1] : ["finding_id": 41, "observation_id": 52, "replayed": replay])
        return Fixtures.ok(["success": true, "data": data],
                           status: replay ? 200 : 201)
    }
}

final class DamageOperationTests: XCTestCase {

    private let unit = "EQP-TEST-0001"
    private let company = "company-a"
    private var directory: URL!
    private var kabba: FakeDamageKabba!
    private var signedInCompany: String? = "company-a"
    private var signedInUser: String? = "11"
    private var hasSession = true

    override func setUp() {
        super.setUp()
        directory = Fixtures.tempDirectory(name)
        kabba = FakeDamageKabba()
        signedInCompany = company
        signedInUser = "11"
        hasSession = true
    }

    override func tearDown() {
        kabba.finish()
        super.tearDown()
    }

    // MARK: Harness

    private func engine(handlers: [SyncOperationHandler]? = nil, backoff: [TimeInterval] = [0.05]) throws -> SyncEngine {
        SyncEngine(store: try FileSyncOperationStore(rootDirectory: directory), httpClient: kabba,
                   handlers: handlers ?? damageHandlers + [TestOperationHandler()],
                   policy: SyncRetryPolicy(backoffSchedule: backoff))
    }

    private var damageHandlers: [SyncOperationHandler] {
        DamageSyncHandler.all(hasSession: { [unowned self] in self.hasSession }, currentTenantKey: { [unowned self] in self.signedInCompany },
                              senderId: { [unowned self] in self.signedInUser })
    }

    private var origin: DamageOperation.Origin { .init(tenantKey: company, capturedBy: "11") }

    private func draft(_ summary: String = "Hydraulic hose leaks", finding: Int? = nil) -> DamageReportDraft {
        DamageReportDraft(equipmentUniqueId: unit, equipmentId: 900, questionId: 3, questionLabel: "Hoses", summary: summary,
                          observedImpact: "stop_use", findingId: finding, evidenceExceptionReason: nil, hourReading: 1240.5,
                          locationNote: "Left side", capturedByUserId: nil, capturedAt: Date(timeIntervalSince1970: 1_797_000_000))
    }

    @discardableResult
    private func report(_ engine: SyncEngine, _ summary: String = "Hydraulic hose leaks", finding: Int? = nil) throws -> SyncOperation {
        try DamageOperation.enqueueReport(draft(summary, finding: finding), origin: origin, into: engine)
    }

    @discardableResult
    private func media(_ engine: SyncEngine, _ parent: DamageMediaParent, video: Bool = false, thumbnail: Bool = false) throws -> SyncOperation {
        let assets = engine.store.assetsDirectory
        let file = try SyncAssetWriter.store(Data(repeating: 7, count: 2_000), in: assets, scope: "damage-" + unit, fieldName: DamageOperation.fileField,
                                             mimeType: video ? "video/mp4" : "image/jpeg", fileExtension: video ? "mp4" : "jpg")
        let small = thumbnail ? try SyncAssetWriter.store(Data(repeating: 1, count: 20), in: assets, scope: "damage-" + unit,
                                                          fieldName: DamageOperation.thumbnailField, mimeType: "image/jpeg", fileExtension: "jpg") : nil
        let capture = DamageMediaCapture(equipmentUniqueId: unit, equipmentId: 900, parent: parent, isVideo: video, purpose: "damage", caption: "Hose",
                                         capturedAt: Date(timeIntervalSince1970: 1_797_000_010), width: 4032, height: 3024,
                                         durationSeconds: video ? 31.5 : nil, capturedByUserId: nil, file: file, thumbnail: small)
        return try DamageOperation.enqueueMedia(capture, origin: origin, into: engine)
    }

    private func state(_ op: SyncOperation, in engine: SyncEngine) -> SyncState? { engine.operation(id: op.id)?.state }
    private func fileExists(_ op: SyncOperation, in engine: SyncEngine) -> Bool {
        op.assets.allSatisfy { SyncAssetWriter.exists($0, in: engine.store.assetsDirectory) }
    }
    private func items(_ engine: SyncEngine) -> [DamageSyncItem] {
        DamageSyncOverview.items(forEquipmentUniqueId: unit, operations: engine.snapshot(), tenantKey: signedInCompany, pause: engine.pause,
                                 assetsDirectory: engine.store.assetsDirectory)
    }
    private func item(_ op: SyncOperation, _ engine: SyncEngine) throws -> DamageSyncItem {
        try XCTUnwrap(items(engine).first { $0.operationId == op.id })
    }
    private func attention(_ op: SyncOperation, _ engine: SyncEngine, file: StaticString = #filePath, line: UInt = #line) throws -> String {
        guard case .needsAttention(let words) = try item(op, engine).status else {
            XCTFail("not waiting for a person: \(try item(op, engine).status)", file: file, line: line)
            return ""
        }
        return words
    }
    /// Enough time for a wrong request to show up.
    private func settle(_ seconds: TimeInterval = 0.25) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
    private func refuse(_ type: String, _ status: Int, _ code: String, retryable: Bool = false, message: String = "failed") {
        kabba.override = { $0.path.hasSuffix(type) ? Fixtures.failure(status, code: code, retryable: retryable, message: message) : nil }
    }

    // MARK: What is sent

    func testAReportIsKeyedByItsMachineAndNeverNamesAnOrder() throws {
        let engine = try engine()
        let op = try report(engine)
        waitUntil { self.state(op, in: engine) == .synced }
        let sent = try XCTUnwrap(kabba.recorded.first)
        XCTAssertEqual(sent.path, "damage-management/units/EQP-TEST-0001/observations")
        XCTAssertEqual(sent.headers["X-Operation-Id"], op.id)
        XCTAssertEqual(sent.jsonBody, .object([
            "client_report_id": .string(op.id), "note": .string("Hydraulic hose leaks"), "observed_impact": .string("stop_use"),
            "question_id": .number(3), "question_label": .string("Hoses"), "hour_reading": .number(1240.5), "location_note": .string("Left side"),
            "media_to_follow": .bool(true), "captured_by": .string("11"),
            "occurred_at": .string(KabbaISO8601.string(from: Date(timeIntervalSince1970: 1_797_000_000))),
            "captured_at": .string(KabbaISO8601.string(from: Date(timeIntervalSince1970: 1_797_000_000))),
        ]))
        XCTAssertNil(op.identity.orderUniqueId)
        XCTAssertNil(op.identity.orderProductUniqueId)
        XCTAssertNotNil(op.id.range(of: "^[A-Za-z0-9-]{16,64}$", options: .regularExpression))
    }

    func testAnObservationNamesItsFindingAndAReasonReplacesThePromiseOfPhotos() throws {
        let engine = try engine()
        var d = draft(finding: 41)
        d.evidenceExceptionReason = " Too dark "
        try DamageOperation.enqueueReport(d, origin: origin, into: engine)
        waitUntil { self.kabba.recorded.count == 1 }
        let body = try XCTUnwrap(kabba.recorded.first?.jsonBody)
        XCTAssertEqual(body["finding_id"]?.intValue, 41)
        XCTAssertEqual(body["evidence_exception_reason"]?.stringValue, "Too dark")
        XCTAssertNil(body["media_to_follow"])
    }

    func testAPhotoNamesItsReportAndCarriesItsOwnIdentity() throws {
        let engine = try engine()
        let r = try report(engine)
        let photo = try media(engine, .report(clientReportId: r.id), thumbnail: true)
        waitUntil { self.state(photo, in: engine) == .synced }
        let sent = try XCTUnwrap(kabba.recorded.last)
        XCTAssertEqual(sent.path, "damage-management/units/EQP-TEST-0001/media")
        XCTAssertEqual(sent.jsonBody?["client_report_id"]?.stringValue, r.id)
        XCTAssertEqual(sent.jsonBody?["client_media_id"]?.stringValue, photo.assets[0].clientMediaId)
        XCTAssertEqual(sent.attachments.map(\.fieldName), ["file", "thumbnail"])
        XCTAssertTrue(sent.prefersBackgroundTransfer)
        XCTAssertEqual(sent.tenantKey, company)
        XCTAssertNil(sent.jsonBody?[SyncOperation.localFactsKey], "what only this phone needs is never sent")
        XCTAssertFalse(fileExists(photo, in: engine), "Kabba confirmed it, so the copy here goes")
    }

    func testAPartAndItsPhotoArriveInOrder() throws {
        kabba.online = false
        let engine = try engine(backoff: [60])
        let r = try report(engine)
        let part = try DamageOperation.enqueuePart(DamagePartDraft(equipmentUniqueId: unit, equipmentId: 900, clientReportId: r.id, workingName: "Boom hose",
                                                                   partNumber: "AB-12", partNumberConfidence: "tentative", quantity: 2), origin: origin, into: engine)
        let photo = try media(engine, .part(clientPartId: part.id))
        kabba.online = true
        engine.kick(reason: "test", ignoreBackoff: true)
        waitUntil { self.state(photo, in: engine) == .synced }
        XCTAssertEqual(kabba.recorded.suffix(3).map(\.operationId), [r.id, part.id, photo.id])
        let body = try XCTUnwrap(kabba.recorded.first { $0.operationId == part.id }?.jsonBody)
        XCTAssertEqual(body["client_report_id"]?.stringValue, r.id)
        XCTAssertEqual(body["working_name"]?.stringValue, "Boom hose")
        XCTAssertEqual(body["quantity"], .number(2))
        XCTAssertEqual(try item(photo, engine).receivedPartId, 63)
    }

    // MARK: Airplane mode

    func testEverythingSavedInAirplaneModeIsSentLaterReportFirst() throws {
        kabba.online = false
        let engine = try engine(backoff: [60])
        let r = try report(engine)
        let photo = try media(engine, .report(clientReportId: r.id))
        let video = try media(engine, .report(clientReportId: r.id), video: true)
        waitUntil { engine.operation(id: r.id)?.attempts.attemptCount == 1 }
        settle()
        XCTAssertEqual(kabba.recorded.map(\.operationId), [r.id], "a photo is not tried before its report")
        XCTAssertEqual(try item(r, engine).status, .failed("No connection to Kabba. It is sent by itself when there is one."))
        XCTAssertEqual(try item(photo, engine).status, .waiting)

        // The app is closed and opened again with a connection.
        kabba.online = true
        let reopened = try self.engine()
        reopened.kick(reason: "launch", ignoreBackoff: true)
        waitUntil { [r, photo, video].allSatisfy { self.state($0, in: reopened) == .synced } }
        XCTAssertEqual(kabba.recorded.dropFirst().first?.operationId, r.id)
        XCTAssertTrue(items(reopened).allSatisfy(\.isReceived))
        XCTAssertEqual(try item(r, reopened).receivedFindingId, 41)
        XCTAssertEqual(try item(photo, reopened).receivedFindingId, 41)
        XCTAssertEqual(try item(photo, reopened).receivedMediaId, "MED-7")
    }

    func testOtherWorkGoesOnWhileAReportWaits() throws {
        refuse("/observations", 422, "VALIDATION_FAILED")
        let engine = try engine()
        let r = try report(engine)
        try media(engine, .report(clientReportId: r.id))
        let other = try engine.enqueue(type: TestOperationHandler.type, payload: Fixtures.payload, capturedAt: Date())
        waitUntil { self.state(other, in: engine) == .synced || self.kabba.recorded.contains { $0.operationId == other.id } }
        XCTAssertFalse(kabba.recorded.contains { $0.path.hasSuffix("/media") })
    }

    // MARK: A refused or removed report with photos waiting

    func testARefusedReportKeepsItsPhotosAndTheyFollowWhenItIsAccepted() throws {
        refuse("/observations", 422, "VALIDATION_FAILED", message: "The note is too long.")
        let engine = try engine()
        let r = try report(engine)
        let photo = try media(engine, .report(clientReportId: r.id))
        waitUntil { self.state(r, in: engine) == .needsAttention }
        settle()
        XCTAssertEqual(state(photo, in: engine), .pending)
        XCTAssertTrue(fileExists(photo, in: engine))
        XCTAssertFalse(kabba.recorded.contains { $0.path.hasSuffix("/media") })
        XCTAssertEqual(try attention(photo, engine), "Its report was not sent: Something in the report was not accepted.")
        XCTAssertTrue(try item(photo, engine).needsAnotherReport)
        let review = SyncRecordReview.of(try XCTUnwrap(engine.operation(id: photo.id)), parents: [try XCTUnwrap(engine.operation(id: r.id))])
        XCTAssertEqual(review.waitingFor, "Saved on this phone. It is not sent because its damage report was not accepted: Something in the report was not accepted. Open that record in this list first.")

        kabba.override = nil
        engine.retryNow(operationId: r.id)
        waitUntil { self.state(photo, in: engine) == .synced }
    }

    func testRemovingAReportKeepsItsPhotosForAnotherReport() throws {
        kabba.online = false
        let engine = try engine(backoff: [60])
        let r = try report(engine)
        let photo = try media(engine, .report(clientReportId: r.id))
        let video = try media(engine, .report(clientReportId: r.id), video: true)
        waitUntil { engine.operation(id: r.id)?.attempts.attemptCount == 1 && self.state(r, in: engine) == .pending }
        XCTAssertTrue(SyncRecordReview.consequence(of: r).contains("Photos, videos and parts that belong to it stay here"))
        try engine.remove(operationId: r.id)

        for op in [photo, video] {
            XCTAssertEqual(state(op, in: engine), .needsAttention)
            XCTAssertEqual(engine.operation(id: op.id)?.attempts.lastErrorCode, SyncEngine.dependencyRemoved)
            XCTAssertTrue(fileExists(op, in: engine), "nothing is deleted silently")
            XCTAssertTrue(try item(op, engine).needsAnotherReport)
            XCTAssertTrue(try attention(op, engine).contains("add the file to another report"))
        }
        kabba.online = true
        let sentBefore = kabba.recorded.count
        let second = try report(engine, "Hose leaks at the boom")
        try DamageOperation.attach(photo.id, to: .report(clientReportId: second.id), in: engine)
        waitUntil { self.state(photo, in: engine) == .synced }
        let sent = try XCTUnwrap(kabba.recorded.dropFirst(sentBefore).last)
        XCTAssertEqual(sent.jsonBody?["client_report_id"]?.stringValue, second.id)
        XCTAssertEqual(sent.jsonBody?["client_media_id"]?.stringValue, photo.assets[0].clientMediaId, "the capture keeps its identity")
        XCTAssertEqual(state(video, in: engine), .needsAttention, "the other file still waits for a person")
    }

    func testACorrectedReportTakesOverWhatWaitedForTheRefusedOne() throws {
        refuse("/observations", 422, "VALIDATION_FAILED")
        let engine = try engine()
        let r = try report(engine)
        let photo = try media(engine, .report(clientReportId: r.id))
        let part = try DamageOperation.enqueuePart(DamagePartDraft(equipmentUniqueId: unit, equipmentId: 900, clientReportId: r.id, workingName: "Hose"), origin: origin, into: engine)
        waitUntil { self.state(r, in: engine) == .needsAttention }
        kabba.override = nil
        let new = try DamageOperation.replaceReport(r.id, with: draft("Hose leaks"), origin: origin, in: engine)
        waitUntil { self.state(photo, in: engine) == .synced && self.state(part, in: engine) == .synced }
        XCTAssertNil(engine.operation(id: r.id))
        XCTAssertFalse(kabba.storedIds.contains(r.id))
        XCTAssertTrue(kabba.storedIds.contains(new.id))
        XCTAssertEqual(kabba.recorded.filter { $0.operationId == part.id }.last?.jsonBody?["client_report_id"]?.stringValue, new.id)
    }

    func testAFileOfClosedDamageCanMoveToANewReport() throws {
        refuse("/media", 409, "FINDING_CLOSED")
        let engine = try engine()
        let photo = try media(engine, .finding(id: 41, observationId: 52))
        waitUntil { self.state(photo, in: engine) == .needsAttention }
        XCTAssertTrue(try attention(photo, engine).hasPrefix("This damage is already closed."))
        XCTAssertTrue(try item(photo, engine).needsAnotherReport)
        kabba.override = nil
        let r = try report(engine)
        try DamageOperation.attach(photo.id, to: .report(clientReportId: r.id), in: engine)
        waitUntil { self.state(photo, in: engine) == .synced }
        let body = try XCTUnwrap(kabba.recorded.last?.jsonBody)
        XCTAssertNil(body["finding_id"])
        XCTAssertNil(body["observation_id"])
    }

    func testAFinishedReportIsKeptWhileAFileWaitsForIt() throws {
        let engine = try engine(backoff: [600])
        kabba.override = { $0.path.hasSuffix("/media") ? Fixtures.failure(503) : nil }
        let r = try report(engine)
        let photo = try media(engine, .report(clientReportId: r.id))
        waitUntil { self.state(r, in: engine) == .synced && engine.operation(id: photo.id)?.attempts.attemptCount == 1 }
        let muchLater = Date().addingTimeInterval(400 * 86_400)
        engine.pruneSynced(now: muchLater)
        XCTAssertEqual(state(r, in: engine), .synced, "not cleaned up while its photo waits")
        kabba.override = nil
        engine.kick(reason: "test", ignoreBackoff: true)
        waitUntil { self.state(photo, in: engine) == .synced }
        engine.pruneSynced(now: muchLater)
        XCTAssertNil(engine.operation(id: r.id))
    }

    // MARK: Interrupted and repeated

    func testAnUploadInterruptedByClosingTheAppIsSentAgainAsTheSameFile() throws {
        kabba.hold = { $0.path.hasSuffix("/media") }
        let engine = try engine()
        let photo = try media(engine, .finding(id: 41, observationId: nil))
        waitUntil { self.state(photo, in: engine) == .syncing }
        XCTAssertEqual(try item(photo, engine).status, .waiting, "nothing sent yet")
        let halfway = DamageSyncOverview.items(forEquipmentUniqueId: unit, operations: engine.snapshot(), tenantKey: company, progress: { _ in 0.5 })
        XCTAssertEqual(halfway.map(\.status), [.uploading(0.5)])

        kabba.hold = nil
        let reopened = try self.engine()
        XCTAssertEqual(state(photo, in: reopened), .pending)
        reopened.kick(reason: "launch")
        waitUntil { self.state(photo, in: reopened) == .synced }
        XCTAssertEqual(kabba.recorded.count, 2)
        XCTAssertEqual(kabba.recorded[0].jsonBody, kabba.recorded[1].jsonBody)
    }

    func testATransferThatIsStillRunningAfterARelaunchIsNotSentTwice() throws {
        kabba.hold = { $0.path.hasSuffix("/media") }
        let engine = try engine()
        let video = try media(engine, .finding(id: 41, observationId: nil), video: true)
        waitUntil { self.state(video, in: engine) == .syncing }

        let reopened = try self.engine()
        reopened.holdForExternalTransfer(operationId: video.id)   // what the background uploader reports at launch
        let next = try media(reopened, .finding(id: 41, observationId: nil), video: true)
        let r = try report(reopened)
        waitUntil { self.state(r, in: reopened) == .synced }
        XCTAssertEqual(kabba.recorded.filter { $0.operationId == video.id }.count, 1)
        XCTAssertFalse(kabba.recorded.contains { $0.operationId == next.id }, "one video at a time")
        kabba.hold = nil
        reopened.completeExternalTransfer(operationId: video.id, result: Fixtures.ok())
        waitUntil { self.state(video, in: reopened) == .synced && self.state(next, in: reopened) == .synced }
    }

    func testAHalfSentFileIsTriedAgainAndKept() throws {
        let engine = try engine(backoff: [60])
        kabba.override = { _ in .failure(APIError.transport(.connectionLost, description: "lost halfway")) }
        let photo = try media(engine, .equipment)
        waitUntil { engine.operation(id: photo.id)?.attempts.attemptCount == 1 && self.state(photo, in: engine) == .pending }
        XCTAssertEqual(try item(photo, engine).status, .failed("No connection to Kabba. It is sent by itself when there is one."))
        XCTAssertTrue(fileExists(photo, in: engine))
        kabba.override = nil
        engine.kick(reason: "connection restored", ignoreBackoff: true)
        waitUntil { self.state(photo, in: engine) == .synced }
    }

    func testALostAnswerIsAskedForAgainAndNothingIsStoredTwice() throws {
        let engine = try engine()
        kabba.hold = { _ in true }
        let r = try report(engine)
        waitUntil { self.kabba.recorded.count == 1 }
        // Kabba stored it, but the answer never came back.
        let body = try XCTUnwrap(kabba.recorded.first)
        kabba.hold = nil
        kabba.perform(body) { _ in }
        kabba.finish(with: .failure(APIError.transport(.timeout, description: "no answer")))
        waitUntil { self.state(r, in: engine) == .synced }
        XCTAssertEqual(kabba.storedIds, [r.id])
        XCTAssertEqual(Set(kabba.recorded.compactMap { $0.headers["X-Operation-Id"] }), [r.id])
    }

    func testTheSameIdWithOtherDetailsIsLeftToAPerson() throws {
        refuse("/observations", 409, "DUPLICATE_CONFLICT")
        let engine = try engine()
        let r = try report(engine)
        waitUntil { self.state(r, in: engine) == .needsAttention }
        XCTAssertTrue(try attention(r, engine).hasPrefix("Kabba already has a different report with this ID."))
        settle()
        XCTAssertEqual(kabba.recorded.count, 1, "never sent again by itself")
    }

    // MARK: Kabba says the report is missing

    func testAMissingReportDelaysOnlyItsOwnFile() throws {
        refuse("/media", 409, "REPORT_NOT_RECEIVED", retryable: true)
        let engine = try engine(backoff: [60])
        let photo = try media(engine, .report(clientReportId: "a-report-this-phone-no-longer-has"))
        waitUntil { engine.operation(id: photo.id)?.attempts.attemptCount == 1 }
        let r = try report(engine)
        waitUntil { self.state(r, in: engine) == .synced }
        XCTAssertEqual(state(photo, in: engine), .pending)
        XCTAssertEqual(try item(photo, engine).status, .waiting)
    }

    func testAMissingReportIsLeftToAPersonInTheEnd() throws {
        let handler = try XCTUnwrap(damageHandlers.first { $0.operationType == DamageOperation.mediaType })
        var op = SyncOperation(type: DamageOperation.mediaType, capturedAt: Date(), queuedAt: Date(), payload: .object([:]))
        let answer = SyncHTTPResponse(statusCode: 409, headers: [:], body: Fixtures.json(["success": false, "message": "x", "error": ["code": "REPORT_NOT_RECEIVED", "message": "x", "retryable": true]]))
        func disposition() -> RetryDisposition? {
            guard case .failed(let error) = handler.interpret(answer, for: op, now: Date()) else { return nil }
            return error.disposition
        }
        op.attempts.attemptCount = DamageSyncHandler.attemptsBeforeAPersonDecides
        XCTAssertEqual(disposition(), .retry, "the attempts before this answer were about the connection")
        op.attempts.lastErrorCode = "REPORT_NOT_RECEIVED"
        XCTAssertEqual(disposition(), .needsAttention)
        op.attempts.attemptCount = 3
        XCTAssertEqual(disposition(), .retry)
    }

    // MARK: Module off, older server

    func testWorkRefusedWhileTheModuleIsOffIsKeptAndSentWhenItIsOnAgain() throws {
        kabba.override = { _ in Fixtures.failure(404, code: "DAMAGE_MANAGEMENT_OFF", retryable: false, message: "Damage Management is off.") }
        let engine = try engine()
        let r = try report(engine)
        let photo = try media(engine, .report(clientReportId: r.id))
        waitUntil { self.state(r, in: engine) == .needsAttention }
        XCTAssertTrue(try attention(r, engine).hasPrefix("Damage Management is switched off."))
        XCTAssertEqual(try attention(photo, engine), "Its report was not sent: Damage Management is switched off.")
        XCTAssertTrue(fileExists(photo, in: engine))
        kabba.override = nil
        engine.retryNow(operationId: r.id)
        waitUntil { self.state(photo, in: engine) == .synced }
    }

    func testAnOlderKabbaWithoutDamageManagementLosesNothing() throws {
        kabba.override = { _ in Fixtures.failure(404, code: "NOT_FOUND", retryable: false, message: "The requested resource was not found.") }
        let engine = try engine()
        let r = try report(engine)
        let photo = try media(engine, .finding(id: 41, observationId: nil))
        waitUntil { self.state(r, in: engine) == .needsAttention && self.state(photo, in: engine) == .needsAttention }
        XCTAssertTrue(try attention(r, engine).contains("Tell the office about the damage"))
        XCTAssertTrue(fileExists(photo, in: engine))
    }

    // MARK: Signing in

    func testSignedOutWorkIsKeptAndSentAfterSigningIn() throws {
        kabba.override = { _ in Fixtures.failure(401, code: "UNAUTHENTICATED", retryable: false) }
        let engine = try engine(backoff: [60])
        let r = try report(engine)
        let photo = try media(engine, .report(clientReportId: r.id))
        waitUntil { engine.pause == .authentication }
        XCTAssertEqual(state(r, in: engine), .pending)
        XCTAssertEqual(try item(r, engine).status, .failed("Sign in to send this. It is saved on this phone."))
        kabba.override = nil
        engine.authenticationRestored()
        waitUntil { self.state(photo, in: engine) == .synced }
    }

    func testWorkSentByAnotherEmployeeStillNamesWhoRecordedIt() throws {
        hasSession = false
        let engine = try engine()
        let r = try report(engine)
        waitUntil { engine.pause == .authentication }
        hasSession = true
        signedInUser = "22"
        engine.authenticationRestored()
        waitUntil { self.state(r, in: engine) == .synced }
        let sent = try XCTUnwrap(kabba.recorded.last)
        XCTAssertEqual(sent.jsonBody?["captured_by"]?.stringValue, "11")
        XCTAssertEqual(sent.jsonBody?["client_report_id"]?.stringValue, r.id)
        XCTAssertEqual(sent.headers["X-Operation-Id"], r.id + "-by-22", "Kabba refuses an operation id another account used")
        XCTAssertNotNil(sent.headers["X-Operation-Id"]?.range(of: "^[A-Za-z0-9-]{16,64}$", options: .regularExpression))
    }

    func testWorkForAnotherCompanyIsNeverSentThere() throws {
        signedInCompany = "company-b"
        let engine = try engine()
        let r = try report(engine)
        let photo = try media(engine, .finding(id: 41, observationId: nil))
        waitUntil { self.state(r, in: engine) == .needsAttention && self.state(photo, in: engine) == .needsAttention }
        XCTAssertTrue(kabba.recorded.isEmpty)
        XCTAssertEqual(SyncRejectionCatalog.explain(try XCTUnwrap(engine.operation(id: r.id))).headline, "Recorded for another company")
        XCTAssertTrue(items(engine).isEmpty, "the other company's screens do not show it")
        XCTAssertTrue(fileExists(photo, in: engine))

        signedInCompany = company
        engine.retryNow(operationId: r.id)
        waitUntil { self.state(r, in: engine) == .synced }
    }

    func testARecordWithoutACompanyIsNotSentAnywhere() throws {
        let engine = try engine()
        let op = try engine.enqueue(type: DamageOperation.reportType, payload: .object(["note": .string("x")]),
                                    identity: SyncBusinessIdentity(equipmentUniqueId: unit), capturedAt: Date())
        waitUntil { self.state(op, in: engine) == .needsAttention }
        XCTAssertTrue(kabba.recorded.isEmpty)
    }

    // MARK: Large videos

    func testALargeVideoHoldsUpNothingElse() throws {
        kabba.hold = { $0.attachments.first?.mimeType == "video/mp4" }
        let engine = try engine()
        let first = try report(engine)
        let video = try media(engine, .report(clientReportId: first.id), video: true)
        waitUntil { self.state(video, in: engine) == .syncing }
        let second = try report(engine, "Cracked mirror")
        let photo = try media(engine, .report(clientReportId: second.id))
        let nextVideo = try media(engine, .report(clientReportId: second.id), video: true)
        waitUntil { self.state(second, in: engine) == .synced && self.state(photo, in: engine) == .synced }
        XCTAssertEqual(state(video, in: engine), .syncing)
        XCTAssertEqual(state(nextVideo, in: engine), .pending, "one video at a time")
        kabba.hold = nil
        kabba.finish()
        waitUntil { self.state(video, in: engine) == .synced && self.state(nextVideo, in: engine) == .synced }
    }

    // MARK: Another build of the app

    func testAnOlderBuildKeepsDamageRecordsItDoesNotKnow() throws {
        kabba.online = false
        let new = try engine(backoff: [60])
        let r = try report(new)
        let photo = try media(new, .report(clientReportId: r.id), thumbnail: true)
        waitUntil { new.operation(id: r.id)?.attempts.attemptCount == 1 }

        kabba.online = true
        let sentBefore = kabba.recorded.count
        let old = try engine(handlers: [TestOperationHandler()])
        old.kick(reason: "launch", ignoreBackoff: true)
        waitUntil { self.state(r, in: old) == .needsAttention }
        settle()
        XCTAssertEqual(kabba.recorded.count, sentBefore)
        XCTAssertTrue(fileExists(photo, in: old))

        let updated = try engine()
        XCTAssertEqual(updated.operation(id: photo.id)?.dependsOn, [r.id], "the older build kept what belongs together")
        XCTAssertEqual(updated.operation(id: photo.id)?.tenantKey, company)
        XCTAssertTrue(try attention(r, updated).contains("Try Again"))
        updated.retryNow(operationId: r.id)
        updated.retryNow(operationId: photo.id)
        waitUntil { self.state(photo, in: updated) == .synced }
        XCTAssertEqual(kabba.recorded.dropFirst(sentBefore).map(\.operationId), [r.id, photo.id])
    }

    func testOtherRecordsAreStoredAndOrderedAsBefore() throws {
        let op = SyncOperation(type: TestOperationHandler.type, capturedAt: Date(), queuedAt: Date(),
                               identity: SyncBusinessIdentity(orderProductUniqueId: "ORD-SCH-1"), payload: Fixtures.payload)
        XCTAssertEqual(op.orderingKey, "ORD-SCH-1")
        XCTAssertNil(op.local)
        XCTAssertEqual(op.payloadToSend, op.payload)
        XCTAssertFalse(TestOperationHandler().transfersBesideQueue(op))
        XCTAssertEqual(SyncRecordReview.of(op).waitingFor, nil)
    }

    // MARK: Words

    func testNoExplanationSendsAnybodyToAnOrder() {
        let codes: [(String?, Int?)] = [("DAMAGE_MANAGEMENT_OFF", 404), ("FINDING_CLOSED", 409), ("DUPLICATE_CONFLICT", 409), ("OPERATION_ID_CONFLICT", 409),
                                        ("FILE_REFUSED", 422), ("WRONG_UNIT", 409), ("REPORT_NOT_RECEIVED", 409), ("PART_NOT_RECEIVED", 409),
                                        ("UNAUTHENTICATED", 401), ("FORBIDDEN", 403), ("HTTP_413", 413), ("NOT_FOUND", 404), ("VALIDATION_FAILED", 422),
                                        ("STALE_RECORD", 409), (SyncEngine.dependencyRemoved, nil), (DamageOperationGuard.otherCompany, nil),
                                        ("SOMETHING_NEW", 409), (nil, nil)]
        for type in DamageOperation.types {
            for (code, status) in codes {
                var op = SyncOperation(type: type, capturedAt: Date(), queuedAt: Date(), payload: .object([:]))
                op.state = .needsAttention
                op.attempts.lastErrorCode = code
                op.attempts.lastStatusCode = status
                let review = SyncRecordReview.of(op)
                let why = SyncRejectionCatalog.explain(op)
                for text in [why.headline, why.detail, why.advice, SyncRecordReview.knowledgeSentence(.uncertain, for: op), SyncRecordReview.consequence(of: op)] {
                    XCTAssertFalse(text.isEmpty, "\(type) \(code ?? "-")")
                    XCTAssertNil(text.range(of: #"\border\b"#, options: [.regularExpression, .caseInsensitive]), "\(type) \(code ?? "-"): \(text)")
                    XCTAssertNil(text.range(of: #"[A-Z]{3,}_[A-Z]+"#, options: .regularExpression), "a code on screen: \(text)")
                }
                XCTAssertFalse(review.title.isEmpty)
            }
        }
    }

    func testAFileThatIsTooLargeSaysSo() {
        let why = DamageRejectionCatalog.explain(type: DamageOperation.mediaType, code: "HTTP_413", statusCode: 413, serverMessage: "<html>413</html>")
        XCTAssertEqual(why.headline, "The file is too large")
        XCTAssertFalse(why.retryMayHelp)
    }

    func testOnMyWayRefusedForDamageNamesTheMachineHold() {
        let why = SyncRejectionCatalog.explain(code: "DAMAGE_HOLD", statusCode: 409, serverMessage: nil)
        XCTAssertEqual(why.headline, "This machine is on hold for damage")
        XCTAssertTrue(why.advice.contains("Call the office"))
    }
}
