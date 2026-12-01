//
//  PriorityMaintenance1032UITests.swift
//  RentnKingUITests — the December 1, 2026 priority maintenance release (1.0.32)
//
//  Against a local Laravel seeded with PriorityMaintenance1032StagingSeed.php (synthetic orders
//  only). Every scenario signs in as the seeded driver through the DEBUG-only staging harness.
//
//    P1  Pickup: the order's delivery instructions sit directly under Load Map & Go, above the
//        gate sentence — complete (paragraphs, list lines, special characters), the customer's
//        note too, never the Billing note.
//    P2  Pickup for an order without notes: the delivery screen's "No delivery instructions" line.
//    P3  Pickup on an order whose customer has another order: only THIS order's note.
//    P4  Delivery is unchanged: Assembly Review still opens with the instructions on top, and an
//        item without options reads "No Product Options Selected".
//    Q1  Queue Line: + Tomorrow is the default and the header reads Delivery Store | Show | Type;
//        All shows the work after tomorrow, Today Only drops tomorrow; Store and Type combine with
//        Show; dismissing the sheet changes nothing; Reset + Apply restores + Tomorrow; a relaunch
//        opens on + Tomorrow again (Show is not remembered, the store is).
//
//  Env: KABBA_BASE_URL / KABBA_EMAIL / KABBA_PASSWORD; KABBA_SHOT_DIR (optional) writes PNGs.
//

import XCTest

final class PriorityMaintenance1032UITests: XCTestCase {

    private var base = "", email = "", password = ""

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        base = env["KABBA_BASE_URL"] ?? ""
        email = env["KABBA_EMAIL"] ?? "driver@pm1032.local"
        password = env["KABBA_PASSWORD"] ?? "pm1032-pass-123"
    }

    // MARK: - Pickup delivery instructions

    func testP1_pickupShowsTheDeliveryInstructionsUnderLoadMapAndGo() {
        XCTAssertFalse(base.isEmpty, "set KABBA_BASE_URL")
        let app = signedIn()
        openDriverChecklist(app, customer: "Paula Pickup", start: "Start Return")

        let heading = element(app, "driverChecklist.instructions.heading")
        XCTAssertTrue(heading.waitForExistence(timeout: 20), "the instructions card on the pickup Driver Checklist")
        XCTAssertEqual(heading.label, "Order / Delivery Instructions")
        let office = element(app, "driverChecklist.instructions.0.text")
        XCTAssertTrue(office.label.hasPrefix("Gate code #4471 — use the SIDE gate"), office.label)
        XCTAssertTrue(office.label.contains("Do NOT drive across the septic field & leach lines"), "the second paragraph")
        XCTAssertTrue(office.label.contains("- Keys in the lockbox (code 0912)"), "the list lines")
        XCTAssertTrue(office.label.contains("\"Beware of dog\""), "quotes intact")
        XCTAssertTrue(office.label.hasSuffix("the driveway is a 15% grade."), "the last paragraph is not cut off")
        XCTAssertTrue(element(app, "driverChecklist.instructions.0.byline").label.hasPrefix("Amber Office"))
        XCTAssertEqual(element(app, "driverChecklist.instructions.1.text").label, "Please latch the pasture gate behind you — horses loose.")
        XCTAssertFalse(textElement(app, "BILLING ONLY").exists, "a Billing note is not a delivery instruction")

        // Directly under Load Map & Go, above the gate sentence.
        // The button's visible title (the storyboard's tap target is larger than the drawn button).
        let go = app.staticTexts["Load Map & Go"].firstMatch
        XCTAssertTrue(go.exists, "the Load Map & Go button")
        let goFrame = go.frame
        XCTAssertGreaterThan(heading.frame.minY, goFrame.maxY - 1, "under the Load Map & Go button")
        XCTAssertLessThan(heading.frame.minY - goFrame.maxY, 60, "immediately under it")
        let gate = element(app, "driverChecklist.blocker")
        if gate.exists { XCTAssertGreaterThan(gate.frame.minY, office.frame.minY, "above the gate sentence") }
        shoot(app, "P1-pickup-instructions-under-load-map-and-go")
        app.swipeUp()
        sleep(1)
        shoot(app, "P1-pickup-instructions-scrolled")
    }

    func testP2_pickupWithoutNotesShowsTheDeliveryScreensNoneLine() {
        XCTAssertFalse(base.isEmpty, "set KABBA_BASE_URL")
        let app = signedIn()
        openDriverChecklist(app, customer: "Ned Nonotes", start: "Start Return")
        let none = element(app, "driverChecklist.instructions.none")
        XCTAssertTrue(none.waitForExistence(timeout: 20))
        XCTAssertEqual(none.label, "No delivery instructions")
        XCTAssertFalse(element(app, "driverChecklist.instructions.heading").exists, "no box when there is nothing to say")
        shoot(app, "P2-pickup-no-instructions")
    }

    func testP3_pickupShowsOnlyThisOrdersNote() {
        XCTAssertFalse(base.isEmpty, "set KABBA_BASE_URL")
        let app = signedIn()
        openDriverChecklist(app, customer: "Clara Combined", start: "Start Return")
        let text = element(app, "driverChecklist.instructions.0.text")
        XCTAssertTrue(text.waitForExistence(timeout: 20))
        XCTAssertEqual(text.label, "Leave the gate open; the owner is on site until noon.")
        XCTAssertFalse(element(app, "driverChecklist.instructions.1.text").exists)
        XCTAssertFalse(textElement(app, "OTHER CUSTOMER ONLY").exists, "another order's note never appears")
        shoot(app, "P3-pickup-only-this-orders-note")
    }

    func testP4_deliveryStillShowsInstructionsAndTheNewProductOptionsWording() {
        XCTAssertFalse(base.isEmpty, "set KABBA_BASE_URL")
        let app = signedIn()
        openDispatchCard(app, customer: "Della Delivery", start: "Start Delivery")
        XCTAssertTrue(element(app, "assemblyReview.order").waitForExistence(timeout: 20), "Start Delivery opens the Assembly Review")
        sleep(3)
        XCTAssertEqual(element(app, "assemblyReview.instructions.0.text").label, "Delivery: set the skid steer on the gravel pad by the shed.")
        let none = app.staticTexts.matching(NSPredicate(format: "label == 'No Product Options Selected'")).firstMatch
        for _ in 0..<4 where !none.exists { app.swipeUp(); usleep(600_000) }
        XCTAssertTrue(none.exists, "the approved wording under Product Options")
        XCTAssertFalse(textElement(app, "No Product Options on this line").exists, "the old wording is gone")
        shoot(app, "P4-assembly-review-delivery-instructions-and-no-product-options-selected")
    }

    // MARK: - Queue Line Show

    func testQ1_queueLineShowFilter() {
        XCTAssertFalse(base.isEmpty, "set KABBA_BASE_URL")
        var app = signedIn()
        openQueueLine(app)

        // Default: + Tomorrow — overdue, today and tomorrow; nothing later.
        expectHeader(app, store: "All", show: "+ Tomorrow", type: "All")
        expectCards(app, present: ["Quinn Overdue", "Tess Today", "Sam Storetoday", "Tom Tomorrow"], absent: ["Ada Ahead", "Fern Faraway"])
        shoot(app, "Q1-01-default-plus-tomorrow")

        // The sheet: SHOW below Type, + Tomorrow selected.
        openFilterSheet(app)
        XCTAssertTrue(element(app, "queueLineFilter.show.tomorrow").isSelected, "+ Tomorrow is selected by default")
        XCTAssertLessThan(element(app, "queueLineFilter.type.all").frame.minY, element(app, "queueLineFilter.show.all").frame.minY)
        XCTAssertLessThan(element(app, "queueLineFilter.show.all").frame.maxY, element(app, "queueLineFilter.apply").frame.minY)
        shoot(app, "Q1-02-filter-sheet-default")

        // Choose All but close without applying: nothing changes.
        tap(app, "queueLineFilter.show.all")
        tap(app, "queueLineFilter.close")
        sleep(1)
        expectHeader(app, store: "All", show: "+ Tomorrow", type: "All")

        // All: the work after tomorrow appears (Monday's rentals on a Friday).
        openFilterSheet(app)
        tap(app, "queueLineFilter.show.all")
        shoot(app, "Q1-03-filter-sheet-all-selected")
        tap(app, "queueLineFilter.apply")
        expectHeader(app, store: "All", show: "All", type: "All")
        expectCards(app, present: ["Quinn Overdue", "Tess Today", "Tom Tomorrow", "Ada Ahead", "Fern Faraway"], absent: [])
        shoot(app, "Q1-04-show-all")

        // Today Only: overdue + today; tomorrow and later drop off.
        openFilterSheet(app)
        tap(app, "queueLineFilter.show.today")
        tap(app, "queueLineFilter.apply")
        expectHeader(app, store: "All", show: "Today Only", type: "All")
        expectCards(app, present: ["Quinn Overdue", "Tess Today", "Sam Storetoday"], absent: ["Tom Tomorrow", "Ada Ahead", "Fern Faraway"])
        shoot(app, "Q1-05-show-today-only")

        // Store + Type + Show together.
        openFilterSheet(app)
        tapStore(app, name: "PM South Yard")
        tap(app, "queueLineFilter.type.store")
        tap(app, "queueLineFilter.show.all")
        tap(app, "queueLineFilter.apply")
        expectHeader(app, store: "PM South Yard", show: "All", type: "In Store")
        expectCards(app, present: ["Sam Storetoday", "Abe Aheadstore"], absent: ["Tom Tomorrow", "Tess Today", "Ada Ahead"])
        shoot(app, "Q1-06-south-in-store-all")

        // The other lanes still work under a Show choice.
        for tab in ["Staged", "Completed", "Pending"] {
            let button = app.buttons[tab].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), "\(tab) tab")
            button.tap()
            usleep(1_200_000)
        }

        // Reset + Apply: Store All, Type All, Show + Tomorrow.
        openFilterSheet(app)
        tap(app, "queueLineFilter.reset")
        XCTAssertTrue(element(app, "queueLineFilter.show.tomorrow").isSelected, "Reset restores + Tomorrow")
        tap(app, "queueLineFilter.apply")
        expectHeader(app, store: "All", show: "+ Tomorrow", type: "All")
        expectCards(app, present: ["Tom Tomorrow"], absent: ["Ada Ahead"])

        // Remembered store, not remembered Show: pick a store + All, relaunch.
        openFilterSheet(app)
        tapStore(app, name: "PM North Yard")
        tap(app, "queueLineFilter.show.all")
        tap(app, "queueLineFilter.apply")
        expectHeader(app, store: "PM North Yard", show: "All", type: "All")
        app.terminate()
        app = XCUIApplication()
        app.launch()
        clearAlerts(app)
        openQueueLine(app)
        expectHeader(app, store: "PM North Yard", show: "+ Tomorrow", type: "All")
        shoot(app, "Q1-07-relaunch-store-remembered-show-default")

        // Leave the device as it was: All stores.
        openFilterSheet(app)
        tap(app, "queueLineFilter.reset")
        tap(app, "queueLineFilter.apply")
    }

    // MARK: - Navigation

    private func openDispatchCard(_ app: XCUIApplication, customer: String, start: String) {
        let dispatch = app.buttons["home.dispatch"]
        XCTAssertTrue(dispatch.waitForExistence(timeout: 30), "Home")
        dispatch.tap()
        sleep(4)
        clearAlerts(app)
        let card = app.cells.containing(NSPredicate(format: "label CONTAINS[c] %@", customer)).firstMatch
        for _ in 0..<10 where !(card.exists && card.isHittable) { app.swipeUp(); usleep(600_000) }
        if !card.exists { dump(app, "no-card-\(customer)") }
        XCTAssertTrue(card.exists, "a Dispatch card for \(customer)")
        let button = card.staticTexts[start].firstMatch
        (button.exists ? button : card).tap()
    }

    private func openDriverChecklist(_ app: XCUIApplication, customer: String, start: String) {
        openDispatchCard(app, customer: customer, start: start)
        let title = app.navigationBars.staticTexts["Driver Checklist"].firstMatch
        if !title.waitForExistence(timeout: 20) { dump(app, "no-driver-checklist-\(customer)") }
        XCTAssertTrue(title.exists, "the Driver Checklist for \(customer)")
        sleep(3)   // the saved copy renders first; the server's answer replaces it
    }

    private func openQueueLine(_ app: XCUIApplication) {
        let entry = textElement(app, "Queue Line")
        XCTAssertTrue(entry.waitForExistence(timeout: 30), "Home screen offered no Queue Line entry")
        entry.tap()
        sleep(3)
    }

    private func openFilterSheet(_ app: XCUIApplication) {
        let icon = app.buttons["icon Filter"].firstMatch
        if icon.waitForExistence(timeout: 8) {
            icon.tap()
        } else if let btn = app.buttons.allElementsBoundByIndex.first(where: { $0.frame.minY < 110 && $0.frame.maxX > app.frame.width - 70 }) {
            btn.tap()
        } else {
            XCTFail("no filter icon in the Queue Line header")
        }
        XCTAssertTrue(element(app, "queueLineFilter.apply").waitForExistence(timeout: 10), "filter sheet did not open")
        usleep(800_000)
    }

    private func tapStore(_ app: XCUIApplication, name: String) {
        let row = app.cells.containing(NSPredicate(format: "label == %@", name)).firstMatch
        let fallback = app.staticTexts[name].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8) || fallback.exists, "store \(name) in the sheet")
        (row.exists ? row : fallback).tap()
        usleep(400_000)
    }

    private func expectHeader(_ app: XCUIApplication, store: String, show: String, type: String, timeout: TimeInterval = 15) {
        let storeLine = element(app, "queueLineFilter.storeLine"), showLine = element(app, "queueLineFilter.showLine"),
            typeLine = element(app, "queueLineFilter.typeLine")
        let ok = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Show: \(show)"), object: showLine)
        XCTWaiter().wait(for: [ok], timeout: timeout)
        XCTAssertEqual(storeLine.label, "Delivery Store: \(store)")
        XCTAssertEqual(showLine.label, "Show: \(show)")
        XCTAssertEqual(typeLine.label, "Type: \(type)")
        // Order: Delivery Store, then Show, then Type (one row, or Store above Show | Type).
        XCTAssertTrue(storeLine.frame.maxX <= showLine.frame.minX + 1 || storeLine.frame.maxY <= showLine.frame.minY + 1)
        XCTAssertLessThan(showLine.frame.minX, typeLine.frame.minX)
    }

    private func expectCards(_ app: XCUIApplication, present: [String], absent: [String]) {
        sleep(2)
        for name in present {
            let card = textElement(app, name)
            for _ in 0..<6 where !card.exists { app.swipeUp(); usleep(500_000) }
            XCTAssertTrue(card.waitForExistence(timeout: 15), "card \(name) should be on the board")
        }
        for _ in 0..<6 { app.swipeDown(); usleep(200_000) }
        for name in absent {
            var seen = textElement(app, name).exists
            for _ in 0..<6 where !seen { app.swipeUp(); usleep(400_000); seen = textElement(app, name).exists }
            XCTAssertFalse(seen, "card \(name) should not be on the board")
            for _ in 0..<6 { app.swipeDown(); usleep(200_000) }
        }
    }

    private func tap(_ app: XCUIApplication, _ id: String) {
        let el = element(app, id)
        XCTAssertTrue(el.waitForExistence(timeout: 8), "no \(id)")
        el.tap()
        usleep(400_000)
    }

    private func signedIn() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-KabbaBaseURL", base, "-KabbaCompanyCode", "KABBA", "-KabbaEmail", email, "-KabbaPassword", password]
        app.launch()
        let login = app.buttons["login.button"]
        XCTAssertTrue(login.waitForExistence(timeout: 40), "staging Login screen did not appear")
        login.tap()
        let deadline = Date().addingTimeInterval(60)
        var lastTap = Date()
        while Date() < deadline, login.exists {
            usleep(400_000)
            if login.exists, Date().timeIntervalSince(lastTap) > 6 { login.tap(); lastTap = Date() }
        }
        XCTAssertFalse(login.exists, "still on the Login screen after sign-in")
        clearAlerts(app)
        return app
    }

    private func clearAlerts(_ app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            var tapped = false
            for host in [springboard, app] {
                for label in ["Not Now", "Allow While Using App", "Allow", "OK"] where host.buttons[label].firstMatch.exists {
                    host.buttons[label].firstMatch.tap(); tapped = true; break
                }
            }
            if !tapped { break }
            usleep(800_000)
        }
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func textElement(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func dump(_ app: XCUIApplication, _ tag: String) {
        print("┏━━ DUMP[\(tag)] ━━━━━━━━━━━━━━━━━━━━━━━━")
        print(app.debugDescription)
        print("┗━━ END DUMP[\(tag)] ━━━━━━━━━━━━━━━━━━━━")
        shoot(app, tag)
    }

    private func shoot(_ app: XCUIApplication, _ tag: String) {
        let shot = app.screenshot()
        if let dir = ProcessInfo.processInfo.environment["KABBA_SHOT_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(tag).png"))
        }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = tag
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
