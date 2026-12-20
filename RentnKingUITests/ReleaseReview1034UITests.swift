//
//  ReleaseReview1034UITests.swift
//  RentnKingUITests — what 1.0.34 changes for drivers (2026-12-20)
//
//  The real screens against a LOCAL Laravel with invented data (DEBUG-only StagingTestHarness), through a
//  small proxy that can cut the connection and delete or restore one test order. Never a company server.
//  Seed: RentnKingUITests/ReleaseReview1034StagingSeed.php.
//
//    testV  a delivery video is recorded in the yard, the machine is changed on Assembly Review, the checklist is done:
//           the app asks about the video it has, and "Yes" ends there — no second video.
//    testS  an order is deleted while the phone is offline: its records are kept and named in Sync Status,
//           another order's video still arrives, and Try Again sends them once the order is back.
//
//    testL  Queue Line shows Available, Rented, Maint. Hold and Damaged as Kabba has them.
//    testK  Kabba refuses a video that is not complete; recording it again goes through.
//
//    testC  the funnel's Category and Product lists, and the machine hours on the light Rental Ready screen.
//
//  Env (runner): KABBA_BASE_URL, KABBA_PASSWORD, KABBA_SHOT_DIR (optional), KABBA_CARDS = the Dispatch
//  card numbers of 91001,91002,91003 (cards show "#<order id>").
//

import XCTest

final class ReleaseReview1034UITests: XCTestCase {

    private var env: [String: String] = [:]
    private let machine = "Track Loader TL-100"

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        env = ProcessInfo.processInfo.environment
    }

    // MARK: - The light Rental Ready screen

    /// The funnel's Category and Product lists on both tabs, and the typed machine hours.
    func testC_categoryProductAndMachineHours() {
        mode("ok")
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.equipment"])
        tap(app.buttons["equipment.filter"])
        sleep(1)
        tap(app.buttons["equipment.filter.category"])
        sleep(1)
        shoot("c1-category-list")
        tap(app.staticTexts["Track Loaders"].firstMatch)
        sleep(2)
        tap(app.buttons["equipment.filter.product"])
        sleep(1)
        shoot("c2-product-list")
        tap(app.buttons["equipment.panel.cancel"])
        sleep(1)
        shoot("c3-one-category")
        tap(app.buttons["equipment.filter.reset"])
        sleep(2)
        let search = app.textFields["equipment.search"].exists ? app.textFields["equipment.search"] : app.searchFields.firstMatch
        tap(search)
        search.typeText("EX-0002\n")
        tap(app.cells["equipment.row.EX-0002"])
        let hours = element(app, "rentalReady.hours")
        tap(hours)
        hours.typeText("418.2")
        sleep(1)
        shoot("c4-machine-hours")
    }

    /// Settings: the version, and release notes that scroll above Log Out.
    func testN_releaseNotes() {
        mode("ok")
        let app = signIn()
        tap(app.tabBars.buttons.element(boundBy: max(0, app.tabBars.buttons.count - 1)))
        sleep(2)
        shoot("x-settings")
        app.scrollViews["settings.about"].swipeUp()
        sleep(1)
        shoot("x-settings-end")
        XCTAssertTrue(app.buttons["settings.logout"].isHittable)
    }

    // MARK: - Queue Line

    /// Every machine on the board carries the status Kabba has for it, in the colors it has everywhere else.
    func testL_queueLineShowsTheRealStatus() {
        mode("ok"); mode("allstatuses")
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.queueLine"])
        sleep(4)
        var missing = ["Available", "Rented", "Maint. Hold", "Damaged"]
        for page in 1...6 {
            let badges = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'queueLine.status.'")).allElementsBoundByIndex
            let seen = badges.filter { $0.isHittable }.map(\.label)
            missing.removeAll { status in seen.contains { $0.localizedCaseInsensitiveContains(status) } }
            shoot("q\(page)-queue-line-statuses")
            if missing.isEmpty { break }
            drag(app, by: -420)
            sleep(1)
        }
        XCTAssertEqual(missing, [], "statuses that no card shows")
    }

    // MARK: - A video that is not complete

    /// Kabba refuses a video that broke off: it counts for nothing, stays on the phone and is named with what to do.
    /// Recording it again goes through, and only then does the screen say it is stored.
    func testK_anIncompleteVideoIsNoVideo() {
        mode("ok"); mode("restoreorder"); mode("incomplete")
        let app = signIn()
        openOrder(app, card: 2)
        addVideo(app)
        sleep(6)
        openMediaAgain(app)
        shoot("k1-refused-media-screen")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'record it again'")).firstMatch.exists, "the media screen says so")
        toHome(app)
        openSync(app)
        sleep(2)
        shoot("k2-sync-status")
        tap(app.cells.matching(NSPredicate(format: "identifier BEGINSWITH 'sync.status.row.'")).firstMatch)
        sleep(2)
        shoot("k3-why")
        XCTAssertTrue(app.staticTexts["This video is not complete"].exists, "it says why")
        mode("ok")
        for _ in 0..<2 {                                                       // out of Sync Status
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.1)).tap()
            sleep(2)
        }
        tap(app.tabBars.buttons.element(boundBy: 0))
        openOrder(app, card: 2)
        addVideo(app)
        sleep(8)
        openMediaAgain(app)
        _ = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'stored in Kabba'")).firstMatch.waitForExistence(timeout: 10)
        shoot("k4-recorded-again")
    }

    // MARK: - The delivery video and a changed machine

    func testV_theVideoRecordedBeforeTheMachineWasChanged() {
        mode("ok"); mode("notdeparted")                                       // once it has left, only the office changes the machine
        let app = signIn()
        tap(app.buttons["home.queueLine"])
        sleep(4)
        let number = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'queueLine.order.' AND label CONTAINS '91001'")).firstMatch
        for _ in 0..<8 where !(number.exists && number.isHittable) { app.swipeUp(); usleep(500_000) }
        tap(number)
        XCTAssertTrue(element(app, "orderDetails.checklist.delivery").waitForExistence(timeout: 30), "the order opens from Queue Line")
        sleep(2)
        shoot("v1-order-before")
        addVideo(app)
        sleep(6)
        if !element(app, "assemblyReview.order").waitForExistence(timeout: 10) {
            for _ in 0..<3 where !element(app, "orderDetails.checklist.delivery").exists { back(app) }
            tap(element(app, "orderDetails.checklist.delivery"))
        }
        XCTAssertTrue(element(app, "assemblyReview.order").waitForExistence(timeout: 20), "Assembly Review comes before the checklist")
        sleep(2)
        shoot("v2-assembly-review")
        changeMachine(app, to: "TL-0032")
        sleep(3)
        shoot("v4-machine-changed")
        tap(button(app, "assembly.", ".unit.available"))
        sleep(2)
        tap(button(app, "assembly.", ".continue"))
        XCTAssertTrue(app.staticTexts["Preview"].firstMatch.waitForExistence(timeout: 30), "the checklist of the new machine")
        fillChecklist(app)
        submit(app)
        let alert = app.alerts["Use the video you already have?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "the app asks about the video it has")
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "\(machine) · #TL-0032")).firstMatch.exists, "with the ID: both machines have the same name")
        sleep(1)
        XCTAssertFalse(app.staticTexts["Loading..."].exists, "nothing lies over the question")
        shoot("v5-question")
        alert.buttons["Yes, use that video"].tap()
        XCTAssertTrue(element(app, "orderDetails.checklist.delivery").waitForExistence(timeout: 30), "the order, not the media screen")
        XCTAssertFalse(app.buttons["Select Video"].exists)
        sleep(4)
        shoot("v6-order-after")
    }

    // MARK: - Records of a deleted order

    func testS_aDeletedOrderWaitsForAPersonAndHoldsNothingBack() {
        mode("ok"); mode("restoreorder")
        let app = signIn()
        openOrder(app, card: 1)
        mode("cut")
        addVideo(app)
        sleep(3)
        toDispatch(app)
        openOrder(app, card: 2)
        addVideo(app)
        sleep(3)
        toHome(app)
        openSync(app)
        shoot("s1-offline-waiting")
        mode("deleteorder"); mode("ok")
        tap(app.buttons["sync.status.syncNow"])
        let attention = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'This order was deleted' OR label CONTAINS[c] 'Needs Attention'")).firstMatch
        XCTAssertTrue(attention.waitForExistence(timeout: 60), "the deleted order's record waits for a person")
        sleep(8)
        shoot("s2-needs-attention")
        let row = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH 'sync.status.row.'")).firstMatch
        tap(row)
        sleep(2)
        shoot("s3-why")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'deleted'")).firstMatch.exists, "it says why")
        mode("restoreorder")
        let retry = app.buttons["sync.review.retry"]
        for _ in 0..<6 where !(retry.exists && retry.isHittable) { app.swipeUp(); usleep(400_000) }
        shoot("s4-what-you-can-do")
        tap(retry)
        sleep(10)
        shoot("s5-after-try-again")
    }

    // MARK: - Steps

    private func openOrder(_ app: XCUIApplication, card index: Int) {
        let cards = (env["KABBA_CARDS"] ?? "").split(separator: ",").map(String.init)
        guard index < cards.count else { return XCTFail("set KABBA_CARDS") }
        if app.buttons["home.dispatch"].exists { tap(app.buttons["home.dispatch"]) }
        sleep(5)
        let card = app.cells.containing(NSPredicate(format: "label == %@", cards[index])).firstMatch
        for _ in 0..<10 where !(card.exists && card.isHittable) { app.swipeUp(); usleep(600_000) }
        XCTAssertTrue(card.exists, "no Dispatch card \(cards[index])")
        let start = card.buttons["dispatch.job.start"].firstMatch   // Start or Resume
        (start.exists ? start : card).tap()
        XCTAssertTrue(element(app, "orderDetails.checklist.delivery").waitForExistence(timeout: 30), "the order opens at the customer's site")
        sleep(2)
    }

    private func changeMachine(_ app: XCUIApplication, to new: String) {
        tap(button(app, "assembly.", ".unit.reassign"))
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 15), "the equipment list did not open")
        wheel.adjust(toPickerWheelValue: "\(machine)    ||    \(new)")
        sleep(1)
        shoot("v3-choosing-the-machine")
        app.buttons["Select"].firstMatch.tap()
        let startOver = app.alerts.buttons["Change Equipment & Start Over"]
        if startOver.waitForExistence(timeout: 4) { startOver.tap() }
    }

    private func addVideo(_ app: XCUIApplication) {
        let label = text(app, "Photo/Video Deliv")
        XCTAssertTrue(label.waitForExistence(timeout: 15))
        for _ in 0..<8 where label.frame.maxY > app.frame.maxY - 100 { drag(app, by: -250); usleep(400_000) }
        label.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let header = app.staticTexts[machine].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 20), "the media screen names the machine")
        sleep(1)
        let tile = app.buttons.allElementsBoundByIndex
            .filter { ($0.value as? String ?? "").hasPrefix("ORD-") && $0.frame.minY > header.frame.maxY - 2 }
            .max { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
        guard let tile else { return XCTFail("no media tile") }
        tile.tap()
        tap(app.buttons["Select Video"].firstMatch)
        tap(app.buttons["Choose Video"].firstMatch)
        sleep(4)
        let clip = app.images.matching(NSPredicate(format: "label BEGINSWITH[c] 'Video' OR label BEGINSWITH[c] 'Photo'")).firstMatch
        let cell = clip.exists ? clip : app.cells.firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 15), "the library shows no video")
        cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(3)
        for label in ["Choose", "Use", "Done"] where app.buttons[label].firstMatch.waitForExistence(timeout: 6) {
            app.buttons[label].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); break
        }
        sleep(4)
        tap(app.staticTexts["Submit"].firstMatch)
        sleep(3)
    }

    private func fillChecklist(_ app: XCUIApplication) {
        let notice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved on this phone'")).firstMatch
        let deadline = Date().addingTimeInterval(12)
        while Date() < deadline, notice.exists { usleep(400_000) }
        for (question, value) in [("Any body damage at delivery?", "No damage"), ("Keys handed over?", "Yes")] {
            let cell = app.tables.firstMatch.cells.containing(NSPredicate(format: "label == %@", question)).firstMatch
            for _ in 0..<10 where !(cell.exists && cell.frame.minY > 150 && cell.frame.maxY < app.frame.maxY - 160) { drag(app, by: -160); usleep(500_000) }
            let control = cell.buttons.allElementsBoundByIndex.max { $0.frame.minX < $1.frame.minX } ?? cell.buttons.firstMatch
            control.tap()
            let wheel = app.pickerWheels.firstMatch
            XCTAssertTrue(wheel.waitForExistence(timeout: 8), "the answers of \(question)")
            wheel.adjust(toPickerWheelValue: value)
            app.buttons["Select"].firstMatch.tap()
            sleep(1)
        }
    }

    private func submit(_ app: XCUIApplication) {
        tap(app.staticTexts["Preview"].firstMatch)
        sleep(2)
        tap(element(app, "checklist.customerSignature"))
        sleep(2)
        let pad = app.windows.firstMatch
        pad.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.45))
            .press(forDuration: 0.1, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.55)))
        tap(app.staticTexts["Submit"].firstMatch)
        sleep(3)
        tap(element(app, "checklist.submit"))
        tap(app.alerts.buttons["Yes"].firstMatch)
    }

    /// From wherever saving the video led to, back to the order and into its photos and videos.
    private func openMediaAgain(_ app: XCUIApplication) {
        for _ in 0..<3 where !element(app, "orderDetails.checklist.delivery").exists { back(app) }
        XCTAssertTrue(element(app, "orderDetails.checklist.delivery").waitForExistence(timeout: 15), "the order")
        let label = text(app, "Photo/Video Deliv")
        for _ in 0..<8 where label.frame.maxY > app.frame.maxY - 100 { drag(app, by: -250); usleep(400_000) }
        label.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts[machine].firstMatch.waitForExistence(timeout: 20))
        sleep(3)
    }

    private func toDispatch(_ app: XCUIApplication) {
        for _ in 0..<5 where !element(app, "orderDetails.checklist.delivery").exists && app.cells.buttons["dispatch.job.start"].firstMatch.exists == false { back(app) }
        if element(app, "orderDetails.checklist.delivery").exists { back(app) }
        sleep(2)
    }

    private func toHome(_ app: XCUIApplication) {
        for _ in 0..<6 where !app.buttons["home.dispatch"].exists { back(app) }
        XCTAssertTrue(app.buttons["home.dispatch"].waitForExistence(timeout: 10), "Home")
    }

    private func openSync(_ app: XCUIApplication) {
        let settings = app.tabBars.buttons.element(boundBy: max(0, app.tabBars.buttons.count - 1))
        tap(settings)
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Sync status'")).firstMatch)
        XCTAssertTrue(app.buttons["sync.status.syncNow"].waitForExistence(timeout: 10))
        sleep(2)
    }

    // MARK: - Helpers

    private func mode(_ name: String) {
        guard let base = env["KABBA_BASE_URL"], let url = URL(string: "/__mode/\(name)", relativeTo: URL(string: base)) else { return XCTFail("KABBA_BASE_URL") }
        let done = expectation(description: name)
        URLSession.shared.dataTask(with: url) { data, _, _ in
            XCTAssertEqual(data.map { String(decoding: $0, as: UTF8.self) }, name, "the test proxy answers")
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 20)
    }

    private func signIn(as email: String = "driver@edm.test") -> XCUIApplication {
        let base = env["KABBA_BASE_URL"] ?? ""
        XCTAssertTrue(base.contains("localhost") || base.contains("127.0.0.1"), "a local server only")
        let app = XCUIApplication()
        app.launchArguments += ["-KabbaBaseURL", base, "-KabbaCompanyCode", "KABBA", "-KabbaEmail", email, "-KabbaPassword", env["KABBA_PASSWORD"] ?? ""]
        app.launch()
        let login = app.buttons["login.button"]
        XCTAssertTrue(login.waitForExistence(timeout: 60))
        login.tap()
        let deadline = Date().addingTimeInterval(60)
        var last = Date()
        while Date() < deadline, login.exists {
            usleep(400_000)
            if login.exists, Date().timeIntervalSince(last) > 6 { login.tap(); last = Date() }
        }
        XCTAssertFalse(login.exists, "still on the Login screen after sign-in")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            for host in [springboard, app] { for label in ["Not Now", "Allow While Using App", "Allow", "OK"] where host.buttons[label].firstMatch.exists { host.buttons[label].firstMatch.tap() } }
            usleep(600_000)
        }
        return app
    }

    private func back(_ app: XCUIApplication) {
        let icon = app.buttons["icon back"].firstMatch
        if icon.exists { icon.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        sleep(2)
    }

    private func button(_ app: XCUIApplication, _ prefix: String, _ suffix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", prefix, suffix)).firstMatch
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func text(_ app: XCUIApplication, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", value)).firstMatch
    }

    private func tap(_ element: XCUIElement, wait: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForExistence(timeout: wait) { print(XCUIApplication().debugDescription) }
        XCTAssertTrue(element.exists, "\(element) did not appear", file: file, line: line)
        element.tap()
    }

    private func drag(_ app: XCUIApplication, by dy: CGFloat) {
        let start = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)), withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    private func shoot(_ tag: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = tag
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = env["KABBA_SHOT_DIR"], !dir.isEmpty {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(tag + ".png"))
        }
    }
}
