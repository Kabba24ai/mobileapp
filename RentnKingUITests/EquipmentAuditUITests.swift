//
//  EquipmentAuditUITests.swift
//  RentnKingUITests — the mobile Equipment Audit against a seeded local or
//  staging audit (2026-10-05; contract 2 workflows 2026-12-07). Drives the
//  real screens through the DEBUG-only StagingTestHarness:
//
//    a  John (Audit Lead, Bon Aqua + Unresolved Section Auditor):
//         one-tap Verify → a Waverly unit found in Bon Aqua is recorded as
//         Verified — Discrepancy (yellow; Kabba unchanged) → found Off-Site,
//         Kabba asks to confirm the discrepancy → Move to Unresolved (Kabba's
//         own validation, then the full documentation; a task is created) →
//         closure blocked with the server's reason → the investigation:
//         add an action, reassign (he leads), resolve → Verified By for one unit.
//    b  Riley (responsible for SS-8's investigation, not the lead): My
//         Investigations → her investigation → adds a finding; no Reassign.
//    c  Vera (contract driver, View + Verify only): one-tap verify, records
//         a discrepancy; no closure buttons.
//    d  Billy (no audit permission): told plainly.
//    e  John: SS-8 resolved → Complete explains what is outstanding → Close
//         Incomplete archives the audit.
//
//  Env (runner): KABBA_BASE_URL (e.g. http://localhost:8124/api/admin/v1/),
//  KABBA_PASSWORD; KABBA_SHOT_DIR (optional) writes screenshots to disk. The
//  audit is seeded by the Laravel side (seed_audit_ui.php); the tests run in
//  name order against ONE fresh seed.
//

import XCTest

final class EquipmentAuditUITests: XCTestCase {

    private var env: [String: String] = [:]

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        env = ProcessInfo.processInfo.environment
        addUIInterruptionMonitor(withDescription: "system-permission") { alert in
            for label in ["Allow", "Allow While Using App", "OK", "Not Now", "Don’t Allow", "Don't Allow"] {
                if alert.buttons[label].exists { alert.buttons[label].tap(); return true }
            }
            return false
        }
    }

    // MARK: - a. John: the yard workflow

    func test_a_john_verifies_records_discrepancies_and_works_an_investigation() {
        let app = signIn(as: "john@audit.local")
        openAudit(app)

        // Lands on his own section, with the web board's tiles and the closure buttons.
        XCTAssertTrue(app.staticTexts["ASSIGNED TO YOU"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Bon Aqua — John Yard"].exists)
        XCTAssertTrue(app.buttons["equipmentAudit.workingStore"].label.contains("Bon Aqua"))
        XCTAssertEqual(app.staticTexts["equipmentAudit.tile.total"].label, "12")
        XCTAssertEqual(app.staticTexts["equipmentAudit.tile.discrepancies"].label, "0")
        XCTAssertTrue(app.staticTexts["equipmentAudit.completion"].label.hasPrefix("Audit Closure Blocked"), "SS-8 is Unresolved")
        XCTAssertTrue(app.buttons["equipmentAudit.complete"].exists)
        XCTAssertTrue(app.buttons["equipmentAudit.closeIncomplete"].exists)
        shoot(app, "01-board-landing")

        // 1. Normal case: one tap.
        tap(app.buttons["equipmentAudit.verify.TAK-SS-14"])
        waitForState(app, "TAK-SS-14", "Verified")
        XCTAssertTrue(app.staticTexts["equipmentAudit.freshness"].label.contains("TAK-SS-14 verified."))
        shoot(app, "02-one-tap-verified")

        // 2. A Waverly unit standing in Bon Aqua: recorded where it was found, never moved.
        search(app, "SS-88")
        tap(app.buttons["equipmentAudit.verify.SS-88"])
        let found = app.alerts["Found Elsewhere"]
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        XCTAssertTrue(found.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Kabba shows: Waverly'")).firstMatch.exists)
        XCTAssertTrue(found.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Found at: Bon Aqua'")).firstMatch.exists)
        XCTAssertTrue(found.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Verified By: John Yard'")).firstMatch.exists)
        XCTAssertFalse(found.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Verify & Move'")).firstMatch.exists, "the audit never moves equipment")
        shoot(app, "03-found-elsewhere")
        found.buttons["Record Where It Was Found…"].tap()
        XCTAssertTrue(app.buttons["equipmentAudit.form.submit"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["equipmentAudit.form.observed_store_id"].label.hasPrefix("Bon Aqua"))
        pick(app, "equipmentAudit.form.verification_method", "Physically inspected")
        shoot(app, "04-where-found-form")
        tap(app.buttons["equipmentAudit.form.submit"])
        waitForState(app, "SS-88", "Verified — Discrepancy")
        XCTAssertTrue(app.cells["equipmentAudit.row.SS-88"].staticTexts.matching(NSPredicate(format: "label == 'Discrepancy · Found: Bon Aqua · Kabba: Waverly · John'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Waverly — Riley Finder"].exists, "Kabba still places it at Waverly")
        clearSearch(app)
        XCTAssertEqual(app.staticTexts["equipmentAudit.tile.discrepancies"].label, "1")
        shoot(app, "05-discrepancy-yellow")

        // 3. Found Off-Site: Kabba asks to confirm the discrepancy in its own words.
        tap(app.buttons["equipmentAudit.more.TAK-SS-16"])
        choose(app, "Found Off-Site…")
        XCTAssertTrue(app.buttons["equipmentAudit.form.submit"].waitForExistence(timeout: 5))
        typeInto(app.textFields["equipmentAudit.form.observed_detail"], "Smith Farm, Hwy 70")
        pick(app, "equipmentAudit.form.verification_method", "Employee / driver report")
        tap(app.buttons["equipmentAudit.form.submit"])
        let confirm = app.alerts["Where It Was Found"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(confirm.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Location Discrepancy'")).firstMatch.exists)
        shoot(app, "06-server-asks-to-confirm")
        confirm.buttons["Record as Verified — Discrepancy"].tap()
        waitForState(app, "TAK-SS-16", "Verified — Discrepancy")

        // 4. Move to Unresolved: Kabba's validation, then the full documentation.
        tap(app.buttons["equipmentAudit.more.TAK-SS-11"])
        choose(app, "Move to Unresolved…")
        XCTAssertTrue(app.buttons["equipmentAudit.form.submit"].waitForExistence(timeout: 5))
        tap(app.buttons["equipmentAudit.form.submit"])
        XCTAssertTrue(app.staticTexts["Choose why the equipment cannot be accounted for."].waitForExistence(timeout: 10), "Kabba's own message")
        XCTAssertTrue(app.staticTexts["Choose the investigation due date."].exists)
        app.swipeDown()
        shoot(app, "07-unresolved-validation")
        pick(app, "equipmentAudit.form.reason", "Not found at any location checked")
        typeInto(app.textViews["equipmentAudit.form.notes"], "Not on the Bon Aqua lot at the morning walk.")
        typeInto(app.textViews["equipmentAudit.form.attempted"], "Walked the lot and the wash bay; asked the shop.")
        typeInto(app.textViews["equipmentAudit.form.follow_up_actions"], "Call the last renter; check the Waverly yard.")
        pick(app, "equipmentAudit.form.responsible_employee_id", "Riley Finder")
        tap(app.buttons["equipmentAudit.form.due_date"])
        tap(app.buttons["equipmentAudit.date.done"])
        shoot(app, "08-move-to-unresolved-form")
        tap(app.buttons["equipmentAudit.form.submit"])
        waitForState(app, "TAK-SS-11", "Unresolved")
        XCTAssertTrue(app.staticTexts["equipmentAudit.freshness"].label.lowercased().contains("unresolved"))
        XCTAssertEqual(app.staticTexts["equipmentAudit.tile.unresolved"].label, "2")

        // 5. Closure is blocked — the server's reason, the units, who is on them.
        app.tables["equipmentAudit.rows"].swipeDown()
        tap(app.buttons["equipmentAudit.complete"])
        let blocked = app.alerts["Audit Closure Blocked"]
        XCTAssertTrue(blocked.waitForExistence(timeout: 10))
        XCTAssertTrue(blocked.staticTexts.matching(NSPredicate(format: "label CONTAINS '2 unresolved equipment investigations'")).firstMatch.exists)
        XCTAssertTrue(blocked.staticTexts.matching(NSPredicate(format: "label CONTAINS 'TAK-SS-11'")).firstMatch.exists)
        shoot(app, "09-closure-blocked")
        blocked.buttons["OK"].tap()
        tap(app.buttons["equipmentAudit.closeIncomplete"])
        XCTAssertTrue(app.alerts["Audit Closure Blocked"].waitForExistence(timeout: 10), "Close Incomplete is blocked too — no override")
        app.alerts["Audit Closure Blocked"].buttons["OK"].tap()

        // 6. The investigation — worked in Equipment Audit.
        search(app, "TAK-SS-11")
        XCTAssertEqual(app.buttons["equipmentAudit.verify.TAK-SS-11"].label, "Open")
        tap(app.buttons["equipmentAudit.verify.TAK-SS-11"])
        XCTAssertTrue(app.staticTexts["equipmentAudit.investigation.title"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["equipmentAudit.investigation.task"].label.contains("Locate Equipment — TAK-SS-11"))
        XCTAssertTrue(app.buttons["equipmentAudit.investigation.reassign"].exists, "John leads the audit")
        shoot(app, "10-investigation")

        tap(app.buttons["equipmentAudit.investigation.addEntry"])
        typeInto(app.textViews["equipmentAudit.form.notes"], "Called the last renter — not with them.")
        tap(app.buttons["equipmentAudit.form.submit"])
        XCTAssertTrue(app.staticTexts["equipmentAudit.investigation.confirmation"].waitForExistence(timeout: 15))

        tap(app.buttons["equipmentAudit.investigation.reassign"])
        pick(app, "equipmentAudit.form.responsible_employee_id", "John Yard")
        typeInto(app.textViews["equipmentAudit.form.reason"], "Riley is out today.")
        tap(app.buttons["equipmentAudit.form.submit"])
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'John Yard' AND identifier == 'equipmentAudit.investigation.responsible'")).firstMatch.waitForExistence(timeout: 15))

        tap(app.buttons["equipmentAudit.investigation.resolve"])
        XCTAssertTrue(app.buttons["equipmentAudit.form.observed_store_id"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["equipmentAudit.form.observed_store_id"].label.hasPrefix("Bon Aqua"), "where Kabba shows it")
        XCTAssertTrue(app.buttons["equipmentAudit.form.performed_by"].label.hasPrefix("John Yard"))
        pick(app, "equipmentAudit.form.verification_method", "Physically inspected")
        typeInto(app.textViews["equipmentAudit.form.findings"], "Behind the wash bay all along.")
        shoot(app, "11-resolve-form")
        tap(app.buttons["equipmentAudit.form.submit"])
        let status = app.staticTexts["equipmentAudit.investigation.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 15))
        XCTAssertTrue(waitFor(status, "label CONTAINS 'RESOLVED'"), "resolved: the task completes with it")
        XCTAssertTrue(app.staticTexts["equipmentAudit.investigation.task"].label.contains("Completed"))
        shoot(app, "12-investigation-resolved")
        goBack(app)
        waitForState(app, "TAK-SS-11", "Verified")
        clearSearch(app)

        // 7. Verified By for one unit only.
        tap(app.buttons["equipmentAudit.more.TAK-SS-7"])
        choose(app, "Verified By…")
        let picker = app.tables["equipmentAudit.picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.staticTexts["Riley Finder"].tap()
        XCTAssertTrue(app.cells["equipmentAudit.row.TAK-SS-7"].staticTexts.matching(NSPredicate(format: "label CONTAINS 'By Riley'")).firstMatch.waitForExistence(timeout: 10))
        tap(app.buttons["equipmentAudit.verify.TAK-SS-7"])
        waitForState(app, "TAK-SS-7", "Verified")
        app.tables["equipmentAudit.rows"].swipeDown()
        shoot(app, "13-board-after")
    }

    // MARK: - b. Riley: her investigation

    func test_b_the_responsible_employee_works_her_investigation_but_cannot_reassign_it() {
        let app = signIn(as: "riley@audit.local")
        tap(app.buttons["home.equipmentAudit"])
        let mine = app.cells["equipmentAudit.myInvestigation.INV-00001"]
        XCTAssertTrue(mine.waitForExistence(timeout: 20), "My Investigations lists SS-8")
        shoot(app, "14-my-investigations")
        mine.tap()
        XCTAssertTrue(app.staticTexts["equipmentAudit.investigation.title"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["equipmentAudit.investigation.responsible"].label.contains("Riley Finder"))
        XCTAssertFalse(app.buttons["equipmentAudit.investigation.reassign"].exists,
                       "only the Audit Lead, a Master Admin or a granted employee reassigns")
        XCTAssertTrue(app.buttons["equipmentAudit.investigation.resolve"].exists)
        tap(app.buttons["equipmentAudit.investigation.addEntry"])
        pick(app, "equipmentAudit.form.kind", "Finding")
        typeInto(app.textViews["equipmentAudit.form.notes"], "Seen on the Waverly back lot camera at 6 AM.")
        tap(app.buttons["equipmentAudit.form.submit"])
        XCTAssertTrue(app.staticTexts["equipmentAudit.investigation.confirmation"].waitForExistence(timeout: 15))
        shoot(app, "15-riley-investigation")
    }

    // MARK: - c. Vera: verify-only contract driver

    func test_c_a_verifier_records_what_she_finds_but_cannot_close_the_audit() {
        let app = signIn(as: "vera@audit.local")
        openAudit(app)
        XCTAssertFalse(app.buttons["equipmentAudit.complete"].exists, "no Complete permission, no closure")

        search(app, "SS-104")
        tap(app.buttons["equipmentAudit.verify.SS-104"])
        waitForState(app, "SS-104", "Verified")
        clearSearch(app)

        // Standing in Bon Aqua: a Waverly unit there is recorded as found there.
        tap(app.buttons["equipmentAudit.workingStore"])
        let stores = app.tables["equipmentAudit.picker"]
        XCTAssertTrue(stores.waitForExistence(timeout: 5))
        stores.staticTexts["Bon Aqua"].tap()
        search(app, "SS-90")
        tap(app.buttons["equipmentAudit.more.SS-90"])
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.sheets.buttons["Move Off-Site…"].exists)
        shoot(app, "16-verifier-menu")
        choose(app, "Found at Bon Aqua…")
        let found = app.alerts["Found Elsewhere"]
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        found.buttons["Record Where It Was Found…"].tap()
        pick(app, "equipmentAudit.form.verification_method", "Physically inspected")
        tap(app.buttons["equipmentAudit.form.submit"])
        waitForState(app, "SS-90", "Verified — Discrepancy")
    }

    // MARK: - d. Billy: no audit permission

    func test_d_an_account_without_audit_permission_is_told_plainly() {
        let app = signIn(as: "billy@audit.local")
        tap(app.buttons["home.equipmentAudit"])
        let message = app.staticTexts["equipmentAudit.list.message"]
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        XCTAssertTrue(message.label.contains("does not have access"))
        shoot(app, "17-no-access")
    }

    // MARK: - e. John: closure once nothing is Unresolved

    func test_e_once_nothing_is_unresolved_the_audit_can_be_closed_incomplete() {
        let app = signIn(as: "john@audit.local")
        openAudit(app)

        search(app, "SS-8")
        tap(app.buttons["equipmentAudit.verify.SS-8"])
        XCTAssertTrue(app.buttons["equipmentAudit.investigation.resolve"].waitForExistence(timeout: 15))
        tap(app.buttons["equipmentAudit.investigation.resolve"])
        XCTAssertTrue(app.buttons["equipmentAudit.form.observed_store_id"].label.hasPrefix("Waverly"))
        pick(app, "equipmentAudit.form.verification_method", "Physically inspected")
        typeInto(app.textViews["equipmentAudit.form.findings"], "Back on the Waverly lot.")
        tap(app.buttons["equipmentAudit.form.submit"])
        XCTAssertTrue(waitFor(app.staticTexts["equipmentAudit.investigation.status"], "label CONTAINS 'RESOLVED'"))
        goBack(app)
        waitForState(app, "SS-8", "Verified")
        clearSearch(app)
        app.tables["equipmentAudit.rows"].swipeDown()
        XCTAssertFalse(app.staticTexts["equipmentAudit.completion"].label.hasPrefix("Audit Closure Blocked"))

        // Complete says what is still outstanding; Close Incomplete is allowed.
        tap(app.buttons["equipmentAudit.complete"])
        let notYet = app.alerts["Complete Audit"]
        XCTAssertTrue(notYet.waitForExistence(timeout: 10))
        XCTAssertTrue(notYet.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Every unit must be verified'")).firstMatch.exists)
        shoot(app, "18-complete-not-yet")
        notYet.buttons["OK"].tap()

        tap(app.buttons["equipmentAudit.closeIncomplete"])
        XCTAssertTrue(app.buttons["equipmentAudit.form.submit"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["equipmentAudit.form.closureSummary"].exists)
        XCTAssertTrue(app.buttons["equipmentAudit.form.performed_by"].label.hasPrefix("John Yard"))
        shoot(app, "19-close-incomplete-form")
        tap(app.buttons["equipmentAudit.form.submit"])
        let closed = app.alerts["Equipment Audit"]
        XCTAssertTrue(closed.waitForExistence(timeout: 15))
        XCTAssertTrue(closed.staticTexts.matching(NSPredicate(format: "label CONTAINS 'closed incomplete and archived'")).firstMatch.exists)
        shoot(app, "20-closed-incomplete")
        closed.buttons["OK"].tap()
        let empty = app.staticTexts["equipmentAudit.list.message"]
        XCTAssertTrue(empty.waitForExistence(timeout: 15))
        XCTAssertTrue(empty.label.contains("No Equipment Audit is in progress"))
    }

    // MARK: - v1. This app against a server WITHOUT contract 2 (production before PR #396)

    /// Runs only when KABBA_LEGACY_BASE_URL points at such a server (seeded like the others).
    func test_v1_on_an_older_server_the_app_keeps_that_servers_flows_and_moves_nothing() throws {
        guard let legacy = env["KABBA_LEGACY_BASE_URL"], !legacy.isEmpty else { throw XCTSkip("KABBA_LEGACY_BASE_URL not provided") }
        let app = signIn(as: "john@audit.local", base: legacy)
        openAudit(app)
        XCTAssertTrue(app.staticTexts["ASSIGNED TO YOU"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["equipmentAudit.complete"].exists, "closure stays on the web for that server")
        XCTAssertFalse(app.staticTexts["equipmentAudit.tile.discrepancies"].exists, "that server does not count discrepancies")
        XCTAssertTrue(app.staticTexts["equipmentAudit.completion"].label.hasPrefix("Not ready to complete"))
        shoot(app, "v1-01-board-older-server")

        tap(app.buttons["equipmentAudit.verify.TAK-SS-14"])
        waitForState(app, "TAK-SS-14", "Verified")

        tap(app.buttons["equipmentAudit.more.TAK-SS-16"])
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5))
        let titles = app.sheets.buttons.allElementsBoundByIndex.map(\.label)
        for retired in ["Move Off-Site…", "Move to Unresolved…", "Found Off-Site…", "Found at a customer location…"] {
            XCTAssertFalse(titles.contains(retired), "\(retired) offered on the older server")
        }
        XCTAssertTrue(titles.contains("Mark Unresolved…"), "that server's own Unresolved")
        shoot(app, "v1-02-menu-older-server")
        // The menu is a popover with no Cancel button on current iOS: tap outside it.
        if app.sheets.buttons["Cancel"].exists { app.sheets.buttons["Cancel"].tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.11)).tap() }
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.sheets.firstMatch)], timeout: 5) == .completed)

        search(app, "SS-88")
        tap(app.buttons["equipmentAudit.verify.SS-88"])
        let mismatch = app.alerts["Location Mismatch"]
        XCTAssertTrue(mismatch.waitForExistence(timeout: 5))
        XCTAssertFalse(mismatch.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Verify & Move'")).firstMatch.exists, "never moves equipment")
        shoot(app, "v1-03-mismatch-older-server")
        mismatch.buttons["Mark Unresolved…"].tap()
        let note = app.alerts["Mark Unresolved"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.textFields.firstMatch.typeText("Seen in Bon Aqua; Kabba says Waverly.")
        note.buttons["Mark Unresolved"].tap()
        waitForState(app, "SS-88", "Unresolved")
        shoot(app, "v1-04-unresolved-older-server")
    }

    // MARK: - Helpers

    private func signIn(as email: String, base override: String? = nil) -> XCUIApplication {
        let base = override ?? env["KABBA_BASE_URL"] ?? ""
        XCTAssertFalse(base.isEmpty, "KABBA_BASE_URL not provided")
        let app = XCUIApplication()
        app.launchArguments += ["-KabbaBaseURL", base, "-KabbaCompanyCode", "KABBA",
                                "-KabbaEmail", email, "-KabbaPassword", env["KABBA_PASSWORD"] ?? "audit-pass-123"]
        app.launch()
        let login = app.buttons["login.button"]
        XCTAssertTrue(login.waitForExistence(timeout: 40), "staging Login screen did not appear")
        login.tap()
        let deadline = Date().addingTimeInterval(60)
        var lastTap = Date()
        while Date() < deadline, login.exists {
            usleep(400_000)
            dismissSystemSheets(app)
            if login.exists, Date().timeIntervalSince(lastTap) > 6 { login.tap(); lastTap = Date() }
        }
        XCTAssertFalse(login.exists, "still on the Login screen after sign-in")
        dismissSystemSheets(app)
        XCTAssertTrue(app.buttons["home.equipmentAudit"].waitForExistence(timeout: 20), "Equipment Audit tile on Home")
        XCTAssertTrue(app.buttons["home.equipmentAudit"].isHittable, "the tile fits on screen")
        return app
    }

    private func openAudit(_ app: XCUIApplication) {
        tap(app.buttons["home.equipmentAudit"])
        let card = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH 'equipmentAudit.audit.'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20), "the active audit is listed")
        shoot(app, "00-audit-list")
        card.tap()
        XCTAssertTrue(app.staticTexts["equipmentAudit.title"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["equipmentAudit.progress"].waitForExistence(timeout: 20))
    }

    private func goBack(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons["icon back"].firstMatch
        if back.waitForExistence(timeout: 5) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
    }

    /// Searches every section; "\n" submits, which dismisses the keyboard.
    private func search(_ app: XCUIApplication, _ text: String) {
        clearSearch(app)
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        if !field.isHittable { app.tables["equipmentAudit.rows"].swipeDown() }
        field.tap()
        field.typeText(text + "\n")
    }

    private func clearSearch(_ app: XCUIApplication) {
        let field = app.searchFields.firstMatch
        guard field.exists else { return }
        if field.buttons["Clear text"].exists {
            field.buttons["Clear text"].tap()
        }
        let deadline = Date().addingTimeInterval(4)
        while app.keyboards.count > 0 && Date() < deadline { usleep(200_000) }
    }

    /// Picks a row-menu item once the menu has settled.
    private func choose(_ app: XCUIApplication, _ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let item = app.sheets.buttons[title]
        XCTAssertTrue(item.waitForExistence(timeout: 8), "menu item \(title) missing", file: file, line: line)
        let deadline = Date().addingTimeInterval(5)
        while !item.isHittable && Date() < deadline { usleep(200_000) }
        usleep(700_000)
        item.tap()
    }

    /// Opens a form choice and picks an option from the searchable picker.
    private func pick(_ app: XCUIApplication, _ id: String, _ option: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(app.buttons[id], file: file, line: line)
        let picker = app.tables["equipmentAudit.picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "picker for \(id)", file: file, line: line)
        let cell = picker.staticTexts[option]
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "\(option) not offered", file: file, line: line)
        cell.tap()
        XCTAssertTrue(waitFor(app.buttons[id], "label BEGINSWITH %@", option), "\(id) shows \(option)", file: file, line: line)
    }

    private func typeInto(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        tap(field)
        field.typeText(text)
        // Put the keyboard (and its toolbar) away so the next control is reachable.
        let app = XCUIApplication()
        if app.keyboards.count > 0 {
            if app.toolbars.buttons["Done"].exists { app.toolbars.buttons["Done"].tap() }
            else if app.keyboards.buttons["Done"].exists { app.keyboards.buttons["Done"].tap() }
            else if app.keyboards.buttons["done"].exists { app.keyboards.buttons["done"].tap() }
        }
    }

    /// Taps once the element is on screen (scrolling if needed).
    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 15), "\(element) never appeared", file: file, line: line)
        var tries = 0
        while !element.isHittable && tries < 6 { XCUIApplication().swipeUp(); tries += 1 }
        element.tap()
    }

    private func waitFor(_ element: XCUIElement, _ format: String, _ args: CVarArg..., timeout: TimeInterval = 15) -> Bool {
        let predicate = NSPredicate(format: format, argumentArray: args)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }

    private func waitForState(_ app: XCUIApplication, _ equipmentId: String, _ state: String, file: StaticString = #filePath, line: UInt = #line) {
        let icon = app.images["equipmentAudit.state.\(equipmentId)"]
        if !waitFor(icon, "label == %@", state, timeout: 20) {
            let alert = app.alerts.firstMatch
            XCTFail("\(equipmentId) never became \(state)\(alert.exists ? " — alert: \(alert.label) \(alert.staticTexts.allElementsBoundByIndex.map(\.label))" : "")", file: file, line: line)
        }
    }

    private func dismissSystemSheets(_ app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for host in [app, springboard] where host.buttons["Not Now"].firstMatch.exists {
            host.buttons["Not Now"].firstMatch.tap()
        }
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        if let dir = env["KABBA_SHOT_DIR"], !dir.isEmpty {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
