//
//  LightDesignHostedTests.swift
//  RentnKing — the light look of 1.0.34 (owner's design, 2026-12-20)
//
//  What the redesign promises: one palette, readable text, the pills mean what the old
//  buttons and checkboxes meant, Start / Resume is only a name, and Directions records nothing.
//

import XCTest
@testable import RentnKing

final class LightDesignHostedTests: XCTestCase {

    // MARK: Palette

    private func hex(_ color: UIColor, _ style: UIUserInterfaceStyle = .light) -> String {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    private func contrast(_ a: UIColor, _ b: UIColor) -> Double {
        func light(_ color: UIColor) -> Double {
            var (r, g, b, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            color.getRed(&r, green: &g, blue: &b, alpha: &alpha)
            func part(_ value: CGFloat) -> Double { value <= 0.03928 ? Double(value) / 12.92 : pow((Double(value) + 0.055) / 1.055, 2.4) }
            return 0.2126 * part(r) + 0.7152 * part(g) + 0.0722 * part(b)
        }
        let (x, y) = (light(a), light(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    func testTheApprovedPalette() {
        XCTAssertEqual(hex(LightTheme.page), "F4F6F7")
        XCTAssertEqual(hex(LightTheme.card), "FFFFFF")
        XCTAssertEqual(hex(LightTheme.text), "152C3C")
        XCTAssertEqual(hex(LightTheme.secondaryText), "5E7180")
        XCTAssertEqual(hex(LightTheme.divider), "E1E7EB")
        XCTAssertEqual(hex(LightTheme.teal), "087E83")
        XCTAssertEqual(hex(LightTheme.returnPurple), "62558D")
        XCTAssertEqual(hex(LightTheme.confirm), "23804B")
        XCTAssertEqual(hex(LightTheme.pillTrack), "E8EDEF")
    }

    /// The older screens take their colors from the app's color assets: the same palette, also on
    /// a phone set to dark.
    func testTheColorAssetsAreTheSamePalette() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            XCTAssertEqual(hex(.background, style), "F4F6F7")
            XCTAssertEqual(hex(.primary, style), "152C3C")
            XCTAssertEqual(hex(.secondary, style), "087E83")
            XCTAssertEqual(hex(.secondaryText, style), hex(UIColor(named: "secondaryText") ?? .clear, style))
        }
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIUserInterfaceStyle") as? String, "Light")
    }

    func testTextIsReadable() {
        let pairs: [(String, UIColor, UIColor)] = [
            ("text on page", LightTheme.text, LightTheme.page), ("text on card", LightTheme.text, LightTheme.card),
            ("secondary on page", LightTheme.secondaryText, LightTheme.page), ("secondary on card", LightTheme.secondaryText, LightTheme.card),
            ("teal on page", LightTheme.teal, LightTheme.page), ("white on teal", .white, LightTheme.teal),
            ("page on teal", LightTheme.page, LightTheme.teal), ("white on purple", .white, LightTheme.returnPurple),
            ("white on green", .white, LightTheme.confirm), ("pill text", LightTheme.pillText, LightTheme.pillTrack),
            ("danger on page", LightTheme.danger, LightTheme.page),
        ]
        for (name, front, back) in pairs { XCTAssertGreaterThanOrEqual(contrast(front, back), 4.48, name) }
        for tone in LightTone.allCases { XCTAssertGreaterThanOrEqual(contrast(tone.foreground, tone.background), 4.5, tone.rawValue) }
        XCTAssertGreaterThanOrEqual(contrast(LightTheme.disabledText, LightTheme.disabledBackground), 3, "not available, still to be read")
    }

    func testStatusColors() {
        XCTAssertEqual(LightTone.status("Available"), .green)
        XCTAssertEqual(LightTone.status("Maint. Hold"), .amber)
        XCTAssertEqual(LightTone.status("Damaged"), .red)
        XCTAssertEqual(LightTone.status("Rented"), .blue)
        XCTAssertEqual(LightTone.payment("Paid"), .green)
        XCTAssertEqual(LightTone.payment("pending"), .amber)
        XCTAssertEqual(LightTone.payment("Failed"), .red)
        func warning(_ code: String) -> LightTone { AssemblyReviewViewController.warningTone(AssemblyWarning(code: code, label: code)) }
        XCTAssertEqual(warning("maintenance_hold"), .amber, "a hold is not damage")
        XCTAssertEqual(warning("damaged"), .red)
        XCTAssertEqual(warning("rented"), .blue)
        XCTAssertEqual(warning("wrong_location"), .red)
    }

    // MARK: Pills

    func testAPillTellsOfAChoiceOnceAndOnlyWhenAPersonMadeIt() {
        let pill = LightPill([.init(title: "All"), .init(title: "Deliveries"), .init(title: "Returns")])
        var chosen: [Int] = []
        pill.onSelect = { chosen.append($0) }
        pill.select(2)
        XCTAssertEqual(pill.selectedIndex, 2)
        XCTAssertTrue(chosen.isEmpty, "the screen setting it is not a choice")
        pill.button("Deliveries")?.sendActions(for: .touchUpInside)
        pill.button("Deliveries")?.sendActions(for: .touchUpInside)
        XCTAssertEqual(chosen, [1])
        XCTAssertEqual(pill.buttons.map { $0.accessibilityTraits.contains(.selected) }, [false, true, false])
    }

    /// Found in review: the old Queue Line tabs reloaded on every tap, also of the tab already shown.
    func testTappingTheChosenOptionAgainIsReportedSeparately() {
        let pill = LightPill([.init(title: "Pending"), .init(title: "Staged")])
        var chosen: [Int] = [], again: [Int] = []
        pill.onSelect = { chosen.append($0) }
        pill.onReselect = { again.append($0) }
        pill.select(0)
        pill.button("Pending")?.sendActions(for: .touchUpInside)
        pill.button("Staged")?.sendActions(for: .touchUpInside)
        pill.button("Staged")?.sendActions(for: .touchUpInside)
        XCTAssertEqual(chosen, [1])
        XCTAssertEqual(again, [0, 1])
    }

    func testQueueLineReloadsWhenTheShownTabIsTappedAgain() {
        let screen = QueueLineViewController()
        _ = UINavigationController(rootViewController: screen)
        screen.loadViewIfNeeded()
        let before = screen.loadSerial
        guard let pending = screen.view.lightPill(id: "queueLine.stage")?.button("Pending") else { return XCTFail("no stage pill") }
        pending.sendActions(for: .touchUpInside)
        XCTAssertEqual(screen.loadSerial, before + 1, "the list is loaded again")
    }

    func testACompactPillStillTakesAFullFinger() {
        let pill = LightPill([.init(title: "Today"), .init(title: "All")], size: .compact)
        pill.frame = CGRect(x: 0, y: 0, width: 140, height: 36)
        pill.layoutIfNeeded()
        XCTAssertTrue(pill.point(inside: CGPoint(x: 20, y: -4), with: nil))
        XCTAssertTrue(pill.point(inside: CGPoint(x: 20, y: 39), with: nil))
        XCTAssertFalse(pill.point(inside: CGPoint(x: 20, y: -5), with: nil))
    }

    func testDispatchTypePillIsTheTwoOldSwitches() throws {
        let storyboard = UIStoryboard(name: GlobalMainConstants.SCHEDULE_MODEL, bundle: nil)
        let vc = try XCTUnwrap(storyboard.instantiateViewController(withIdentifier: "DispatchListViewController") as? DispatchListViewController)
        vc.isReachable = { false }
        vc.loadViewIfNeeded()
        let expected: [(delivery: Bool, returns: Bool)] = [(true, true), (true, false), (false, true)]
        for (index, want) in expected.enumerated() {
            vc.typeChanged(index)
            XCTAssertEqual(vc.isDeliverySelect, want.delivery, "\(index)")
            XCTAssertEqual(vc.isReturnSelect, want.returns, "\(index)")
            XCTAssertEqual(vc.typePill.selectedIndex, index)
        }
        XCTAssertEqual(vc.typePill.options.map(\.title), ["All", "Deliveries", "Returns"])
        XCTAssertEqual(vc.dayPill.options.map(\.title), ["Today", "All"])
    }

    func testScheduleAllIsBothOldCheckboxes() throws {
        let storyboard = UIStoryboard(name: GlobalMainConstants.SCHEDULE_MODEL, bundle: nil)
        let vc = try XCTUnwrap(storyboard.instantiateViewController(withIdentifier: "ScheduleListViewController") as? ScheduleListViewController)
        vc.loadViewIfNeeded()
        let expected: [(truck: Bool, store: Bool, mode: String)] = [(true, false, "Truck"), (false, true, "Store"), (true, true, "All")]
        for (index, want) in expected.enumerated() {
            vc.isSelectDelivery = index != 1
            vc.isSelectPickup = index != 0
            vc.setDeliveryType()
            XCTAssertEqual(vc.isSelectDelivery, want.truck)
            XCTAssertEqual(vc.isSelectPickup, want.store)
            XCTAssertEqual(vc.transportPill.selectedIndex, index)
            XCTAssertEqual(vc.selectDeliveryType, want.mode)
        }
        XCTAssertEqual(vc.transportPill.options.map(\.title), ["Truck", "Store", "All"])
        XCTAssertEqual(vc.dayPill.options.map(\.title), ["Today", "Tomorrow", "All"])
    }

    // MARK: A job

    private func row(delivery: Bool, left: Bool = false) throws -> SchedulesModel {
        let checklist: [String: Any] = left ? ["ready_to_go_at": "2026-12-20 09:00:00"] : [:]
        return try XCTUnwrap(SchedulesModel(JSON: [
            "unique_id": "OP-1", "product_name": "Skid Steer", "is_delivered": !delivery, "is_returned": false,
            "delivery_date": "12/20/2026", "delivery_time": "9:00 AM", "pickup_date": "12/21/2026", "pickup_time": "4:00 PM",
            "delivery_checklist": checklist, "pickup_checklist": checklist,
            "order": ["id": 5960, "customer_name": "Test Customer", "customer_phone": "(865) 555-0142",
                      "delivery_address": ["full_address": "1 Test Road, Testville, TN 37000"]],
        ]))
    }

    func testStartAndResumeAreNamesForTheSavedProgress() throws {
        func title(_ delivery: Bool, saved: Bool, left: Bool = false) throws -> String {
            DispatchJobPresentation(row: try row(delivery: delivery, left: left), hasSavedProgress: saved).actionTitle
        }
        XCTAssertEqual(try title(true, saved: false), "Start Delivery")
        XCTAssertEqual(try title(true, saved: true), "Resume Delivery")
        XCTAssertEqual(try title(true, saved: false, left: true), "Resume Delivery")
        XCTAssertEqual(try title(false, saved: false), "Start Return")
        XCTAssertEqual(try title(false, saved: true), "Resume Return")

        let delivery = DispatchJobPresentation(row: try row(delivery: true), hasSavedProgress: false)
        XCTAssertEqual(hex(delivery.actionColor), "087E83")
        XCTAssertFalse(delivery.isInProgress)
        let back = DispatchJobPresentation(row: try row(delivery: false), hasSavedProgress: true)
        XCTAssertEqual(hex(back.actionColor), "62558D")
        XCTAssertTrue(back.isInProgress)
        XCTAssertEqual(back.dateTime, "12/21/2026 · 4:00 PM", "a return shows the return's date")
    }

    func testTheJobHeaderShowsTheJob() throws {
        let header = DispatchJobHeader(hasAction: true)
        header.show(DispatchJobPresentation(row: try row(delivery: true), hasSavedProgress: true), showsOrderNumber: true)
        XCTAssertTrue(header.dateLabel.text?.contains("12/20/2026 · 9:00 AM") ?? false)
        XCTAssertTrue(header.customerLabel.text?.contains("Test Customer") ?? false)
        XCTAssertEqual(header.phoneButton.configuration?.title, "(865) 555-0142")
        XCTAssertFalse(header.progressBadge.superview?.isHidden ?? true)
        XCTAssertEqual(header.actionButton.configuration?.title, "Resume Delivery")
        XCTAssertTrue(header.route.toLabel.attributedText?.string.contains("1 Test Road") ?? false, "a delivery goes to the customer")
        header.show(DispatchJobPresentation(row: try row(delivery: false), hasSavedProgress: false), showsOrderNumber: true)
        XCTAssertTrue(header.route.fromLabel.attributedText?.string.contains("1 Test Road") ?? false, "a return comes from the customer")
        XCTAssertTrue(header.progressBadge.superview?.isHidden ?? false)
        XCTAssertEqual(header.actionButton.configuration?.title, "Start Return")
    }

    /// Found on an iPhone SE at the largest text size: "Mai…Hold" on Queue Line.
    func testABadgeGrowsWithTheTextButStaysWhole() {
        let biggest = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        XCTAssertLessThanOrEqual(LightFont.font(11, .bold, maximum: LightBadge.largest, traits: biggest).pointSize, LightBadge.largest)
        let badge = LightBadge("Maint. Hold", tone: .amber)
        XCTAssertEqual(badge.contentCompressionResistancePriority(for: .horizontal), .required, "a name beside it gives way, not the status")
    }

    /// Found on an iPhone SE at the largest text size: the phone number was cut off ("(555) 010-01…").
    func testAtTheLargestTextThePhoneNumberWrapsInsteadOfBeingCutOff() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("trait overrides need iOS 17") }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        let header = DispatchJobHeader(hasAction: true)
        header.frame = CGRect(x: 0, y: 0, width: 343, height: 600)
        window.addSubview(header)
        window.isHidden = false
        defer { window.isHidden = true }
        header.show(DispatchJobPresentation(row: try row(delivery: true), hasSavedProgress: false), showsOrderNumber: true)

        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        window.layoutIfNeeded(); header.layoutIfNeeded()
        XCTAssertEqual(header.phoneButton.configuration?.titleLineBreakMode, .byWordWrapping)
        XCTAssertEqual(header.driverButton.configuration?.titleLineBreakMode, .byWordWrapping)
        XCTAssertEqual(header.phoneButton.configuration?.title, "(865) 555-0142", "the whole number")

        window.traitOverrides.preferredContentSizeCategory = .large
        window.layoutIfNeeded(); header.layoutIfNeeded()
        XCTAssertEqual(header.phoneButton.configuration?.titleLineBreakMode, .byTruncatingTail, "beside the name, as before")
    }

    /// Looking at the way is not leaving.
    func testDirectionsRecordNothing() throws {
        let vc = DispatchListViewController()
        let nav = UINavigationController(rootViewController: vc)
        vc.arrDispatchList = [try row(delivery: true)]
        var opened: [String] = []
        vc.openMaps = { address, done in opened.append(address); done(true) }
        let before = KabbaSync.engine?.snapshot().count

        vc.showDirections(at: 0)

        XCTAssertEqual(opened, ["1 Test Road, Testville, TN 37000"])
        XCTAssertEqual(KabbaSync.engine?.snapshot().count, before, "nothing to send to Kabba")
        XCTAssertTrue(nav.topViewController === vc, "still on Dispatch")
        XCTAssertFalse(vc.hasSavedDriverProgress(vc.arrDispatchList[0], leg: DriverChecklistLocalState.legDelivery), "and the job is not started")
        XCTAssertFalse((DirectionsNotice.alert().message ?? "").contains("saved"), "the notice claims no saved status")
    }

    // MARK: Order Details

    func testEachLegOfAnOrderSaysWhoDrives() throws {
        let storyboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
        let vc = try XCTUnwrap(storyboard.instantiateViewController(withIdentifier: "OrderDetailsViewController") as? OrderDetailsViewController)
        vc.loadViewIfNeeded()
        let cell = try XCTUnwrap(vc.tblView.dequeueReusableCell(withIdentifier: "CartListCell") as? CartListCell)
        cell.showLeg(isDelivery: true, byTruck: true, store: "Bon Aqua", date: "12/20/2026")
        cell.showLeg(isDelivery: false, byTruck: false, store: nil, date: nil)
        XCTAssertEqual(cell.lblDelivery.attributedText?.string, "Delivery From: Bon Aqua")
        XCTAssertEqual(cell.lblDeliveryDate?.text, "12/20/2026")
        XCTAssertEqual(cell.imgDelivery.accessibilityLabel, "Our truck")
        XCTAssertEqual(hex(cell.imgDelivery.tintColor), "087E83")
        XCTAssertEqual(cell.lblPickup.attributedText?.string, "Return To: Pending")
        XCTAssertEqual(cell.lblPickupDate?.text, "")
        XCTAssertEqual(cell.imgPickup.accessibilityLabel, "Customer at the store")
        XCTAssertEqual(hex(cell.imgPickup.tintColor), "62558D")
    }

    /// The office can give a leg to the customer after checkout: the icon follows the line, not the
    /// checkout's copy, and the other leg is not touched.
    func testALegFollowsTheScheduleAsItIsNow() throws {
        let frozen: [String: Any] = ["delivery_transport_mode": "Truck", "pickup_transport_mode": "Truck", "delivery_date": "12/01/2026", "pickup_date": "12/02/2026"]
        let line = try XCTUnwrap(ProductModel(JSON: ["unique_id": "OP-1", "product_data": frozen, "delivery_transport_mode": "Truck",
                                                     "pickup_transport_mode": "Store", "delivery_date": "12/20/2026", "pickup_date": ""]))
        XCTAssertTrue(line.legByTruck(isDelivery: true))
        XCTAssertFalse(line.legByTruck(isDelivery: false), "the customer brings it back")
        XCTAssertEqual(line.legDate(isDelivery: true), "12/20/2026")
        XCTAssertEqual(line.legDate(isDelivery: false), "12/02/2026", "an empty value is no answer")
        let older = try XCTUnwrap(ProductModel(JSON: ["unique_id": "OP-1", "product_data": frozen]))
        XCTAssertTrue(older.legByTruck(isDelivery: false), "a copy saved without the line's own values")
    }

    // MARK: Cameras

    func testACameraKeepsWhiteStatusTextAndGivesItBack() {
        let original = LightChrome.setStatusBar
        defer { LightChrome.setStatusBar = original }
        var styles: [UIStatusBarStyle] = []
        LightChrome.setStatusBar = { styles.append($0) }
        let camera = UIViewController()
        LightChrome.enterDark(camera)
        LightChrome.leaveDark(camera)
        XCTAssertEqual(styles, [.lightContent, .darkContent])
    }

    // MARK: Privacy Policy (build 1024)

    func testThePrivacyPolicyIsThePublishedPage() {
        XCTAssertEqual(PrivacyPolicy.url.absoluteString, "https://kabba.ai/privacy-policy", "the page App Store Connect links to")
    }

    /// Opens the screen on the smallest iPhone, taps its link and returns what was opened.
    private func tapPrivacyPolicy(of screen: UIViewController, id: String, file: StaticString = #filePath, line: UInt = #line) throws -> (link: UIButton, window: UIWindow, opened: [URL]) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.rootViewController = screen
        window.isHidden = false
        window.layoutIfNeeded()
        let link = try XCTUnwrap(screen.view.button(id: id), "no \(id)", file: file, line: line)
        let original = PrivacyPolicy.open
        defer { PrivacyPolicy.open = original }
        var opened: [URL] = []
        PrivacyPolicy.open = { opened.append($0) }
        let middle = link.convert(CGPoint(x: link.bounds.midX, y: link.bounds.midY), to: window)
        XCTAssertTrue(window.hitTest(middle, with: nil) === link, "nothing lies over the link", file: file, line: line)
        XCTAssertGreaterThanOrEqual(link.bounds.height, LightTheme.touch, "a full finger high", file: file, line: line)
        link.sendActions(for: .touchUpInside)
        return (link, window, opened)
    }

    func testTheSignInScreenLinksThePrivacyPolicy() throws {
        let savedBaseURL = UserDefaults.standard.baseURL   // the sign-in screen empties it
        defer { UserDefaults.standard.baseURL = savedBaseURL }
        let storyboard = UIStoryboard(name: GlobalMainConstants.LOGIN_MODEL, bundle: nil)
        let login = try XCTUnwrap(storyboard.instantiateViewController(withIdentifier: "LoginViewController") as? LoginViewController)
        let (link, window, opened) = try tapPrivacyPolicy(of: login, id: "login.privacyPolicy")
        defer { window.isHidden = true; window.rootViewController = nil }
        XCTAssertEqual(opened, [PrivacyPolicy.url])
        XCTAssertEqual(link.currentTitle, "Privacy Policy")
        let frame = link.convert(link.bounds, to: window)
        XCTAssertTrue(window.bounds.contains(frame), "on the screen")
        XCTAssertFalse(frame.intersects(login.viewLogin.convert(login.viewLogin.bounds, to: window)), "apart from Login")
        XCTAssertGreaterThan(frame.minY, login.viewLogin.convert(login.viewLogin.bounds, to: window).maxY, "below Login")
    }

    func testSettingsLinksThePrivacyPolicy() throws {
        let storyboard = UIStoryboard(name: GlobalMainConstants.HOME_MODEL, bundle: nil)
        let settings = try XCTUnwrap(storyboard.instantiateViewController(withIdentifier: "SettingViewController") as? SettingViewController)
        let (link, window, opened) = try tapPrivacyPolicy(of: settings, id: "settings.privacyPolicy")
        defer { window.isHidden = true; window.rootViewController = nil }
        XCTAssertEqual(opened, [PrivacyPolicy.url])
        XCTAssertEqual(link.configuration?.title, "Privacy Policy")
        let about = try XCTUnwrap(settings.view.subviews.first { $0.accessibilityIdentifier == "settings.about" })
        XCTAssertLessThanOrEqual(link.convert(link.bounds, to: window).maxY, about.convert(about.bounds, to: window).maxY,
                                 "seen without scrolling on the smallest iPhone")
    }
}

private extension UIView {
    func button(id: String) -> UIButton? {
        if let button = self as? UIButton, button.accessibilityIdentifier == id { return button }
        for sub in subviews { if let hit = sub.button(id: id) { return hit } }
        return nil
    }

    func lightPill(id: String) -> LightPill? {
        if let pill = self as? LightPill, pill.accessibilityIdentifier == id { return pill }
        for sub in subviews { if let hit = sub.lightPill(id: id) { return hit } }
        return nil
    }
}
