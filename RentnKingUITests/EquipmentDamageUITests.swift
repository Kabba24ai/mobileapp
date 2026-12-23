//
//  EquipmentDamageUITests.swift
//  RentnKingUITests — Equipment: Rental Ready and Damages (2026-12-18)
//
//  Drives the real screens against a LOCAL Laravel with invented data
//  (DEBUG-only StagingTestHarness). Never a production or company server.
//
//  Env (runner): KABBA_BASE_URL (e.g. http://localhost:8127/api/admin/v1/),
//  KABBA_PASSWORD, KABBA_SHOT_DIR (optional: writes the screenshots there).
//

import XCTest

final class EquipmentDamageUITests: XCTestCase {

    private var env: [String: String] = [:]

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        env = ProcessInfo.processInfo.environment
    }

    // MARK: - Screens outside Equipment stay as they were

    /// Queue Line (dark) → Maint. Hold → the machine → Back: the board looks the same afterwards.
    func testQ_queueLineComesBackUnchanged() {
        mode("ok"); mode("maintenance")
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.queueLine"])
        let hold = app.buttons["Maint. Hold"].firstMatch
        XCTAssertTrue(hold.waitForExistence(timeout: 30), "a machine on Maint. Hold is on the board")
        sleep(2)
        shoot(app, "80-queue-line-before")
        hold.tap()
        XCTAssertTrue(app.buttons["rentalReady.save.ready"].waitForExistence(timeout: 20), "the checklist of the machine")
        sleep(2)
        shoot(app, "81-queue-line-machine")
        back(app)
        XCTAssertTrue(hold.waitForExistence(timeout: 10))
        sleep(1)
        shoot(app, "82-queue-line-after")
        // The same machine without a checklist: the empty page is light too.
        back(app)
        mode("nochecklist")
        defer { mode("checklist") }
        tap(app.buttons["home.queueLine"])
        XCTAssertTrue(hold.waitForExistence(timeout: 30))
        sleep(2)
        hold.tap()
        sleep(4)
        XCTAssertFalse(app.buttons["rentalReady.save.ready"].exists)
        shoot(app, "81b-queue-line-machine-without-checklist")
        XCTAssertTrue(app.buttons["equipment.mode.damages"].exists, "the pill is there without opening Equipment first")
        swipeBack(app)
        XCTAssertTrue(hold.waitForExistence(timeout: 10))
        sleep(1)
        shoot(app, "82b-queue-line-after-swipe-back")
    }

    // MARK: - Rental Ready

    /// List, funnel, inspection, pickers: the same flow as before in the light look.
    func testR_rentalReady() {
        let app = signIn(as: "master@edm.test")
        shoot(app, "01-home")
        tap(app.buttons["home.equipment"])
        XCTAssertTrue(app.cells.matching(NSPredicate(format: "identifier BEGINSWITH 'equipment.row.'")).firstMatch.waitForExistence(timeout: 30))
        sleep(1)
        shoot(app, "10-rental-ready-list")
        tap(app.buttons["equipment.filter"])
        sleep(1)
        shoot(app, "11-rental-ready-filter")
        tap(app.buttons["equipment.filter.status"])
        sleep(1)
        shoot(app, "12-rental-ready-status-picker")
        tap(app.cells["Available"].exists ? app.cells["Available"] : app.staticTexts["Available"].firstMatch)
        sleep(2)
        shoot(app, "13-rental-ready-filtered")
        tap(app.buttons["equipment.filter.reset"])
        sleep(2)
        search(app, "EX-0002")
        tap(app.cells["equipment.row.EX-0002"])
        XCTAssertTrue(app.buttons["rentalReady.save.ready"].waitForExistence(timeout: 20))
        sleep(1)
        shoot(app, "14-rental-ready-machine")
        tap(app.buttons["rentalReady.employee"])
        sleep(1)
        shoot(app, "15-rental-ready-employee")
        app.buttons["equipment.panel.cancel"].tap()
        sleep(1)
        tap(app.buttons["rentalReady.answer.0"])
        sleep(1)
        shoot(app, "16-rental-ready-answer")
        app.cells.element(boundBy: 1).tap()
        sleep(1)
        shoot(app, "17-rental-ready-checklist")
        swipeBack(app)
        XCTAssertTrue(app.buttons["equipment.filter"].waitForExistence(timeout: 10), "swiping back returns to the list")
        sleep(1)
        shoot(app, "18-list-after-swipe-back")
        back(app)
        XCTAssertTrue(app.buttons["home.queueLine"].waitForExistence(timeout: 10))
        sleep(1)
        shoot(app, "19-home-after")
    }

    // MARK: - Damages

    /// The list, its filters, the story of one machine, its photos and video.
    func testD_damages() {
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.equipment"])
        tap(app.buttons["equipment.mode.damages"])
        XCTAssertTrue(app.cells["equipment.row.TL-0001"].waitForExistence(timeout: 30))
        sleep(1)
        shoot(app, "20-damages-list")
        tap(app.buttons["equipment.scope.damaged"])
        sleep(2)
        shoot(app, "21-damages-damaged-only")
        tap(app.buttons["equipment.scope.all"])
        tap(app.buttons["equipment.billingNeeded"])
        XCTAssertTrue(app.cells["equipment.row.TL-0020"].waitForExistence(timeout: 20))
        sleep(1)
        shoot(app, "22-damages-billing-needed")
        XCTAssertFalse(app.cells["equipment.row.TL-0021"].exists, "a machine that is billed already is not in it")
        tap(app.cells["equipment.row.TL-0020"])
        sleep(3)
        shoot(app, "24-story-billing")
        back(app)
        tap(app.buttons["equipment.billingNeeded"])
        tap(app.buttons["equipment.filter"])
        sleep(1)
        shoot(app, "23-damages-filter")
        tap(app.buttons["equipment.filter.payment"])
        XCTAssertTrue(app.cells["equipment.row.TL-0021"].waitForExistence(timeout: 20))
        sleep(1)
        shoot(app, "33-damages-payment-outstanding")
        XCTAssertFalse(app.cells["equipment.row.TL-0020"].exists, "a machine that still must be billed is not in it")
        if app.buttons["equipment.filter.payment"].exists == false { tap(app.buttons["equipment.filter"]) }
        tap(app.buttons["equipment.filter.reset"])
        sleep(1)
        tap(app.buttons["equipment.filter"])
        search(app, "tl0001")
        sleep(1)
        shoot(app, "34-search-by-equipment-id")
        search(app, "TL-0001")
        tap(app.cells["equipment.row.TL-0001"])
        XCTAssertTrue(app.buttons["damage.finding.add.1"].waitForExistence(timeout: 20))
        sleep(2)
        shoot(app, "25-story-top")
        let story = app.scrollViews["damage.story"]
        for (index, name) in ["26-story-findings", "27-story-plan", "28-story-history", "29-story-parts"].enumerated() {
            story.swipeUp(velocity: .slow)
            sleep(1)
            shoot(app, name)
            _ = index
        }
        for _ in 0..<5 { story.swipeDown(velocity: .fast) }
        tap(app.buttons["damage.media.view"])
        sleep(2)
        shoot(app, "30-media")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'damage.media.EDM'")).firstMatch.tap()
        XCTAssertTrue(app.images["damage.viewer.photo"].waitForExistence(timeout: 20))
        sleep(2)
        shoot(app, "31-photo")
        app.images["damage.viewer.photo"].doubleTap()
        sleep(1)
        shoot(app, "32-photo-zoomed")
    }

    // MARK: - Reporting (an employee who may report, not decide)

    /// New damage with a photo and a video, the damage that is already known, no service, and service again.
    func testF_report() {
        mode("ok")
        let app = signIn(as: "yard@edm.test")
        openDamages(app, "TL-0001")
        XCTAssertFalse(app.buttons["damage.finding.manage.1"].exists, "an employee who may only report sees no manager actions")
        XCTAssertFalse(app.buttons["damage.plan"].exists)
        tap(app.buttons["damage.report"])
        sleep(2)
        shoot(app, "40-report-form")
        tap(app.buttons["damage.report.question"])
        sleep(1)
        shoot(app, "41-report-where")
        pick(app, "Hydraulic")
        XCTAssertTrue(app.buttons["damage.report.same.0"].waitForExistence(timeout: 5), "the open damage on the same item is offered")
        shoot(app, "42-report-already-known")
        tap(app.buttons["damage.report.question"])
        pick(app, "Engine oil level")
        let note = app.textViews["damage.report.note"]
        tap(note)
        note.typeText("Oil drips from the filter housing")
        reach(app, app.buttons["damage.report.impact"]).tap()
        pick(app, "Stop use")
        reach(app, app.buttons["damage.capture.library"]).tap()
        chooseFromLibrary(app, 2)
        XCTAssertTrue(app.images["damage.capture.file.2"].waitForExistence(timeout: 40), "the photo and the video are on the form")
        sleep(1)
        shoot(app, "43-report-filled")
        reach(app, app.buttons["damage.report.save"]).tap()
        XCTAssertTrue(app.staticTexts["Received: report, 1 photo, 1 video"].waitForExistence(timeout: 30), "one short line says what Kabba has")
        sleep(2)
        shoot(app, "44-story-received")
        XCTAssertFalse(app.staticTexts["From this phone"].exists, "nothing waits, so nothing is listed")

        // No service: the report is kept, and says so.
        mode("cut")
        reach(app, app.buttons["damage.report"], up: false).tap()
        tap(app.textViews["damage.report.note"])
        app.textViews["damage.report.note"].typeText("Left track is loose")
        reach(app, app.buttons["damage.report.save"]).tap()
        sleep(1)
        shoot(app, "45-report-missing-reason")
        let reason = app.textFields["damage.report.reason"]
        reach(app, reason).tap()
        reason.typeText("Camera is broken")
        reach(app, app.buttons["damage.report.save"]).tap()
        sleep(5)
        shoot(app, "46-no-service-saved-on-phone")
        app.scrollViews["damage.story"].swipeUp(velocity: .slow)
        sleep(1)
        shoot(app, "47-no-service-story")
        mode("ok")
        app.terminate()
        // The app was closed with a report waiting: it is sent after the next start.
        // (The test harness starts every launch at the sign-in page.)
        let again = signIn(as: "yard@edm.test")
        sleep(8)
        openDamages(again, "TL-0001", signedIn: true)
        sleep(4)
        shoot(again, "48-received-after-restart")
        XCTAssertFalse(again.staticTexts["From this phone"].exists, "nothing is waiting any more")
        XCTAssertFalse(again.staticTexts["damage.phone.received"].exists, "what arrived earlier is not told again")
        XCTAssertTrue(reach(again, again.staticTexts["Left track is loose"].firstMatch, tries: 14).exists, "the report that waited is in Kabba now")
        shoot(again, "48b-sent-after-restart")
    }

    /// More about known damage, media for it, a part and the supplier preview.
    func testG_observationMediaPart() {
        mode("ok")
        let app = signIn(as: "yard@edm.test")
        openDamages(app, "TL-0005")
        shoot(app, "49-story-monitor")
        XCTAssertFalse(app.buttons["Manager actions"].exists, "an employee who is asked for a photo is no manager")
        back(app)
        search(app, "TL-0001")
        tap(app.cells["equipment.row.TL-0001"])
        reach(app, app.buttons["damage.finding.observe.1"]).tap()
        sleep(1)
        shoot(app, "50-add-observation")
        tap(app.textViews["damage.report.note"])
        app.textViews["damage.report.note"].typeText("Leak is worse after lunch")
        reach(app, app.buttons["damage.report.save"]).tap()
        sleep(5)
        XCTAssertTrue(reach(app, app.staticTexts["Leak is worse after lunch"].firstMatch, up: true).exists)
        shoot(app, "51-observation-in-story")
        reach(app, app.buttons["damage.finding.add.1"]).tap()
        sleep(1)
        tap(app.buttons["damage.capture.library"])
        chooseFromLibrary(app, 1)
        XCTAssertTrue(app.images["damage.capture.file.1"].waitForExistence(timeout: 40))
        shoot(app, "52-add-media")
        tap(app.buttons["damage.media.purpose"])
        sleep(1)
        shoot(app, "53-media-purpose")
        app.cells.element(boundBy: 1).tap()
        reach(app, app.buttons["damage.media.save"]).tap()
        sleep(3)
        shoot(app, "54-media-waiting")
        reach(app, app.buttons["damage.part.new"]).tap()
        sleep(1)
        shoot(app, "55-part-form")
        tap(app.textFields["damage.part.name"])
        app.textFields["damage.part.name"].typeText("Oil filter")
        reach(app, app.buttons["damage.capture.library"]).tap()
        chooseFromLibrary(app, 1)
        XCTAssertTrue(app.images["damage.capture.file.1"].waitForExistence(timeout: 40), "a part needs a photo")
        reach(app, app.buttons["damage.part.save"]).tap()
        sleep(5)
        XCTAssertTrue(reach(app, app.staticTexts["Oil filter"].firstMatch, tries: 20).exists)
        shoot(app, "56-part-in-story")
        let preview = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'damage.part.preview.'")).firstMatch
        reach(app, preview).tap()
        sleep(1)
        shoot(app, "57-supplier-preview")
    }

    // MARK: - Manager actions

    func testM_manager() {
        mode("ok")
        let app = signIn(as: "master@edm.test")
        openDamages(app, "TL-0001")
        reach(app, app.buttons["damage.finding.manage.2"]).tap()
        sleep(1)
        shoot(app, "60-manager-actions")
        pick(app, "Assess")
        sleep(1)
        shoot(app, "61-assess")
        tap(app.buttons["damage.decision.save"])
        sleep(1)
        shoot(app, "62-assess-what-is-missing")
        tap(app.buttons["damage.decision.eligibility"])
        sleep(1)
        shoot(app, "63-assess-choices")
        app.cells.element(boundBy: 1).tap()
        tap(app.textViews["damage.decision.reason"])
        app.textViews["damage.decision.reason"].typeText("Crack is outside the view of the operator")
        reach(app, app.buttons["damage.decision.save"]).tap()
        sleep(4)
        shoot(app, "64-assessed")
        reach(app, app.buttons["damage.plan"]).tap()
        sleep(1)
        shoot(app, "65-plan")
        tap(app.buttons["damage.decision.route"])
        pick(app, "dealer")
        sleep(1)
        shoot(app, "66-plan-dealer")
        app.buttons["damage.decision.cancel"].exists ? reach(app, app.buttons["damage.decision.cancel"]).tap() : back(app)
        sleep(1)
        shoot(app, "67-leave-unsaved")
        if app.buttons["Leave"].exists { app.buttons["Leave"].tap() } else { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Leave' OR label BEGINSWITH 'Discard'")).firstMatch.tap() }
        sleep(1)
        back(app)
        search(app, "BL-0004")
        tap(app.cells["equipment.row.BL-0004"])
        reach(app, app.buttons["damage.departure"]).tap()
        sleep(1)
        shoot(app, "68-dealer-departure")
        tap(app.buttons["damage.decision.save"])
        sleep(4)
        shoot(app, "69-at-the-dealer")
        reach(app, app.buttons["damage.return"]).tap()
        sleep(1)
        shoot(app, "70-dealer-return")
    }

    // MARK: - A rented machine, and an inspection that cannot free the machine

    func testW_rentedMachine() {
        mode("ok")
        let app = signIn(as: "master@edm.test")
        openDamages(app, "WC-0014")
        shoot(app, "71-rented-damages")
        tap(app.buttons["equipment.mode.rentalReady"])
        XCTAssertTrue(app.buttons["equipment.moveToOrder"].waitForExistence(timeout: 20), "its status and the way to the order")
        XCTAssertFalse(app.buttons["rentalReady.save.ready"].exists, "no checklist")
        shoot(app, "72-rented-rental-ready")
        app.buttons["equipment.moveToOrder"].tap()
        sleep(4)
        shoot(app, "72b-the-order")
    }

    func testS_saveKeepsTheHold() {
        mode("ok")
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.equipment"])
        tap(app.buttons["equipment.mode.rentalReady"])
        search(app, "TL-0001")
        tap(app.cells["equipment.row.TL-0001"])
        XCTAssertTrue(app.buttons["rentalReady.save.ready"].waitForExistence(timeout: 20))
        if !app.staticTexts["Yuri Yard"].exists {
            tap(app.buttons["rentalReady.employee"])
            sleep(1)
            app.cells.element(boundBy: 0).tap()
        }
        for index in 0..<8 {
            let answer = app.buttons["rentalReady.answer.\(index)"]
            guard reach(app, answer, tries: 4).exists else { break }
            answer.tap()
            sleep(1)
            // The first answer passes, except of "Miscellaneous", which the server adds itself.
            let operable = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'Operable'")).firstMatch
            (operable.exists ? operable : app.cells.element(boundBy: 0)).tap()
            sleep(1)
        }
        shoot(app, "73-inspection-filled")
        XCTAssertTrue(app.buttons["rentalReady.save.ready"].isEnabled, "every answer passes")
        reach(app, app.buttons["rentalReady.save.ready"]).tap()
        sleep(4)
        shoot(app, "74-inspection-saved-still-on-hold")
        XCTAssertFalse(app.staticTexts["Updated successfully."].exists, "Kabba saved it, and the machine stays on hold")
    }

    // MARK: - The switch, and an older server

    func testO_moduleOffAndOlderServer() {
        defer { mode("on"); mode("ok") }
        mode("off")
        var app = signIn(as: "master@edm.test")
        tap(app.buttons["home.equipment"])
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30))
        sleep(3)
        shoot(app, "90-module-off")
        XCTAssertFalse(app.buttons["equipment.mode.damages"].exists, "no pill while the module is off")
        app.terminate()
        mode("on"); mode("old")
        app = XCUIApplication()
        app.launch()
        tap(app.buttons["home.equipment"], wait: 60)
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30))
        sleep(3)
        shoot(app, "91-older-server")
        XCTAssertFalse(app.buttons["equipment.mode.damages"].exists, "no pill on an older server")
        app.cells["equipment.row.EX-0002"].exists ? app.cells["equipment.row.EX-0002"].tap() : app.cells.firstMatch.tap()
        sleep(3)
        shoot(app, "92-older-server-machine")
    }

    // MARK: - Dispatch

    func testH_dispatch() {
        mode("ok")
        let app = signIn(as: "driver@edm.test")
        tap(app.buttons["home.dispatch"])
        sleep(6)
        shoot(app, "83-dispatch")
        let known = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Known damage'")).firstMatch
        XCTAssertTrue(known.waitForExistence(timeout: 10), "the row of the machine that comes back names its damage")
        tap(app.buttons.matching(NSPredicate(format: "label ENDSWITH ' Return'")).firstMatch)     // Start or Resume
        sleep(4)
        shoot(app, "84-dispatch-details")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Known damage'")).firstMatch.exists, "the checklist names it too")
        back(app)
        sleep(2)
        tap(app.buttons.matching(NSPredicate(format: "label ENDSWITH ' Delivery'")).firstMatch)
        sleep(4)
        shoot(app, "85-delivery-checklist")
    }

    /// The yard reports damage after the driver confirmed the machine: On My Way is refused, says why,
    /// the map stays closed and the checklist is still there to send again later.
    func testI_onMyWayRefused() {
        mode("ok"); mode("clean")
        let app = signIn(as: "driver@edm.test")
        tap(app.buttons["home.dispatch"])
        sleep(6)
        // The order of EX-0004, the machine the yard reports below (not "the second card": the board's
        // order changes with the date).
        let card = app.cells.containing(NSPredicate(format: "label CONTAINS 'Order #7,'")).firstMatch
        tap(card.buttons.matching(NSPredicate(format: "label ENDSWITH ' Delivery'")).firstMatch)
        let confirm = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assembly.' AND identifier ENDSWITH '.unit.available'")).firstMatch
        tap(confirm)
        sleep(2)
        // The order's options are confirmed too: Assembly Review lets the driver go on only then.
        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assembly.' AND identifier CONTAINS '.option.' AND identifier ENDSWITH '.available'"))
        for index in 0..<options.count { options.element(boundBy: index).tap(); sleep(1) }
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assembly.' AND identifier ENDSWITH '.continue'")).firstMatch)
        sleep(3)
        element(app, "driverChecklist.call.step.address").tap()
        for _ in 0..<2 { tap(app.buttons["callWizard.primary"]); sleep(1) }
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'callWizard.situation.'")).firstMatch.tap()
        tap(app.buttons["callWizard.primary"])
        sleep(2)
        shoot(app, "86-ready-to-go")
        mode("damaged")
        let go = app.staticTexts["Load Map & Go"].firstMatch
        XCTAssertTrue(reach(app, go).exists)
        go.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let alert = app.alerts["This machine is on hold for damage"]
        XCTAssertTrue(alert.waitForExistence(timeout: 15), "the driver is told why")
        shoot(app, "87-on-my-way-refused")
        alert.buttons.firstMatch.tap()
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground, "no map was opened")
        XCTAssertTrue(go.exists, "the checklist is still there")
        shoot(app, "88-after-the-refusal")
    }

    // MARK: - Large text, dark phone, iPad: the same pages once more (run with the simulator set so)

    func testX_look() {
        mode("ok")
        let prefix = env["KABBA_LOOK"] ?? "x"
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.equipment"])
        tap(app.buttons["equipment.mode.rentalReady"])
        sleep(2)
        shoot(app, "\(prefix)-1-rental-ready")
        search(app, "EX-0002")
        tap(app.cells["equipment.row.EX-0002"])
        sleep(3)
        shoot(app, "\(prefix)-2-inspection")
        back(app)
        openDamages(app, "TL-0001", signedIn: true, onList: true)
        shoot(app, "\(prefix)-4-story")
        app.scrollViews["damage.story"].swipeUp(velocity: .slow)
        sleep(1)
        shoot(app, "\(prefix)-5-findings")
        for _ in 0..<6 { app.scrollViews["damage.story"].swipeDown(velocity: .fast) }
        reach(app, app.buttons["damage.report"]).tap()
        sleep(2)
        shoot(app, "\(prefix)-6-report")
    }

    // MARK: - Helpers

    /// The local test proxy plays: ok, cut (no service), old (older server), off / on (the module's switch).
    private func mode(_ name: String) {
        guard let base = env["KABBA_BASE_URL"], let url = URL(string: "/__mode/\(name)", relativeTo: URL(string: base)) else { return XCTFail("KABBA_BASE_URL") }
        let done = expectation(description: name)
        URLSession.shared.dataTask(with: url) { data, _, _ in
            XCTAssertEqual(data.map { String(decoding: $0, as: UTF8.self) }, name, "the test proxy answers")
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 20)
    }

    /// Equipment → Damages → the machine.
    private func openDamages(_ app: XCUIApplication, _ unit: String, signedIn: Bool = false, onList: Bool = false) {
        if !onList { tap(app.buttons["home.equipment"]) }
        tap(app.buttons["equipment.mode.damages"])
        sleep(1)
        if onList { shoot(app, "\(env["KABBA_LOOK"] ?? "x")-3-damages") }
        search(app, unit)
        tap(app.cells["equipment.row.\(unit)"])
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 20))
        sleep(2)
    }

    /// Scrolls the page until the element can be touched.
    @discardableResult
    private func reach(_ app: XCUIApplication, _ element: XCUIElement, up: Bool = true, tries: Int = 10) -> XCUIElement {
        for _ in 0..<tries where !(element.exists && element.isHittable) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: up ? 0.62 : 0.42))
            from.press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: up ? 0.3 : 0.75)))
            usleep(500_000)
        }
        return element
    }

    private func pick(_ app: XCUIApplication, _ words: String) {
        let row = app.cells.containing(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
        let own = app.tables["equipment.picker"].cells.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
        if own.waitForExistence(timeout: 5) { own.tap() } else { tap(row) }
        sleep(1)
    }

    /// Apple's picker runs outside the app; its pictures are still reachable from the test.
    private func chooseFromLibrary(_ app: XCUIApplication, _ count: Int) {
        let pictures = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'"))
        _ = pictures.firstMatch.waitForExistence(timeout: 20)
        sleep(2)
        // The test may not touch another process's elements, but a finger can: by place.
        let all = pictures.allElementsBoundByIndex.filter { $0.frame.minY > 340 && $0.frame.maxY < app.frame.maxY - 60 }
        let video = all.first { $0.label.localizedCaseInsensitiveContains("video") }, photo = all.first { !$0.label.localizedCaseInsensitiveContains("video") }
        for picture in [photo, count > 1 ? video : nil].compactMap({ $0 }) {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: picture.frame.midX, dy: picture.frame.midY)).tap()
            usleep(800_000)
        }
        shoot(app, "43-library")
        for label in ["Done", "Add"] where app.buttons[label].firstMatch.exists { app.buttons[label].firstMatch.tap(); break }
    }

    private func signIn(as email: String, extra: [String] = []) -> XCUIApplication {
        let base = env["KABBA_BASE_URL"] ?? ""
        XCTAssertTrue(base.contains("localhost") || base.contains("127.0.0.1"), "a local server only")
        let app = XCUIApplication()
        app.launchArguments += ["-KabbaBaseURL", base, "-KabbaCompanyCode", "KABBA",
                                "-KabbaEmail", email, "-KabbaPassword", env["KABBA_PASSWORD"] ?? ""] + extra
        app.launch()
        let login = app.buttons["login.button"]
        XCTAssertTrue(login.waitForExistence(timeout: 60), "staging Login screen did not appear")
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

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ element: XCUIElement, wait: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: wait), "\(element) did not appear", file: file, line: line)
        element.tap()
    }

    private func search(_ app: XCUIApplication, _ text: String) {
        if !app.textFields["equipment.search"].exists, app.buttons["equipment.filter"].exists { app.buttons["equipment.filter"].tap(); sleep(1) }  // 1.0.35: Damages search is in Filters
        let field = app.textFields["equipment.search"]
        tap(field)
        if let old = field.value as? String, old != field.placeholderValue { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
        field.typeText(text + "\n")
        sleep(2)
    }

    private func swipeBack(_ app: XCUIApplication) {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        sleep(1)
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
    }

    private func clearAlerts(_ app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            var tapped = false
            for host in [springboard, app] {
                for label in ["Not Now", "Allow While Using App", "Allow", "OK", "Close"] where host.buttons[label].firstMatch.exists {
                    host.buttons[label].firstMatch.tap(); tapped = true; break
                }
            }
            if !tapped { break }
            usleep(800_000)
        }
    }

    private func shoot(_ app: XCUIApplication, _ tag: String) {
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
