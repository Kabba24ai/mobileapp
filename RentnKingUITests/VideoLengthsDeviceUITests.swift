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
//    KABBA_CHANGE    the walk with a changed machine: "order:new machine:Yes" or "…:No"
//
//  All walks can run in one go, so the phone never locks itself in between: a value for one walk only gets its letter,
//  such as KABBA_ORDERS_D.
//
//  On a simulator the walks take the simulator's own sample clip instead of the camera: that only tries the walk out.
//

import AVFoundation
import XCTest

final class VideoLengthsDeviceUITests: XCTestCase {

    /// Xcode hands "http://" to a phone as "http:/": put back what was written.
    private let env = ProcessInfo.processInfo.environment.mapValues {
        $0.replacingOccurrences(of: "http:/+", with: "http://", options: .regularExpression)
    }
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    /// The value for this walk (KABBA_ORDERS_D for testD), or the common one.
    private func value(_ key: String) -> String? {
        let letter = name.components(separatedBy: " test").last?.prefix(1) ?? ""
        return env["\(key)_\(letter)"] ?? env[key]
    }

    private func orders() -> [String] { (value("KABBA_ORDERS") ?? "").split(separator: ",").map(String.init) }

    private func pairs(_ name: String, _ divider: Character) -> [(String, Int)] {
        (value(name) ?? "").split(separator: ",").compactMap { item in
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
        rest(app, 20)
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
        UIApplication.shared.isIdleTimerDisabled = true          // nobody touches the screen while a video plays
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
        let orders = orders()
        try XCTSkipIf(orders.count < 2, "KABBA_ORDERS is not set")
        mode("half")
        var app = signedIn()
        send(app, orders[0], seconds: 15)
        rest(app, 8)
        shoot("d1-connection-broke")
        app.terminate()
        mode("broken")
        app = reopened()
        rest(app, 12)
        shoot("d2-arrived-without-its-end")
        mode("slow")
        app.terminate()
        app = reopened()
        send(app, orders[1], seconds: 15)
        rest(app, 25)
        mode("ok")
        openSync(app)
        shoot("d3-sync-status")
        let now = app.buttons["sync.status.syncNow"]
        if now.exists { now.tap() }
        rest(app, 25)
        shoot("d4-all-sent")
    }

    /// No service: several videos wait, the app is closed and opened without service, and they are sent by themselves afterwards.
    func testE_offlineClosedAndReopened() throws {
        let orders = orders()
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
        rest(app, 30)                                                                 // nobody taps anything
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
        rest(app, 15)
        shoot("f1-return-video")
    }

    /// A damage report with a video from the camera (module switched on).
    func testG_damageVideo() throws {
        guard let unit = value("KABBA_UNIT") else { throw XCTSkip("KABBA_UNIT is not set") }
        #if targetEnvironment(simulator)
        throw XCTSkip("no camera; EquipmentDamageUITests reports damage from the library")
        #endif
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
        let done = app.toolbars.buttons.allElementsBoundByIndex.last ?? app.buttons["Done"].firstMatch
        if done.exists, done.isHittable { done.tap(); sleep(1) }                  // closes the keyboard
        func reach(_ element: XCUIElement) -> XCUIElement {
            for _ in 0..<6 where !(element.exists && element.isHittable && element.frame.maxY < app.frame.maxY * 0.55) { app.swipeUp(velocity: .slow); usleep(400_000) }
            return element
        }
        reach(app.buttons["damage.capture.photo"]).tap()
        photograph(app)
        XCTAssertTrue(app.images["damage.capture.file.1"].waitForExistence(timeout: 30), "the photo is on the form")
        app.buttons["damage.capture.video"].tap()
        record(app, seconds: 12)
        XCTAssertTrue(app.images["damage.capture.file.2"].waitForExistence(timeout: 60), "the video is on the form")
        shoot("g1-report-with-video")
        let save = app.buttons["damage.report.save"]
        for _ in 0..<6 where !(save.exists && save.isHittable) { app.swipeUp(velocity: .slow); usleep(400_000) }
        save.tap()
        XCTAssertTrue(app.staticTexts["Received: report, 1 photo, 1 video"].waitForExistence(timeout: 40), "Kabba has the report and its video")
        shoot("g2-received")
        app.buttons["View media"].firstMatch.tap()
        sleep(3)
        shoot("g3-the-video-in-the-story")
    }

    /// A video first, then another machine, then the checklist: the app asks about the video it has.
    /// "Yes" asks for no second one; "No" leads to the camera.
    func testH_videoThenAnotherMachine() throws {
        let parts = (value("KABBA_CHANGE") ?? "").split(separator: ":").map(String.init)
        try XCTSkipIf(parts.count != 3, "KABBA_CHANGE is not set")
        let (order, machine, yes) = (parts[0], parts[1], parts[2] == "Yes")
        mode("ok")
        let app = signedIn()
        openOrder(app, order)
        openMedia(app)
        film(app, seconds: 8)
        app.staticTexts["Submit"].firstMatch.tap()
        let checklist = element(app, "orderDetails.checklist.delivery"), review = element(app, "assemblyReview.order")
        XCTAssertTrue(checklist.waitForExistence(timeout: 90), "back on the order")
        sleep(5)
        if !review.exists { checklist.tap() }
        XCTAssertTrue(review.waitForExistence(timeout: 20), "Assembly Review comes before the checklist")
        sleep(2)
        button(app, "assembly.", ".unit.reassign").tap()
        choose(app) { now in (now.components(separatedBy: "    ||    ").first ?? "") + "    ||    " + machine }
        let startOver = app.alerts.buttons["Change Equipment & Start Over"]
        if startOver.waitForExistence(timeout: 4) { startOver.tap() }
        sleep(3)
        shoot("h1-machine-changed")
        button(app, "assembly.", ".unit.available").tap()
        sleep(2)
        button(app, "assembly.", ".continue").tap()
        XCTAssertTrue(app.staticTexts["Preview"].firstMatch.waitForExistence(timeout: 30), "the checklist of the new machine")
        sleep(6)
        for (question, answer) in [("Any body damage at delivery?", "No damage"), ("Keys handed over?", "Yes")] {
            let cell = app.tables.firstMatch.cells.containing(NSPredicate(format: "label == %@", question)).firstMatch
            for _ in 0..<10 where !(cell.exists && cell.frame.minY > 150 && cell.frame.maxY < app.frame.maxY - 160) { app.swipeUp(velocity: .slow); usleep(500_000) }
            (cell.buttons.allElementsBoundByIndex.max { $0.frame.minX < $1.frame.minX } ?? cell.buttons.firstMatch).tap()
            choose(app) { _ in answer }
        }
        app.staticTexts["Preview"].firstMatch.tap()
        let signature = element(app, "checklist.customerSignature")
        XCTAssertTrue(signature.waitForExistence(timeout: 20))
        signature.tap()
        sleep(2)
        let pad = app.windows.firstMatch
        pad.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.45))
            .press(forDuration: 0.1, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.55)))
        app.staticTexts["Submit"].firstMatch.tap()
        let submit = element(app, "checklist.submit")
        XCTAssertTrue(submit.waitForExistence(timeout: 20))
        sleep(2)
        submit.tap()
        let sure = app.alerts.buttons["Yes"].firstMatch
        XCTAssertTrue(sure.waitForExistence(timeout: 15))
        sure.tap()
        let question = app.alerts["Use the video you already have?"]
        XCTAssertTrue(question.waitForExistence(timeout: 30), "the app asks about the video it has")
        XCTAssertTrue(question.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "#\(machine)")).firstMatch.exists, "and names the new machine")
        sleep(1)
        XCTAssertFalse(app.staticTexts["Loading..."].exists, "nothing lies over the question")
        shoot("h2-question")
        question.buttons[yes ? "Yes, use that video" : "No, record a new video"].tap()
        if !yes {
            XCTAssertTrue(app.staticTexts["Submit"].firstMatch.waitForExistence(timeout: 30), "the media screen")
            sleep(2)
            shoot("h3-a-new-video-is-needed")
            film(app, seconds: 6)
            app.staticTexts["Submit"].firstMatch.tap()
        }
        XCTAssertTrue(checklist.waitForExistence(timeout: 60), "the order, with nothing else asked for")
        rest(app, 15)
        shoot("h4-order-after")
    }

    /// The office deletes an order while its video waits. The video stays on the phone and says why it waits;
    /// once the order is back, Try Again sends the same record.
    func testI_deletedOrder() throws {
        guard let order = orders().first else { throw XCTSkip("KABBA_ORDERS is not set") }
        mode("half")
        let app = signedIn()
        send(app, order, seconds: 8)
        mode("deleteorder-\(order)")
        defer { mode("restoreorder-\(order)") }
        mode("ok")
        openSync(app)
        let now = app.buttons["sync.status.syncNow"]
        if now.exists { now.tap() }
        let why = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'This order was deleted'")).firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 60), "it waits for a person and says why")
        shoot("i1-needs-attention")
        app.cells.containing(NSPredicate(format: "label CONTAINS[c] 'This order was deleted'")).firstMatch.tap()
        sleep(2)
        shoot("i2-why")
        mode("restoreorder-\(order)")
        let again = app.buttons["sync.review.retry"]
        for _ in 0..<6 where !(again.exists && again.isHittable) { app.swipeUp(velocity: .slow); usleep(400_000) }
        again.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Stored in Kabba'")).firstMatch.waitForExistence(timeout: 60), "sent once the order is back")
        shoot("i3-sent")
    }

    /// Equipment Damage Management switched off: filming and sending are the same.
    func testY_moduleOff() throws {
        let films = pairs("KABBA_FILM", ":")
        try XCTSkipIf(films.isEmpty, "KABBA_FILM is not set")
        mode("off")
        defer { mode("on") }
        let app = signedIn()
        for (order, seconds) in films { send(app, order, seconds: seconds) }
        rest(app, 12)
        shoot("y1-module-off")
    }

    // MARK: Steps

    /// Waits without letting the phone lock itself: a touch on the very top of the screen every few seconds.
    /// On the right: the left side can carry a link back to the app that was open before.
    private func rest(_ app: XCUIApplication, _ seconds: Int) {
        let end = Date().addingTimeInterval(Double(seconds))
        while Date() < end {
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.01)).tap()
            Thread.sleep(forTimeInterval: min(8, max(0.2, end.timeIntervalSinceNow)))
        }
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func button(_ app: XCUIApplication, _ start: String, _ end: String) -> XCUIElement {
        let found = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", start, end)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 20), "\(start)…\(end)")
        return found
    }

    /// Turns the wheel to a row; `row` gets the row it stands on.
    private func choose(_ app: XCUIApplication, _ row: (String) -> String) {
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 15), "nothing to choose from")
        wheel.adjust(toPickerWheelValue: row(wheel.value as? String ?? ""))
        sleep(1)
        app.buttons["Select"].firstMatch.tap()
        sleep(1)
    }

    /// Switches the test connection. A simulator asks the proxy itself. On an iPhone iOS keeps a test off the local network,
    /// so the Mac reads the printed line and switches.
    private func mode(_ name: String) {
        print("KABBA-MODE \(name) ")
        #if targetEnvironment(simulator)
        guard let url = URL(string: "/__mode/\(name)", relativeTo: URL(string: env["KABBA_BASE_URL"] ?? "")) else { return XCTFail("KABBA_BASE_URL") }
        let done = expectation(description: name)
        URLSession.shared.dataTask(with: url) { data, _, _ in
            XCTAssertEqual(data.map { String(decoding: $0, as: UTF8.self) }, name, "the test proxy answers")
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 20)
        #else
        sleep(4)
        #endif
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
        for _ in 0..<4 where !bar.firstMatch.waitForExistence(timeout: 3) { back(app) }     // from an order or the list of orders to Home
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
        #if targetEnvironment(simulator)
        let choices = ["Select Video", "Choose Video"]
        #else
        let choices = ["Select Video", "Take Video"]
        #endif
        for choice in choices {
            let button = app.buttons[choice].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 8), "no \(choice)")
            button.tap()
        }
        record(app, seconds: seconds)
    }

    /// A simulator has no camera: the first clip of its own library. Never used on an iPhone.
    private func takeSampleClip(_ app: XCUIApplication) {
        sleep(4)
        let inGrid = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info' AND label CONTAINS[c] 'video'")).firstMatch
        let alone = app.images.matching(NSPredicate(format: "label BEGINSWITH[c] 'Video' OR label BEGINSWITH[c] 'Photo'")).firstMatch
        let clip = inGrid.waitForExistence(timeout: 8) ? inGrid : alone
        XCTAssertTrue(clip.waitForExistence(timeout: 10), "the simulator's library shows no video")
        // The test may not touch another process's elements, but a finger can: by place.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: clip.frame.midX, dy: clip.frame.midY)).tap()
        sleep(3)
        for label in ["Choose", "Use", "Add", "Done"] where app.buttons[label].firstMatch.waitForExistence(timeout: 4) {
            app.buttons[label].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); break
        }
        sleep(4)
    }

    private func photograph(_ app: XCUIApplication) {
        sleep(3)
        allowSystemQuestions()
        let shutter = app.buttons["PhotoCapture"].firstMatch
        XCTAssertTrue(shutter.waitForExistence(timeout: 15), "no camera")
        sleep(1)
        shutter.tap()
        let use = app.buttons["Use Photo"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 20), "no photo was taken")
        use.tap()
        sleep(2)
    }

    private func record(_ app: XCUIApplication, seconds: Int) {
        #if targetEnvironment(simulator)
        return takeSampleClip(app)
        #else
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
        #endif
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
