//
//  DamageSyncHostedTests.swift
//  RentnKingHostedTests — offline damage reporting on the phone (2026-12-18)
//
//  KabbaDamageSync, the app's own network client, its uploader and its review screen, against a
//  small server on this device's loopback address. No other server is contacted. The uploader uses
//  an ordinary session here: an unsigned simulator build cannot use the background one.
//

import Network
import XCTest
@testable import RentnKing

final class DamageSyncHostedTests: XCTestCase {

    private let unit = "EQP-TEST-0001"
    private var server: DamageLoopback!
    private var root: URL!
    private var engine: SyncEngine!
    private var client: KabbaAPIClient!
    private var baseURL: URL!
    private var tenantKey: String? { DispatchOfflineTenant.key(baseURL: baseURL) }
    private var userId = "11"
    private var savedEnvironment: (() -> KabbaDamageSync.Environment?)!
    private var uploader: SyncBackgroundUploader!

    override func setUpWithError() throws {
        try super.setUpWithError()
        server = try DamageLoopback()
        baseURL = server.url
        root = FileManager.default.temporaryDirectory.appendingPathComponent("DamageSync-" + UUID().uuidString, isDirectory: true)
        savedEnvironment = KabbaDamageSync.environment
        uploader = SyncBackgroundUploader(testConfiguration: .ephemeral)
        uploader.configure(rootDirectory: root)
        uploader.progressChanged = { id, _ in KabbaDamageSync.transferProgressed(id) }
        engine = try makeEngine()
        KabbaDamageSync.environment = { [unowned self] in
            .init(engine: self.engine, tenantKey: self.tenantKey, userId: self.userId, progress: { self.uploader.progress(of: $0) })
        }
    }

    override func tearDown() {
        KabbaDamageSync.environment = savedEnvironment
        server.releaseAll()
        wait(5) { !self.engine.snapshot().contains { $0.state == .syncing } }
        server.stop()
        try? FileManager.default.removeItem(at: root)
        super.tearDown()
    }

    // MARK: Harness

    private func makeEngine() throws -> SyncEngine {
        let store = try FileSyncOperationStore(rootDirectory: root)
        let configuration = KabbaAPIClientConfiguration(
            baseURL: { [unowned self] in self.baseURL }, accessToken: { "test-token" }, language: { "en" },
            metadata: { MobileClientMetadata.current(installation: InstallationIdentity(directory: self.root)) }, timeout: 20)
        client = KabbaAPIClient(configuration: configuration)
        client.assetsDirectory = store.assetsDirectory
        client.uploader = uploader
        let engine = SyncEngine(store: store, httpClient: client,
                                handlers: DamageSyncHandler.all(hasSession: { true }, currentTenantKey: { [unowned self] in self.tenantKey },
                                                                senderId: { [unowned self] in self.userId },
                                                                assetsDirectory: { store.assetsDirectory }),
                                policy: SyncRetryPolicy(backoffSchedule: [0.2]))
        engine.eventHandler = { event in
            if case .operationChanged(let op) = event { KabbaDamageSync.operationChanged(op) }
        }
        return engine
    }

    private func draft(_ summary: String = "Hydraulic hose leaks") -> DamageReportDraft {
        DamageReportDraft(equipmentUniqueId: unit, equipmentId: 900, questionId: nil, questionLabel: nil, summary: summary, observedImpact: "stop_use",
                          findingId: nil, evidenceExceptionReason: nil, hourReading: nil, locationNote: nil, capturedByUserId: nil, capturedAt: Date())
    }

    private func file(_ name: String, bytes: Int) throws -> (URL, Data) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + name)
        let data = Data((0..<bytes).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try data.write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return (url, data)
    }

    @discardableResult
    private func addMedia(_ url: URL, video: Bool = false, thumbnail: Data? = nil, to parent: DamageMediaParent) throws -> String {
        try KabbaDamageSync.enqueueMedia(fileURL: url, isVideo: video, purpose: "damage", caption: "Hose", capturedAt: Date(), thumbnailJPEG: thumbnail,
                                         width: 40, height: 30, durationSeconds: video ? 12 : nil, parent: parent, equipmentUniqueId: unit, equipmentId: 900)
    }

    private func wait(_ timeout: TimeInterval = 15, until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
    }

    private func items() -> [DamageSyncItem] { KabbaDamageSync.items(forEquipmentUniqueId: unit) }
    private func status(_ id: String) -> DamageSyncItem.Status? { items().first { $0.id == id }?.status }
    private func needsAPerson(_ id: String) -> Bool { if case .needsAttention = status(id) { return true } else { return false } }

    // MARK: Tests

    func testAReportAndItsPhotoReachKabbaComplete() throws {
        let changed = expectation(forNotification: KabbaDamageSync.didChange, object: nil) { $0.userInfo?["equipmentUniqueId"] as? String == self.unit }
        changed.assertForOverFulfill = false
        let reportId = try KabbaDamageSync.enqueueReport(draft())
        let (photo, bytes) = try file("hose.jpg", bytes: 120_000)
        let small = Data(repeating: 9, count: 3_000)
        let mediaId = try addMedia(photo, thumbnail: small, to: .report(clientReportId: reportId))
        XCTAssertTrue(FileManager.default.fileExists(atPath: photo.path), "the caller's file is left alone")
        wait { self.status(mediaId) == .received }
        XCTAssertEqual(items().map(\.status), [.received, .received])
        wait(for: [changed], timeout: 5)

        XCTAssertEqual(server.requests.map(\.path), ["/api/admin/v1/damage-management/units/\(unit)/observations", "/api/admin/v1/damage-management/units/\(unit)/media"])
        let report = try XCTUnwrap(server.requests.first)
        XCTAssertEqual(report.headers["x-operation-id"], reportId)
        XCTAssertEqual(report.json["captured_by"] as? String, "11")
        XCTAssertNil(report.json["_phone"])
        let media = try XCTUnwrap(server.requests.last)
        XCTAssertEqual(media.field("client_report_id"), reportId)
        XCTAssertEqual(media.field("client_media_id"), mediaId)
        XCTAssertEqual(media.field("captured_by"), "11")
        XCTAssertNotNil(media.body.range(of: bytes), "every byte of the photo")
        XCTAssertNotNil(media.body.range(of: small), "and its preview")
        XCTAssertNil(media.body.range(of: Data("_phone".utf8)))
        XCTAssertNil(items().last?.fileURL, "the copy on this phone is gone once Kabba has it")
    }

    func testALongVideoDoesNotHoldUpTheNextReport() throws {
        let first = try KabbaDamageSync.enqueueReport(draft())
        server.holdMedia = true
        let (clip, _) = try file("walkaround.mp4", bytes: 3_000_000)
        let video = try addMedia(clip, video: true, to: .report(clientReportId: first))
        wait { if case .uploading = self.status(video) { return true } else { return false } }
        let second = try KabbaDamageSync.enqueueReport(draft("Cracked mirror"))
        wait { self.status(second) == .received }
        guard case .uploading(let fraction) = status(video) else { return XCTFail("\(String(describing: status(video)))") }
        XCTAssertEqual(fraction, 1, accuracy: 0.001, "all sent, not confirmed: still not received")
        server.releaseAll()
        wait { self.status(video) == .received }
        XCTAssertEqual(status(video), .received)
    }

    // MARK: The whole file, or nothing (2026-12-20)

    private func sample(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("KabbaSyncCore/Fixtures/videos/\(name)")
    }

    func testAVideoIsStoredOnlyWhenKabbaHasTheSameFile() throws {
        let video = try Data(contentsOf: sample("index-first.mp4"))
        server.describeMedia = { #","byte_size":\#(video.count),"sha256":"\#(MediaIntegrity.sha256(of: video))""# }
        let mediaId = try addMedia(sample("index-first.mp4"), video: true, to: .finding(id: 41, observationId: nil))
        wait { self.items().first?.isReceived == true }
        XCTAssertEqual(status(mediaId), .stored)
        let sent = try XCTUnwrap(server.requests.last)
        XCTAssertEqual(sent.field("byte_size"), "\(video.count)")
        XCTAssertEqual(sent.field("sha256"), MediaIntegrity.sha256(of: video))
        XCTAssertNotNil(sent.body.range(of: video))
    }

    func testAnAnswerAboutAnotherFileKeepsTheVideoOnThisPhone() throws {
        let video = try Data(contentsOf: sample("index-first.mp4"))
        server.describeMedia = { #","byte_size":\#(video.count - 1_000),"sha256":"\#(MediaIntegrity.sha256(of: video.dropLast(1_000)))""# }
        let mediaId = try addMedia(sample("index-first.mp4"), video: true, to: .finding(id: 41, observationId: nil))
        wait { self.needsAPerson(mediaId) }
        XCTAssertTrue(needsAPerson(mediaId))
        let kept = try XCTUnwrap(items().first?.fileURL)
        XCTAssertEqual(try Data(contentsOf: kept), video)
    }

    func testACutVideoIsNotSentAndSaysWhatToDo() throws {
        let mediaId = try addMedia(sample("cut-index-first.mp4"), video: true, to: .finding(id: 41, observationId: nil))
        wait { self.needsAPerson(mediaId) }
        XCTAssertTrue(needsAPerson(mediaId))
        XCTAssertTrue(server.requests.isEmpty, "nothing left this phone")
        let operationId = try XCTUnwrap(items().first?.operationId)
        let screen = SyncRecordReviewViewController(operationId: operationId, theme: .system, engine: { [unowned self] in self.engine })
        screen.loadViewIfNeeded()
        screen.beginAppearanceTransition(true, animated: false)
        screen.endAppearanceTransition()
        let words = Self.texts(in: screen.view).joined(separator: "\n")
        XCTAssertTrue(words.contains("This video is not complete"), words)
    }

    func testPartOfADownloadIsNeverKept() throws {
        let identity = DamageFeature.identity, cache = DamageCache.root
        defer { DamageFeature.identity = identity; DamageCache.root = cache }
        DamageFeature.identity = { ("test-only", 11) }
        DamageCache.root = root.appendingPathComponent("damage-cache", isDirectory: true)
        let loader = DamageFileLoader()
        loader.clientProvider = { [unowned self] in self.client }
        let whole = "all of the video", sum = MediaIntegrity.sha256(of: Data(whole.utf8))

        func open(_ id: String, answering body: String, size: Int?, sum: String?) throws -> Result<URL, APIError> {
            server.answer = (200, body)
            var json: [String: Any] = ["id": id, "kind": "video", "mime_type": "video/mp4", "url": server.url.appendingPathComponent("file/\(id)").absoluteString, "requires_sign_in": true]
            json["byte_size"] = size
            json["sha256"] = sum
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let media = try decoder.decode(DamageMedia.self, from: JSONSerialization.data(withJSONObject: json))
            var result: Result<URL, APIError>?
            loader.load(media) { result = $0 }
            wait { result != nil }
            let got = try XCTUnwrap(result)
            if case .failure = got { XCTAssertNil(DamageFileLoader.kept(media), "what did not arrive completely is asked for again") }
            return got
        }

        guard case .failure = try open("short", answering: "all of", size: whole.utf8.count, sum: nil) else { return XCTFail("a short file was kept") }
        guard case .failure = try open("other", answering: "all of the v1deo", size: whole.utf8.count, sum: sum) else { return XCTFail("a different file was kept") }
        XCTAssertEqual(try Data(contentsOf: open("whole", answering: whole, size: whole.utf8.count, sum: sum).get()), Data(whole.utf8))
        XCTAssertNoThrow(try open("older", answering: whole, size: nil, sum: nil).get(), "a Kabba that does not say the size")
    }

    func testNothingGoesToAnotherCompanyEvenWhenItChangesAtTheLastMoment() throws {
        // The operation was allowed for the company signed in; the address changes before it is sent.
        let answered = expectation(description: "answered")
        let request = SyncHTTPRequest(path: "damage-management/units/\(unit)/observations", jsonBody: .object(["note": .string("x")]),
                                      operationId: UUID().uuidString, tenantKey: "another-company")
        client.perform(request) { result in
            guard case .failure(let error) = result else { return XCTFail("sent") }
            XCTAssertEqual(error.code, DamageOperationGuard.otherCompany)
            XCTAssertEqual(error.disposition, .needsAttention)
            answered.fulfill()
        }
        wait(for: [answered], timeout: 5)
        XCTAssertTrue(server.requests.isEmpty)
    }

    func testWorkForOneCompanyWaitsThereAndIsSentAfterSigningInAgain() throws {
        let reportId = try KabbaDamageSync.enqueueReport(draft())
        wait { self.status(reportId) == .received }
        let home = baseURL!
        server.answer = (503, #"{"success":false}"#)
        let waiting = try KabbaDamageSync.enqueueReport(draft("Cracked mirror"))
        wait { self.server.requests.count >= 2 }
        server.answer = nil

        let other = try DamageLoopback()
        defer { other.stop() }
        baseURL = other.url
        engine.kick(reason: "test", ignoreBackoff: true)
        wait { self.engine.operation(id: waiting)?.state == .needsAttention }
        XCTAssertEqual(engine.operation(id: waiting)?.attempts.lastErrorCode, DamageOperationGuard.otherCompany)
        XCTAssertTrue(items().isEmpty)
        XCTAssertTrue(other.requests.isEmpty)

        baseURL = home
        KabbaDamageSync.sessionDidStart()
        wait { self.status(waiting) == .received }
        XCTAssertEqual(status(waiting), .received)
    }

    func testWorkRefusedWhileTheModuleWasOffIsSentOnceItIsOn() throws {
        server.answer = (404, #"{"success":false,"message":"Damage Management is switched off.","error":{"code":"DAMAGE_MANAGEMENT_OFF","message":"Damage Management is switched off.","retryable":false}}"#)
        let reportId = try KabbaDamageSync.enqueueReport(draft())
        let (photo, _) = try file("hose.jpg", bytes: 2_000)
        let mediaId = try addMedia(photo, to: .report(clientReportId: reportId))
        wait { self.needsAPerson(reportId) }
        XCTAssertTrue(needsAPerson(mediaId))
        XCTAssertNotNil(items().last?.fileURL)

        server.answer = nil
        KabbaDamageSync.moduleIsOn()
        wait { self.status(mediaId) == .received }
        XCTAssertEqual(status(mediaId), .received)
    }

    func testAFileTheServerFindsTooLargeSaysSoInTheReviewScreen() throws {
        server.answer = (413, "<html><h1>413 Request Entity Too Large</h1></html>")
        let (photo, _) = try file("hose.jpg", bytes: 2_000)
        let mediaId = try addMedia(photo, to: .finding(id: 41, observationId: nil))
        wait { self.needsAPerson(mediaId) }
        let operationId = try XCTUnwrap(items().first?.operationId)

        let screen = SyncRecordReviewViewController(operationId: operationId, theme: .system, engine: { [unowned self] in self.engine })
        screen.loadViewIfNeeded()
        screen.beginAppearanceTransition(true, animated: false)
        screen.endAppearanceTransition()
        let words = Self.texts(in: screen.view).joined(separator: "\n")
        XCTAssertTrue(words.contains("The file is too large"), words)
        XCTAssertNil(words.range(of: #"\border\b"#, options: [.regularExpression, .caseInsensitive]), words)
        XCTAssertFalse(words.contains("<html>"), words)
    }

    func testAPhotoWhoseReportWasRemovedIsKeptAndMovesToAnother() throws {
        server.answer = (422, #"{"success":false,"message":"Validation failed.","error":{"code":"VALIDATION_FAILED","message":"Validation failed.","retryable":false}}"#)
        let refused = try KabbaDamageSync.enqueueReport(draft())
        let (photo, bytes) = try file("hose.jpg", bytes: 5_000)
        let mediaId = try addMedia(photo, to: .report(clientReportId: refused))
        wait { self.needsAPerson(refused) }
        try engine.remove(operationId: refused)
        wait { self.engine.snapshot().first?.state == .needsAttention }
        let left = try XCTUnwrap(items().first)
        XCTAssertTrue(left.needsAnotherReport)
        XCTAssertEqual(try left.fileURL.map { try Data(contentsOf: $0) }, bytes)

        server.answer = nil
        let second = try KabbaDamageSync.enqueueReport(draft("Hose leaks"))
        try KabbaDamageSync.attach(operationId: left.operationId, to: .report(clientReportId: second))
        wait { self.status(mediaId) == .received }
        XCTAssertEqual(server.requests.last?.field("client_report_id"), second)
        XCTAssertEqual(server.requests.last?.field("client_media_id"), mediaId)
    }

    func testAFileThatCannotBeReadIsRefusedAndLeavesNothingBehind() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("not-there.jpg")
        XCTAssertThrowsError(try addMedia(missing, to: .equipment)) { XCTAssertEqual($0 as? KabbaDamageSync.Failure, .fileUnreadable) }
        let (empty, _) = try file("empty.jpg", bytes: 0)
        XCTAssertThrowsError(try addMedia(empty, to: .equipment)) { XCTAssertEqual($0 as? KabbaDamageSync.Failure, .fileUnreadable) }
        XCTAssertTrue(engine.snapshot().isEmpty)
        let left = FileManager.default.enumerator(at: engine.store.assetsDirectory, includingPropertiesForKeys: [.isRegularFileKey])?
            .compactMap { $0 as? URL }.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
        XCTAssertEqual(left ?? [], [])
    }

    func testNothingIsSavedForNobody() throws {
        userId = ""
        XCTAssertThrowsError(try KabbaDamageSync.enqueueReport(draft())) { XCTAssertEqual($0 as? KabbaDamageSync.Failure, .notSignedIn) }
        XCTAssertTrue(engine.snapshot().isEmpty)
    }

    func testTheUploaderReportsHowMuchWasSent() throws {
        let uploader = SyncBackgroundUploader()
        var told: [Double] = []
        uploader.progressChanged = { id, fraction in if id == "op-1" { told.append(fraction) } }
        let task = URLSession.shared.dataTask(with: server.url)   // never started
        task.taskDescription = SyncBackgroundUploader.encode(.init(operationId: "op-1", requestId: "r", bodyFileURL: root.appendingPathComponent("body")))
        for sent in [Int64(100), 101, 500, 1_000] {
            uploader.urlSession(.shared, task: task, didSendBodyData: 0, totalBytesSent: sent, totalBytesExpectedToSend: 1_000)
        }
        XCTAssertEqual(told, [0.1, 0.5, 1], "a tenth of a percent is not worth a redraw")
        XCTAssertEqual(uploader.progress(of: "op-1"), 1)
        uploader.urlSession(.shared, task: task, didCompleteWithError: nil)
        XCTAssertNil(uploader.progress(of: "op-1"))
    }

    func testTheAppItselfSendsDamageRecords() throws {
        let app = try XCTUnwrap(KabbaSync.engine)
        try XCTSkipIf(UserDefaults.standard.user != nil, "signed in on this simulator")
        let pausedBefore = app.pause
        app.authenticationRestored()
        let op = try DamageOperation.enqueueReport(draft(), origin: .init(tenantKey: "test-only", capturedBy: "11"), into: app)
        wait { app.pause == .authentication || app.operation(id: op.id)?.state == .needsAttention }
        XCTAssertNotEqual(app.operation(id: op.id)?.attentionReason, "No handler for operation type \(op.type)")
        XCTAssertEqual(app.pause, .authentication, "its handler asked for a sign-in, so it is registered")
        try app.remove(operationId: op.id)
        if pausedBefore == .none { app.authenticationRestored() }
    }

    private static func texts(in view: UIView) -> [String] {
        var out: [String] = []
        if let label = view as? UILabel, let text = label.text { out.append(text) }
        if let button = view as? UIButton, let text = button.title(for: .normal) ?? button.configuration?.title { out.append(text) }
        return out + view.subviews.flatMap(texts)
    }
}

/// Answers the damage routes. `holdMedia` keeps file uploads waiting for their answer.
private final class DamageLoopback {

    struct Request {
        let path: String
        let headers: [String: String]
        let body: Data
        var json: [String: Any] { (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:] }
        /// A form field of a multipart body.
        func field(_ name: String) -> String? {
            guard let start = body.range(of: Data("name=\"\(name)\"\r\n".utf8)),
                  let value = body.range(of: Data("\r\n\r\n".utf8), in: start.lowerBound..<body.endIndex),
                  let end = body.range(of: Data("\r\n--".utf8), in: value.upperBound..<body.endIndex) else { return nil }
            return String(decoding: body[value.upperBound..<end.lowerBound], as: UTF8.self)
        }
    }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "damage-loopback")
    private let lock = NSLock()
    private var received: [Request] = []
    private var fixed: (Int, String)?
    private var holding = false
    private var held: [() -> Void] = []
    private var description: () -> String = { "" }
    let url: URL

    var requests: [Request] { lock.withLock { received } }
    var answer: (Int, String)? { get { lock.withLock { fixed } } set { lock.withLock { fixed = newValue } } }
    /// What the answer says about a stored file, besides its ids.
    var describeMedia: () -> String { get { lock.withLock { description } } set { lock.withLock { description = newValue } } }
    var holdMedia: Bool { get { lock.withLock { holding } } set { lock.withLock { holding = newValue } } }

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready, .failed: ready.signal()
            default: break
            }
        }
        var accept: ((NWConnection) -> Void)?
        listener.newConnectionHandler = { accept?($0) }
        listener.start(queue: queue)
        _ = ready.wait(timeout: .now() + 5)
        url = URL(string: "http://127.0.0.1:\(try XCTUnwrap(listener.port?.rawValue))/api/admin/v1/")!
        queue.sync { accept = { [weak self] in self?.serve($0) } }
    }

    func stop() { listener.cancel() }

    func releaseAll() {
        let waiting: [() -> Void] = lock.withLock {
            defer { held = [] }
            holding = false
            return held
        }
        waiting.forEach { $0() }
    }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, Data())
    }

    private func receive(_ connection: NWConnection, _ buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, done, error in
            guard let self = self else { return }
            let all = buffer + (data ?? Data())
            guard let split = all.range(of: Data("\r\n\r\n".utf8)) else {
                if !done && error == nil { self.receive(connection, all) }
                return
            }
            let lines = String(decoding: all[..<split.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
            var headers: [String: String] = [:]
            for line in lines.dropFirst() {
                guard let colon = line.firstIndex(of: ":") else { continue }
                headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            }
            let body = Data(all[split.upperBound...])
            if body.count < Int(headers["content-length"] ?? "") ?? 0 {
                if !done && error == nil { self.receive(connection, all) }
                return
            }
            let path = lines[0].components(separatedBy: " ").dropFirst().first ?? ""
            let isMedia = path.hasSuffix("/media")
            let number: Int = self.lock.withLock {
                self.received.append(Request(path: path, headers: headers, body: body))
                return self.received.count
            }
            let reply = { [weak self] in
                guard let self = self else { return }
                let data = isMedia ? #"{"media":{"id":"MED-\#(number)","media_id":\#(number)\#(self.describeMedia())},"replayed":false}"#
                                   : #"{"finding_id":\#(number),"observation_id":\#(number),"replayed":false}"#
                let answer = self.answer ?? (201, #"{"success":true,"message":"Saved.","data":\#(data)}"#)
                let text = "HTTP/1.1 \(answer.0) Test\r\nContent-Type: application/json\r\nContent-Length: \(answer.1.utf8.count)\r\nConnection: close\r\n\r\n\(answer.1)"
                connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
            let wait: Bool = self.lock.withLock {
                guard isMedia, self.holding else { return false }
                self.held.append { self.queue.async(execute: reply) }
                return true
            }
            if !wait { reply() }
        }
    }
}
