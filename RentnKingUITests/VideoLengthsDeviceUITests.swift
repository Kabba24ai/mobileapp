//
//  VideoLengthsDeviceUITests.swift
//  RentnKingUITests — every video arrives whole and plays to its end, on a PHYSICAL iPhone
//  (2026-12-20), against a test server with invented orders.
//
//  Run it with a copy of the app that has its OWN bundle id, beside the Kabba app the phone
//  already has: docs/releases/PHONE_TEST_1.0.34.md. Nothing in the phone's own app is touched.
//
//  Env (forwarded by xcodebuild as TEST_RUNNER_*):
//    KABBA_BASE_URL / KABBA_EMAIL / KABBA_PASSWORD   the test server's harness login
//    KABBA_APP_ID    the copy's bundle id (Xcode cannot start a copy that was signed again by itself)
//    KABBA_FILM      what to film with the camera: "order:seconds", comma-separated
//    KABBA_STORED    what Kabba stored: "address|seconds", comma-separated
//    KABBA_ORDERS    the orders for the walks with a bad connection, comma-separated
//    KABBA_UNIT      the machine for the damage video
//    KABBA_WATCH     an order whose stored video is opened in the app and watched
//

import AVFoundation
import XCTest

final class VideoLengthsDeviceUITests: XCTestCase {

    private let env = ProcessInfo.processInfo.environment
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    private func pairs(_ name: String, _ divider: Character) -> [(String, Int)] {
        (env[name] ?? "").split(separator: ",").compactMap { item in
            let parts = item.split(separator: divider)
            return parts.count == 2 ? Int(parts[1]).map { (String(parts[0]), $0) } : nil
        }
    }

    // MARK: Filming

    /// Films each order with the camera and sends it. What arrived is checked on the server.
    func testA_filmsEveryLength() throws {
        let films = pairs("KABBA_FILM", ":")
        try XCTSkipIf(films.isEmpty, "KABBA_FILM is not set")
        let app = signedIn()
        for (order, seconds) in films {
            openOrder(app, order)
            openMedia(app)
            film(app, seconds: seconds)
            shoot("\(order)-\(seconds)s-selected")
            let submit = app.staticTexts["Submit"].firstMatch
            XCTAssertTrue(submit.waitForExistence(timeout: 15))
            submit.tap()
            XCTAssertTrue(app.descendants(matching: .any)["orderDetails.checklist.delivery"].firstMatch.waitForExistence(timeout: 90), "\(order): saving the video did not return to the order")
            shoot("\(order)-\(seconds)s-saved")
            back(app)
        }
        sleep(20)
        shoot("after-filming")
    }

    /// The same from the order's own screen: what it says about the video, and the video itself.
    func testB_theStoredVideoPlaysInTheApp() throws {
        guard let (order, seconds) = pairs("KABBA_WATCH", ":").first else { throw XCTSkip("KABBA_WATCH is not set") }
        let app = signedIn()
        openOrder(app, order)
        openMedia(app)
        sleep(4)
        shoot("\(order)-media")
        // The stored files come first, the tile to add one comes last.
        let tiles = app.buttons.allElementsBoundByIndex.filter { ($0.value as? String ?? "").hasPrefix("ORD-") }
            .sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
        print("TILES \(app.buttons.allElementsBoundByIndex.map { "\($0.label)|\($0.value ?? "")|\($0.frame)" })")
        let add = try XCTUnwrap(tiles.last, "no tiles")
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: add.frame.midX - add.frame.width * 1.1, dy: add.frame.midY)).tap()   // the video left of it
        sleep(UInt32(max(1, seconds - 2)))
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()   // shows the controls
        usleep(600_000)
        shoot("\(order)-near-the-end")
        print("PLAYER \(app.sliders.allElementsBoundByIndex.map { "\($0.label)=\($0.value ?? "")" }) \(app.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label))")
    }

    // MARK: What Kabba stored, played by this iPhone from start to end

    func testC_theStoredVideosPlayToTheirEnd() throws {
        let stored = pairs("KABBA_STORED", "|")
        try XCTSkipIf(stored.isEmpty, "KABBA_STORED is not set")
        continueAfterFailure = true
        // An iPhone does not play a picture for an app that is in the background: this test's own app has to be in front.
        Bundle.main.bundleIdentifier.map { XCUIApplication(bundleIdentifier: $0).activate() }
        allowSystemQuestions()
        try AVAudioSession.sharedInstance().setCategory(.playback)
        try AVAudioSession.sharedInstance().setActive(true)
        for (address, seconds) in stored {
            let item = AVPlayerItem(url: try XCTUnwrap(URL(string: address)))
            let player = AVPlayer(playerItem: item)
            player.volume = 0
            let ended = expectation(forNotification: .AVPlayerItemDidPlayToEndTime, object: item)
            let started = Date()
            player.play()
            let result = XCTWaiter().wait(for: [ended], timeout: Double(seconds) + 40)
            let at = player.currentTime().seconds, long = item.duration.seconds
            print(String(format: "PLAYED %@ to %.2f of %.2f s, in %.1f s, %@", (address as NSString).lastPathComponent, at, long, Date().timeIntervalSince(started), result == .completed ? "ended by itself" : "DID NOT END: \(player.timeControlStatus.rawValue) \(player.reasonForWaitingToPlay?.rawValue ?? "") \(UIApplication.shared.applicationState.rawValue)"))
            XCTAssertEqual(result, .completed, address)
            XCTAssertEqual(at, long, accuracy: 0.3, address)
            XCTAssertEqual(long, Double(seconds), accuracy: 2.5, address)
            player.pause()
        }
    }

    // MARK: A bad connection (KABBA_BASE_URL goes through the test proxy: GET /__mode/<ok|cut|half|broken|slow>)

    /// An upload that breaks halfway, with the app closed in between; one that arrives without its end; one that crawls.
    /// Each video has to arrive once and whole. That is checked on the server.
    func testD_interruptedUploads() throws {
        let orders = (env["KABBA_ORDERS"] ?? "").split(separator: ",").map(String.init)
        try XCTSkipIf(orders.count < 2, "KABBA_ORDERS is not set")
        mode("half")
        var app = signedIn()
        send(app, orders[0], seconds: 15)
        sleep(8)
        shoot("d1-connection-broke")
        app.terminate()
        mode("broken")
        app = reopened()
        sleep(12)
        shoot("d2-arrived-without-its-end")
        mode("slow")
        app.terminate()
        app = reopened()
        send(app, orders[1], seconds: 15)
        sleep(25)
        mode("ok")
        openSync(app)
        shoot("d3-sync-status")
        let now = app.buttons["sync.status.syncNow"]
        if now.exists { now.tap() }
        sleep(25)
        shoot("d4-all-sent")
    }

    /// No service: several videos wait, the app is closed and opened without service, and they are sent by themselves afterwards.
    func testE_offlineClosedAndReopened() throws {
        let orders = (env["KABBA_ORDERS"] ?? "").split(separator: ",").map(String.init)
        try XCTSkipIf(orders.count < 2, "KABBA_ORDERS is not set")
        mode("half")                                                              // the orders open, no video gets through
        var app = signedIn()
        for order in orders { send(app, order, seconds: 6) }
        mode("cut")
        app.terminate()
        app = reopened()
        sleep(3)
        openSync(app)
        shoot("e1-no-service-all-waiting")
        mode("ok")
        app.terminate()
        app = reopened()
        sleep(30)                                                                 // nobody taps anything
        openSync(app)
        shoot("e2-sent-by-itself")
    }

    /// The return side of an order.
    func testF_returnVideo() throws {
        let films = pairs("KABBA_FILM", ":")
        try XCTSkipIf(films.isEmpty, "KABBA_FILM is not set")
        mode("ok")
        let app = signedIn()
        for (order, seconds) in films { send(app, order, seconds: seconds, tile: "Photo/Video Ret") }
        sleep(15)
        shoot("f1-return-video")
    }

    /// A damage report with a video from the camera (module switched on).
    func testG_damageVideo() throws {
        guard let unit = env["KABBA_UNIT"] else { throw XCTSkip("KABBA_UNIT is not set") }
        mode("ok")
        let app = signedIn(as: "yard@edm.test")
        app.buttons["home.equipment"].tap()
        let damages = app.buttons["equipment.mode.damages"]
        XCTAssertTrue(damages.waitForExistence(timeout: 20))
        damages.tap()
        let search = app.textFields["equipment.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText(unit + "\n")
        let row = app.cells["equipment.row.\(unit)"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let report = app.buttons["damage.report"]
        XCTAssertTrue(report.waitForExistence(timeout: 20))
        report.tap()
        let note = app.textViews["damage.report.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap(); note.typeText("Test recording")
        let video = app.buttons["damage.capture.video"]
        for _ in 0..<6 where !(video.exists && video.isHittable) { app.swipeUp(velocity: .slow); usleep(400_000) }
        video.tap()
        record(app, seconds: 12)
        XCTAssertTrue(app.images["damage.capture.file.1"].waitForExistence(timeout: 60), "the video is on the form")
        shoot("g1-report-with-video")
        let save = app.buttons["damage.report.save"]
        for _ in 0..<6 where !(save.exists && save.isHittable) { app.swipeUp(velocity: .slow); usleep(400_000) }
        save.tap()
        _ = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Received: report'")).firstMatch.waitForExistence(timeout: 40)
        shoot("g2-received")
    }

    // MARK: Steps

    private func mode(_ name: String) {
        guard let url = URL(string: "/__mode/\(name)", relativeTo: URL(string: env["KABBA_BASE_URL"] ?? "")) else { return XCTFail("KABBA_BASE_URL") }
        let done = expectation(description: name)
        URLSession.shared.dataTask(with: url) { data, _, _ in
            XCTAssertEqual(data.map { String(decoding: $0, as: UTF8.self) }, name, "the test proxy answers")
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 20)
    }

    /// The app as an employee opens it again: still signed in, no test arguments.
    private func reopened() -> XCUIApplication {
        let app = env["KABBA_APP_ID"].map { XCUIApplication(bundleIdentifier: $0) } ?? XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertFalse(app.buttons["login.button"].waitForExistence(timeout: 5), "still signed in")
        return app
    }

    private func send(_ app: XCUIApplication, _ order: String, seconds: Int, tile: String = "Photo/Video Deliv") {
        openOrder(app, order)
        openMedia(app, tile: tile)
        film(app, seconds: seconds)
        app.staticTexts["Submit"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["orderDetails.checklist.delivery"].firstMatch.waitForExistence(timeout: 90), "\(order): back on the order")
        back(app)
    }

    private func openSync(_ app: XCUIApplication) {
        let bar = app.tabBars.buttons
        XCTAssertTrue(bar.firstMatch.waitForExistence(timeout: 20))
        bar.element(boundBy: bar.count - 1).tap()
        let status = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Sync status'")).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        status.tap()
        sleep(3)
    }

    private func signedIn(as email: String? = nil) -> XCUIApplication {
        let app = env["KABBA_APP_ID"].map { XCUIApplication(bundleIdentifier: $0) } ?? XCUIApplication()
        app.launchArguments += ["-KabbaBaseURL", env["KABBA_BASE_URL"] ?? "", "-KabbaCompanyCode", "KABBA",
                                "-KabbaEmail", email ?? env["KABBA_EMAIL"] ?? "", "-KabbaPassword", env["KABBA_PASSWORD"] ?? ""]
        app.launch()
        allowSystemQuestions()
        let login = app.buttons["login.button"]
        XCTAssertTrue(login.waitForExistence(timeout: 40), "the test sign-in did not appear")
        let deadline = Date().addingTimeInterval(90)
        while Date() < deadline, login.exists {
            let failed = app.alerts.buttons["Ok"].firstMatch                  // the first try can come before the local network is allowed
            if failed.exists { failed.tap(); sleep(1) }
            login.tap(); allowSystemQuestions(); sleep(4)
        }
        XCTAssertFalse(login.exists, "still on the sign-in screen")
        allowSystemQuestions()
        for label in ["Not Now", "Never for This Website"] where springboard.buttons[label].firstMatch.exists { springboard.buttons[label].firstMatch.tap() }
        return app
    }

    /// Camera, microphone, notifications, the local network.
    private func allowSystemQuestions() {
        for _ in 0..<5 {
            guard let button = ["Allow", "OK", "Allow While Using App"].map({ springboard.buttons[$0].firstMatch }).first(where: \.exists) else { return }
            button.tap()
            usleep(900_000)
        }
    }

    private func openOrder(_ app: XCUIApplication, _ order: String) {
        let entry = app.staticTexts["Orders"].firstMatch
        if entry.waitForExistence(timeout: 20) { entry.tap(); sleep(3) }
        let row = app.staticTexts.matching(NSPredicate(format: "label == %@", order)).firstMatch
        for _ in 0..<12 where !(row.exists && row.isHittable) { app.swipeUp(); usleep(600_000) }
        if !row.exists { shoot("no-order-\(order)") }
        XCTAssertTrue(row.exists, "no order \(order)")
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["orderDetails.checklist.delivery"].firstMatch.waitForExistence(timeout: 25))
        sleep(2)
    }

    private func openMedia(_ app: XCUIApplication, tile name: String = "Photo/Video Deliv") {
        let tile = app.staticTexts[name].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 15))
        for _ in 0..<8 where tile.frame.maxY > app.windows.firstMatch.frame.maxY - 120 { app.swipeUp(velocity: .slow); usleep(400_000) }
        tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Submit"].firstMatch.waitForExistence(timeout: 20), "the media screen did not open")
        sleep(2)
    }

    private func film(_ app: XCUIApplication, seconds: Int) {
        let add = app.buttons.allElementsBoundByIndex.filter { ($0.value as? String ?? "").hasPrefix("ORD-") }
            .max { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
        guard let add else { shoot("no-add-tile"); return XCTFail("no tile to add a video") }
        add.tap()
        for choice in ["Select Video", "Take Video"] {
            let button = app.buttons[choice].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 8), "no \(choice)")
            button.tap()
        }
        record(app, seconds: seconds)
    }

    private func record(_ app: XCUIApplication, seconds: Int) {
        sleep(3)
        allowSystemQuestions()
        let shutter = app.buttons["VideoCapture"].firstMatch
        XCTAssertTrue(shutter.waitForExistence(timeout: 15), "no camera")
        sleep(1)
        shutter.tap()
        if seconds >= 30 {
            sleep(34)   // the camera stops by itself at 30 seconds
        } else {
            let until = Date().addingTimeInterval(Double(seconds))
            while Date() < until { usleep(50_000) }
            shutter.tap()
        }
        let stopped = app.alerts.buttons["OK"].firstMatch                      // "Video Recording Stopped" at 30 seconds
        if seconds >= 30, stopped.waitForExistence(timeout: 10) { stopped.tap(); sleep(1) }
        let use = app.buttons["Use Video"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 20), "the recording did not finish")
        use.tap()
        sleep(3)
    }

    private func back(_ app: XCUIApplication) {
        let button = app.buttons["icon back"].firstMatch
        if button.waitForExistence(timeout: 5) { button.tap() }
        sleep(2)
    }

    private func shoot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
