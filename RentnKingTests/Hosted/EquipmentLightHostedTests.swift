//
//  EquipmentLightHostedTests.swift
//  RentnKingHostedTests — the light Equipment screens inside the dark app (2026-12-18)
//
//  The design's colors, the pill, the three equal buttons, the status bar and
//  navigation bar that go back to the app's own when a light screen leaves, and
//  what a driver reads on a Dispatch row. No server is contacted.
//

import ObjectMapper
import XCTest
@testable import RentnKing

final class EquipmentLightHostedTests: XCTestCase {

    private func rgb(_ color: UIColor, dark: Bool = false) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    /// WCAG contrast of two colors.
    private func contrast(_ one: UIColor, _ two: UIColor) -> CGFloat {
        func luminance(_ color: UIColor) -> CGFloat {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            let l = [r, g, b].map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
        }
        let values = [luminance(one), luminance(two)].sorted(by: >)
        return (values[0] + 0.05) / (values[1] + 0.05)
    }

    // MARK: Colors

    func testTheColorsOfTheApprovedDesign() {
        let wanted: [(UIColor, String)] = [
            (LightTheme.page, "F4F6F7"), (LightTheme.card, "FFFFFF"), (LightTheme.text, "152C3C"), (LightTheme.secondaryText, "5E7180"),
            (LightTheme.teal, "087E83"), (LightTheme.billing, "FFF4E4"), (LightTheme.billingText, "79450B"), (LightTheme.billingOn, "A45B08"),
            (LightTone.red.background, "FCE7E5"), (LightTone.red.foreground, "9C3836"), (LightTone.green.foreground, "31754C"),
        ]
        for (color, hex) in wanted {
            XCTAssertEqual(rgb(color), hex)
            XCTAssertEqual(rgb(color, dark: true), hex, "the same on a phone in dark mode")
        }
    }

    func testEveryWordCanBeRead() {
        for tone in LightTone.allCases { XCTAssertGreaterThanOrEqual(contrast(tone.foreground, tone.background), 4.5, "\(tone)") }
        for (text, ground) in [(LightTheme.text, LightTheme.page), (LightTheme.secondaryText, LightTheme.card), (LightTheme.secondaryText, LightTheme.page),
                               (UIColor.white, LightTheme.teal), (LightTheme.pillText, LightTheme.pillTrack), (LightTheme.billingText, LightTheme.billing),
                               (UIColor.white, LightTheme.billingOn)] {
            XCTAssertGreaterThanOrEqual(contrast(text, ground), 4.5, "\(rgb(text)) on \(rgb(ground))")
        }
    }

    // MARK: Controls

    func testThePillSwitchesOnceAndSaysWhichModeIsOpen() throws {
        let pill = EquipmentModePill(selected: .rentalReady, damagesTitle: "Damages (2)")
        var chosen: [EquipmentMode] = []
        pill.onSelect = { chosen.append($0) }
        let buttons = pill.allSubviews.compactMap { $0 as? UIButton }
        XCTAssertEqual(buttons.map { $0.title(for: .normal) }, ["Rental Ready", "Damages (2)"])
        XCTAssertTrue(buttons[0].accessibilityTraits.contains(.selected))
        buttons[1].sendActions(for: .touchUpInside)
        buttons[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(chosen, [.damages], "the open mode does nothing when it is pressed again")
        XCTAssertTrue(buttons[1].accessibilityTraits.contains(.selected))
        XCTAssertFalse(buttons[0].accessibilityTraits.contains(.selected))
    }

    func testTheThreeButtonsAreEqualAndLargeEnoughAtEveryWidth() {
        for width in [CGFloat(250), 288, 345, 700] {
            let row = LightButtonRow([LightButton("Add media", style: .primary, size: 12) {}, LightButton("View media", size: 12) {}, LightButton("Add observation", size: 12) {}])
            let holder = UIView(frame: CGRect(x: 0, y: 0, width: width, height: 400))
            row.translatesAutoresizingMaskIntoConstraints = false
            holder.addSubview(row)
            NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo: holder.leadingAnchor), row.trailingAnchor.constraint(equalTo: holder.trailingAnchor), row.topAnchor.constraint(equalTo: holder.topAnchor)])
            holder.layoutIfNeeded()
            let buttons = row.allSubviews.compactMap { $0 as? LightButton }
            XCTAssertEqual(buttons.count, 3)
            for button in buttons {
                XCTAssertEqual(button.bounds.width, buttons[0].bounds.width, accuracy: 1, "equal width at \(width)")
                XCTAssertGreaterThanOrEqual(button.bounds.height, 44, "a finger's size at \(width)")
                XCTAssertNil(button.image(for: .normal), "no icons")
            }
        }
    }

    // MARK: The largest text sizes

    /// `make` gets its views while `size` is already the phone's text size.
    private func laidOut(_ size: UIContentSizeCategory, _ make: (UIView) -> Void) -> UIView {
        let parent = UIViewController(), child = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window.rootViewController = parent
        window.isHidden = false
        parent.addChild(child)
        parent.setOverrideTraitCollection(UITraitCollection(preferredContentSizeCategory: size), forChild: child)
        child.view.frame = parent.view.bounds
        parent.view.addSubview(child.view)
        child.didMove(toParent: parent)
        make(child.view)
        window.layoutIfNeeded()
        addTeardownBlock { window.isHidden = true }
        return child.view
    }

    func testTheIDAndTheDateStandAtTheLeftAboveTheNameAtTheLargestTextSizes() throws {
        for (size, stacked) in [(UIContentSizeCategory.large, false), (.accessibilityMedium, true), (.accessibilityExtraExtraExtraLarge, true)] {
            let cell = EquipmentCardCell(style: .default, reuseIdentifier: nil)
            let view = laidOut(size) { page in
                cell.frame = CGRect(x: 0, y: 0, width: 393, height: 800)
                page.addSubview(cell)
                cell.show(EquipmentCard(code: "EX-0002", date: "12/18/2026", name: "Mini Excavator 40", detail: "Mini Excavators", badges: []))
            }
            func frame(_ text: String) throws -> (UILabel, CGRect) {
                let label = try XCTUnwrap(view.allSubviews.compactMap { $0 as? UILabel }.first { $0.text == text }, text)
                return (label, label.convert(label.bounds, to: view))
            }
            let (_, code) = try frame("EX-0002"), (date, day) = try frame("12/18/2026"), (_, name) = try frame("Mini Excavator 40")
            XCTAssertEqual(code.minX, name.minX, accuracy: 1, "the ID begins where the name begins at \(size.rawValue)")
            if stacked {
                XCTAssertEqual(day.minX, name.minX, accuracy: 1, "the date too")
                XCTAssertGreaterThanOrEqual(day.minY, code.maxY, "the date is below the ID")
                XCTAssertEqual(date.textAlignment, .natural)
            } else {
                XCTAssertGreaterThan(day.minX, code.maxX - 1, "the date is beside the ID")
                XCTAssertEqual(date.textAlignment, .right)
            }
        }
    }

    func testLongWordsWrapInsteadOfBeingCutOff() throws {
        let long = "Hydraulics and hoses · Hose, fitting or cylinder leaks"
        for size in [UIContentSizeCategory.large, .extraExtraExtraLarge, .accessibilityExtraExtraExtraLarge] {
            let badge = LightBadge("Open", tone: .amber)
            let rows: [(String, UIView)] = [
                ("beside a badge", LightSplitLine(UILabel.light(long, size: 12), badge, sideBySide: .top)),
                ("in a closed list", LightSelect("Good, but it needs a closer look soon", name: "Engine", identifier: "x") {}),
                ("beside a box", LightCheckbox("Show only equipment that is assigned now", isOn: true, identifier: "y") {}),
            ]
            for (place, row) in rows {
                let card = LightCard()
                card.add(row, UILabel.light("Hydraulic leak", size: 15, weight: .bold))
                _ = laidOut(size) { page in
                    card.translatesAutoresizingMaskIntoConstraints = false
                    page.addSubview(card)
                    NSLayoutConstraint.activate([card.leadingAnchor.constraint(equalTo: page.leadingAnchor), card.topAnchor.constraint(equalTo: page.topAnchor), card.widthAnchor.constraint(equalToConstant: 288)])
                }
                let words = try XCTUnwrap(row.allSubviews.compactMap { $0 as? UILabel }.first)
                let needed = words.textRect(forBounds: CGRect(x: 0, y: 0, width: words.bounds.width, height: 2000), limitedToNumberOfLines: words.numberOfLines).height
                XCTAssertGreaterThanOrEqual(words.bounds.height, needed - 1, "\(place) at \(size.rawValue), \(words.bounds.size)")
                XCTAssertGreaterThan(words.bounds.width, 100, "\(place), not squeezed at \(size.rawValue)")
            }
            XCTAssertLessThanOrEqual(badge.frame.maxX, 262.5, "the badge stays inside the card at \(size.rawValue)")
        }
    }

    func testARowOfFieldsTakesTheFullWidthWhenItIsStacked() {
        for (size, stacked) in [(UIContentSizeCategory.large, false), (.accessibilityExtraExtraExtraLarge, true)] {
            let row = LightButtonRow([LightButton("Category", size: 12) {}, LightButton("Product", size: 12) {}], spacing: 8)
            row.sideBySide = .bottom
            _ = laidOut(size) { page in
                row.frame = CGRect(x: 0, y: 0, width: 345, height: 300)
                page.addSubview(row)
            }
            XCTAssertEqual(row.axis, stacked ? .vertical : .horizontal)
            XCTAssertEqual(row.alignment, stacked ? .fill : .bottom, "bottom is only for one row")
            XCTAssertEqual(row.arrangedSubviews[0].frame.width, stacked ? 345 : 168.5, accuracy: 1)
        }
    }

    // MARK: The app around them stays dark

    func testTheStatusBarGoesBackWhenTheLastLightScreenLeaves() {
        let before = LightChrome.setStatusBar
        defer { LightChrome.setStatusBar = before }
        var styles: [UIStatusBarStyle] = []
        LightChrome.setStatusBar = { styles.append($0) }
        let list = UIViewController(), machine = UIViewController()
        LightChrome.enter(list)
        // To another light screen: UIKit tells the new one first or the old one first, both end dark on light.
        LightChrome.enter(machine)
        LightChrome.leave(list)
        XCTAssertEqual(styles.last, .darkContent, "still a light screen")
        LightChrome.leave(machine)
        XCTAssertEqual(styles.last, .lightContent, "white text again for the rest of the app")
    }

    func testALightScreenDressesOnlyItself() {
        let dark = UIViewController(), light = LightPageViewController(title: "Test")
        let navigation = UINavigationController(rootViewController: dark)
        let shared = UINavigationBarAppearance()
        shared.configureWithOpaqueBackground()
        shared.backgroundColor = .black
        navigation.navigationBar.standardAppearance = shared
        navigation.pushViewController(light, animated: false)
        light.loadViewIfNeeded()
        XCTAssertEqual(light.navigationItem.standardAppearance?.backgroundColor, LightTheme.card)
        XCTAssertEqual(navigation.navigationBar.standardAppearance.backgroundColor, .black, "the shared bar is not touched")
        XCTAssertNil(dark.navigationItem.standardAppearance)
        XCTAssertEqual(light.overrideUserInterfaceStyle, .light, "its keyboard and menus are light on a dark phone")
        XCTAssertEqual(dark.overrideUserInterfaceStyle, .unspecified)
    }

    // MARK: Dispatch

    private func row(_ name: String = "damage_dispatch_row", _ change: (inout [String: Any]) -> Void = { _ in }) throws -> SchedulesModel {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("KabbaSyncCore/Fixtures/\(name).json")
        var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        change(&json)
        return try XCTUnwrap(Mapper<SchedulesModel>().map(JSON: json))
    }

    func testAReturnRowNamesTheDamageAndADeliveryDoesNot() throws {
        let label = UILabel()
        label.font = .boldSystemFont(ofSize: 18)
        let returning = try row()
        let notice = try XCTUnwrap(DispatchDamageNotice.notice(for: returning, operations: []))
        DispatchDamageNotice.apply(notice, name: returning.product_name ?? "", to: label)
        let text = try XCTUnwrap(label.attributedText?.string)
        XCTAssertTrue(text.hasPrefix("Skid Steer Rental\n"), text)
        XCTAssertTrue(text.contains("Known damage: stop using"))
        XCTAssertTrue(text.contains("Cracked step"))
        XCTAssertEqual(label.numberOfLines, 0)
        XCTAssertEqual(label.accessibilityLabel, "Skid Steer Rental. Known damage: stop using. Cracked step")

        // The cell is used again for a machine without damage.
        DispatchDamageNotice.apply(nil, name: "Mini Excavator", to: label)
        XCTAssertEqual(label.text, "Mini Excavator")
        XCTAssertNil(label.accessibilityLabel.flatMap { $0.contains("damage") ? $0 : nil })

        XCTAssertNil(DispatchDamageNotice.notice(for: try row { $0["is_delivered"] = false }, operations: []), "a delivery is not warned about a return")
        XCTAssertNil(DispatchDamageNotice.notice(for: try row { $0["return_attention"] = nil }, operations: []), "off, or an older server")
        XCTAssertNil(DispatchDamageNotice.notice(for: try row { $0["is_returned"] = true }, operations: []), "the return is done")
    }

    func testARefusedDepartureIsToldInPlainWordsUntilItIsDealtWith() throws {
        let delivery = try row { $0["is_delivered"] = false }
        var step = SyncOperation(type: EffectiveFieldState.driverChecklistType, capturedAt: Date(),
                                 payload: .object(["order_product_unique_id": .string(delivery.unique_id ?? ""), "checklist_type": .string("delivery"),
                                                   "equipment_driver_status": .string("On My Way")]))
        XCTAssertNil(DispatchDamageNotice.notice(for: delivery, operations: [step]), "waiting to be sent is no refusal")
        step.state = .needsAttention
        step.attempts.lastErrorCode = "DISPATCH_ASSIGNMENT_CHANGED"
        XCTAssertNil(DispatchDamageNotice.notice(for: delivery, operations: [step]), "another refusal is told as before")
        step.attempts.lastErrorCode = "DAMAGE_HOLD"
        step.attempts.lastErrorMessage = "Do not leave with SK-0001 Skid Steer 70. It has damage that keeps it off rent: Boom leaks (DMG-00007). Call the office. They can give you another machine, or a manager can clear the damage."
        let notice = try XCTUnwrap(DispatchDamageNotice.notice(for: delivery, operations: [step]))
        XCTAssertEqual(notice.title, "This machine is on hold for damage")
        XCTAssertEqual(notice.lines, [step.attempts.lastErrorMessage], "Kabba's own sentence, once")
        XCTAssertEqual(DispatchDamageNotice.alertText(refused: step).components(separatedBy: "Call the office").count, 2, "said once")
        XCTAssertTrue(DispatchDamageNotice.alertText(refused: step).contains("On My Way was not recorded"))
        step.attempts.lastErrorMessage = nil
        XCTAssertEqual(DispatchDamageNotice.notice(for: delivery, operations: [step])?.lines.last, "Do not take it. Call the office.", "without a sentence from Kabba")
        XCTAssertNil(DispatchDamageNotice.notice(for: try row { $0["is_delivered"] = false; $0["unique_id"] = "ANOTHER" }, operations: [step]), "only that job")
        step.state = .synced
        XCTAssertNil(DispatchDamageNotice.notice(for: delivery, operations: [step]), "sent again and accepted")
    }

    // MARK: A rented machine

    func testARentedMachineFindsItsOrderInTheAnswerKabbaSends() throws {
        func machine(_ json: [String: Any]) throws -> MachineModel { try XCTUnwrap(MachineModel(JSON: ["unique_id": "U1", "current_status": "Rented"].merging(json) { $1 })) }
        XCTAssertEqual(RentedMachine.orderUniqueId(try machine(["current_order_id": 2, "equipment_location_detail": ["order_id": 2, "order_unique_id": "ORD-2"]])), "ORD-2")
        XCTAssertEqual(RentedMachine.orderUniqueId(try machine(["current_order_unique_id": "ORD-1", "equipment_location_detail": ["order_unique_id": "ORD-2"]])), "ORD-1")
        XCTAssertEqual(RentedMachine.orderUniqueId(try machine(["equipment_location_detail": ["order_unique_id": NSNull()]])), "", "no order: no button")
    }

    // MARK: From this phone

    private func saved(_ id: String, _ kind: DamageSyncItem.Kind, _ status: DamageSyncItem.Status, minute: Double, report: String? = nil, part: String? = nil, finding: Int? = nil) -> DamageSyncItem {
        DamageSyncItem(id: id, operationId: "op-" + id, kind: kind, status: status, title: "Damage report · TL-0001 · " + id, equipmentUniqueId: "U1",
                       capturedAt: Date(timeIntervalSince1970: minute * 60), capturedByUserId: nil,
                       clientReportId: report, findingId: finding, observationId: nil, clientPartId: part, partId: nil, purpose: nil, caption: nil, fileURL: nil, thumbnailURL: nil,
                       receivedFindingId: nil, receivedObservationId: nil, receivedPartId: nil, receivedMediaId: nil, needsAnotherReport: false)
    }

    private func order(_ records: DamagePhoneRecords) -> [[String]] { records.groups.map { ([$0.report] + $0.others).compactMap { $0?.id } } }

    func testOnlyWhatStillHasToBeSentIsListedNewestFirst() {
        let items = [
            saved("old", .report, .failed("No connection"), minute: 1), saved("old-photo", .photo, .waiting, minute: 2, report: "old"),
            saved("done", .report, .received, minute: 3), saved("done-photo", .photo, .received, minute: 4, report: "done"),
            saved("refused", .observation, .needsAttention("Closed."), minute: 5),
            saved("new", .report, .uploading(0), minute: 6), saved("new-photo", .photo, .waiting, minute: 7, report: "new"), saved("new-video", .video, .waiting, minute: 8, report: "new"),
        ]
        XCTAssertEqual(order(DamagePhoneRecords(items)), [["new", "new-video", "new-photo"], ["refused"], ["old", "old-photo"]])
    }

    func testWhatArrivesIsOneLineAndGoneTheNextTimeThePageOpens() {
        let items = [
            saved("earlier", .report, .received, minute: 1), saved("a", .report, .received, minute: 2), saved("a1", .photo, .received, minute: 3, report: "a"),
            saved("a2", .video, .received, minute: 4, report: "a"),
        ]
        let open = DamagePhoneRecords(items, receivedBefore: ["op-earlier"])
        XCTAssertTrue(open.groups.isEmpty, "nothing received takes room above the damage")
        XCTAssertEqual(open.receivedLine, "Received: report, 1 photo, 1 video")
        let next = DamagePhoneRecords(items, receivedBefore: Set(items.map(\.operationId)))
        XCTAssertTrue(next.groups.isEmpty)
        XCTAssertNil(next.receivedLine)
        XCTAssertNil(DamagePhoneRecords([saved("w", .report, .waiting, minute: 1)]).receivedLine, "waiting is never called received")
    }

    func testAFileThatStillWaitsNamesTheReportKabbaHas() {
        let records = DamagePhoneRecords([
            saved("a", .report, .received, minute: 1), saved("a1", .photo, .received, minute: 2, report: "a"), saved("a2", .video, .uploading(0.4), minute: 3, report: "a"),
            saved("p", .part, .waiting, minute: 4, finding: 7), saved("p1", .photo, .waiting, minute: 5, part: "p"),
        ], receivedBefore: ["op-a", "op-a1"])
        XCTAssertEqual(order(records), [["p1", "p"], ["a2"]], "a photo of a part stays with its part")
        XCTAssertEqual(records.groups.last?.sentReport?.id, "a")
        XCTAssertNil(records.receivedLine)
    }

    func testAHeldMachineAsksInItsOwnWords() {
        var json: [String: Any] = ["unique_id": "U1", "display_id": "TL-0001", "name": "Track Loader", "status_label": "Damaged"]
        XCTAssertEqual(EquipmentCandidate(candidateJSON: json).map(EquipmentPickTriage.of), .askAboutStatus("Damaged"), "module off: as before")
        json["damage_hold"] = true
        XCTAssertEqual(EquipmentCandidate(candidateJSON: json).map(EquipmentPickTriage.of), .askAboutDamage)
        json["status_label"] = "Rented"
        XCTAssertEqual(EquipmentCandidate(candidateJSON: json).map(EquipmentPickTriage.of), .refuseRented, "a rented machine is never assigned")
        XCTAssertFalse(EquipmentPickTriage.damageQuestion.contains("Available"), "nothing here makes it Available")
    }

    // MARK: Photos

    func testAPhotoKeepsItsDetail() throws {
        XCTAssertGreaterThanOrEqual(DamageCapture.photoQuality, 0.8, "labels and part numbers have to be read later")
        let size = CGSize(width: 3000, height: 2250)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.gray.setFill(); context.fill(CGRect(origin: .zero, size: size))
            UIColor.white.setFill(); context.fill(CGRect(x: 100, y: 100, width: 900, height: 40))
        }
        let file = try DamageCapture.photo(image)
        defer { DamageCapture.delete([file]) }
        XCTAssertFalse(file.isVideo)
        let saved = try XCTUnwrap(UIImage(contentsOfFile: file.url.path))
        XCTAssertGreaterThanOrEqual(max(saved.size.width, saved.size.height) * saved.scale, 2000, "not shrunk to a thumbnail")
        XCTAssertNotNil(file.thumbnailJPEG)
        XCTAssertLessThan(file.thumbnailJPEG?.count ?? 0, 1_000_000, "a preview over 1 MB is left out when it is sent")
    }
}

private extension UIView {
    var allSubviews: [UIView] { subviews.flatMap { [$0] + $0.allSubviews } }
}
