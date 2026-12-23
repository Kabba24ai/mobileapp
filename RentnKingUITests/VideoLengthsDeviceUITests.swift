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
//    KABBA_UNIT      the machine for the damage video (testG), and for the 1.0.35 service ticket hand-off (testT)
//    KABBA_WATCH     an order whose stored video is opened in the app and watched
//    KABBA_CHANGE    the walk with a changed machine: "order:new machine:Yes" or "…:No"
//    KABBA_LIBRARY   the order that gets two made-up photos from the photo library (the third goes on a damage
//                    report for KABBA_UNIT); KABBA_PHOTO_TIMES reuses the three an earlier run added ("4:15,16:15")
//    KABBA_MOBILE_DATA  "1": testA0 switches Wi-Fi off in Settings and testZZ switches it on again. KABBA_BASE_URL is
//                    then a temporary HTTPS address of the test server; the phone stays on its cable to the Mac.
//
//  All walks can run in one go, so the phone never locks itself in between: a value for one walk only gets its letter,
//  such as KABBA_ORDERS_D.
//
//  On a simulator the walks take the simulator's own sample clip instead of the camera: that only tries the walk out.
//

import AVFoundation
import Network
import Photos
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

    // MARK: 1.0.35 session

    /// The 1.0.35 real-iPhone session (docs/releases/PHONE_TEST_1.0.35.md): signs the copy in as KABBA_EMAIL on the
    /// local test server and stops on Home, so nobody types a password on the phone. Changes nothing else.
    func testS_signInForTheSession() throws {
        let host = URL(string: env["KABBA_BASE_URL"] ?? "")?.host ?? ""
        XCTAssertTrue(["192.168.", "10.", "172.", "127.", "localhost"].contains { host.hasPrefix($0) }, "a test server on this network only")
        let app = signedIn()
        XCTAssertTrue(app.buttons["home.dispatch"].waitForExistence(timeout: 30), "on Home")
    }

    /// 1.0.35 session (§3) with the iPhone's camera: Report Damage with a photo and a short video, Repair assessment ›
    /// Create Service Ticket. Kabba cannot be reached when Save is tapped (the test proxy drops the connection; the phone
    /// keeps its Wi-Fi, which carries the test itself): the hand-off says the damage is saved and offers no ticket form.
    /// When Kabba answers again the page continues by itself to Continue to Service Ticket, which is never tapped, so no
    /// ticket can exist. A second report is saved while Kabba cannot be reached, the app is closed and opened again, and
    /// the report goes by itself. The Mac counts afterwards: each report once, no service ticket.
    /// KABBA_UNIT: the machine (TL-0001 of the 1.0.35 test data).
    func testT_reportToServiceTicketWithoutConnection() throws {
        guard let unit = value("KABBA_UNIT") else { throw XCTSkip("KABBA_UNIT is not set") }
        #if targetEnvironment(simulator)
        throw XCTSkip("no camera: ReleaseReview1035UITests.testK walks the hand-off on a simulator")
        #else
        mode("ok")
        var app = signedIn()
        openMachine(app, unit)
        app.buttons["damage.report"].tap()
        startTicketReport(app, note: "Cracked hydraulic fitting at the lift arm (phone test 1)", video: 8)
        shoot("t1-report-to-ticket")
        mode("cut")
        let save = app.buttons["damage.report.save"]
        reachUp(app, save).tap()
        allowSystemQuestions()
        XCTAssertTrue(app.scrollViews["damage.handoff.page"].waitForExistence(timeout: 30), "saved once, then the hand-off")
        sleep(8)
        XCTAssertFalse(app.buttons["damage.handoff.continue"].exists, "no ticket form before Kabba has the damage")
        shoot("t2-handoff-not-sent")
        mode("ok")
        XCTAssertTrue(app.buttons["damage.handoff.continue"].waitForExistence(timeout: 180), "continues by itself once Kabba has the damage")
        sleep(1)
        shoot("t3-handoff-ready")
        app.buttons["damage.handoff.done"].tap()
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 30))
        sleep(3)
        shoot("t4-back-on-the-machine")

        // The second report waits while the app is closed and opened again.
        reachDown(app, app.buttons["damage.report"]).tap()
        startTicketReport(app, note: "Second report: the app is closed before Kabba has it (phone test 2)", video: 4)
        mode("cut")
        reachUp(app, save).tap()
        XCTAssertTrue(app.scrollViews["damage.handoff.page"].waitForExistence(timeout: 30))
        sleep(4)
        XCTAssertFalse(app.buttons["damage.handoff.continue"].exists)
        shoot("t5-second-not-sent")
        app.terminate()
        app = reopened()
        sleep(4)
        shoot("t6-opened-again")
        mode("ok")
        openMachine(app, unit)
        sleep(60)                                                                 // nobody taps anything
        shoot("t7-second-arrived")
        #endif
    }

    /// The release check (2026-12-23): Continue to Service Ticket opens Kabba's ticket form on the web, filled in from the
    /// damage. The web asks for a sign-in first (KABBA_EMAIL / KABBA_PASSWORD of the same synthetic account); after it,
    /// Continue opens the filled form. Nothing is submitted: no service ticket is created.
    func testV_openTheServiceTicketOnTheWeb() throws {
        guard let unit = value("KABBA_UNIT") else { throw XCTSkip("KABBA_UNIT is not set") }
        #if targetEnvironment(simulator)
        throw XCTSkip("no camera: ReleaseReview1035UITests.testK walks the hand-off on a simulator")
        #else
        mode("ok")
        let app = signedIn()
        openMachine(app, unit)
        app.buttons["damage.report"].tap()
        startTicketReport(app, note: "Bent step on the platform ladder (phone test 3)", video: 4)
        reachUp(app, app.buttons["damage.report.save"]).tap()
        allowSystemQuestions()
        let go = app.buttons["damage.handoff.continue"]
        XCTAssertTrue(go.waitForExistence(timeout: 120), "Kabba has the damage, the ticket form can open")
        sleep(1)
        shoot("v1-handoff-ready")
        go.tap()
        sleep(10)
        shoot("v2-web-opened")
        print("KABBA-TREE-1 \(app.debugDescription)")
        let password = app.webViews.secureTextFields.firstMatch            // only the sign-in page has one
        if password.waitForExistence(timeout: 20) {
            let email = app.webViews.textFields.firstMatch
            email.tap(); email.typeText(env["KABBA_EMAIL"] ?? "")
            password.tap(); password.typeText(env["KABBA_PASSWORD"] ?? "")
            shoot("v3-web-sign-in-filled")
            let submit = app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sign in' OR label CONTAINS[c] 'log in' OR label CONTAINS[c] 'login'")).firstMatch
            if submit.exists { submit.tap() } else { password.typeText("\n") }
            sleep(10)
            shoot("v4-after-web-sign-in")
            notNowToSavingThePassword(app)                                       // never "Save": no test password on Gary's phone
            print("KABBA-TREE-2 \(app.debugDescription)")
            let close = safariClose(app)
            if close.exists { close.tap(); sleep(3) }
            if !go.waitForExistence(timeout: 10) { print("KABBA-TREE-3 \(app.debugDescription)") }
            go.tap()
            sleep(10)
        } else {
            print("KABBA-NO-SIGN-IN-FIELD")
        }
        notNowToSavingThePassword(app)
        shoot("v5-ticket-form")
        print("KABBA-TREE-4 \(app.debugDescription)")
        for _ in 0..<3 { app.webViews.firstMatch.swipeUp(velocity: .slow); usleep(600_000) }
        shoot("v6-ticket-form-scrolled")
        let close = safariClose(app)
        if close.exists { close.tap(); sleep(3) }
        shoot("v7-back-in-the-app")
        #endif
    }

    /// 1.0.35 session (§6, §7) while Kabba cannot be reached (the test proxy drops the connection): + Manual Dispatch cannot
    /// load its form and says so with Try again, with nothing to create or keep for later; Inventory Transfers says it
    /// cannot load. When Kabba answers again, Try again loads the form and pulling the list down loads the transfers.
    /// Nothing is created.
    func testU_dispatchWithoutConnection() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("ReleaseReview1035UITests walks Manual Dispatch and Transfers on a simulator")
        #else
        mode("ok")
        let app = signedIn()
        app.buttons["home.dispatch"].tap()
        let create = app.buttons["dispatch.manual.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 30), "+ Manual Dispatch")
        sleep(2)
        mode("cut")
        create.tap()
        let problem = app.descendants(matching: .any)["manualDispatch.problem"].firstMatch
        XCTAssertTrue(problem.waitForExistence(timeout: 90), "says the form cannot load")
        let retry = app.buttons["manualDispatch.retry"]
        XCTAssertTrue(retry.exists, "Try again")
        XCTAssertFalse(app.buttons["manualDispatch.save"].exists, "nothing to create")
        sleep(1)
        shoot("u1-manual-dispatch-no-connection")
        mode("ok")
        retry.tap()
        XCTAssertTrue(app.descendants(matching: .any)["manualDispatch.relatesTo.2"].firstMatch.waitForExistence(timeout: 40), "Try again loads the form")
        sleep(2)
        shoot("u2-try-again-loads")
        reachUp(app, app.buttons["manualDispatch.cancel"]).tap()
        if app.alerts.firstMatch.waitForExistence(timeout: 3) { app.alerts.firstMatch.buttons["Leave"].tap() }
        sleep(2)

        let transfers = app.buttons["dispatch.transfers"]
        XCTAssertTrue(transfers.waitForExistence(timeout: 20), "Transfers")
        mode("cut")
        transfers.tap()
        XCTAssertTrue(app.navigationBars["Inventory Transfers"].waitForExistence(timeout: 20))
        let unavailable = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Transfers unavailable'")).firstMatch
        XCTAssertTrue(unavailable.waitForExistence(timeout: 90), "says the transfers cannot load")
        shoot("u3-transfers-no-connection")
        mode("ok")
        let top = app.tables.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        top.press(forDuration: 0.1, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 420)), withVelocity: .slow, thenHoldForDuration: 1.0)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Transfers unavailable'")).firstMatch.waitForNonExistence(timeout: 40), "pull to refresh loads them")
        sleep(2)
        shoot("u4-transfers-refreshed")
        #endif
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
        if !app.textFields["equipment.search"].exists, app.buttons["equipment.filter"].exists { app.buttons["equipment.filter"].tap(); sleep(1) }  // 1.0.35: Damages search is in Filters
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

    // MARK: Mobile data only

    /// Wi-Fi off in Settings, then proof that this iPhone reaches the test server over the mobile network only.
    func testA0_mobileDataOnly() throws {
        try XCTSkipIf(env["KABBA_MOBILE_DATA"] != "1", "KABBA_MOBILE_DATA is not 1")
        #if targetEnvironment(simulator)
        throw XCTSkip("a simulator has no mobile network")
        #else
        wifi(on: false)
        var path = currentPath()
        for _ in 0..<10 where path?.usesInterfaceType(.wifi) != false || path?.status != .satisfied { sleep(2); path = currentPath() }
        print("NETWORK wifi=\(path?.usesInterfaceType(.wifi) ?? true) cellular=\(path?.usesInterfaceType(.cellular) ?? false) status=\(String(describing: path?.status))")
        XCTAssertEqual(path?.usesInterfaceType(.wifi), false, "Wi-Fi is still in use")
        XCTAssertEqual(path?.usesInterfaceType(.cellular), true, "no mobile network")
        XCTAssertEqual(path?.status, .satisfied, "no mobile data")
        print("SERVER answers \(answer(from: "login")) over the mobile network")
        #endif
    }

    /// Wi-Fi on again, as it was before the test.
    func testZZ_wifiBackOn() throws {
        try XCTSkipIf(env["KABBA_MOBILE_DATA"] != "1", "KABBA_MOBILE_DATA is not 1")
        #if targetEnvironment(simulator)
        throw XCTSkip("a simulator has no Wi-Fi switch")
        #else
        wifi(on: true)
        var path = currentPath()
        for _ in 0..<15 where path?.usesInterfaceType(.wifi) != true { sleep(2); path = currentPath() }
        print("NETWORK wifi=\(path?.usesInterfaceType(.wifi) ?? false) cellular=\(path?.usesInterfaceType(.cellular) ?? false)")
        XCTAssertEqual(path?.usesInterfaceType(.wifi), true, "Wi-Fi is not back")
        #endif
    }

    // MARK: The photo library

    /// Three made-up photos are added to the library (add-only access: the test cannot see any other picture), then
    /// chosen in the app by their exact time: two on an order's delivery media, one on a damage report. Nothing else is
    /// chosen; when the three are not found, the picker is closed without a choice.
    func testJ_photosFromTheLibrary() throws {
        guard let order = value("KABBA_LIBRARY") else { throw XCTSkip("KABBA_LIBRARY is not set") }
        // KABBA_PHOTO_TIMES ("4:15,16:15"): the three were added by an earlier run; never add more.
        let times = try value("KABBA_PHOTO_TIMES").map { $0.split(separator: ",").map(String.init) } ?? addTestPhotos()
        if order != "-" { try photosOnTheOrder(order, times) }    // "-": only the damage report
        guard let unit = value("KABBA_UNIT") else { return }
        try photoOnADamageReport(unit, times)
    }

    private func photosOnTheOrder(_ order: String, _ times: [String]) throws {
        let app = signedIn()
        openOrder(app, order)
        openMedia(app)
        for n in 0..<2 {
            let add = try XCTUnwrap(addTile(app), "no tile to add a photo")
            add.tap()
            for choice in ["Select Image", "Choose Photo"] {
                let button = app.buttons[choice].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 8), "no \(choice)")
                button.tap()
            }
            try pickTestPhoto(app, times, number: n, then: "Choose")
            sleep(3)
        }
        shoot("j1-two-test-photos-chosen")
        app.staticTexts["Submit"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["orderDetails.checklist.delivery"].firstMatch.waitForExistence(timeout: 120), "\(order): back on the order")
        shoot("j2-saved")
        openMedia(app)
        sleep(5)
        shoot("j3-stored")
        // The stored photo left of the tile to add one: opened full size.
        if let add = addTile(app) {
            app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: add.frame.midX - add.frame.width * 1.1, dy: add.frame.midY)).tap()
            sleep(4)
            shoot("j4-stored-photo-opened")
        }
    }

    private func photoOnADamageReport(_ unit: String, _ times: [String]) throws {
        let yard = signedIn(as: "yard@edm.test")
        yard.buttons["home.equipment"].tap()
        let damages = yard.buttons["equipment.mode.damages"]
        XCTAssertTrue(damages.waitForExistence(timeout: 20))
        sleep(2)
        damages.tap()
        sleep(2)
        shoot("j5a-damages-list")
        if !yard.textFields["equipment.search"].exists, yard.buttons["equipment.filter"].exists { yard.buttons["equipment.filter"].tap(); sleep(1) }  // 1.0.35: Damages search is in Filters
        let search = yard.textFields["equipment.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        if let old = search.value as? String, old != search.placeholderValue { search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
        search.typeText(unit + "\n")
        sleep(2)
        shoot("j5b-searched")
        let row = yard.cells["equipment.row.\(unit)"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        sleep(2)
        shoot("j5c-machine")
        let report = yard.buttons["damage.report"]
        XCTAssertTrue(report.waitForExistence(timeout: 20))
        report.tap()
        let note = yard.textViews["damage.report.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap(); note.typeText("Test photo from the library")
        let done = yard.toolbars.buttons.allElementsBoundByIndex.last ?? yard.buttons["Done"].firstMatch
        if done.exists, done.isHittable { done.tap(); sleep(1) }
        let library = yard.buttons["damage.capture.library"]
        for _ in 0..<6 where !(library.exists && library.isHittable && library.frame.maxY < yard.frame.maxY * 0.55) { yard.swipeUp(velocity: .slow); usleep(400_000) }
        library.tap()
        try pickTestPhoto(yard, times, number: 2, then: "Add")
        XCTAssertTrue(yard.images["damage.capture.file.1"].waitForExistence(timeout: 30), "the photo is on the form")
        shoot("j5-damage-report-with-test-photo")
        // A report needs a photo and a video, or the reason one is missing.
        let reason = yard.textFields["damage.report.reason"]
        for _ in 0..<6 where !(reason.exists && reason.isHittable) { yard.swipeUp(velocity: .slow); usleep(400_000) }
        XCTAssertTrue(reason.exists, "no field for the reason")
        reason.tap(); reason.typeText("Test: a photo only, no video")
        let close = yard.toolbars.buttons.allElementsBoundByIndex.last ?? yard.buttons["Done"].firstMatch
        if close.exists, close.isHittable { close.tap(); sleep(1) }
        let save = yard.buttons["damage.report.save"]
        for _ in 0..<6 where !(save.exists && save.isHittable) { yard.swipeUp(velocity: .slow); usleep(400_000) }
        save.tap()
        let received = yard.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Received: report, 1 photo'")).firstMatch
        XCTAssertTrue(received.waitForExistence(timeout: 60), "Kabba has the report and its photo")
        shoot("j6-received")
        yard.buttons["View media"].firstMatch.tap()
        sleep(4)
        shoot("j7-the-photo-in-the-story")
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

    /// The Safari view's close button: "Close" (an X) on iOS 26, "Done" before.
    private func safariClose(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["Close"].exists ? app.buttons["Close"].firstMatch : app.buttons["Done"].firstMatch
    }

    /// Safari's "Save Password?" after the web sign-in: always Not Now.
    private func notNowToSavingThePassword(_ app: XCUIApplication) {
        for host in [app, springboard] {
            let ask = host.alerts["Save Password?"]
            if ask.waitForExistence(timeout: 3) { ask.buttons["Not Now"].tap(); sleep(2) }
        }
    }

    /// Equipment › Damages › the machine's page.
    private func openMachine(_ app: XCUIApplication, _ unit: String) {
        app.buttons["home.equipment"].tap()
        let damages = app.buttons["equipment.mode.damages"]
        XCTAssertTrue(damages.waitForExistence(timeout: 20))
        damages.tap()
        if !app.textFields["equipment.search"].exists, app.buttons["equipment.filter"].exists { app.buttons["equipment.filter"].tap(); sleep(1) }
        let search = app.textFields["equipment.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText(unit + "\n")
        let row = app.cells["equipment.row.\(unit)"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 30))
        sleep(2)
    }

    /// Report Damage, already open: the note, a camera photo, a video of `video` seconds (0: none, which the form refuses
    /// without a reason), and Repair assessment › Create Service Ticket.
    private func startTicketReport(_ app: XCUIApplication, note words: String, video: Int) {
        let note = app.textViews["damage.report.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        note.tap(); note.typeText(words)
        let done = app.toolbars.buttons.allElementsBoundByIndex.last ?? app.buttons["Done"].firstMatch
        if done.exists, done.isHittable { done.tap(); sleep(1) }                  // closes the keyboard
        reachUp(app, app.buttons["damage.capture.photo"]).tap()
        photograph(app)
        XCTAssertTrue(app.images["damage.capture.file.1"].waitForExistence(timeout: 30), "the photo is on the form")
        if video > 0 {
            app.buttons["damage.capture.video"].tap()
            record(app, seconds: video)
            XCTAssertTrue(app.images["damage.capture.file.2"].waitForExistence(timeout: 60), "the video is on the form")
        }
        reachUp(app, app.descendants(matching: .any)["damage.report.assessment.2"].firstMatch).tap()
        sleep(1)
        XCTAssertEqual(app.buttons["damage.report.save"].label, "Save Damage & Continue to Service Ticket")
    }

    @discardableResult
    private func reachUp(_ app: XCUIApplication, _ element: XCUIElement) -> XCUIElement {
        for _ in 0..<8 where !(element.exists && element.isHittable && element.frame.maxY < app.frame.maxY * 0.8) { app.swipeUp(velocity: .slow); usleep(400_000) }
        return element
    }

    @discardableResult
    private func reachDown(_ app: XCUIApplication, _ element: XCUIElement) -> XCUIElement {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeDown(velocity: .slow); usleep(400_000) }
        return element
    }

    private func back(_ app: XCUIApplication) {
        let button = app.buttons["icon back"].firstMatch
        if button.waitForExistence(timeout: 5) { button.tap() }
        sleep(2)
    }

    /// The last tile on the media screen: the one that adds a file.
    private func addTile(_ app: XCUIApplication) -> XCUIElement? {
        app.buttons.allElementsBoundByIndex.filter { ($0.value as? String ?? "").hasPrefix("ORD-") }
            .max { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
    }

    /// Settings › Wi-Fi, the switch as asked. Settings is closed again afterwards.
    private func wifi(on: Bool) {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        let row = settings.staticTexts["Wi-Fi"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "no Wi-Fi in Settings")
        row.tap()
        let toggle = settings.switches["Wi-Fi"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), "no Wi-Fi switch")
        let isOn = { (toggle.value as? String) == "1" }
        if isOn() != on { toggle.tap(); sleep(3) }
        if isOn() != on { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(3) }
        XCTAssertEqual(isOn(), on, "the Wi-Fi switch")
        sleep(4)
        settings.terminate()
    }

    private final class Box<T>: @unchecked Sendable {
        private let lock = NSLock(); private var stored: T?
        var value: T? { get { lock.lock(); defer { lock.unlock() }; return stored } set { lock.lock(); stored = newValue; lock.unlock() } }
    }

    private func currentPath() -> NWPath? {
        let monitor = NWPathMonitor(), box = Box<NWPath>()
        monitor.pathUpdateHandler = { box.value = $0 }
        monitor.start(queue: DispatchQueue(label: "path"))
        for _ in 0..<50 where box.value == nil { usleep(100_000) }
        monitor.cancel()
        return box.value
    }

    /// The HTTP status of a GET to the test server, or the error.
    private func answer(from endpoint: String) -> String {
        guard let url = URL(string: endpoint, relativeTo: URL(string: env["KABBA_BASE_URL"] ?? "")) else { return "no address" }
        let box = Box<String>()
        URLSession.shared.dataTask(with: url) { _, response, error in
            box.value = (response as? HTTPURLResponse).map { "HTTP \($0.statusCode)" } ?? "error \(error?.localizedDescription ?? "?")"
        }.resume()
        for _ in 0..<300 where box.value == nil { usleep(100_000) }
        return box.value ?? "no answer in 30 s"
    }

    /// A made-up picture: four colored quarters and its number, so it can be recognised on the server.
    private static func testPhoto(_ number: Int) -> UIImage {
        let size = CGSize(width: 1200, height: 900)
        return UIGraphicsImageRenderer(size: size).image { context in
            let colors: [UIColor] = [.init(red: 1, green: 0, blue: 0, alpha: 1), .init(red: 0, green: 0.78, blue: 0, alpha: 1),
                                     .init(red: 0, green: 0, blue: 1, alpha: 1), .init(red: 1, green: 0.86, blue: 0, alpha: 1)]
            for (i, color) in colors.enumerated() {
                color.setFill()
                context.fill(CGRect(x: CGFloat(i % 2) * 600, y: CGFloat(i / 2) * 450, width: 600, height: 450))
            }
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 380, width: 1200, height: 140))
            let words = "KABBA TEST PHOTO \(number) OF 3 - MADE UP FOR TESTING" as NSString
            words.draw(at: CGPoint(x: 40, y: 420), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 44), .foregroundColor: UIColor.black])
        }
    }

    /// Adds the three test photos with add-only access and returns the ways their time can be written ("4:21", "16:21").
    private func addTestPhotos() throws -> [String] {
        Bundle.main.bundleIdentifier.map { XCUIApplication(bundleIdentifier: $0).activate() }
        let status = Box<PHAuthorizationStatus>()
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status.value = $0 }
        for _ in 0..<30 where status.value == nil { allowSystemQuestions(); usleep(500_000) }
        XCTAssertEqual(status.value, .authorized, "adding to the photo library was not allowed")
        let when = Date()
        try PHPhotoLibrary.shared().performChangesAndWait {
            for n in 1...3 { PHAssetChangeRequest.creationRequestForAsset(from: Self.testPhoto(n)).creationDate = when }
        }
        let short = DateFormatter(), long = DateFormatter()
        short.dateFormat = "h:mm"; long.dateFormat = "HH:mm"
        print("TEST PHOTOS added at \(short.string(from: when)) / \(long.string(from: when))")
        return [short.string(from: when), long.string(from: when)]
    }

    /// In Apple's picker: one of the three test photos, found by "Photo" and its exact time, tapped by place (the picker
    /// is another process). No picture of the picker is taken. Without all three, the picker is closed and nothing is chosen.
    private func pickTestPhoto(_ app: XCUIApplication, _ times: [String], number: Int, then confirm: String) throws {
        sleep(4)
        let isTime = times.map { NSPredicate(format: "label CONTAINS[c] 'photo' AND label CONTAINS %@", $0) }
        let query = app.descendants(matching: .any).matching(NSCompoundPredicate(orPredicateWithSubpredicates: isTime))
        var found: [XCUIElement] = []
        for _ in 0..<10 {
            found = query.allElementsBoundByIndex.filter { $0.frame.width > 30 && $0.frame.height > 30 && $0.frame.width < 400 }
            if found.count >= 3 { break }
            sleep(1)
        }
        // Only the shape of the labels, never their content: digits become 9, letters x.
        let shapes = Set(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] 'photo'")).allElementsBoundByIndex.prefix(40)
            .map { $0.label.replacingOccurrences(of: "[0-9]", with: "9", options: .regularExpression).replacingOccurrences(of: "[A-Za-z]", with: "x", options: .regularExpression) })
        print("PICKER \(found.count) test photos found; label shapes \(shapes.sorted().prefix(6))")
        guard found.count >= 3 else {
            for label in ["Cancel", "Close"] where app.buttons[label].firstMatch.exists { app.buttons[label].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); break }
            throw XCTSkip("the three test photos were not found by their time; nothing was chosen")
        }
        let cell = found.sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }[number]
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: cell.frame.midX, dy: cell.frame.midY)).tap()
        let button = app.buttons[confirm].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(confirm)")
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func shoot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
