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
        let app = signIn(as: "master@edm.test")
        tap(app.buttons["home.queueLine"])
        let hold = app.buttons["Maint. Hold"].firstMatch
        XCTAssertTrue(hold.waitForExistence(timeout: 30), "a machine on Maint. Hold is on the board")
        sleep(2)
        shoot(app, "80-queue-line-before")
        hold.tap()
        sleep(3)
        shoot(app, "81-queue-line-machine")
        back(app)
        XCTAssertTrue(hold.waitForExistence(timeout: 10))
        sleep(1)
        shoot(app, "82-queue-line-after")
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
        tap(app.buttons["equipment.filter"])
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

    // MARK: - Helpers

    private func signIn(as email: String, extra: [String] = []) -> XCUIApplication {
        let base = env["KABBA_BASE_URL"] ?? ""
        XCTAssertTrue(base.contains("localhost") || base.contains("127.0.0.1"), "a local server only")
        let app = XCUIApplication()
        app.launchArguments += ["-KabbaBaseURL", base, "-KabbaCompanyCode", "KABBA",
                                "-KabbaEmail", email, "-KabbaPassword", env["KABBA_PASSWORD"] ?? "edm-check-123"] + extra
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

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(element) did not appear", file: file, line: line)
        element.tap()
    }

    private func search(_ app: XCUIApplication, _ text: String) {
        let field = app.textFields["equipment.search"]
        tap(field)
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
