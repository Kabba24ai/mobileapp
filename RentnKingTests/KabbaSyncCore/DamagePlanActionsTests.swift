//
//  DamagePlanActionsTests.swift
//  KabbaSyncCoreTests
//
//  1.0.35: the ordered action plan, Manage Location and the Report Damage hand-off to a
//  service ticket read exactly what the server's contract fixtures contain, an older Kabba
//  keeps working, and the phone sends only what Kabba takes.
//

import XCTest
@testable import KabbaSyncCore

final class DamagePlanActionsTests: XCTestCase {

    private func fixture(_ name: String) throws -> Data {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("Fixture \(name).json not synced: run Scripts/sync-contract-fixtures.sh") }
        return try Data(contentsOf: url)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try DamageDecoding.decode(type, envelope: try fixture(name))
    }

    private func object(_ value: JSONValue) -> [String: JSONValue] {
        if case .object(let o) = value { return o }
        return [:]
    }

    private func items(_ value: JSONValue) -> [[String: JSONValue]] {
        if case .array(let a) = value { return a.map(object) }
        return []
    }

    private let catalog = DamagePlanActionCatalog(
        kinds: [.init(code: "service_ticket", label: "Create Service Ticket", opens: "Opens Report Damage, then the service ticket form."),
                .init(code: "bill_customer", label: "Bill Customer", opens: nil),
                .init(code: "other", label: "Other", opens: "A reminder on the plan.")],
        statuses: [.init(code: "pending", label: "Pending"), .init(code: "in_progress", label: "In Progress"), .init(code: "completed", label: "Completed")],
        saved: [], max: 12)

    // MARK: The plan

    func test_options_say_what_an_action_can_be() throws {
        let options = try decode(DamageOptions.self, "damage_options")
        XCTAssertTrue(options.supports("ordered_actions"))
        XCTAssertTrue(options.supports("manage_location"))
        XCTAssertTrue(options.supports("repair_assessment"))
        let catalog = try XCTUnwrap(options.planActions)
        XCTAssertEqual(catalog.kinds.map(\.code), ["service_ticket", "service_center", "move_locations", "bill_customer", "contact_customer", "order_parts", "other"])
        XCTAssertEqual(catalog.kinds.map(\.code), DamagePlanActionKind.allCases.map(\.rawValue))
        XCTAssertEqual(catalog.statuses.map(\.label), ["Pending", "In Progress", "Completed"])
        XCTAssertEqual(catalog.max, 12)
        XCTAssertEqual(catalog.kind("service_ticket")?.opens, "Opens Report Damage, then the service ticket form.")
    }

    func test_the_story_lists_the_actions_in_order() throws {
        let story = try decode(DamageStory.self, "damage_unit_story_actions")
        XCTAssertTrue(story.may(.manageLocation))
        let plan = try XCTUnwrap(story.unitPlan)
        let actions = try XCTUnwrap(plan.actions)
        XCTAssertEqual(actions.map(\.kind), ["service_ticket", "other"])
        XCTAssertEqual(actions[0].detail, "Hose at the lift arm")
        XCTAssertEqual(actions[1].statusLabel, "In Progress")
        XCTAssertEqual(plan.nextAction, "Create Service Ticket: Hose at the lift arm")
        XCTAssertEqual(DamagePlanActionList(plan: plan).rows, actions)
        XCTAssertEqual(DamagePlanActionList.line(actions[0], number: 1), "1. Create Service Ticket — Hose at the lift arm")
    }

    func test_an_older_kabba_or_a_plan_from_before_reads_as_one_action_and_loses_no_word() throws {
        let story = try decode(DamageStory.self, "damage_unit_story")
        let plan = try XCTUnwrap(story.unitPlan)
        let list = DamagePlanActionList(plan: plan)
        XCTAssertEqual(list.rows.count, 1)
        XCTAssertEqual(list.rows[0].kind, "other")
        XCTAssertEqual(list.rows[0].legacy, true)

        let long = String(repeating: "Check the hydraulic hose at the lift arm and the fitting behind it. ", count: 7).trimmingCharacters(in: .whitespaces)
        let split = DamagePlanActionList.split(long)
        XCTAssertLessThanOrEqual(split.label.count, DamagePlanActionList.labelMax)
        XCTAssertEqual(split.label + " " + (split.detail ?? ""), long)
        // The same cut as Kabba's: a label ends on a whole word.
        XCTAssertFalse(split.label.hasSuffix(" "))
        XCTAssertTrue(long.hasPrefix(split.label + " "))

        // Sent back: no id for the line from before (Kabba gives it one), its words as an Other action.
        let row = items(list.body)[0]
        XCTAssertNil(row["id"])
        XCTAssertEqual(row["kind"]?.stringValue, "other")
        XCTAssertEqual(row["label"]?.stringValue, list.rows[0].label)
    }

    func test_the_list_is_edited_in_order_and_sends_only_what_kabba_takes() {
        var list = DamagePlanActionList(rows: [], max: 3)
        XCTAssertEqual(list.problem?.words, "Add at least one next action.")
        list.add("service_ticket", label: "Create Service Ticket")
        list.add("other", label: "ignored")
        list.add("bill_customer", label: "Bill Customer")
        XCTAssertTrue(list.isFull)
        list.add("other", label: "")
        XCTAssertEqual(list.rows.count, 3, "never more than the plan holds")

        XCTAssertEqual(list.problem?.row, 1)
        XCTAssertEqual(list.problem?.words, "Say what the \"Other\" action is.")
        list.setLabel("Pressure test after repair", at: 1)
        list.setKeep(true, at: 1)
        list.setDetail("  at 3000 psi ", at: 1)
        list.setStatus("in_progress", label: "In Progress", at: 0)
        XCTAssertNil(list.problem)

        list.move(from: 1, to: 0)
        XCTAssertEqual(list.rows.map(\.kind), ["other", "service_ticket", "bill_customer"])
        XCTAssertTrue(list.keeps(0), "the company-list choice moves with its action")
        list.move(from: 0, to: 2)
        XCTAssertTrue(list.keeps(2))
        XCTAssertFalse(list.keeps(0))

        let body = items(list.body)
        XCTAssertEqual(body.map { $0["kind"]?.stringValue }, ["service_ticket", "bill_customer", "other"])
        XCTAssertNil(body[0]["label"], "Kabba names its own kinds")
        XCTAssertEqual(body[0]["status"]?.stringValue, "in_progress")
        XCTAssertEqual(body[2]["label"]?.stringValue, "Pressure test after repair")
        XCTAssertEqual(body[2]["detail"]?.stringValue, "at 3000 psi")
        XCTAssertEqual(body[2]["save_to_list"], .bool(true))
        XCTAssertNil(body[1]["save_to_list"])

        list.remove(at: 0)
        XCTAssertEqual(list.rows.map(\.kind), ["bill_customer", "other"])
        XCTAssertTrue(list.keeps(1))
        list.setKind("bill_customer", label: "Bill Customer", at: 1)
        XCTAssertFalse(list.keeps(1), "only Other wording is kept for the company")
    }

    func test_an_accepted_ai_draft_adds_other_actions_after_the_plan() throws {
        let story = try decode(DamageStory.self, "damage_unit_story_actions")
        var list = DamagePlanActionList(plan: story.unitPlan, max: 4)
        list.append(DamagePlanActionList.fromDraft(["Inspect the hose", "  ", "Order the fitting", "Test", "One too many"], max: list.max).rows)
        XCTAssertEqual(list.rows.count, 4)
        XCTAssertEqual(list.rows.map(\.label), ["Create Service Ticket", "Pressure test after repair", "Inspect the hose", "Order the fitting"])
        XCTAssertEqual(list.rows[2].kind, "other")
        XCTAssertEqual(list.rows[2].status, "pending")
        XCTAssertEqual(catalog.statusLabel("in_progress"), "In Progress")
    }

    func test_the_plan_answer_decodes() throws {
        let saved = try decode(DamageCommandResult.self, "damage_plan_saved_actions")
        XCTAssertEqual(saved.version, 1)
        XCTAssertEqual(saved.unit?.equipmentId, "TL-0001")
    }

    // MARK: Manage Location

    func test_the_location_feed_and_what_may_be_recorded() throws {
        let feed = try decode(DamageLocationFeed.self, "damage_location_feed")
        XCTAssertEqual(feed.location.state, "at_store")
        XCTAssertEqual(feed.placeName, "Main Yard")
        XCTAssertEqual(feed.operations.map(\.code), ["move_to_store", "move_off_site"])
        XCTAssertNil(feed.conflict)
        XCTAssertTrue(feed.operation("move_to_store")?.explains?.contains("No dispatch is created. Existing damage status is retained for a store correction.") ?? false)
        XCTAssertFalse(feed.suppliers.isEmpty)
        XCTAssertEqual(feed.reasons.first?.label, "Unit already moved")

        let held = try decode(DamageLocationFeed.self, "damage_location_feed_transfer")
        XCTAssertTrue(held.operations.isEmpty)
        let conflict = try XCTUnwrap(held.conflict)
        XCTAssertEqual(conflict.code, "transfer")
        XCTAssertTrue(conflict.message.contains("A unit can be on only one active transfer at a time."))
        XCTAssertNotNil(conflict.link.flatMap(URL.init(string:)))

        let recorded = try decode(DamageLocationRecorded.self, "damage_location_recorded")
        XCTAssertTrue(recorded.changed)
        XCTAssertEqual(recorded.location?.location.store?.name, "Waverly")

        let stale = APIErrorClassifier.classify(statusCode: 409, body: try fixture("damage_error_location_stale"))
        XCTAssertEqual(stale.code, "STALE_RECORD")
        XCTAssertTrue(stale.message.contains("location changed while you were looking"))
        XCTAssertEqual(DamagePaths.location("EQP-1"), DamagePaths.command("EQP-1", "location"))
    }

    func test_a_location_choice_is_checked_explained_and_sent_with_the_version_seen() throws {
        let feed = try decode(DamageLocationFeed.self, "damage_location_feed")
        var choice = DamageLocationChoice(feed: feed)
        XCTAssertNil(choice.operation, "two things it could be: the person chooses")
        XCTAssertEqual(choice.problems(feed).map(\.field), [.operation, .reason])

        choice.choose("move_to_store")
        XCTAssertEqual(choice.problems(feed).map(\.field), [.store, .reason])
        choice.storeId = 2
        choice.reason = "other"
        XCTAssertEqual(choice.problems(feed).map(\.words), ["Explain the reason in the note."])
        choice.note = "Found it behind the wash bay"
        XCTAssertTrue(choice.problems(feed).isEmpty)

        let words = choice.confirmation(feed, unit: "TL-0001")
        XCTAssertTrue(words.hasPrefix("TL-0001 will be recorded at Waverly."))
        XCTAssertTrue(words.contains("No dispatch is created."))

        let body = choice.body(feed)
        XCTAssertEqual(body["operation"]?.stringValue, "move_to_store")
        XCTAssertEqual(body["version"]?.stringValue, feed.version)
        XCTAssertEqual(body["store_id"], .number(2))
        XCTAssertNil(body["supplier_id"])
        XCTAssertEqual(body["reason"]?.stringValue, "other")
        XCTAssertEqual(body["note"]?.stringValue, "Found it behind the wash bay")

        // The same store: said plainly, nothing changes.
        choice.storeId = 1
        XCTAssertTrue(choice.confirmation(feed, unit: "TL-0001").hasPrefix("TL-0001 is already recorded at Main Yard. Nothing will change."))

        // Off-Site needs the supplier, never a store.
        choice.choose("move_off_site")
        XCTAssertNil(choice.storeId)
        XCTAssertEqual(choice.problems(feed).map(\.field), [.supplier])
        choice.supplierId = feed.suppliers[0].id
        XCTAssertNil(choice.body(feed)["store_id"])
        XCTAssertEqual(choice.body(feed)["supplier_id"], .number(Double(feed.suppliers[0].id)))
        XCTAssertEqual(choice.destination(feed), feed.suppliers[0].name)
    }

    // MARK: Report Damage → service ticket

    func test_the_repair_assessment_travels_with_the_report_only_when_given() {
        var draft = DamageReportDraft(equipmentUniqueId: "EQP-1", equipmentId: 1, summary: "Hose leaking", observedImpact: "unknown",
                                      evidenceExceptionReason: "Camera unavailable")
        XCTAssertNil(object(DamageOperation.reportPayload(draft, clientReportId: "r-1", capturedBy: "7"))["repair_assessment"])
        draft.repairAssessment = DamageRepairAssessment.serviceTicket.rawValue
        XCTAssertEqual(object(DamageOperation.reportPayload(draft, clientReportId: "r-1", capturedBy: "7"))["repair_assessment"]?.stringValue, "service_ticket")
        XCTAssertEqual(DamageRepairAssessment.allCases.map(\.label), ["No service ticket needed", "Needs further assessment", "Create Service Ticket"])
    }

    func test_the_ticket_form_opens_only_once_kabba_has_the_damage() throws {
        let answer = try XCTUnwrap(JSONValue.parse(try fixture("damage_report_service_ticket")))
        let data = answer["data"]
        let handoff = try XCTUnwrap(DamageServiceTicketHandoff.from(data))
        XCTAssertEqual(handoff.state, "create")
        XCTAssertFalse(handoff.isLinked)
        XCTAssertNil(handoff.ticket)
        XCTAssertTrue(handoff.webURL?.absoluteString.contains("tickets/create?damage_finding=") ?? false)

        var op = SyncOperation(type: DamageOperation.reportType, capturedAt: Date(), payload: .object([:]))
        XCTAssertEqual(DamageTicketHandoffState.of(op), .waiting)
        op.attempts.attemptCount = 2
        op.attempts.lastErrorMessage = "No connection."
        XCTAssertEqual(DamageTicketHandoffState.of(op), .retrying("No connection."))
        op.state = .syncing
        XCTAssertEqual(DamageTicketHandoffState.of(op), .sending)
        op.state = .needsAttention
        op.attempts.lastErrorMessage = "The machine is not on Kabba."
        XCTAssertEqual(DamageTicketHandoffState.of(op), .needsAttention("The machine is not on Kabba."))
        op.state = .synced
        op.acknowledgment = SyncAcknowledgment(acknowledgedAt: Date(), statusCode: 201, requestId: nil, replayed: false, serverReceivedAt: nil, data: data)
        XCTAssertEqual(DamageTicketHandoffState.of(op), .ready(handoff))
        // An older Kabba answers without a hand-off.
        op.acknowledgment = SyncAcknowledgment(acknowledgedAt: Date(), statusCode: 201, requestId: nil, replayed: false, serverReceivedAt: nil, data: .object(["finding_id": .number(1)]))
        XCTAssertEqual(DamageTicketHandoffState.of(op), .noHandoff)
        XCTAssertEqual(DamageTicketHandoffState.of(nil), .unknown)

        let linked = try XCTUnwrap(DamageServiceTicketHandoff.from(.object(["service_ticket": .object([
            "state": .string("linked"), "ticket": .object(["id": .number(5), "number": .string("SVC-5")]), "url": .string("javascript:alert(1)"),
        ])])))
        XCTAssertTrue(linked.isLinked)
        XCTAssertEqual(linked.ticket?.number, "SVC-5")
        XCTAssertNil(linked.webURL, "only a web address opens")
    }

    func test_manual_dispatch_can_start_on_the_supplier_list_when_kabba_offers_it() throws {
        let form = try DamageDecoding.decode(ManualDispatchForm.self, envelope: try fixture("manual_dispatch_form"))
        let offered = form.locationSources?.contains { $0.value == "supplier" } ?? false
        let start = ManualDispatchStart(relatesTo: .equipment, equipmentCode: "TL-0001", machineContext: true, locationSource: "supplier")
        XCTAssertEqual(ManualDispatchDraft(today: "2026-12-22", start: start, form: form).locationSource, offered ? "supplier" : (form.defaultLocationSource ?? "manual"))
        // Never on a transfer: it goes store to store.
        let transfer = ManualDispatchStart(relatesTo: .inventoryTransfer, equipmentCode: "TL-0001", machineContext: true, locationSource: "supplier")
        XCTAssertEqual(ManualDispatchDraft(today: "2026-12-22", start: transfer, form: form).locationSource, form.defaultLocationSource ?? "manual")
    }
}
