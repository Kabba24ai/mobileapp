import Foundation
import XCTest
#if canImport(KabbaSyncCore)
@testable import KabbaSyncCore
#endif

/// The delivery video that had to be recorded twice (2026-12-19). Film → pick the machine that is
/// really going → complete the checklist → the app asked for another video. The first one is safe
/// and shows the right machine; it belongs to the cycle of the machine Kabba had before. The app
/// now asks about it once, and "Yes" counts at once, offline too.
final class EarlierDeliveryVideoTests: XCTestCase {

    private let product = "ORD-SCH-5976"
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

    // MARK: - Builders

    private struct ConfirmHandler: SyncOperationHandler {
        var operationType: String { EffectiveFieldState.deliveryVideoConfirmType }
        func makeRequest(for operation: SyncOperation) throws -> SyncHTTPRequest { try EarlierDeliveryVideoOperation.request(for: operation) }
    }

    private struct UploadHandler: SyncOperationHandler {
        var kind = MediaKind.delivery
        var operationType: String { kind.operationType }
        func makeRequest(for operation: SyncOperation) throws -> SyncHTTPRequest { try MediaRequestFactory.uploadRequest(for: operation) }
    }

    /// The same folder again = the app opened again.
    private func engine() throws -> SyncEngine {
        SyncEngine(store: try FileSyncOperationStore(rootDirectory: dir), httpClient: client, handlers: [UploadHandler(), ConfirmHandler()],
                   policy: SyncRetryPolicy(backoffSchedule: [60]))
    }

    private func setting(_ root: JSONValue, _ path: [String], _ value: JSONValue?) -> JSONValue {
        guard let key = path.first, case .object(var object) = root else { return root }
        object[key] = path.count == 1 ? value : setting(object[key] ?? .object([:]), Array(path.dropFirst()), value)
        return .object(object)
    }

    /// The checklist context Laravel answers (the shared fixture), for a cycle and its machine.
    /// `earlier` nil = a Kabba from before this change: the key is absent.
    private func context(cycle: String = "CX-B", unit: String = "EQP-B", name: String = "Skid Steer 15", code: String = "SS-15",
                         earlier: [[String: String]]? = [], videoPresent: Bool = false, leg: String = "delivery",
                         writtenAt: Date = Date()) throws -> ChecklistContext {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/delivery_checklist_context.json")
        var json = try XCTUnwrap(JSONValue.parse(try Data(contentsOf: url))?["data"])
        json = setting(json, ["identity", "checklist_execution_id"], .string(cycle))
        json = setting(json, ["identity", "order_product_unique_id"], .string(product))
        json = setting(json, ["identity", "order_unique_id"], .string("ORD-5976"))
        json = setting(json, ["identity", "leg"], .string(leg))
        json = setting(json, ["equipment", "equipment_unique_id"], unit.isEmpty ? .null : .string(unit))
        json = setting(json, ["equipment", "equipment_name"], .string(name))
        json = setting(json, ["equipment", "equipment_code"], .string(code))
        json = setting(json, ["server_state", "delivery_video_present"], .bool(videoPresent))
        json = setting(json, ["server_state", "earlier_delivery_videos"],
                       earlier.map { .array($0.map { .object($0.mapValues { JSONValue.string($0) }) }) })
        json = setting(json, ["server_time"], .string(KabbaISO8601.string(from: writtenAt)))
        return try ChecklistContext.decode(envelopeData: try json.serialized())
    }

    /// A delivery video recorded while machine A was on the line.
    @discardableResult
    private func film(_ engine: SyncEngine, id: String = "cm-first", mime: String = "video/quicktime", cycle: String? = "CX-A",
                      line: String? = nil, at: Date = Date().addingTimeInterval(-60)) throws -> SyncOperation {
        let file = dir.appendingPathComponent(UUID().uuidString + ".mov")
        try Data(repeating: 7, count: 2_000).write(to: file)
        let stored = try SyncAssetWriter.importFile(at: file, in: engine.store.assetsDirectory, scope: line ?? product, fieldName: "media", mimeType: mime)
        let asset = SyncAsset(clientMediaId: id, relativePath: stored.relativePath, mimeType: mime, fieldName: "media")
        return try MediaOperationBuilder.enqueue(MediaCapture(kind: .delivery, orderUniqueId: "ORD-5976", orderProductUniqueId: line ?? product,
                                                              checklistExecutionId: cycle, equipmentUniqueId: "EQP-A", capturedAt: at, asset: asset), into: engine)
    }

    private func uploaded(_ cycle: String?, receivedAt: Date = Date()) -> SyncHTTPResult {
        Fixtures.ok(["success": true, "request_id": "r", "data": ["checklist_execution_id": cycle as Any? ?? NSNull(), "checklist_execution_resolved": true,
                                                                   "server_received_at": KabbaISO8601.string(from: receivedAt)]])
    }

    private func met(_ engine: SyncEngine, _ context: ChecklistContext) -> Bool {
        MediaRequirementPolicy.deliveryVideoSatisfied(serverHasVideoForCycle: context.serverState.deliveryVideoPresent == true,
                                                      operations: engine.snapshot(), orderProductUniqueId: product,
                                                      activeExecutionId: context.executionId,
                                                      activeEquipmentUniqueId: context.equipment.equipmentUniqueId, orderHasVideo: false)
    }

    private func routeAfterSubmit(_ engine: SyncEngine, _ context: ChecklistContext) -> CustomerSiteRoute {
        CustomerSiteRouter.afterStep(.checklistCompleted, stage: .arrived, isDeliveryLeg: true, videoRequirementMet: met(engine, context), checklistComplete: true)
    }

    private func offered(_ engine: SyncEngine, _ context: ChecklistContext) -> EarlierDeliveryVideo? {
        EarlierDeliveryVideos.offered(context: context, operations: engine.snapshot())
    }

    private func tile(_ engine: SyncEngine, _ context: ChecklistContext) -> RequirementStatus? {
        LegCompletionEvaluator.evaluate(leg: .delivery, inputs: LegCompletionInputs(
            orderUniqueId: "ORD-5976", orderProductUniqueId: product, orderProductUniqueIds: [product],
            activeDeliveryExecutionId: context.executionId, activeDeliveryEquipmentUniqueId: context.equipment.equipmentUniqueId ?? ""),
            operations: engine.snapshot()).status(.deliveryMedia)
    }

    private func state(_ engine: SyncEngine, _ op: SyncOperation) -> SyncState? { engine.operation(id: op.id)?.state }

    // MARK: - The reported workflow

    func testTheVideoRecordedBeforeTheMachineWasPickedIsNotAskedForAgain() throws {
        client.enqueue(uploaded("CX-A"))
        let phone = try engine()
        let video = try film(phone)
        waitUntil("uploaded") { self.state(phone, video) == .synced }
        // The employee picks another machine; its checklist loads, and Kabba knows the video.
        let context = try context(earlier: [["client_media_id": "cm-first", "order_media_unique_id": "ORD-MED-1", "captured_at": KabbaISO8601.string(from: video.capturedAt),
                                             "equipment_unique_id": "EQP-A", "equipment_name": "Skid Steer 12"]])
        XCTAssertEqual(routeAfterSubmit(phone, context), .video, "without an answer a video is required, as before")

        let offer = try XCTUnwrap(offered(phone, context))
        XCTAssertEqual(offer.clientMediaId, "cm-first")
        let yes = try EarlierDeliveryVideoOperation.enqueue(offer, context: context, into: phone)          // no connection at this moment

        XCTAssertEqual(routeAfterSubmit(phone, context), .mainOrder, "the checklist is done and nothing more is asked")
        XCTAssertEqual(tile(phone, context), .satisfied, "Main Order's tile and the Complete gate agree")
        XCTAssertNil(offered(phone, context), "one answer; asking again would queue it twice")

        // The app is closed and opened again, still offline; then Kabba answers.
        let reopened = try engine()
        XCTAssertEqual(routeAfterSubmit(reopened, context), .mainOrder)
        client.defaultResult = uploaded("CX-B")
        reopened.kick(reason: "connected", ignoreBackoff: true)
        waitUntil("confirmed") { self.state(reopened, yes) == .synced }
        XCTAssertEqual(routeAfterSubmit(reopened, context), .mainOrder)
        XCTAssertEqual(client.recorded.filter { $0.path == MediaRequestFactory.path }.count, 1, "the file went up once")
        let sent = try XCTUnwrap(client.recorded.last)
        XCTAssertEqual(sent.path, "orders/media/confirm-unit")
        XCTAssertEqual(sent.headers["X-Operation-Id"], yes.id)
        XCTAssertEqual(sent.jsonBody?["equipment_unique_id"]?.stringValue, "EQP-B")
        XCTAssertEqual(sent.jsonBody?["client_media_id"]?.stringValue, "cm-first")
        XCTAssertNotNil(sent.jsonBody?["captured_at"]?.stringValue)
    }

    /// Offline, or Kabba has not answered yet: its context cannot list the video, the phone knows it.
    func testAVideoStillOnThePhoneIsOfferedAndKabbaGetsTheFileBeforeTheAnswer() throws {
        let phone = try engine()
        let video = try film(phone)
        let context = try context()
        let offer = try XCTUnwrap(offered(phone, context))
        XCTAssertNil(offer.orderMediaUniqueId)
        let yes = try EarlierDeliveryVideoOperation.enqueue(offer, context: context, into: phone)
        XCTAssertEqual(routeAfterSubmit(phone, context), .mainOrder)

        let before = client.requestCount
        client.enqueue(uploaded("CX-A"), uploaded("CX-B"))
        phone.kick(reason: "connected", ignoreBackoff: true)
        waitUntil("both reached Kabba") { self.state(phone, video) == .synced && self.state(phone, yes) == .synced }
        XCTAssertEqual(client.recorded.dropFirst(before).map(\.operationId), [video.id, yes.id])
        XCTAssertTrue(met(phone, context))
    }

    /// The app was closed during the upload and the system goes on with it: the answer waits for
    /// the file. Sent earlier, Kabba would refuse it for good.
    func testTheAnswerWaitsForAnUploadThatOutlivedTheApp() throws {
        let first = try engine()
        let video = try film(first)
        let yes = try EarlierDeliveryVideoOperation.enqueue(try XCTUnwrap(offered(first, try context())), context: try context(), into: first)
        waitUntil { first.operation(id: video.id)?.attempts.attemptCount == 1 }

        let reopened = try engine()
        reopened.holdForExternalTransfer(operationId: video.id)
        waitUntil { self.state(reopened, video) == .syncing }
        let before = client.requestCount
        client.defaultResult = uploaded("CX-B")
        reopened.kick(reason: "app active", ignoreBackoff: true)
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        XCTAssertEqual(client.requestCount, before, "nothing is sent about a file Kabba does not have yet")
        XCTAssertEqual(routeAfterSubmit(reopened, try context()), .mainOrder, "and nothing is asked meanwhile")

        guard case .response(let done) = uploaded("CX-A") else { return XCTFail("fixture") }
        reopened.completeExternalTransfer(operationId: video.id, result: .response(done))
        waitUntil("the answer follows") { self.state(reopened, yes) == .synced }
    }

    func testAVideoKabbaFiledUnderNoMachineIsOfferedToo() throws {
        client.enqueue(uploaded(nil))
        let phone = try engine()
        let video = try film(phone, cycle: nil)
        waitUntil { self.state(phone, video) == .synced }
        let context = try context()                                  // written while the upload was on its way
        XCTAssertFalse(met(phone, context))
        XCTAssertEqual(offered(phone, context)?.clientMediaId, "cm-first")
    }

    /// Another phone, or this one after its records were cleared: Kabba's list is enough.
    func testAColleaguesPhoneCanAnswerForAVideoItNeverHeld() throws {
        let phone = try engine()
        let context = try context(earlier: [["order_media_unique_id": "ORD-MED-9", "captured_at": "2026-12-18T16:37:58-06:00"]])
        let offer = try XCTUnwrap(offered(phone, context))
        let yes = try EarlierDeliveryVideoOperation.enqueue(offer, context: context, into: phone)
        XCTAssertTrue(met(phone, context))
        XCTAssertEqual(yes.payload["order_media_unique_id"]?.stringValue, "ORD-MED-9")
        XCTAssertNil(yes.payload["client_media_id"])
    }

    // MARK: - One machine's video never stands for another

    func testAnAnswerCountsForOneMachineOnly() throws {
        let phone = try engine()
        try film(phone)
        let b = try context()
        try EarlierDeliveryVideoOperation.enqueue(try XCTUnwrap(offered(phone, b)), context: b, into: phone)
        let c = try context(cycle: "CX-C", unit: "EQP-C", name: "Skid Steer 20")
        XCTAssertTrue(met(phone, b))
        XCTAssertFalse(met(phone, c), "a third machine was picked: the answer was about the second")
        XCTAssertEqual(routeAfterSubmit(phone, c), .video)
        XCTAssertNotNil(offered(phone, c), "asked about the third machine")
    }

    func testARefusedAnswerCountsForNothingAndIsNotAskedAgain() throws {
        let phone = try engine()
        try film(phone)
        waitUntil { phone.summary().pending == 1 && self.client.requestCount == 1 }
        client.enqueue(uploaded("CX-A"), Fixtures.failure(409, code: "EQUIPMENT_ASSIGNMENT_CONFLICT", retryable: false, message: "The machine changed again."))
        let context = try context()
        let yes = try EarlierDeliveryVideoOperation.enqueue(try XCTUnwrap(offered(phone, context)), context: context, into: phone)
        phone.kick(reason: "connected", ignoreBackoff: true)
        waitUntil("refused") { self.state(phone, yes) == .needsAttention }

        XCTAssertFalse(met(phone, context))
        XCTAssertEqual(tile(phone, context), .incomplete)
        XCTAssertNil(offered(phone, context), "a new video is needed now")
        let review = SyncRecordReview.of(try XCTUnwrap(phone.operation(id: yes.id)))
        XCTAssertEqual(review.explanation?.headline, "The earlier video could not be used")
        XCTAssertTrue(review.removalConsequence.contains("ask for a delivery video again"))

        try film(phone, id: "cm-second", cycle: "CX-B", at: Date())
        XCTAssertTrue(met(phone, context), "recording it settles the delivery")
    }

    /// Kabba looked at its stored copy and it is not all there (2026-12-20).
    func testAVideoKabbaDoesNotHaveCompleteIsRecordedAgain() throws {
        let phone = try engine()
        try film(phone)
        waitUntil { phone.summary().pending == 1 && self.client.requestCount == 1 }
        client.enqueue(uploaded("CX-A"), Fixtures.failure(422, code: "MEDIA_INCOMPLETE", retryable: false, message: "Kabba does not have all of this video."))
        let context = try context()
        let yes = try EarlierDeliveryVideoOperation.enqueue(try XCTUnwrap(offered(phone, context)), context: context, into: phone)
        phone.kick(reason: "connected", ignoreBackoff: true)
        waitUntil("refused") { self.state(phone, yes) == .needsAttention }

        XCTAssertFalse(met(phone, context))
        XCTAssertNil(offered(phone, context))
        let review = SyncRecordReview.of(try XCTUnwrap(phone.operation(id: yes.id)))
        XCTAssertEqual(review.explanation?.headline, "The earlier video could not be used")
        XCTAssertTrue(review.explanation?.advice.contains("Record a delivery video") == true)
    }

    // MARK: - Media that is genuinely missing

    func testNothingIsOfferedWhenTheVideoIsReallyMissing() throws {
        let context = try context()
        XCTAssertNil(offered(try engine(), context), "nothing was recorded")

        let phone = try engine()
        try film(phone, id: "cm-photo", mime: "image/jpeg")
        try film(phone, id: "cm-sibling", line: "ORD-SCH-OTHER")
        XCTAssertNil(offered(phone, context), "a photo, or another item's video")
        XCTAssertEqual(routeAfterSubmit(phone, context), .video)
    }

    func testAFailedUploadIsNeverOffered() throws {
        client.enqueue(Fixtures.failure(413, code: "MEDIA_TOO_LARGE", retryable: false))
        let phone = try engine()
        let video = try film(phone)
        waitUntil { self.state(phone, video) == .needsAttention }
        XCTAssertNil(offered(phone, try context()))
        XCTAssertEqual(routeAfterSubmit(phone, try context()), .video)
    }

    func testAfterStartOverOrAFinishedDeliveryANewVideoIsRequired() throws {
        for (type, cycle) in [(EffectiveFieldState.deliveryRestartType, "CX-A"), (EffectiveFieldState.deliveryCompleteType, "CX-A")] {
            let phone = try engine()
            let video = try film(phone, id: "cm-\(type)")
            var later = SyncOperation(type: type, capturedAt: Date(), queuedAt: video.queuedAt.addingTimeInterval(1),
                                      identity: SyncBusinessIdentity(orderProductUniqueId: product, checklistExecutionId: cycle), payload: .object([:]))
            later.state = .synced
            XCTAssertNil(EarlierDeliveryVideos.offered(context: try context(), operations: [video, later]), type)
            XCTAssertNotNil(EarlierDeliveryVideos.offered(context: try context(), operations: [video]), "control")
        }
        // This delivery's own completion is no earlier one: the question comes after Submit.
        let phone = try engine()
        let video = try film(phone, id: "cm-own")
        let own = SyncOperation(type: EffectiveFieldState.deliveryCompleteType, capturedAt: Date(), queuedAt: video.queuedAt.addingTimeInterval(1),
                                identity: SyncBusinessIdentity(orderProductUniqueId: product, checklistExecutionId: "CX-B"), payload: .object([:]))
        XCTAssertNotNil(EarlierDeliveryVideos.offered(context: try context(), operations: [video, own]))
    }

    func testKabbasOwnListIsTheWordOnAFileItAlreadyHad() throws {
        client.enqueue(uploaded("CX-A", receivedAt: Date().addingTimeInterval(-3600)))
        let phone = try engine()
        let video = try film(phone)
        waitUntil { self.state(phone, video) == .synced }
        XCTAssertNil(offered(phone, try context(earlier: [])), "Kabba had it an hour ago and does not list it: started over on another phone")
    }

    func testOnlyAskedWhenThereIsSomethingToAskAndKabbaKnowsTheQuestion() throws {
        let phone = try engine()
        try film(phone)
        XCTAssertNotNil(offered(phone, try context()), "control")
        XCTAssertNil(offered(phone, try context(earlier: nil)), "a Kabba from before this change: everything stays as it was")
        XCTAssertNil(offered(phone, try context(videoPresent: true)), "the requirement is met")
        XCTAssertNil(offered(phone, try context(unit: "")), "no machine to ask about")
        XCTAssertNil(offered(phone, try context(leg: "return")), "the return has its own rule")
        XCTAssertNil(EarlierDeliveryVideos.offered(context: nil, operations: phone.snapshot()))
    }

    // MARK: - The same machine, and the return: recorded once, asked for once

    /// Records, loses Kabba's answer, closes the app, and is answered late: at no point is another
    /// file asked for, and the same record is sent again (Kabba answers a repeat with the first result).
    private func assertOneFileIsEnough(_ kind: MediaKind, mime: String, cycle: String?, line: UInt = #line,
                                       route: (SyncEngine) throws -> CustomerSiteRoute) throws {
        dir = Fixtures.tempDirectory(); client = FakeSyncHTTPClient()
        let handlers: [SyncOperationHandler] = [UploadHandler(kind: kind)]
        func open() throws -> SyncEngine {
            SyncEngine(store: try FileSyncOperationStore(rootDirectory: dir), httpClient: client, handlers: handlers, policy: SyncRetryPolicy(backoffSchedule: [60]))
        }
        let phone = try open()
        XCTAssertEqual(try route(phone), .video, "nothing recorded yet: it is required", line: line)

        let file = dir.appendingPathComponent(UUID().uuidString)
        try Data(repeating: 7, count: 2_000).write(to: file)
        let stored = try SyncAssetWriter.importFile(at: file, in: phone.store.assetsDirectory, scope: product, fieldName: "media", mimeType: mime)
        client.enqueue(.failure(APIError.transport(.timeout, description: "the file arrived, the answer did not")))
        let op = try MediaOperationBuilder.enqueue(MediaCapture(kind: kind, orderUniqueId: "ORD-5976", orderProductUniqueId: product, checklistExecutionId: cycle,
                                                                equipmentUniqueId: "EQP-B", capturedAt: Date(),
                                                                asset: SyncAsset(clientMediaId: "cm-one", relativePath: stored.relativePath, mimeType: mime, fieldName: "media")), into: phone)
        waitUntil { phone.operation(id: op.id)?.attempts.attemptCount == 1 && phone.operation(id: op.id)?.state == .pending }
        XCTAssertEqual(try route(phone), .mainOrder, "the answer is missing, not the file", line: line)

        let reopened = try open()
        XCTAssertEqual(try route(reopened), .mainOrder, "after the app was closed", line: line)
        client.latency = 0.2
        client.defaultResult = uploaded(cycle)
        reopened.kick(reason: "connected", ignoreBackoff: true)
        waitUntil { reopened.operation(id: op.id)?.state == .syncing }
        XCTAssertEqual(try route(reopened), .mainOrder, "while Kabba is slow", line: line)
        waitUntil { reopened.operation(id: op.id)?.state == .synced }
        XCTAssertEqual(try route(reopened), .mainOrder, "and after it answered", line: line)
        XCTAssertEqual(Set(client.recorded.map(\.operationId)), [op.id], "one record, sent again as itself", line: line)
    }

    private func returnRoute(_ engine: SyncEngine, cycle: String) -> CustomerSiteRoute {
        let inputs = LegCompletionInputs(orderUniqueId: "ORD-5976", orderProductUniqueId: product, orderProductUniqueIds: [product], activeReturnExecutionId: cycle)
        let met = LegCompletionEvaluator.evaluate(leg: .return, inputs: inputs, operations: engine.snapshot()).status(.returnMedia)?.isSatisfied == true
        return CustomerSiteRouter.afterStep(.checklistCompleted, stage: .arrived, isDeliveryLeg: false, videoRequirementMet: met, checklistComplete: true)
    }

    func testADeliveryVideoOfTheRightMachineIsAskedForOnce() throws {
        let context = try context()
        try assertOneFileIsEnough(.delivery, mime: "video/quicktime", cycle: "CX-B") { self.routeAfterSubmit($0, context) }
    }

    func testAReturnVideoOrPhotoIsAskedForOnce() throws {
        for mime in ["video/quicktime", "image/jpeg"] {
            for cycle in ["RX-1", nil] {      // recorded on the checklist, or from Main Order before it was opened
                try assertOneFileIsEnough(.pickup, mime: mime, cycle: cycle) { self.returnRoute($0, cycle: "RX-1") }
            }
        }
    }

    func testTheDeliverysVideoNeverStandsForTheReturn() throws {
        let phone = try engine()
        try film(phone, cycle: "RX-1")
        XCTAssertEqual(returnRoute(phone, cycle: "RX-1"), .video)
    }

    // MARK: - Words

    func testTheQuestionNamesTheTimeAndTheMachine() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        let now = try XCTUnwrap(KabbaISO8601.date(from: "2026-12-18T16:39:47-06:00"))
        func message(_ captured: String?) throws -> String {
            EarlierDeliveryVideos.question(about: EarlierDeliveryVideo(capturedAt: captured), context: try context(), now: now,
                                           calendar: calendar, locale: Locale(identifier: "en_US"))
                .message.replacingOccurrences(of: "\u{202F}", with: " ")
        }
        XCTAssertEqual(try message("2026-12-18T16:37:58-06:00"),
                       "A delivery video was recorded at 4:37 PM, before Skid Steer 15 · #SS-15 was chosen for this order. Does that video show Skid Steer 15 · #SS-15?")
        XCTAssertTrue(try message("2026-12-17T09:05:00-06:00").hasPrefix("A delivery video was recorded on Dec 17, 2026"))
        XCTAssertTrue(try message(nil).hasPrefix("A delivery video was recorded, before Skid Steer 15"))
    }

    /// Two machines of one kind share a name: only the ID says which of them is meant.
    func testTheQuestionTellsMachinesWithTheSameNameApart() throws {
        func ask(_ unit: String, _ name: String, _ code: String) throws -> String {
            EarlierDeliveryVideos.question(about: EarlierDeliveryVideo(), context: try context(unit: unit, name: name, code: code)).message
        }
        XCTAssertTrue(try ask("EQP-A", "Track Loader TL-100", "TL-0031").hasSuffix("Does that video show Track Loader TL-100 · #TL-0031?"))
        XCTAssertTrue(try ask("EQP-B", "Track Loader TL-100", "TL-0032").hasSuffix("Does that video show Track Loader TL-100 · #TL-0032?"))
        XCTAssertTrue(try ask("EQP-C", "", "TL-0033").hasSuffix("Does that video show #TL-0033?"))
        XCTAssertTrue(try ask("EQP-D", "", "").hasSuffix("Does that video show this machine?"))
    }

    /// The media screen said "Video received by Kabba" while it asked for another one.
    func testTheMediaScreenSaysWhyAVideoIsStillNeeded() throws {
        client.enqueue(uploaded("CX-A"))
        let phone = try engine()
        let video = try film(phone)
        waitUntil { self.state(phone, video) == .synced }
        func notice(_ ops: [SyncOperation], met: Bool?) -> String? {
            CapturedMediaNotice.notice(operations: ops, orderUniqueId: "ORD-5976", orderProductUniqueId: product, kind: .delivery,
                                       serverCopyHasVideo: false, serverCopyHasMedia: false, deliveryVideoMet: met)?.text
        }
        XCTAssertEqual(notice(phone.snapshot(), met: false), "The earlier video does not count for this machine · record this one")
        XCTAssertEqual(notice(phone.snapshot(), met: true), "Video received by Kabba")
        XCTAssertEqual(notice(phone.snapshot(), met: nil), "Video received by Kabba")
        let photo = try film(try engine(), id: "cm-p", mime: "image/jpeg")
        XCTAssertEqual(notice([photo], met: false), "Photo saved on this phone · uploads automatically · a delivery video is still needed")
        XCTAssertEqual(notice([photo], met: true), "Photo saved on this phone · uploads automatically")
    }

    func testTheSharedContextsCarryTheListAndOldOnesStillDecode() throws {
        XCTAssertEqual(try context().serverState.earlierDeliveryVideos, [])
        XCTAssertNil(try context(earlier: nil).serverState.earlierDeliveryVideos)
        // Stored on the phone and read back: the question survives a restart without a connection.
        let store = try ChecklistContextStore(rootDirectory: dir, tenantKey: { "t" })
        try store.save(try context(earlier: [["client_media_id": "cm-1", "captured_at": "2026-12-18T16:37:58-06:00"]]))
        XCTAssertEqual(store.load(orderProductUniqueId: product, leg: .delivery)?.serverState.earlierDeliveryVideos?.first?.clientMediaId, "cm-1")
    }
}
