//
//  LightLook1034UITests.swift
//  RentnKingUITests — the light look of 1.0.34 on the real screens (2026-12-20)
//
//  A picture of every screen, and what the new controls must and must not do: the pills filter as
//  the old buttons did, Directions starts nothing, Resume is only a name.
//  The same LOCAL Laravel with invented data as ReleaseReview1034UITests. Never a company server.
//
//    testA  a driver's delivery: Dispatch, Assembly Review, Driver Checklist, the call, On My Way, the order, exceptions
//    testB  the return road
//    testC  Queue Line, Schedule, Orders
//    testD  CRM, Suppliers, Equipment Audit, Equipment, Settings, Time Clock
//
//  Env (runner): KABBA_BASE_URL, KABBA_PASSWORD, KABBA_SHOT_DIR (optional), KABBA_CARDS (see ReleaseReview1034UITests).
//

import XCTest

final class LightLook1034UITests: XCTestCase {

    private var env: [String: String] = [:]

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        // Xcode hands "http://" to a phone as "http:/": put back what was written.
        env = ProcessInfo.processInfo.environment.mapValues {
            $0.replacingOccurrences(of: "http:/+", with: "http://", options: .regularExpression)
        }
    }

    // MARK: - The delivery

    func testA_delivery() {
        let app = signIn()
        shoot("a01-home")
        tap(app.buttons["home.dispatch"])
        sleep(5)
        shoot("a02-dispatch-all")

        // Directions shows the way and starts nothing.
        let first = app.buttons["dispatch.job.start"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        let before = first.label
        let directions = app.buttons["dispatch.job.directions"].firstMatch
        if directions.isEnabled {
            directions.tap()
            sleep(4)
            shoot("a03-directions")
            app.activate()
            sleep(2)
            if app.alerts.buttons["OK"].exists { app.alerts.buttons["OK"].tap() }
            XCTAssertEqual(app.buttons["dispatch.job.start"].firstMatch.label, before, "looking at the way does not start the job")
        }

        tap(app.buttons["dispatch.type.deliveries"])
        sleep(4)
        shoot("a04-dispatch-deliveries")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier == 'dispatch.job.start' AND label CONTAINS 'Return'")).firstMatch.exists, "deliveries only")
        tap(app.buttons["dispatch.day.today"])
        sleep(4)
        shoot("a05-dispatch-today")
        tap(app.buttons["dispatch.day.all"])
        sleep(4)

        openJob(app, card: 0)
        sleep(2)
        shoot("a06-after-start")
        if element(app, "assemblyReview.order").exists {
            shoot("a07-assembly-review")
            app.swipeUp(); sleep(1)
            shoot("a08-assembly-review-end")
            app.swipeDown(); sleep(1)
            confirmUnits(app)
            shoot("a09-assembly-go")
            let go = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assembly.' AND identifier ENDSWITH '.continue'")).firstMatch
            if go.exists { tap(go) }
            sleep(4)
        }
        shoot("a10-driver-checklist")
        app.swipeUp(); sleep(1)
        shoot("a11-driver-checklist-end")
        app.swipeDown(); sleep(1)

        callCustomer(app, "a1")
        app.swipeUp(); sleep(1)
        shoot("a18-driver-checklist-ready")
    }

    /// After testA_delivery: the same job continues (Resume), leaves, arrives, and ends at its exceptions.
    func testA2_departure() {
        let app = signIn()
        tap(app.buttons["home.dispatch"])
        sleep(5)
        shoot("a20-dispatch-resume")
        // Needs a machine without damage: Kabba refuses any other departure (EquipmentDamageUITests).
        // KABBA_DEPART_CARD picks another job when the first one's machine is damaged on that server.
        openJob(app, card: Int(env["KABBA_DEPART_CARD"] ?? "") ?? 0)
        if element(app, "assemblyReview.order").exists {
            confirmUnits(app)
            tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assembly.' AND identifier ENDSWITH '.continue'")).firstMatch)
            sleep(4)
        }
        callCustomer(app, "a3")
        shoot("a21-driver-checklist")
        depart(app, "a22")
        leaveMaps(app)
        let complete = text(app, "Next Mission")
        for _ in 0..<4 where !(complete.exists && app.frame.insetBy(dx: 0, dy: 40).contains(complete.frame)) { app.swipeUp(); usleep(700_000) }
        guard complete.exists else { return XCTFail("the order has no Next Mission button") }
        complete.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(3)
        shoot("a26-exceptions")
        XCTAssertTrue(app.buttons["Back to Order"].exists || text(app, "Back to Order").exists, "the missing work is listed")
        let reason = text(app, "Select reason")
        if reason.exists, reason.isHittable { reason.tap(); sleep(1); shoot("a27-exception-reasons") }
    }

    private func confirmUnits(_ app: XCUIApplication) {
        for _ in 0..<6 {
            let open = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assembly.' AND identifier ENDSWITH '.available' AND value == 'not confirmed'")).firstMatch
            guard open.exists else { break }
            open.tap(); sleep(1)
        }
    }

    /// The three steps are walked once; a call that is already confirmed opens one step to review.
    private func callCustomer(_ app: XCUIApplication, _ tag: String) {
        let address = element(app, "driverChecklist.call.step.address")
        guard address.exists, !text(app, "Call confirmed").exists else { return }
        address.tap(); sleep(2)
        shoot("\(tag)2-call-address")
        tap(app.buttons["callWizard.primary"]); sleep(2)
        shoot("\(tag)3-call-equipment")
        tap(app.buttons["callWizard.primary"]); sleep(2)
        shoot("\(tag)4-call-unloading")
        let other = app.buttons["callWizard.situation.other"]
        if other.exists { other.tap(); sleep(1); shoot("\(tag)5-call-other") }
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'callWizard.situation.'")).firstMatch)
        sleep(1)
        shoot("\(tag)6-call-chosen")
        tap(app.buttons["callWizard.primary"]); sleep(3)
        shoot("\(tag)7-driver-checklist-called")
    }

    /// Load Map & Go, On My Way, the way again, Arrived, the order.
    private func depart(_ app: XCUIApplication, _ tag: String) {
        let go = app.staticTexts["Load Map & Go"].firstMatch
        // A clear button lies over the words, so the words are never "hittable": the tap goes to their place.
        for _ in 0..<4 where !(go.exists && app.frame.insetBy(dx: 0, dy: 60).contains(go.frame)) { app.swipeUp(); usleep(700_000) }
        guard go.exists else { return XCTFail("no Load Map & Go") }
        go.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(5)
        leaveMaps(app)
        shoot("\(tag)-on-my-way")
        // The green button's own words (a clear button lies over them): exactly "Arrived".
        let arrived = app.staticTexts.matching(NSPredicate(format: "label == 'Arrived'")).firstMatch
        XCTAssertTrue(arrived.exists, "the On My Way screen offers Arrived")
        arrived.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(5)
        XCTAssertTrue(element(app, "orderDetails.checklist.delivery").waitForExistence(timeout: 20), "Arrived opens the order")
        shoot("\(tag)b-arrived-order")
    }

    private func leaveMaps(_ app: XCUIApplication) {
        app.activate()
        sleep(2)
        if app.alerts.buttons["OK"].exists { shoot("a23-no-way-found"); app.alerts.buttons["OK"].tap(); sleep(1) }
    }

    /// The order of a job that is already at the customer's site, its exceptions and its media.
    func testB_theOrder() {
        let app = signIn()
        tap(app.buttons["home.dispatch"])
        sleep(5)
        openJob(app, card: 1)
        XCTAssertTrue(element(app, "orderDetails.checklist.delivery").waitForExistence(timeout: 30), "the order")
        sleep(2)
        shoot("b01-order")
        XCTAssertFalse(app.buttons["+View Billing"].exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Delivery Arrived'")).firstMatch.exists)
        app.swipeUp(); sleep(1)
        shoot("b02-order-end")
        let complete = text(app, "Next Mission")
        if complete.exists, complete.isHittable {
            complete.tap(); sleep(2)
            shoot("b03-exceptions")
            let reason = app.buttons["Select reason"].firstMatch
            if reason.exists { reason.tap(); sleep(1); shoot("b04-exception-reasons"); if app.buttons["Cancel"].firstMatch.exists { app.buttons["Cancel"].firstMatch.tap() } }
            sleep(1)
            if app.buttons["Back to Order"].exists { app.buttons["Back to Order"].tap() }
            sleep(2)
        }
        let media = text(app, "Photo/Video Deliv")
        if media.exists { media.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(3); shoot("b05-media"); back(app) }
        let checklist = element(app, "orderDetails.checklist.delivery")
        if checklist.exists { checklist.tap(); sleep(4); shoot("b06-checklist"); app.swipeUp(); sleep(1); shoot("b07-checklist-end"); back(app) }
    }

    func testB2_return() {
        let app = signIn()
        tap(app.buttons["home.dispatch"])
        sleep(5)
        tap(app.buttons["dispatch.type.returns"])
        sleep(4)
        shoot("b10-dispatch-returns")
        let start = app.buttons["dispatch.job.start"].firstMatch
        guard start.waitForExistence(timeout: 10) else { return }
        XCTAssertTrue(start.label.hasSuffix(" Return"), start.label)
        start.tap(); sleep(4)
        shoot("b11-return-checklist")
        app.swipeUp(); sleep(1)
        shoot("b12-return-checklist-end")
    }

    // MARK: - The yard and the office

    func testC_boards() {
        let app = signIn(as: "master@edm.test")
        shoot("c00-home")
        tap(app.buttons["home.queueLine"]); sleep(4)
        shoot("c01-queue-pending")
        for stage in ["Staged", "Completed"] {
            tap(app.buttons["queueLine.stage.\(stage)"]); sleep(3)
            shoot("c02-queue-\(stage.lowercased())")
        }
        filterPanel(app, "c03-queue-filter")
        back(app)
        if app.buttons["home.schedule"].exists {
            tap(app.buttons["home.schedule"]); sleep(4)
            shoot("c04-schedule")
            for pill in ["schedule.transport.truck", "schedule.transport.store", "schedule.transport.all", "schedule.day.all"] {
                tap(app.buttons[pill]); sleep(3)
                XCTAssertTrue(app.buttons[pill].isSelected, pill)
                shoot("c05-\(pill)")
            }
            filterPanel(app, "c06-schedule-filter")
            back(app)
        }
        if app.buttons["home.orders"].exists {
            tap(app.buttons["home.orders"]); sleep(5)
            shoot("c07-orders")
            filterPanel(app, "c08-orders-filter")
            app.tables.cells.firstMatch.tap(); sleep(4)
            shoot("c09-order")
            app.swipeUp(); sleep(1)
            shoot("c10-order-end")
        }
    }

    func testD_everythingElse() {
        let app = signIn(as: "master@edm.test")
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home.'")).allElementsBoundByIndex.map(\.identifier)
        print("TILES", tiles)
        for id in tiles where !["home.dispatch", "home.queueLine", "home.schedule", "home.orders"].contains(id) {
            let name = id.replacingOccurrences(of: "home.", with: "")
            let tile = app.buttons[id]
            for _ in 0..<3 where !tile.isHittable { app.swipeUp() }
            tap(tile); sleep(4)
            shoot("d-\(name)-1")
            let cell = app.tables.cells.firstMatch.exists ? app.tables.cells.firstMatch : app.collectionViews.cells.firstMatch
            if cell.exists, cell.isHittable {
                cell.tap(); sleep(3)
                shoot("d-\(name)-2")
                app.swipeUp(); sleep(1)
                shoot("d-\(name)-3")
            }
            for _ in 0..<5 where !app.buttons["home.dispatch"].exists { back(app) }
            if !app.buttons["home.dispatch"].exists { app.terminate(); app.launch(); sleep(5) }
        }
        for index in 1..<app.tabBars.buttons.count {
            app.tabBars.buttons.element(boundBy: index).tap(); sleep(3)
            shoot("d-tab-\(index)")
        }
    }

    /// Build 1024: Settings and the sign-in screen open the published privacy policy in Safari, where it
    /// needs no sign-in, and the way back returns to the same screen. Ends signed out.
    func testE_privacyPolicy() {
        var app = env["KABBA_APP_ID"].map { XCUIApplication(bundleIdentifier: $0) } ?? XCUIApplication()
        app.launch()
        // Signed in already (an earlier run stopped before signing out)? Then start from Settings.
        if !(app.tabBars.firstMatch.waitForExistence(timeout: 15) && !app.buttons["login.button"].exists) {
            app = signIn(as: "master@edm.test")
        }
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap(); sleep(3)
        shoot("e1-settings")
        tap(app.buttons["settings.privacyPolicy"])
        expectThePublishedPolicy(app, shot: "e2-settings-policy")
        XCTAssertTrue(app.buttons["settings.privacyPolicy"].waitForExistence(timeout: 10), "back on Settings")

        tap(app.buttons["settings.logout"])
        tap(app.alerts.buttons["Logout"].firstMatch)
        let link = app.buttons["login.privacyPolicy"]
        XCTAssertTrue(link.waitForExistence(timeout: 20), "signed out: the sign-in screen with its link")
        shoot("e3-login")
        tap(link)
        expectThePublishedPolicy(app, shot: "e4-login-policy")
        XCTAssertTrue(app.buttons["login.privacyPolicy"].waitForExistence(timeout: 10), "back on the sign-in screen")
        shoot("e5-login-again")
    }

    private func expectThePublishedPolicy(_ app: XCUIApplication, shot: String, file: StaticString = #filePath, line: UInt = #line) {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20), "Safari opened", file: file, line: line)
        // The page's own words; a sign-in page has none of them.
        let words = NSPredicate(format: "label CONTAINS[c] 'Information We Collect' OR label CONTAINS[c] 'Last updated' OR label CONTAINS[c] 'Effective Date'")
        let found = safari.descendants(matching: .any).matching(words).firstMatch.waitForExistence(timeout: 40)
        sleep(2)
        shoot(shot)
        XCTAssertTrue(found, "the privacy policy did not show", file: file, line: line)
        let address = NSPredicate(format: "value CONTAINS[c] 'kabba.ai' OR label CONTAINS[c] 'kabba.ai'")
        XCTAssertTrue(safari.descendants(matching: .any).matching(address).firstMatch.exists, "the address is kabba.ai", file: file, line: line)
        // Back as a person goes back: iOS's "◀ KABBA.AI" link at the top left, else the app switcher.
        let breadcrumb = safari.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Return to' OR label == 'KABBA.AI' OR label == 'RentnKing'")).firstMatch
        print("BACK", breadcrumb.exists ? breadcrumb.debugDescription.prefix(160) : "no back link; activating the app")
        if breadcrumb.exists, breadcrumb.isHittable { breadcrumb.tap() } else { app.activate() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "back in the app", file: file, line: line)
        sleep(2)
    }

    // MARK: - Steps

    private func openJob(_ app: XCUIApplication, card index: Int) {
        let cards = (env["KABBA_CARDS"] ?? "").split(separator: ",").map(String.init)
        guard index < cards.count else { return XCTFail("set KABBA_CARDS") }
        let card = app.cells.containing(NSPredicate(format: "label CONTAINS %@", cards[index])).firstMatch
        for _ in 0..<10 where !(card.exists && card.buttons["dispatch.job.start"].firstMatch.isHittable) { app.swipeUp(); usleep(600_000) }
        XCTAssertTrue(card.exists, "no Dispatch card \(cards[index])")
        card.buttons["dispatch.job.start"].firstMatch.tap()
        sleep(4)
    }

    private func filterPanel(_ app: XCUIApplication, _ name: String) {
        let filter = app.buttons["icon Filter"].firstMatch
        guard filter.exists else { return }
        filter.tap(); sleep(2)
        shoot(name)
        for label in ["icon close", "icon closeSmall", "Close", "Cancel", "Apply"] where app.buttons[label].firstMatch.exists {
            app.buttons[label].firstMatch.tap(); sleep(2); return
        }
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.95)).tap()
        sleep(2)
    }

    private func signIn(as email: String = "driver@edm.test") -> XCUIApplication {
        let base = env["KABBA_BASE_URL"] ?? ""
        XCTAssertTrue(base.contains("localhost") || base.contains("127.0.0.1") || base.contains("://192.168."), "a test server on this computer or its own network only")
        // On a phone the walk drives the separate test copy ("Kabba TEST"), never the real app.
        let app = env["KABBA_APP_ID"].map { XCUIApplication(bundleIdentifier: $0) } ?? XCUIApplication()
        app.launchArguments += ["-KabbaBaseURL", base, "-KabbaCompanyCode", "KABBA", "-KabbaEmail", email, "-KabbaPassword", env["KABBA_PASSWORD"] ?? ""]
        app.launch()
        let login = app.buttons["login.button"]
        XCTAssertTrue(login.waitForExistence(timeout: 60))
        shoot("a00-login")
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

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func text(_ app: XCUIApplication, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", value)).firstMatch
    }

    private func tap(_ element: XCUIElement, wait: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        guard element.waitForExistence(timeout: wait) else { return XCTFail("\(element) did not appear", file: file, line: line) }
        element.tap()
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
