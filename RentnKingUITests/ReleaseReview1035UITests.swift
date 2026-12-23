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
//    testH  Manage Location: beside where the unit is; operation, actual store, reason; the implications and
//           Confirm location before anything is saved; the new location on the page and in its history.
//    testI  Manage Location while the unit is on an active Inventory Transfer: refused, with the transfer's link.
//    testJ  the ordered action plan: a plan from before reads as action 1; add, word an Other action for the
//           company list, reorder, change a status, save; the numbered plan and Open action on the machine.
//    testK  Report Damage → service ticket: the repair assessment, Save Damage & Continue; without a connection
//           the page waits; once Kabba has the damage, Continue to Service Ticket (the existing form).
//
//    testM  Home: the Option C logo panel; Damages: the search inside Filters and Reset clears it;
//           Equipment history last, three events, Show more / Show less.
//    testN  Home at an accessibility text size.
//
//    §4H (revision 4): an employee on site confirms an existing Inventory Transfer.
//    testO  a yard employee with no admin role: Transfers beside Home and + Manual Dispatch; every open transfer
//           (unassigned, another driver's, one the driver already arrived); search by an extra unit; decline;
//           an extra unit that cannot move is refused and nothing changes; retry completes the whole load;
//           a load changed behind the phone's back is refused, then refreshed; Mark Arrived keeps it open;
//           an arrived transfer offers only Mark Complete and keeps the driver's arrival.
//    testP  a driver's own transfer: Task Details › Update Transfer Status › Mark Complete; no Next Stop prompt.
//    testQ  the Transfers button, list and choices at an accessibility text size (run on the iPhone SE); read only.
//
//  Env (runner): KABBA_BASE_URL (the proxy, e.g. http://localhost:8138/api/admin/v1/), KABBA_PASSWORD,
//  KABBA_SHOT_DIR (optional), KABBA_LOOK (optional screenshot prefix, e.g. "se").
//
//  On a real iPhone (docs/releases/PHONE_TEST_1.0.35.md): KABBA_BASE_URL is the test proxy on the Mac's local address,
//  KABBA_APP_ID the "Kabba TEST" copy's bundle id. iOS keeps a test runner off the local network, so a walk prints
//  "KABBA-MODE <mode>" and the Mac's driver switches the proxy while the walk waits.
//

import XCTest

final class ReleaseReview1035UITests: XCTestCase {

    private var env: [String: String] = [:]
    /// Synthetic machines of the test database.
    private let undescribed = "TR-0011", analyzed = "TL-0001", movable = "TL-0031"

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        // Xcode hands "http://" to a phone as "http:/": put back what was written.
        env = ProcessInfo.processInfo.environment.mapValues { $0.replacingOccurrences(of: "http:/+", with: "http://", options: .regularExpression) }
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
        // Kabba answers with a draft for the record as it is now: a new one, or the one it already
        // made for this same record (it never asks the AI twice for the same record).
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: problem)
        wait(for: [gone], timeout: 90)
        XCTAssertTrue(element(app, "damage.analysis.disclaimer").waitForExistence(timeout: 10), "the draft")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'out of date'")).firstMatch.exists, "for the record as it is now")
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
        XCTAssertFalse(app.buttons["dispatch.transfers"].exists, "§4H: no Transfers for a contractor")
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
        XCTAssertFalse(app.buttons["dispatch.transfers"].exists, "§4H: a server without the transfer API shows no Transfers")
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
        XCTAssertTrue(app.buttons["dispatch.transfers"].waitForExistence(timeout: 20), "§4H: nor do Transfers")
        sleep(1)
        shoot("16-module-off-dispatch")
    }

    func testL_largeText() {
        mode("ok")
        let app = signIn(as: "master@edm.test", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openDamages(app, undescribed)
        let dispatch = reach(app, app.buttons["damage.dispatch"])
        XCTAssertTrue(dispatch.isHittable && app.buttons["damage.report"].exists, "both buttons, whole and tappable")
        shoot("17-large-text-damage")
        for _ in 0..<5 where !app.buttons["home.dispatch"].exists { back(app) }
        tap(app.buttons["home.dispatch"])
        tap(app.buttons["dispatch.manual.create"], wait: 30)
        XCTAssertTrue(app.scrollViews["manualDispatch.form"].waitForExistence(timeout: 20))
        sleep(2)
        shoot("18-large-text-form")
        leaveForm(app)
    }

    // MARK: - Manage Location, ordered plan, ticket hand-off (1.0.35)

    func testH_manageLocation() {
        mode("reset")
        defer { mode("reset") }
        let app = signIn(as: "master@edm.test")
        openDamages(app, undescribed)
        let manage = app.buttons["damage.location"]
        XCTAssertTrue(manage.waitForExistence(timeout: 10), "Manage Location beside the location")
        XCTAssertEqual(element(app, "damage.location.label").label, "South Yard")
        shoot("20-manage-location-header")
        manage.tap()
        XCTAssertTrue(app.buttons["damage.location.operation"].waitForExistence(timeout: 20))
        sleep(1)
        shoot("21-manage-location")
        tap(app.buttons["damage.location.operation"])
        pick(app, "Move to Store")
        tap(app.buttons["damage.location.store"])
        pick(app, "North Yard")
        tap(app.buttons["damage.location.reason"])
        pick(app, "Unit already moved")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'No dispatch is created. Existing damage status is retained for a store correction.'")).firstMatch.exists,
                      "the implications are stated before saving")
        shoot("21b-manage-location-filled")
        reach(app, app.buttons["damage.location.save"]).tap()
        let confirm = app.alerts.firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(confirm.label.contains("Confirm location") || confirm.staticTexts["Confirm location"].exists)
        shoot("21c-confirm-location")
        confirm.buttons["Confirm location"].tap()
        // Kabba's own words for what it recorded, then the machine's page.
        let said = app.alerts.firstMatch
        XCTAssertTrue(said.waitForExistence(timeout: 30))
        XCTAssertTrue(said.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Location recorded'")).firstMatch.exists, "what Kabba recorded")
        shoot("21c2-location-recorded-message")
        said.buttons["OK"].tap()
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 30))
        sleep(4)
        reach(app, element(app, "damage.location.label"), up: false)
        XCTAssertEqual(element(app, "damage.location.label").label, "North Yard", "the location Kabba recorded")
        shoot("21d-location-recorded")
        let recorded = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Location recorded: South Yard → North Yard'")).firstMatch
        XCTAssertTrue(reach(app, recorded).exists, "in the equipment history")
        shoot("21e-location-in-history")
    }

    func testI_manageLocationRefusedDuringTransfer() {
        mode("reset")
        defer { mode("reset") }
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.dispatch"])
        tap(app.buttons["dispatch.manual.create"], wait: 30)
        XCTAssertTrue(app.scrollViews["manualDispatch.form"].waitForExistence(timeout: 20))
        chooseTransfer(app, unit: 17, code: movable)
        tap(element(app, "manualDispatch.to"))
        pick(app, "South Yard")
        reach(app, app.buttons["manualDispatch.save"]).tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 30), "the transfer is created")
        app.alerts.firstMatch.buttons["OK"].tap()
        sleep(2)
        for _ in 0..<5 where !app.buttons["home.equipment"].exists { back(app) }
        openDamages(app, movable, all: true)
        tap(app.buttons["damage.location"])
        let conflict = element(app, "damage.location.conflict")
        XCTAssertTrue(conflict.waitForExistence(timeout: 20), "refused while the transfer is active")
        XCTAssertTrue(conflict.label.contains("only one active transfer") || app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'only one active transfer'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["damage.location.conflict.open"].exists, "with the transfer's link")
        XCTAssertFalse(app.buttons["damage.location.save"].exists, "nothing to confirm")
        sleep(1)
        shoot("22-manage-location-transfer")
    }

    func testJ_orderedActionPlan() {
        mode("reset")
        defer { mode("reset") }
        let app = signIn(as: "master@edm.test")
        openDamages(app, analyzed)
        let first = element(app, "damage.plan.item.0.title")
        XCTAssertTrue(reach(app, first).exists, "a plan from before is action 1")
        XCTAssertTrue(first.label.contains("Pressure test the lift circuit"))
        shoot("23-plan-card-before")
        reach(app, app.buttons["damage.plan"]).tap()
        XCTAssertTrue(element(app, "damage.plan.actions").waitForExistence(timeout: 20))
        sleep(1)
        reach(app, element(app, "damage.plan.actions"))
        shoot("24-action-plan-editor")

        // Create Service Ticket (the first kind), then an Other action kept for the company.
        reach(app, app.buttons["damage.plan.add"]).tap()
        XCTAssertTrue(app.buttons["damage.plan.action.kind"].waitForExistence(timeout: 10))
        sleep(1)
        shoot("24b-add-action")
        tap(app.buttons["damage.plan.action.done"])
        sleep(1)
        reach(app, app.buttons["damage.plan.add"]).tap()
        tap(app.buttons["damage.plan.action.kind"])
        pick(app, "Other")
        let label = app.textFields["damage.plan.action.label"]
        tap(label)
        label.typeText("Check the cab glass")
        app.switches["damage.plan.action.keep"].tap()
        let detail = app.textFields["damage.plan.action.detail"]
        tap(detail)
        detail.typeText("Left door")
        sleep(1)
        shoot("24c-other-action")
        tap(app.buttons["damage.plan.action.done"])
        sleep(1)
        reach(app, app.buttons["damage.plan.add"]).tap()
        tap(app.buttons["damage.plan.action.kind"])
        pick(app, "Bill Customer")
        tap(app.buttons["damage.plan.action.done"])
        sleep(1)

        // Order: Bill Customer up one; action 1 In Progress.
        reach(app, app.buttons["damage.plan.action.3.up"]).tap()
        sleep(1)
        reach(app, app.buttons["damage.plan.action.0.edit"], up: false).tap()
        tap(app.buttons["damage.plan.action.status"])
        pick(app, "In Progress")
        tap(app.buttons["damage.plan.action.done"])
        sleep(1)
        let titles = (0..<4).map { element(app, "damage.plan.action.\($0).title").label }
        XCTAssertEqual(titles, ["1. Pressure test the lift circuit", "2. Create Service Ticket", "3. Bill Customer", "4. Check the cab glass"])
        reach(app, element(app, "damage.plan.action.0"), up: false)
        shoot("25-action-plan-ordered")
        reach(app, app.buttons["damage.decision.save"]).tap()
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 30))
        sleep(4)
        let saved = element(app, "damage.plan.item.1.title")
        XCTAssertTrue(reach(app, saved).exists)
        XCTAssertEqual(saved.label, "2. Create Service Ticket")
        XCTAssertEqual(element(app, "damage.plan.item.0.status").staticTexts.firstMatch.label, "In Progress", "the badge reads the status")
        XCTAssertTrue(app.buttons["damage.plan.item.1.open"].exists, "Create Service Ticket opens Report Damage")
        XCTAssertFalse(app.buttons["damage.plan.item.3.open"].exists, "an Other action is a reminder only")
        shoot("26-plan-card-actions")

        app.buttons["damage.plan.item.1.open"].tap()
        // Two damages are open on this machine: Kabba asks which one needs the ticket.
        let which = app.tables["equipment.picker"]
        XCTAssertTrue(which.waitForExistence(timeout: 10), "which damage needs the ticket")
        XCTAssertTrue(which.cells.matching(NSPredicate(format: "label CONTAINS[c] 'New damage'")).firstMatch.exists, "or a new one")
        sleep(1)
        shoot("26b-which-damage")
        tap(which.cells.firstMatch)
        sleep(2)
        let save = app.buttons["damage.report.save"]
        XCTAssertTrue(reach(app, save).waitForExistence(timeout: 20))
        XCTAssertEqual(save.label, "Save Damage & Continue to Service Ticket", "the service ticket is asked for already")
        reach(app, element(app, "damage.report.assessment"), up: false)
        shoot("27-report-from-plan")
        tap(app.buttons["damage.report.cancel"].exists ? app.buttons["damage.report.cancel"] : reach(app, app.buttons["damage.report.cancel"]))
        if app.alerts.firstMatch.waitForExistence(timeout: 3) { app.alerts.firstMatch.buttons["Leave"].tap() }
    }

    func testK_reportToServiceTicket() {
        mode("reset")
        defer { mode("reset") }
        let app = signIn(as: "master@edm.test")
        openDamages(app, analyzed)
        tap(app.buttons["damage.report"])
        let note = app.textViews["damage.report.note"]
        tap(note)
        note.typeText("Cracked hydraulic fitting at the lift arm")
        let reason = reach(app, app.textFields["damage.report.reason"])
        tap(reason)
        reason.typeText("Camera unavailable\n")
        let ticket = reach(app, element(app, "damage.report.assessment.2"))
        XCTAssertEqual(app.buttons["damage.report.save"].label, "Save and send")
        ticket.tap()
        sleep(1)
        XCTAssertEqual(app.buttons["damage.report.save"].label, "Save Damage & Continue to Service Ticket")
        reach(app, app.buttons["damage.report.save"])
        shoot("28-report-assessment")

        mode("cut")
        app.buttons["damage.report.save"].tap()
        XCTAssertTrue(app.scrollViews["damage.handoff.page"].waitForExistence(timeout: 20), "saved once, then the hand-off")
        sleep(3)
        XCTAssertFalse(app.buttons["damage.handoff.continue"].exists, "no ticket form before Kabba has the damage")
        shoot("29a-handoff-waiting")
        mode("ok")
        let next = app.buttons["damage.handoff.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 150), "continues by itself once Kabba has the damage")
        sleep(1)
        shoot("29b-handoff-ready")
        tap(app.buttons["damage.handoff.done"])
        XCTAssertTrue(app.scrollViews["damage.story"].waitForExistence(timeout: 20))
    }

    func testM_homeFiltersAndHistory() {
        mode("reset")
        defer { mode("reset") }
        let app = signIn(as: "master@edm.test")
        let brand = element(app, "home.brand")
        XCTAssertTrue(brand.waitForExistence(timeout: 20), "the Option C logo panel")
        let tile = app.buttons["home.equipment"]
        XCTAssertTrue(tile.waitForExistence(timeout: 20))
        XCTAssertLessThan(brand.frame.maxY, tile.frame.minY, "above the tiles")
        let left = app.buttons["home.queueLine"], right = app.buttons["home.dispatch"]
        XCTAssertEqual(brand.frame.minX, left.frame.minX, accuracy: 2, "lined up with the tiles' left edge")
        XCTAssertEqual(brand.frame.maxX, right.frame.maxX, accuracy: 2, "and their right edge")
        sleep(1)
        shoot("30-home-option-c")

        tap(tile)
        tap(app.buttons["equipment.mode.damages"])
        sleep(2)
        XCTAssertFalse(app.textFields["equipment.search"].exists, "no separate search above the list")
        shoot("31-damages-list")
        app.buttons["equipment.filter"].tap()
        let field = app.textFields["equipment.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the search is in Filters")
        tap(field)
        field.typeText(analyzed + "\n")
        sleep(2)
        XCTAssertTrue(app.cells["equipment.row.\(analyzed)"].exists)
        XCTAssertFalse(app.cells["equipment.row.\(undescribed)"].exists, "the search narrows the list")
        shoot("31b-filters-search")
        tap(app.buttons["equipment.filter.reset"])
        sleep(2)
        XCTAssertNotEqual(app.textFields["equipment.search"].value as? String, analyzed, "Reset clears the search")
        XCTAssertTrue(app.cells["equipment.row.\(undescribed)"].waitForExistence(timeout: 10), "every machine again")
        shoot("31c-filters-reset")
        for _ in 0..<5 where !app.buttons["home.equipment"].exists { back(app) }

        openDamages(app, analyzed)
        let more = reach(app, app.buttons["damage.history.more"])
        XCTAssertTrue(more.exists, "history shows three events first")
        shoot("32-history-three")
        more.tap()
        sleep(1)
        let less = reach(app, app.buttons["damage.history.less"])
        XCTAssertTrue(less.exists)
        shoot("32b-history-more")
        less.tap()
        sleep(1)
        XCTAssertTrue(reach(app, app.buttons["damage.history.more"]).exists, "folded again")
    }

    func testN_homeLargeText() {
        mode("ok")
        let app = signIn(as: "master@edm.test", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertTrue(element(app, "home.brand").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["home.equipment"].exists)
        sleep(1)
        shoot("33-home-large-text")
    }

    // MARK: - Steps

    // MARK: - §4H Inventory Transfer confirmation

    func testO_transfersForAYardEmployee() {
        mode("reset"); mode("seed4h")
        defer { mode("on4h") }   // the transfers stay for the database check after the walk; the next reset clears them
        let app = signIn(as: "yard@edm.test")
        tap(app.buttons["home.dispatch"])
        let transfers = app.buttons["dispatch.transfers"]
        XCTAssertTrue(transfers.waitForExistence(timeout: 30), "Transfers for an active employee")
        XCTAssertTrue(app.buttons["dispatch.manual.create"].waitForExistence(timeout: 20), "+ Manual Dispatch stays")
        sleep(2)
        shoot("40-dispatch-transfers")
        transfers.tap()
        XCTAssertTrue(app.navigationBars["Inventory Transfers"].waitForExistence(timeout: 20))
        let unassigned = transferRow(app, "TL-0033")
        XCTAssertTrue(unassigned.waitForExistence(timeout: 30), "the unassigned transfer, listed with its extra unit")
        XCTAssertTrue(says(unassigned, "Unassigned"))
        XCTAssertTrue(says(unassigned, "Tie downs"), "the typed item of the saved load")
        XCTAssertTrue(says(transferRow(app, "TL-0034"), "Dana Driver"), "another driver's transfer")
        XCTAssertTrue(says(transferRow(app, "TL-0005"), "Arrived"), "a transfer the driver already marked Arrived")
        sleep(1)
        shoot("41-transfers-list")

        let search = app.searchFields.firstMatch
        tap(search)
        search.typeText("tl-0033")
        sleep(2)
        XCTAssertTrue(transferRow(app, "TL-0033").exists, "search finds an additional unit")
        XCTAssertFalse(transferRow(app, "TL-0034").exists)
        shoot("42-transfers-search")
        endSearch(app)
        XCTAssertTrue(transferRow(app, "TL-0034").waitForExistence(timeout: 10), "the whole list again")

        let choice = app.alerts["North Yard → South Yard"]
        tap(transferRow(app, "TL-0033"))
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        XCTAssertTrue(choice.buttons["Mark Complete"].exists && choice.buttons["Mark Arrived"].exists)
        XCTAssertFalse(choice.buttons["Mark On My Way"].exists, "no departure for a transfer without a driver")
        XCTAssertTrue(says(choice, "entire load"), "the whole saved load is the condition")
        shoot("43-unassigned-actions")
        choice.buttons["Cancel"].tap()
        sleep(1)
        XCTAssertTrue(transferRow(app, "TL-0033").exists, "declined: still open")

        let notice = app.alerts["Inventory Transfer"]
        mode("off4h")
        tap(transferRow(app, "TL-0033"))
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        choice.buttons["Mark Complete"].tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "Kabba's refusal")
        XCTAssertTrue(says(notice, "could not be updated"), "the server's own sentence")
        shoot("44-extra-unit-refused")
        notice.buttons["OK"].tap()
        mode("on4h")
        sleep(1)
        XCTAssertTrue(transferRow(app, "TL-0033").exists, "refused: still open")

        tap(transferRow(app, "TL-0033"))
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        choice.buttons["Mark Complete"].tap()
        XCTAssertTrue(gone(transferRow(app, "TL-0033"), 30), "the whole load completed: no longer open")
        sleep(1)
        shoot("45-unassigned-completed")

        tap(transferRow(app, "TL-0034"))
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        XCTAssertTrue(choice.buttons["Mark On My Way"].exists, "an assigned driver's trip may record On My Way")
        shoot("46-assigned-actions")
        mode("stale4h")
        choice.buttons["Mark Complete"].tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 30))
        XCTAssertTrue(says(notice, "This transfer changed"), "a load changed since the list was read is refused")
        shoot("47-changed-refused")
        notice.buttons["OK"].tap()
        sleep(1)
        let first = transferRow(app, "TL-0034").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        #if targetEnvironment(simulator)
        first.press(forDuration: 0.05, thenDragTo: first.withOffset(CGVector(dx: 0, dy: 320)))
        #else
        // A real iPhone needs a longer, slower pull that is held until the list starts refreshing.
        first.press(forDuration: 0.1, thenDragTo: first.withOffset(CGVector(dx: 0, dy: 420)), withVelocity: .slow, thenHoldForDuration: 1.0)
        #endif
        sleep(4)
        tap(transferRow(app, "TL-0034"))
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        choice.buttons["Mark Arrived"].tap()
        let arrived = app.cells.containing(NSPredicate(format: "label CONTAINS 'TL-0034'"))
            .containing(NSPredicate(format: "label CONTAINS 'Arrived'")).firstMatch
        XCTAssertTrue(arrived.waitForExistence(timeout: 30), "Arrived and still open")

        tap(transferRow(app, "TL-0005"))
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        XCTAssertTrue(choice.buttons["Mark Complete"].exists)
        XCTAssertFalse(choice.buttons["Mark Arrived"].exists || choice.buttons["Mark On My Way"].exists, "only Mark Complete after arrival")
        XCTAssertTrue(says(choice, "recorded arrival will be preserved"))
        shoot("48-arrived-complete-only")
        choice.buttons["Mark Complete"].tap()
        XCTAssertTrue(gone(transferRow(app, "TL-0005"), 30))
        sleep(1)
        shoot("49-after-confirmations")
        app.navigationBars["Inventory Transfers"].buttons["Done"].tap()
        sleep(1)
    }

    func testP_driverConfirmsOwnTransferFromTaskDetails() {
        mode("reset"); mode("seed4h")
        let app = signIn(as: "driver@edm.test")
        tap(app.buttons["home.dispatch"])
        XCTAssertTrue(app.buttons["dispatch.transfers"].waitForExistence(timeout: 30), "a staff driver is an active employee")
        // The transfer's own card (its route "North Yard → South Yard"), not an order card whose damage-hold line names TL-0006.
        let card = app.cells.containing(NSPredicate(format: "label CONTAINS 'TL-0006'")).containing(NSPredicate(format: "label CONTAINS '→'")).firstMatch
        if !card.waitForExistence(timeout: 30) { print(app.debugDescription) }
        sleep(2)
        shoot("50-driver-board")
        reach(app, card).tap()
        let update = app.buttons["Update Transfer Status"]
        XCTAssertTrue(reach(app, update).waitForExistence(timeout: 20), "Task Details offers Update Transfer Status")
        shoot("51-task-details-update")
        update.tap()
        let choice = app.alerts["North Yard → South Yard"]
        XCTAssertTrue(choice.waitForExistence(timeout: 30))
        XCTAssertTrue(choice.buttons["Mark On My Way"].exists, "her own assigned trip")
        shoot("52-own-transfer-actions")
        choice.buttons["Mark Complete"].tap()
        XCTAssertTrue(gone(update, 30), "back on the board")
        sleep(3)
        XCTAssertFalse(app.staticTexts["What are you doing next?"].exists, "an employee confirmation never starts Next Stop")
        XCTAssertFalse(element(app, "nextStop.mainMenu").exists)
        shoot("53-driver-board-after")
    }

    func testQ_transfersLargeText() {
        mode("reset"); mode("seed4h")
        let app = signIn(as: "yard@edm.test", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        tap(app.buttons["home.dispatch"])
        let transfers = app.buttons["dispatch.transfers"]
        XCTAssertTrue(transfers.waitForExistence(timeout: 30))
        XCTAssertTrue(transfers.isHittable, "Transfers stays reachable at a large text size")
        XCTAssertEqual(transfers.label, "Inventory Transfers", "VoiceOver reads the full name")
        sleep(2)
        shoot("54-dispatch-large-text")
        transfers.tap()
        let row = transferRow(app, "TL-0033")
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        sleep(1)
        shoot("55-transfers-large-text")
        row.tap()
        let choice = app.alerts["North Yard → South Yard"]
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        XCTAssertTrue(choice.buttons["Mark Complete"].exists)
        shoot("56-choices-large-text")
        choice.buttons["Cancel"].tap()
        sleep(1)
        XCTAssertTrue(transferRow(app, "TL-0033").exists, "nothing chosen, nothing changed")
    }

    /// The release check (2026-12-23): at the LARGEST accessibility text size (Accessibility XXXL) the whole load of a
    /// transfer (TL-0032, TL-0033 and the extra line "Tie downs") can be read in the list and in the choice before
    /// anything is confirmed. Cancel changes nothing.
    func testR_transferLoadLargestText() {
        mode("reset"); mode("seed4h")
        let app = signIn(as: "yard@edm.test", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        tap(reach(app, app.buttons["home.dispatch"]))
        let transfers = app.buttons["dispatch.transfers"]
        XCTAssertTrue(transfers.waitForExistence(timeout: 30))
        reach(app, transfers)
        XCTAssertTrue(transfers.isHittable, "Transfers stays reachable at the largest text size")
        sleep(2)
        shoot("57-dispatch-largest-text")
        transfers.tap()
        let load = ["TL-0032", "TL-0033", "Tie downs"]
        let row = transferRow(app, "TL-0033")
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        sleep(1)
        let rowText = row.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        print("KABBA-ROW \(rowText.replacingOccurrences(of: "\n", with: " / "))")
        for words in load { XCTAssertTrue(rowText.contains(words), "the list names \(words)") }
        shoot("58-transfers-largest-text")
        for _ in 0..<3 { app.swipeUp(velocity: .slow); usleep(500_000) }
        shoot("59-transfers-largest-text-scrolled")
        for _ in 0..<6 { app.swipeDown(velocity: .slow); usleep(300_000) }
        sleep(1)
        let first = transferRow(app, "TL-0033")
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        if !first.isHittable { reach(app, first, up: false) }
        first.tap()
        let choice = app.alerts["North Yard → South Yard"]
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        let message = choice.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        print("KABBA-CHOICE \(message.replacingOccurrences(of: "\n", with: " / "))")
        for words in load { XCTAssertTrue(message.contains(words), "the choice names \(words)") }
        XCTAssertTrue(message.contains("entire load"), "the instruction is there too")
        sleep(1)
        shoot("60-choice-largest-text")
        // The message scrolls: drag it up to the end, then the choices.
        for i in 0..<4 {
            let from = choice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            from.press(forDuration: 0.05, thenDragTo: choice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
            usleep(600_000)
            shoot("61-choice-largest-text-\(i + 1)")
        }
        let complete = choice.buttons["Mark Complete"]
        XCTAssertTrue(complete.exists)
        for _ in 0..<4 where !complete.isHittable {
            let from = choice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
            from.press(forDuration: 0.05, thenDragTo: choice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
            usleep(600_000)
        }
        XCTAssertTrue(complete.isHittable, "Mark Complete can be reached")
        let cancel = choice.buttons["Cancel"]
        for _ in 0..<4 where !cancel.isHittable {
            let from = choice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
            from.press(forDuration: 0.05, thenDragTo: choice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
            usleep(600_000)
        }
        shoot("62-choice-largest-text-buttons")
        XCTAssertTrue(cancel.isHittable, "Cancel can be reached")
        cancel.tap()
        sleep(1)
        XCTAssertTrue(transferRow(app, "TL-0033").exists, "nothing chosen, nothing changed")
    }

    private func transferRow(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.tables.cells.containing(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// iOS 26 puts the search at the bottom with a close button; earlier versions show Cancel.
    private func endSearch(_ app: XCUIApplication) {
        if app.buttons["Clear text"].exists { app.buttons["Clear text"].tap() }
        for label in ["Cancel", "Close"] where app.buttons[label].firstMatch.exists {
            app.buttons[label].firstMatch.tap()
            break
        }
        sleep(2)
        if app.keyboards.count > 0 { print(app.debugDescription) }
    }

    private func says(_ element: XCUIElement, _ words: String) -> Bool {
        element.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch.exists
            || element.label.localizedCaseInsensitiveContains(words)
    }

    private func gone(_ element: XCUIElement, _ timeout: TimeInterval) -> Bool {
        let done = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter.wait(for: [done], timeout: timeout) == .completed
    }

    private func openDamages(_ app: XCUIApplication, _ unit: String, all: Bool = false) {
        tap(app.buttons["home.equipment"])
        tap(app.buttons["equipment.mode.damages"])
        sleep(1)
        if all { tap(app.buttons["equipment.scope.all"]); sleep(2) }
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
        #if targetEnvironment(simulator)
        guard let base = env["KABBA_BASE_URL"], let url = URL(string: "/__mode/\(name)", relativeTo: URL(string: base)) else { return XCTFail("KABBA_BASE_URL") }
        let done = expectation(description: name)
        URLSession.shared.dataTask(with: url) { data, _, _ in
            XCTAssertEqual(data.map { String(decoding: $0, as: UTF8.self) }, name, "the test proxy answers")
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 40)
        #else
        print("KABBA-MODE \(name) ")
        sleep(name == "seed4h" ? 30 : name == "reset" ? 12 : 6)
        #endif
    }

    private func signIn(as email: String, extra: [String] = []) -> XCUIApplication {
        let base = env["KABBA_BASE_URL"] ?? ""
        let host = URL(string: base)?.host ?? ""
        XCTAssertTrue(["localhost", "127.", "192.168.", "10."].contains { host.hasPrefix($0) }, "a test server on this Mac or its local network only")
        let app = target()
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
        // At the very edge, a drag on a real iPhone can leave the app: a little further in there.
        #if targetEnvironment(simulator)
        let x: CGFloat = 0.02
        #else
        let x: CGFloat = 0.15
        #endif
        for _ in 0..<tries where !(element.exists && element.isHittable) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: up ? 0.62 : 0.42))
            from.press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: up ? 0.3 : 0.75)))
            usleep(500_000)
        }
        return element
    }

    private func back(_ app: XCUIApplication) {
        let icon = app.buttons["icon back"].firstMatch
        if icon.exists { icon.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        sleep(2)
    }

    /// The app under test: on an iPhone the "Kabba TEST" copy (KABBA_APP_ID), which Xcode cannot start by its path.
    private func target() -> XCUIApplication { env["KABBA_APP_ID"].map { XCUIApplication(bundleIdentifier: $0) } ?? XCUIApplication() }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func tap(_ element: XCUIElement, wait: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForExistence(timeout: wait) { print(target().debugDescription) }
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
