//
//  ReleaseReview1035UITests.swift
//  RentnKingUITests — what 1.0.35 adds: Next Step, Analyze Damage, Dispatch from Damages, + Manual Dispatch (2026-12-22)
//
//  The real screens against a LOCAL Laravel with invented data (DEBUG-only StagingTestHarness), through a
//  small proxy that can cut the connection, play the server of today (no Manual Dispatch API, no next step),
//  switch the damage module, move one test machine behind the form's back and restore its snapshot.
//  Never a company server. Analyze Damage runs in the server's "simulated" mode: nothing reaches an AI provider.
//
//    testA  a Damaged machine with nothing described: one Next Step Needed panel, [Dispatch | + Report Damage],
//           Analyze Damage waits for something to analyze; the step is edited and saved; Dispatch opens the form prefilled.
//    testB  Analyze Damage: the notice, a dropped connection with Try again, the draft with what was used,
//           the suggested plan, Edit Plan and Accept Plan (the plan form prefilled, nothing saved).
//    testC  + Manual Dispatch under the Dispatch filters; an Inventory Transfer: From locked, To the other store,
//           created once; the same unit again shows the active transfer and its link.
//    testD  the unit moves before Create: Kabba refuses, the route is refreshed and To is empty again.
//    testE  a contract driver: no + Manual Dispatch.
//    testF  the server of today: no panel, no Dispatch button, the old warning, no + Manual Dispatch.
//    testG  the damage module off: no Damages; + Manual Dispatch stays.
//    testL  accessibility text size: the buttons wrap and stay tappable.
//
//  Env (runner): KABBA_BASE_URL (the proxy, e.g. http://localhost:8138/api/admin/v1/), KABBA_PASSWORD,
//  KABBA_SHOT_DIR (optional), KABBA_LOOK (optional screenshot prefix, e.g. "se").
//

import XCTest

final class ReleaseReview1035UITests: XCTestCase {

    private var env: [String: String] = [:]
    /// Synthetic machines of the test database.
    private let undescribed = "TR-0011", analyzed = "TL-0001", movable = "TL-0031"

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        env = ProcessInfo.processInfo.environment
    }

    // MARK: - Damages

    func testA_nextStepPanelAndDispatchRow() {
        mode("reset")
        let app = signIn(as: "master@edm.test")
        openDamages(app, undescribed)
        shoot("01-damage-detail")
        let panel = element(app, "damage.nextStep")
        XCTAssertTrue(panel.exists, "one Next Step Needed panel")
        for words in ["no damage is described", "nobody has described the problem"] {
            XCTAssertLessThanOrEqual(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).count, 1, "never the same sentence twice: \(words)")
        }
        let dispatch = app.buttons["damage.dispatch"], report = app.buttons["damage.report"]
        XCTAssertTrue(dispatch.exists && report.exists)
        XCTAssertLessThan(dispatch.frame.minX, report.frame.minX, "Dispatch on the left")
        XCTAssertLessThan(dispatch.frame.width, report.frame.width, "Report Damage is the wider one")
        XCTAssertTrue(dispatch.isEnabled)
        let analyze = reach(app, app.buttons["damage.analyze"])
        XCTAssertFalse(analyze.isEnabled, "nothing to analyze yet")
        XCTAssertTrue(element(app, "damage.analysis.nothing").exists)
        shoot("01b-analyze-waits")

        reach(app, app.buttons["damage.nextStep.edit"], up: false).tap()
        let text = app.textViews["damage.nextStep.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        sleep(1)
        shoot("05-next-step-editor")
        text.tap()
        if let old = text.value as? String, !old.isEmpty { text.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
        text.typeText("Photograph the bent tie-down and describe it before the trailer moves.")
        tap(app.buttons["damage.nextStep.save"])
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 20))
        sleep(3)
        let headline = element(app, "damage.nextStep.headline")
        reach(app, headline, up: false)
        XCTAssertTrue((headline.label).contains("bent tie-down"), "the saved step is shown: \(headline.label)")
        shoot("06-next-step-saved")

        reach(app, dispatch, up: false).tap()
        XCTAssertTrue(app.scrollViews["manualDispatch.form"].waitForExistence(timeout: 20))
        sleep(3)
        XCTAssertTrue(element(app, "manualDispatch.selectedUnit").exists, "the machine is filled in")
        XCTAssertTrue(element(app, "manualDispatch.selectedUnit").label.contains(undescribed) ||
                      app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", undescribed)).count > 0)
        shoot("07-dispatch-prefilled")
        leaveForm(app)
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 10), "back on the machine, nothing created")
    }

    func testB_analyzeDamage() {
        mode("ok")
        let app = signIn(as: "master@edm.test")
        openDamages(app, analyzed)
        let analyze = reach(app, app.buttons["damage.analyze"])
        XCTAssertTrue(analyze.isEnabled)
        mode("cut")
        analyze.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10), "the notice comes first")
        shoot("02a-analyze-notice")
        app.alerts.firstMatch.buttons["Analyze"].tap()
        let problem = element(app, "damage.analysis.problem")
        XCTAssertTrue(problem.waitForExistence(timeout: 40), "a dropped connection is said, with Try again")
        reach(app, problem)
        shoot("02b-analyze-no-connection")
        mode("ok")
        reach(app, app.buttons["damage.analysis.retry"]).tap()
        // The new draft, not the one made earlier by someone else.
        let mine = app.staticTexts.matching(NSPredicate(format: "identifier == 'damage.analysis.disclaimer' AND label CONTAINS 'Max Master'")).firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 90), "the new draft")
        XCTAssertTrue(element(app, "damage.analysis.summary").exists)
        sleep(2)
        reach(app, element(app, "damage.nextStep"), up: false)
        shoot("02-ai-draft-top")
        reach(app, element(app, "damage.analysis.coverage"))
        shoot("02-ai-draft")
        let plan = element(app, "damage.analysis.plan")
        reach(app, app.buttons["damage.analysis.plan.accept"])
        shoot("02c-suggested-plan")
        XCTAssertTrue(plan.exists)

        tap(app.buttons["damage.analysis.plan.edit"])
        XCTAssertTrue(app.textViews["damage.draftPlan.text"].waitForExistence(timeout: 10))
        sleep(1)
        shoot("02d-edit-plan")
        tap(app.buttons["damage.draftPlan.cancel"])
        sleep(2)
        reach(app, app.buttons["damage.analysis.plan.accept"]).tap()
        sleep(3)
        shoot("02e-accept-plan-prefilled")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Filled in from the AI draft'")).firstMatch.exists,
                      "the plan form says where the words came from")
        back(app)
        if app.alerts.firstMatch.waitForExistence(timeout: 3) { app.alerts.firstMatch.buttons["Leave"].tap(); sleep(1) }
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 10), "nothing was saved")
    }

    // MARK: - Dispatch

    func testC_manualDispatchFromDispatchAndTransfer() {
        mode("reset")
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.dispatch"])
        let create = app.buttons["dispatch.manual.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 30), "+ Manual Dispatch under the filters")
        sleep(3)
        shoot("03-dispatch-list")
        create.tap()
        XCTAssertTrue(app.scrollViews["manualDispatch.form"].waitForExistence(timeout: 20))
        sleep(2)
        shoot("03b-form-general")
        chooseTransfer(app, unit: 17, code: movable)
        XCTAssertTrue(element(app, "manualDispatch.from").exists, "From is locked to the unit's store")
        shoot("04-inventory-transfer")
        tap(element(app, "manualDispatch.to"))
        pick(app, "South Yard")
        shoot("04b-transfer-ready")
        reach(app, app.buttons["manualDispatch.save"]).tap()
        let done = app.alerts.firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 30), "created")
        shoot("09-transfer-created")
        done.buttons["OK"].tap()
        sleep(2)

        tap(create)
        XCTAssertTrue(app.scrollViews["manualDispatch.form"].waitForExistence(timeout: 20))
        chooseTransfer(app, unit: 17, code: movable)
        let facts = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open MDT-'")).firstMatch
        XCTAssertTrue(reach(app, facts).exists, "the active transfer and its link")
        shoot("10-transfer-active")
        leaveForm(app)
    }

    func testD_routeChangedBeforeCreate() {
        mode("reset"); mode("unmove")
        defer { mode("unmove") }
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.dispatch"])
        tap(app.buttons["dispatch.manual.create"], wait: 30)
        XCTAssertTrue(app.scrollViews["manualDispatch.form"].waitForExistence(timeout: 20))
        chooseTransfer(app, unit: 17, code: movable)
        tap(element(app, "manualDispatch.to"))
        pick(app, "South Yard")
        mode("move")
        reach(app, app.buttons["manualDispatch.save"]).tap()
        sleep(4)
        if app.alerts.firstMatch.exists { shoot("11a-route-changed-alert"); app.alerts.firstMatch.buttons.firstMatch.tap(); sleep(2) }
        let notice = element(app, "manualDispatch.routeChanged")
        XCTAssertTrue(reach(app, notice, up: false).exists, "the route is reviewed again")
        let to = element(app, "manualDispatch.to")
        XCTAssertTrue(app.staticTexts["Select the destination store"].exists || to.label.contains("Select") || (to.value as? String ?? "").contains("Select"),
                      "To is not filled in again")
        shoot("11-route-changed")
        leaveForm(app)
    }

    func testE_contractDriverHasNoManualDispatch() {
        mode("ok")
        let app = signIn(as: "contractor@edm.test")
        tap(app.buttons["home.dispatch"], wait: 30)
        sleep(6)
        XCTAssertFalse(app.buttons["dispatch.manual.create"].exists)
        shoot("12-contract-driver-dispatch")
    }

    func testF_serverOfToday() {
        defer { mode("ok") }
        mode("ok"); mode("old")
        let app = signIn(as: "master@edm.test")
        openDamages(app, undescribed)
        XCTAssertFalse(element(app, "damage.nextStep").exists)
        XCTAssertFalse(app.buttons["damage.dispatch"].exists)
        XCTAssertFalse(app.buttons["damage.analyze"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'no damage is described'")).firstMatch.exists,
                      "the warning of today")
        shoot("13-server-of-today-damage")
        for _ in 0..<5 where !app.buttons["home.dispatch"].exists { back(app) }
        tap(app.buttons["home.dispatch"])
        sleep(6)
        XCTAssertFalse(app.buttons["dispatch.manual.create"].exists)
        shoot("14-server-of-today-dispatch")
    }

    func testG_moduleOffKeepsManualDispatch() {
        defer { mode("on") }
        mode("ok"); mode("off")
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.equipment"])
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30))
        sleep(2)
        XCTAssertFalse(app.buttons["equipment.mode.damages"].exists, "Damages hidden")
        shoot("15-module-off-equipment")
        back(app)
        tap(app.buttons["home.dispatch"])
        XCTAssertTrue(app.buttons["dispatch.manual.create"].waitForExistence(timeout: 30), "Manual Dispatch does not depend on the damage module")
        shoot("16-module-off-dispatch")
    }

    func testL_largeText() {
        mode("ok")
        let app = signIn(as: "master@edm.test", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openDamages(app, undescribed)
        let dispatch = reach(app, app.buttons["damage.dispatch"], up: false)
        XCTAssertTrue(dispatch.isHittable && app.buttons["damage.report"].exists)
        shoot("17-large-text-damage")
        for _ in 0..<5 where !app.buttons["home.dispatch"].exists { back(app) }
        tap(app.buttons["home.dispatch"])
        tap(app.buttons["dispatch.manual.create"], wait: 30)
        XCTAssertTrue(app.scrollViews["manualDispatch.form"].waitForExistence(timeout: 20))
        sleep(2)
        shoot("18-large-text-form")
        leaveForm(app)
    }

    // MARK: - Steps

    private func openDamages(_ app: XCUIApplication, _ unit: String) {
        tap(app.buttons["home.equipment"])
        tap(app.buttons["equipment.mode.damages"])
        sleep(1)
        if !app.textFields["equipment.search"].exists, app.buttons["equipment.filter"].exists { app.buttons["equipment.filter"].tap(); sleep(1) }  // 1.0.35: Damages search is in Filters
        let field = app.textFields["equipment.search"]
        tap(field)
        field.typeText(unit + "\n")
        sleep(2)
        tap(app.cells["equipment.row.\(unit)"])
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 20))
        sleep(2)
    }

    /// Task Relates To: Inventory Transfer, then the unit from the searchable list.
    private func chooseTransfer(_ app: XCUIApplication, unit id: Int, code: String) {
        tap(element(app, "manualDispatch.relatesTo.2"))
        sleep(1)
        tap(element(app, "manualDispatch.equipment"))
        let search = app.searchFields["manualDispatch.picker.search"].exists ? app.searchFields["manualDispatch.picker.search"] : app.textFields["manualDispatch.picker.search"]
        tap(search)
        search.typeText(code)
        tap(element(app, "manualDispatch.picker.unit.\(id)"), wait: 20)
        XCTAssertTrue(element(app, "manualDispatch.selectedUnit").waitForExistence(timeout: 20))
        sleep(3)
    }

    private func leaveForm(_ app: XCUIApplication) {
        let cancel = reach(app, app.buttons["manualDispatch.cancel"])
        cancel.tap()
        if app.alerts.firstMatch.waitForExistence(timeout: 3) { app.alerts.firstMatch.buttons["Leave"].tap() }
        sleep(2)
    }

    private func pick(_ app: XCUIApplication, _ words: String) {
        let row = app.tables["equipment.picker"].cells.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
        tap(row)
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
        wait(for: [done], timeout: 40)
    }

    private func signIn(as email: String, extra: [String] = []) -> XCUIApplication {
        let base = env["KABBA_BASE_URL"] ?? ""
        XCTAssertTrue(base.contains("localhost") || base.contains("127.0.0.1"), "a local server only")
        let app = XCUIApplication()
        app.launchArguments += ["-KabbaBaseURL", base, "-KabbaCompanyCode", "KABBA", "-KabbaEmail", email, "-KabbaPassword", env["KABBA_PASSWORD"] ?? ""] + extra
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
            for host in [springboard, app] { for label in ["Not Now", "Allow While Using App", "Allow", "OK", "Close"] where host.buttons[label].firstMatch.exists { host.buttons[label].firstMatch.tap() } }
            usleep(600_000)
        }
        return app
    }

    @discardableResult
    private func reach(_ app: XCUIApplication, _ element: XCUIElement, up: Bool = true, tries: Int = 12) -> XCUIElement {
        for _ in 0..<tries where !(element.exists && element.isHittable) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: up ? 0.62 : 0.42))
            from.press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: up ? 0.3 : 0.75)))
            usleep(500_000)
        }
        return element
    }

    private func back(_ app: XCUIApplication) {
        let icon = app.buttons["icon back"].firstMatch
        if icon.exists { icon.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        sleep(2)
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func tap(_ element: XCUIElement, wait: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForExistence(timeout: wait) { print(XCUIApplication().debugDescription) }
        XCTAssertTrue(element.exists, "\(element) did not appear", file: file, line: line)
        element.tap()
    }

    private func shoot(_ tag: String) {
        let name = (env["KABBA_LOOK"].map { $0 + "-" } ?? "") + tag
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = env["KABBA_SHOT_DIR"], !dir.isEmpty {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }
}
