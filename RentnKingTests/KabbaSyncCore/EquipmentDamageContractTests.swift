//
//  EquipmentDamageContractTests.swift
//  KabbaSyncCoreTests
//
//  The Damages screens read exactly what the server's own contract fixtures
//  (damage_*.json, checked by the Laravel tests) contain, the pill follows the
//  server's answer, and each mode keeps its own filters.
//

import XCTest
@testable import KabbaSyncCore

final class EquipmentDamageContractTests: XCTestCase {

    private func fixture(_ name: String) throws -> Data {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("Fixture \(name).json not synced: run Scripts/sync-contract-fixtures.sh") }
        return try Data(contentsOf: url)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try DamageDecoding.decode(type, envelope: try fixture(name))
    }

    private func root(_ name: String) throws -> JSONValue {
        try XCTUnwrap(JSONValue.parse(try fixture(name)))
    }

    /// The same story with one thing changed, to prove a screen's rule.
    private func story(_ change: (inout [String: JSONValue]) -> Void = { _ in }) throws -> DamageStory {
        guard case .object(var all) = try root("damage_unit_story"), case .object(var data) = all["data"],
              case .object(var unit) = data["unit"] else { throw XCTSkip("no unit in the fixture") }
        change(&unit)
        data["unit"] = .object(unit)
        all["data"] = .object(data)
        return try DamageDecoding.decode(DamageStory.self, envelope: JSONValue.object(all).serialized())
    }

    // MARK: Decoding

    func testOptions() throws {
        let options = try decode(DamageOptions.self, "damage_options")
        XCTAssertEqual(options.contract, 2)
        XCTAssertTrue(options.canListAllEquipment)
        XCTAssertTrue(options.supports("client_report_id"))
        XCTAssertTrue(options.supports("hour_reading"))
        XCTAssertTrue(options.can.manage)
        XCTAssertEqual(options.filters.products.first?.uniqueId, "PRO-INVO-PQA3")
        XCTAssertEqual(options.filters.products(inCategory: "1").count, 1)
        XCTAssertTrue(options.filters.products(inCategory: "999").isEmpty)
        XCTAssertEqual(options.observedImpacts.first?.label, "Unknown: needs assessment")
        XCTAssertFalse(options.damagePurposes.contains { $0.value.hasPrefix("part_") })
        XCTAssertFalse(options.partPurposes.isEmpty)
        XCTAssertEqual(options.damagePurposes.count + options.partPurposes.count, options.mediaPurposes.count)
    }

    func testTheListOfDamagedMachinesAndOfAllMachines() throws {
        let damaged = try decode(DamageUnitPage.self, "damage_units_list")
        XCTAssertEqual(damaged.units.map(\.equipmentId), ["TL-0001"], "leading zeros are kept")
        XCTAssertEqual(damaged.units[0].headline?.summary, "Hydraulic leak near the lift arm")
        XCTAssertEqual(damaged.units[0].bucket?.label, "On Yard")
        XCTAssertEqual(damaged.billingNeededCount, 0)
        XCTAssertEqual(damaged.paymentOutstandingCount, 0)
        XCTAssertFalse(damaged.pagination.hasMore)

        let all = try decode(DamageUnitPage.self, "damage_units_all")
        XCTAssertEqual(all.units.count, 2)
        XCTAssertNil(all.units[0].bucket, "a machine without damage has no place in the work")
        XCTAssertEqual(all.units[0].openFindings, 0)
    }

    func testTheStoryOfAMachine() throws {
        let story = try story()
        XCTAssertEqual(story.openFindings.count, 1)
        let finding = try XCTUnwrap(story.openFindings.first)
        XCTAssertEqual(finding.headline, "Hydraulic leak near the lift arm")
        XCTAssertEqual(finding.evidence?.missing, "video")
        XCTAssertEqual(finding.observations.first?.capturedByName, "Pat Photographer")
        XCTAssertEqual(finding.observations.first?.hourReading, "1234.5", "a number and a text are both read")
        XCTAssertEqual(finding.observations.first?.locationNote, "Back of the yard, row 4")
        XCTAssertEqual(finding.photoCount, 1)
        XCTAssertEqual(finding.videoCount, 0)
        XCTAssertEqual(story.unitPlan?.nextAction, "Assess the leak")
        XCTAssertFalse(story.timeline.events.isEmpty)
        XCTAssertEqual(story.unit.billing?.webUrl, "http://admin.kabba.local/maintenance-management/damage-management/units/EQP-21ND-H1MY")
        XCTAssertTrue(story.allMedia.contains { $0.media.id == finding.media[0].id && $0.context == finding.headline })
    }

    func testAPersonWithoutBillingGetsNoMoneyAndNoLink() throws {
        let story = try story { $0["billing"] = .object(["needed": .bool(true), "payment_outstanding": .bool(false)]) }
        XCTAssertEqual(story.unit.billing?.needed, true)
        XCTAssertNil(story.unit.billing?.items)
        XCTAssertNil(story.unit.billing?.webUrl)
    }

    func testOnlyWhatTheServerAllowsIsOffered() throws {
        let story = try story { unit in
            unit["actions"] = .array([.string("report"), .string("a_word_from_a_newer_server")])
            guard case .array(var findings) = unit["findings"], case .object(var first) = findings[0] else { return }
            first["actions"] = .array([.string("add_media")])
            findings[0] = .object(first)
            unit["findings"] = .array(findings)
        }
        XCTAssertTrue(story.may(.report))
        for action in [DamageAction.plan, .release, .confirmDeparture, .confirmReturn, .documentPart] { XCTAssertFalse(story.may(action)) }
        let finding = try XCTUnwrap(story.details.findings.first)
        XCTAssertTrue(finding.may(.addMedia))
        for action in [DamageAction.assess, .resolve, .invalidate, .reopen, .evidence, .addObservation] { XCTAssertFalse(finding.may(action)) }
    }

    func testTheWarningAboutMissingMedia() throws {
        let finding = try XCTUnwrap(try story().openFindings.first)
        let warning = try XCTUnwrap(DamageWords.missingMedia(finding))
        XCTAssertTrue(warning.localizedCaseInsensitiveContains("video"), warning)
        XCTAssertFalse(warning.localizedCaseInsensitiveContains("photo"), "only what is missing is asked for: \(warning)")
        XCTAssertTrue(warning.contains("Yuri Yard"), "who gets it")
    }

    func testTheReportFormOffersDamageThatIsAlreadyKnown() throws {
        let form = try decode(DamageReportForm.self, "damage_report_form")
        XCTAssertEqual(form.similar(toQuestion: 3).map(\.id), [1], "the same checklist item")
        XCTAssertEqual(form.similar(toQuestion: nil).map(\.id), [1], "nobody can tell: all open damage is shown")
        XCTAssertTrue(form.similar(toQuestion: 99_999).isEmpty)
    }

    // MARK: Dispatch and Rental Ready

    func testAMachineComingBackNamesItsDamage() throws {
        let row = try root("damage_dispatch_row")
        let value = (row["data"] ?? row)["return_attention"] ?? row["return_attention"]
        let known = try XCTUnwrap(DamageReturnAttention.from(any: value?.anyValue))
        XCTAssertEqual(known.title, "Known damage: stop using")
        XCTAssertEqual(known.lines, ["Cracked step"])
        XCTAssertNil(DamageReturnAttention.from(any: nil), "off, or an older server")
        XCTAssertNil(DamageReturnAttention.from(any: NSNull()))
        XCTAssertNil(DamageReturnAttention.from(any: ["open_findings": 0, "stop_use": false, "findings": [Any]()] as [String: Any]))
    }

    func testAnInspectionThatDoesNotFreeTheMachineSaysSo() throws {
        let hold = try XCTUnwrap(DamageHold.from(any: try root("damage_rental_ready_save")["damage_hold"]?.anyValue))
        XCTAssertEqual(hold.text, "Inspection saved. This machine stays on hold because of open damage.")
        XCTAssertNil(DamageHold.from(any: nil), "every other save is told as before")
        XCTAssertNil(DamageHold.from(any: ["held": false] as [String: Any]))
    }

    // MARK: Is the module on?

    func testThePillFollowsTheServersAnswer() throws {
        let options = try decode(DamageOptions.self, "damage_options")
        XCTAssertTrue(try XCTUnwrap(DamageAvailability.from(statusCode: 200, options: options)).showsPill)
        XCTAssertEqual(DamageAvailability.from(statusCode: 404, options: nil), .off, "off, and a server without the module")
        XCTAssertEqual(DamageAvailability.from(statusCode: 403, options: nil), .noAccess)
        XCTAssertNil(DamageAvailability.from(statusCode: nil, options: nil), "no connection says nothing about the module")
        XCTAssertNil(DamageAvailability.from(statusCode: 500, options: nil))
        XCTAssertNil(DamageAvailability.from(statusCode: 200, options: nil), "an answer that cannot be read changes nothing")
        for other in [DamageAvailability.unknown, .off, .noAccess] { XCTAssertFalse(other.showsPill) }
    }

    func testTheAnswerIsRememberedPerCompanyAndPerson() throws {
        var kept: [String: Data] = [:]
        let memory = DamageAvailabilityMemory(read: { kept[$0] }, write: { kept[$0] = $1 })
        let options = try decode(DamageOptions.self, "damage_options")
        memory.save(.on(options), tenant: "north", userId: 7)
        memory.save(.off, tenant: "south", userId: 7)
        XCTAssertEqual(memory.load(tenant: "north", userId: 7), .on(options))
        XCTAssertEqual(memory.load(tenant: "south", userId: 7), .off, "another company on the same phone")
        XCTAssertEqual(memory.load(tenant: "north", userId: 8), .unknown, "another person on the same phone")
        memory.save(.on(options), tenant: nil, userId: 7)
        memory.save(.on(options), tenant: "north", userId: nil)
        XCTAssertEqual(kept.count, 2, "nothing is remembered for nobody")
    }

    // MARK: Filters

    func testEachModeKeepsItsOwnFilters() {
        var filters = EquipmentListFilters()
        filters.search = "TL-0001"
        filters.status = "Available"; filters.storeId = "4"; filters.storeName = "North"
        filters.toggleBillingNeeded()
        filters.damageStatus = .init(value: "damaged", label: "Damaged")

        let query = Dictionary(uniqueKeysWithValues: filters.damageQuery(page: 1, canListAll: true))
        XCTAssertEqual(query["scope"], "all"); XCTAssertEqual(query["search"], "TL-0001")
        XCTAssertEqual(query["billing"], "needed"); XCTAssertEqual(query["status"], "damaged")
        XCTAssertNil(query["location"], "Rental Ready's store is not asked for in Damages")

        filters.reset(.rentalReady)
        XCTAssertEqual(filters.status, "All")
        XCTAssertTrue(filters.billingNeeded, "Reset clears only the mode it is in")
        XCTAssertEqual(filters.damageStatus?.value, "damaged")
    }

    /// 1.0.35 (package §4B): in Damages the ID / name text is one of the filters: it shows in the summary, lights the
    /// funnel, combines with the rest in one query, and Reset clears it. Rental Ready keeps its search field on top.
    func testTheDamagesSearchIsAFilterThatResetClears() {
        var filters = EquipmentListFilters()
        XCTAssertFalse(filters.isActive(.damages))
        filters.search = " TL-00 "
        filters.damageStatus = .init(value: "damaged", label: "Damaged")
        XCTAssertTrue(filters.isActive(.damages))
        XCTAssertEqual(filters.summary(.damages), "“TL-00” · Damaged")
        XCTAssertNil(filters.summary(.rentalReady), "Rental Ready shows its search in its own field")
        let query = Dictionary(uniqueKeysWithValues: filters.damageQuery(page: 1, canListAll: true))
        XCTAssertEqual(query["status"], "damaged")
        XCTAssertNotNil(query["search"])
        filters.reset(.damages)
        XCTAssertEqual(filters.search, "")
        XCTAssertFalse(filters.isActive(.damages))
        XCTAssertNil(filters.summary(.damages))
    }

    func testBillingNeededAndPaymentOutstandingAreDifferentQuestions() {
        var filters = EquipmentListFilters()
        filters.toggleBillingNeeded()
        filters.togglePaymentOutstanding()
        XCTAssertFalse(filters.billingNeeded)
        XCTAssertEqual(filters.damageQuery(page: 1, canListAll: true).first { $0.0 == "billing" }?.1, "unpaid")
        filters.toggleBillingNeeded()
        XCTAssertFalse(filters.paymentOutstanding)
        filters.toggleBillingNeeded()
        XCTAssertNil(filters.damageQuery(page: 1, canListAll: true).first { $0.0 == "billing" }, "a second tap clears it")
    }

    func testAnOlderServerIsNeverAskedForAllEquipment() {
        XCTAssertFalse(EquipmentListFilters().damageQuery(page: 1, canListAll: false).contains { $0.0 == "scope" })
        var damagedOnly = EquipmentListFilters()
        damagedOnly.allEquipment = false
        XCTAssertFalse(damagedOnly.damageQuery(page: 1, canListAll: true).contains { $0.0 == "scope" })
    }

    func testAProductOutsideTheChosenCategoryIsDropped() throws {
        let products = try decode(DamageOptions.self, "damage_options").filters.products
        var filters = EquipmentListFilters()
        filters.product = .init(id: products[0].id, uniqueId: products[0].uniqueId, name: products[0].name)
        filters.choose(category: .init(value: "1", label: "Skid Steer"), products: products)
        XCTAssertNotNil(filters.product)
        filters.choose(category: .init(value: "2", label: "Other"), products: products)
        XCTAssertNil(filters.product)
    }

    func testPathsAreEscaped() {
        XCTAssertEqual(DamagePaths.units([("search", "TL 1&2")]), "damage-management/units?search=TL%201%262")
        XCTAssertEqual(DamagePaths.finding("EQP-1", 5, .addMedia), "damage-management/units/EQP-1/findings/5/add_media")
    }

    // MARK: Wording

    func testReceivedIsSaidOnlyAfterKabbaConfirmed() {
        XCTAssertEqual(DamageWords.state(.waiting), "Waiting to send")
        XCTAssertEqual(DamageWords.state(.uploading(0.42)), "Sending 42%")
        XCTAssertEqual(DamageWords.state(.uploading(1)), "Sending 100%", "everything sent is not yet received")
        XCTAssertEqual(DamageWords.state(.failed("No connection")), "Not sent yet")
        XCTAssertEqual(DamageWords.state(.received), "Received")
        XCTAssertEqual(DamageWords.damagesTab(open: 2), "Damages (2)")
        XCTAssertEqual(DamageWords.damagesTab(open: 0), "Damages")
    }
}
