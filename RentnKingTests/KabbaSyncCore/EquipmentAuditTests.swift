//
//  EquipmentAuditTests.swift
//  KabbaSyncCoreTests — mobile Equipment Audit (2026-10-05; one architecture 2026-12-07)
//
//  Contract decode of the shared Laravel fixtures (equipment_audit_*) and the
//  phone's pure presentation, routing and request bodies. The phone never
//  re-derives a state, a sort, a rule or a permission — the tests assert it
//  renders the server's, that the one capability check turns Equipment Audit
//  off on a server without it, and that no flow moves equipment.
//

import Foundation
import XCTest
#if canImport(KabbaSyncCore)
@testable import KabbaSyncCore
#endif

final class EquipmentAuditTests: XCTestCase {

    // MARK: Fixtures

    private func fixture(_ name: String) throws -> Data {
        let candidates = [
            URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json"),
            Bundle(for: EquipmentAuditTests.self).url(forResource: name, withExtension: "json"),
        ].compactMap { $0 }
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            return try Data(contentsOf: url)
        }
        throw XCTSkip("Fixture \(name).json not synced — run Scripts/sync-contract-fixtures.sh")
    }

    private func board() throws -> EquipmentAuditBoard {
        try EquipmentAuditDecoding.decode(EquipmentAuditBoard.self, envelope: fixture("equipment_audit_board"))
    }

    /// The board fixture with one row's JSON changed (states the fixture world does not hold).
    private func board(editing equipmentId: String, _ change: (inout [String: Any]) -> Void) throws -> EquipmentAuditBoard {
        var json = try JSONSerialization.jsonObject(with: fixture("equipment_audit_board")) as! [String: Any]
        var data = json["data"] as! [String: Any]
        var sections = data["sections"] as! [[String: Any]]
        for i in sections.indices {
            var rows = sections[i]["rows"] as! [[String: Any]]
            for j in rows.indices where (rows[j]["equipment"] as! [String: Any])["equipment_id"] as? String == equipmentId {
                change(&rows[j])
            }
            sections[i]["rows"] = rows
        }
        data["sections"] = sections
        json["data"] = data
        return try EquipmentAuditDecoding.decode(EquipmentAuditBoard.self, envelope: JSONSerialization.data(withJSONObject: json))
    }

    private func row(_ board: EquipmentAuditBoard, _ equipmentId: String) -> EquipmentAuditRow {
        board.sections.flatMap(\.rows).first { $0.equipment.equipmentId == equipmentId }!
    }

    private var bonAqua: Int { 3 }
    private var waverly: Int { 4 }
    private let utc = TimeZone(identifier: "UTC")!
    private var auditDay: Date { KabbaISO8601.date(from: "2026-12-07T20:00:00+00:00")! }

    // MARK: The one capability check

    func testAServerWithThisArchitecturePassesTheCapabilityCheck() throws {
        XCTAssertTrue(EquipmentAuditCapability.isSupported(envelope: try fixture("equipment_audit_index")))
        XCTAssertTrue(EquipmentAuditCapability.isSupported(envelope: try fixture("equipment_audit_board")))
        XCTAssertEqual(try board().capabilities.contract, 2)
    }

    func testAServerWithoutItTurnsEquipmentAuditOffWithTheUpdateMessage() throws {
        XCTAssertFalse(EquipmentAuditCapability.isSupported(envelope: try fixture("equipment_audit_older_server_index")),
                       "production before PR #396: no capabilities")
        XCTAssertFalse(EquipmentAuditCapability.isSupported(envelope: Data(#"{"success":true,"data":{"capabilities":{"contract":1}}}"#.utf8)))
        XCTAssertFalse(EquipmentAuditCapability.isSupported(envelope: Data("not json".utf8)))
        XCTAssertEqual(EquipmentAuditCapability.updateRequiredMessage,
                       "Equipment Audit requires the latest Kabba system update. This feature will become available after your system has been updated.")
    }

    // MARK: Decode

    func testTheActiveAuditListCarriesMyInvestigations() throws {
        let index = try EquipmentAuditDecoding.decode(EquipmentAuditIndex.self, envelope: fixture("equipment_audit_index"))

        XCTAssertEqual(index.me.name, "John Yard")
        XCTAssertEqual(index.capabilities.contract, 2)
        XCTAssertEqual(index.myInvestigations, [], "John is not responsible for an investigation in the fixture")
        let audit = index.audits[0]
        XCTAssertEqual(audit.mySections.map(\.label), ["Bon Aqua", "Unresolved"])
        XCTAssertTrue(audit.completion.blockedByUnresolved)
        XCTAssertFalse(audit.completion.canComplete)
        XCTAssertFalse(audit.completion.canCloseIncomplete)
        XCTAssertEqual(audit.summary.discrepancies, 0)
    }

    func testTheBoardDecodesIndicatorsOptionsAndTheServersOwnActions() throws {
        let b = try board()

        XCTAssertEqual(b.sections.map(\.key), ["store:3", "store:4", "customer_rentals", "off_site", "unresolved"])
        XCTAssertEqual(b.sections[0].rows.map(\.equipment.equipmentId), ["SS-1", "TAK-SS-14", "TAK-SS-16", "SS-9"])
        XCTAssertEqual(b.sections[0].rows.map { EquipmentAuditPresentation.indicator($0) },
                       [.verified, .needsVerification, .needsVerification, .needsVerification])
        XCTAssertEqual(b.audit.summary.percentage, 14.29)

        let open = row(b, "TAK-SS-14")
        XCTAssertTrue(open.actions.verify)
        XCTAssertTrue(open.actions.observe)
        XCTAssertTrue(open.actions.moveToUnresolved)

        let lost = row(b, "SS-8")
        XCTAssertEqual(lost.state, .unresolved)
        XCTAssertEqual(EquipmentAuditPresentation.indicator(lost), .unresolved)
        XCTAssertFalse(lost.actions.verify, "an Unresolved unit is resolved through its investigation, never a plain verify")
        XCTAssertTrue(lost.actions.viewInvestigation)
        XCTAssertEqual(lost.unresolved?.investigation?.reference, "INV-00002")
        XCTAssertEqual(lost.unresolved?.investigation?.responsible?.name, "Yard Walker")
        XCTAssertEqual(lost.unresolved?.legacy, false)

        XCTAssertEqual(b.options.unresolvedReasons.last?.label, "Other", "server order: alphabetical, Other last")
        XCTAssertTrue(b.options.verificationMethods.contains { $0.value == "physical_inspection" })
        XCTAssertEqual(b.options.locationTypes.map(\.value), ["store", "customer", "off_site"])
    }

    func testAnObservationAtAnotherStoreComesBackVerifiedDiscrepancy() throws {
        let result = try EquipmentAuditDecoding.decode(EquipmentAuditActionResult.self, envelope: fixture("equipment_audit_observed_discrepancy"))
        let unit = try XCTUnwrap(result.unit)

        XCTAssertEqual(unit.state, .verified, "a discrepancy counts as verified")
        XCTAssertEqual(EquipmentAuditPresentation.indicator(unit), .discrepancy)
        XCTAssertEqual(unit.system.label, "Bon Aqua", "Kabba is unchanged")
        XCTAssertEqual(unit.verification?.observedLabel, "Waverly")
        XCTAssertEqual(unit.verification?.methodLabel, "Physically inspected")
        XCTAssertEqual(result.audit.summary.discrepancies, 1)
        XCTAssertNil(result.investigation)
        XCTAssertEqual(EquipmentAuditPresentation.rowDetail(unit, now: auditDay, timeZone: utc), "Discrepancy · Found: Waverly · Kabba: Bon Aqua · John")
    }

    func testAnInvestigationDecodesWithItsTaskHistoryAndWhatThisAccountMayDo() throws {
        let i = try EquipmentAuditDecoding.decode(EquipmentAuditInvestigation.self, envelope: fixture("equipment_audit_investigation"))

        XCTAssertTrue(i.reference.hasPrefix("INV-"))
        XCTAssertTrue(i.isOpen)
        XCTAssertEqual(i.equipment.equipmentId, "SS-8")
        XCTAssertEqual(i.reason.label, "Not found where Kabba expects it")
        XCTAssertEqual(i.circumstances, "Unable to establish actual location.")
        XCTAssertEqual(i.attempted, "Walked the Bon Aqua lot and the wash bay.")
        XCTAssertEqual(i.followUpActions, "Call the last renter; check the Waverly yard.")
        XCTAssertEqual(i.original?.locationLabel, "Waverly")
        XCTAssertNil(i.original?.seenAt, "Move to Unresolved no longer records where a unit was seen")
        XCTAssertEqual(i.current?.expectedKey, "store:\(try XCTUnwrap(i.current?.storeId))", "the stale-screen guard for Resolve")
        XCTAssertEqual(i.task?.title, "Locate Equipment — SS-8")
        XCTAssertEqual(i.task?.assignedTo?.name, "Yard Walker")
        XCTAssertFalse(i.taskUnavailable)
        XCTAssertNil(i.resolution)
        XCTAssertEqual(i.history.map(\.label), ["Moved to Unresolved", "Investigation Task Linked"])
        XCTAssertEqual(i.can, EquipmentAuditInvestigation.Can(addEntry: true, reassign: false, resolve: true, replaceTask: false),
                       "John is neither the Audit Lead, a Master Admin nor granted Reassign")
        XCTAssertEqual(i.entryKinds.map(\.label), ["Action Taken", "Finding", "Investigation Note"])
    }

    func testInvestigationWorkAnswersWithTheInvestigationAsItNowStands() throws {
        let result = try EquipmentAuditDecoding.decode(EquipmentAuditActionResult.self, envelope: fixture("equipment_audit_investigation_entry"))
        XCTAssertEqual(result.unit?.equipment.equipmentId, "SS-8")
        XCTAssertEqual(result.investigation?.history.map(\.type), ["unresolved", "investigation_task_linked", "investigation_note"])
    }

    func testClosureDecodesTheServersRulesAndTheClosedAudit() throws {
        let closure = try EquipmentAuditDecoding.decode(EquipmentAuditClosure.self, envelope: fixture("equipment_audit_closure"))
        XCTAssertFalse(closure.canComplete)
        XCTAssertFalse(closure.canCloseIncomplete)
        XCTAssertTrue(closure.blockedReason?.hasPrefix("Audit Closure Blocked") == true)
        XCTAssertEqual(closure.unresolved.map(\.equipmentId), ["SS-8"])
        XCTAssertEqual(closure.unresolved.first?.responsible, "Yard Walker")
        XCTAssertEqual(closure.needsVerification.count, 4)

        let closed = try EquipmentAuditDecoding.decode(EquipmentAuditClosedResult.self, envelope: fixture("equipment_audit_closed"))
        XCTAssertEqual(closed.audit.status, "closed_incomplete")
        XCTAssertEqual(closed.audit.statusLabel, "Closed — Incomplete")
        XCTAssertEqual(closed.audit.summary.percentage, 50)
    }

    func testRefusalsKeepTheServersCodesAndWords() throws {
        let blocked = APIErrorClassifier.classify(statusCode: 409, body: try fixture("equipment_audit_closure_blocked"))
        XCTAssertEqual(blocked.code, "AUDIT_HAS_UNRESOLVED")
        XCTAssertEqual(blocked.details?["context"]?["units"]?.arrayValue?.first?["equipment_id"]?.stringValue, "SS-8")

        let stale = APIErrorClassifier.classify(statusCode: 409, body: try fixture("equipment_audit_stale_screen"))
        XCTAssertEqual(stale.code, "STALE_SCREEN")

        let mismatch = APIErrorClassifier.classify(statusCode: 409, body: try fixture("equipment_audit_discrepancy_confirmation_required"))
        XCTAssertEqual(mismatch.code, "DISCREPANCY_CONFIRMATION_REQUIRED")
        XCTAssertTrue(mismatch.message.contains("Verified — Discrepancy"), "the one rule, in Kabba's words")

        let invalid = APIErrorClassifier.classify(statusCode: 422, body: try fixture("equipment_audit_validation_failure"))
        XCTAssertTrue(invalid.isValidationFailure)
        XCTAssertEqual(invalid.validationErrors["reason"], ["Choose why the equipment cannot be accounted for."])
        XCTAssertEqual(invalid.validationErrors["due_date"], ["Choose the investigation due date."])
    }

    // MARK: Presentation

    func testTheFiveTilesFollowTheWebBoard() throws {
        let b = try board()
        XCTAssertEqual(EquipmentAuditPresentation.tiles(b.audit.summary).map(\.label),
                       ["Total Units", "Verified", "Needs Verification", "Unresolved", "Discrepancies"])
        XCTAssertEqual(EquipmentAuditPresentation.tiles(b.audit.summary).map(\.value), [7, 1, 5, 1, 0])
        XCTAssertEqual(EquipmentAuditPresentation.percentageLabel(b.audit.summary), "14%")
    }

    func testTheClosureLineIsTheServersBlockedReason() throws {
        let b = try board()
        XCTAssertEqual(EquipmentAuditPresentation.completionLine(b.audit.completion),
                       "Audit Closure Blocked — there is 1 unresolved equipment investigation that must be resolved before this audit can be completed or closed incomplete.")
        let open = EquipmentAuditCompletion(needsVerification: 3, unresolved: 0, canComplete: false, canCloseIncomplete: true,
                                            blockedByUnresolved: false, blockedReason: nil)
        XCTAssertEqual(EquipmentAuditPresentation.completionLine(open),
                       "3 still need verification. Complete it when done, or Close Incomplete to archive it and start fresh.")
        let done = EquipmentAuditCompletion(needsVerification: 0, unresolved: 0, canComplete: true, canCloseIncomplete: false,
                                            blockedByUnresolved: false, blockedReason: nil)
        XCTAssertEqual(EquipmentAuditPresentation.completionLine(done), "Every unit is verified — ready to complete.")
    }

    func testSectionHeadersCountDiscrepanciesWithinVerified() throws {
        let b = try board()
        XCTAssertEqual(EquipmentAuditPresentation.sectionTitle(b.sections[0]), "Bon Aqua — John Yard")
        XCTAssertEqual(EquipmentAuditPresentation.sectionProgress(b.sections[0]), "1 Verified · 3 Need Verification")
        XCTAssertEqual(EquipmentAuditPresentation.sectionProgress(b.sections[1]), "0 Verified · 0 Need Verification · 1 Unresolved",
                       "Waverly's unit waiting in the Unresolved queue is still counted for Waverly")
        let withOne = EquipmentAuditCounts(total: 4, verified: 2, needsVerification: 2, unresolved: 0, discrepancies: 1, percentage: 50)
        let section = EquipmentAuditSection(key: "store:3", label: "Bon Aqua", kind: "store", storeId: 3, auditor: nil, assignedToMe: true,
                                            counts: withOne, unresolvedElsewhere: 0, rows: [])
        XCTAssertEqual(EquipmentAuditPresentation.sectionProgress(section), "2 Verified (1 Discrepancy) · 2 Need Verification")
        XCTAssertEqual(EquipmentAuditPresentation.overallDetail(withOne), "2 Need Verification · 1 Discrepancy")
    }

    func testRowsReadInTwoCompactLines() throws {
        let b = try board()

        XCTAssertEqual(EquipmentAuditPresentation.rowTitle(row(b, "TAK-SS-14")), "Cab - Tak TL8 — TAK-SS-14")
        XCTAssertEqual(EquipmentAuditPresentation.rowDetail(row(b, "TAK-SS-14")), "Needs Verification · System: Bon Aqua")
        // The fixture's verification time is when the fixtures were generated (2026-12-07, UTC).
        let sameDay = EquipmentAuditPresentation.rowDetail(row(b, "SS-1"), now: auditDay, timeZone: utc)
        XCTAssertNotNil(sameDay.range(of: #"^Verified · Bon Aqua · John · \d{1,2}:\d{2} [AP]M$"#, options: .regularExpression), sameDay)
        let later = EquipmentAuditPresentation.rowDetail(row(b, "SS-1"), now: auditDay.addingTimeInterval(86_400 * 2), timeZone: utc)
        XCTAssertNotNil(later.range(of: #"^Verified · Bon Aqua · John · Dec 7, \d{1,2}:\d{2} [AP]M$"#, options: .regularExpression), later)
        XCTAssertEqual(EquipmentAuditPresentation.rowDetail(row(b, "SS-8"), now: auditDay, timeZone: utc), "Unresolved · Due Dec 8 · Yard Walker")
        XCTAssertEqual(EquipmentAuditPresentation.rowDetail(row(b, "SS-4")), "Needs Verification · Off-Site — Humphreys County Fair")
        XCTAssertEqual(EquipmentAuditPresentation.rowDetail(row(b, "SS-110")), "Needs Verification · With Jane Renter")
    }

    func testDueDatesReadShortThisYearAndOverdueComesFirst() throws {
        let b = try board()
        let summary = try XCTUnwrap(row(b, "SS-8").unresolved?.investigation)
        XCTAssertEqual(EquipmentAuditPresentation.dayLabel("2026-12-08", now: auditDay, timeZone: utc), "Dec 8")
        XCTAssertEqual(EquipmentAuditPresentation.dayLabel("2027-01-04", now: auditDay, timeZone: utc), "Jan 4, 2027")
        XCTAssertEqual(EquipmentAuditPresentation.ymd(auditDay, timeZone: utc), "2026-12-07")

        var json = try JSONSerialization.jsonObject(with: JSONEncoder.snake.encode(summary)) as! [String: Any]
        json["overdue"] = true
        let overdue = try EquipmentAuditDecoding.decoder().decode(EquipmentAuditInvestigationSummary.self,
                                                                   from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(EquipmentAuditPresentation.investigationDueLine(overdue, now: auditDay, timeZone: utc), "OVERDUE · Due Dec 8 · Yard Walker")
    }

    // MARK: Sections, search, Verified By

    func testTheDefaultFilterIsMySectionsPlusTheUnresolvedQueue() throws {
        let b = try board()
        XCTAssertEqual(EquipmentAuditPresentation.defaultVisibleSectionKeys(b), ["store:3", "unresolved"])
        XCTAssertEqual(EquipmentAuditPresentation.orderedSections(b, visible: Set(b.sections.map(\.key))).map(\.key),
                       ["store:3", "unresolved", "store:4", "customer_rentals", "off_site"])
        XCTAssertEqual(EquipmentAuditPresentation.defaultWorkingStoreId(b), bonAqua)
        XCTAssertEqual(EquipmentAuditPresentation.resolveWorkingStoreId(remembered: waverly, board: b), waverly)
        XCTAssertEqual(EquipmentAuditPresentation.resolveWorkingStoreId(remembered: 999, board: b), bonAqua)
    }

    func testWithNoAssignmentEverySectionIsShown() throws {
        let b = try board()
        let sections = b.sections.map {
            EquipmentAuditSection(key: $0.key, label: $0.label, kind: $0.kind, storeId: $0.storeId, auditor: nil, assignedToMe: false,
                                  counts: $0.counts, unresolvedElsewhere: $0.unresolvedElsewhere, rows: $0.rows)
        }
        let unassigned = b.with(mySectionKeys: [], sections: sections)
        XCTAssertEqual(EquipmentAuditPresentation.defaultVisibleSectionKeys(unassigned), b.sections.map(\.key))
        XCTAssertNil(EquipmentAuditPresentation.defaultWorkingStoreId(unassigned))
    }

    func testSearchFindsAUnitByIdOrNameWhereverKabbaPlacesIt() throws {
        let b = try board()
        XCTAssertEqual(EquipmentAuditPresentation.search(b, query: "tak ss 14").flatMap(\.rows).map(\.equipment.equipmentId), ["TAK-SS-14"])
        XCTAssertEqual(EquipmentAuditPresentation.search(b, query: "ss8").flatMap(\.rows).map(\.equipment.equipmentId), ["SS-8"])
        XCTAssertEqual(EquipmentAuditPresentation.search(b, query: "Cat 259").map(\.key), ["customer_rentals"])
        XCTAssertEqual(EquipmentAuditPresentation.search(b, query: "  ").flatMap(\.rows).count, 7)
        XCTAssertTrue(EquipmentAuditPresentation.search(b, query: "nothing like it").isEmpty)
    }

    func testVerifiedByIsTheRowsDefaultThenThePhonesChoiceThenTheSectionAuditorHoldingThePhone() throws {
        let b = try board()
        XCTAssertEqual(EquipmentAuditPresentation.verifier(for: row(b, "TAK-SS-14"), board: b, fallbackEmployeeId: nil)?.name, "John Yard")
        XCTAssertNil(row(b, "SS-4").verifiedByDefault)
        XCTAssertEqual(EquipmentAuditPresentation.verifier(for: row(b, "SS-4"), board: b, fallbackEmployeeId: nil)?.id, b.me.id)
        let other = b.employees.first { $0.id != b.me.id }!
        XCTAssertEqual(EquipmentAuditPresentation.verifier(for: row(b, "SS-4"), board: b, fallbackEmployeeId: other.id), other)
        XCTAssertEqual(EquipmentAuditPresentation.verifier(for: row(b, "TAK-SS-14"), board: b, fallbackEmployeeId: other.id)?.name, "John Yard")
        XCTAssertEqual(EquipmentAuditPresentation.verifier(for: row(b, "SS-4"), board: b, fallbackEmployeeId: other.id, foundAtStoreId: bonAqua)?.name, "John Yard",
                       "found at Bon Aqua: Bon Aqua's auditor saw it")
        let unassigned = b.with(mySectionKeys: [])
        XCTAssertNil(EquipmentAuditPresentation.verifier(for: row(unassigned, "SS-4"), board: unassigned, fallbackEmployeeId: nil))
    }

    func testReplacingARowKeepsTheRestOfTheBoard() throws {
        let b = try board()
        // The action fixture comes from its own seeded run: give its unit this board's identity.
        var json = try JSONSerialization.jsonObject(with: fixture("equipment_audit_verified")) as! [String: Any]
        var data = json["data"] as! [String: Any]
        var unit = data["unit"] as! [String: Any]
        var equipment = unit["equipment"] as! [String: Any]
        equipment["unique_id"] = row(b, "TAK-SS-14").equipment.uniqueId
        unit["equipment"] = equipment
        data["unit"] = unit
        json["data"] = data
        let result = try EquipmentAuditDecoding.decode(EquipmentAuditActionResult.self, envelope: JSONSerialization.data(withJSONObject: json))
        let fresh = b.replacing(try XCTUnwrap(result.unit), audit: result.audit)
        XCTAssertEqual(fresh.options, b.options)
        XCTAssertEqual(fresh.audit.summary.verified, 2)
        XCTAssertEqual(row(fresh, "TAK-SS-14").state, .verified)
    }

    // MARK: Routing

    func testTheNormalCaseIsOneTap() throws {
        let b = try board()
        XCTAssertEqual(EquipmentAuditRouting.primaryTap(row(b, "TAK-SS-14"), workingStoreId: bonAqua, board: b), .verifyHere(storeId: bonAqua))
        XCTAssertEqual(EquipmentAuditRouting.primaryTap(row(b, "TAK-SS-14"), workingStoreId: nil, board: b), .verifyHere(storeId: bonAqua))
        XCTAssertEqual(EquipmentAuditRouting.primaryTap(row(b, "SS-1"), workingStoreId: bonAqua, board: b), .none, "already verified")
    }

    func testFoundElsewhereIsRecordedAsADiscrepancyNeverAMove() throws {
        let b = try board()
        guard case .mismatch(let m) = EquipmentAuditRouting.primaryTap(row(b, "TAK-SS-14"), workingStoreId: waverly, board: b) else {
            return XCTFail("a Bon Aqua unit found while working Waverly is a discrepancy to record")
        }
        XCTAssertEqual(m.title, "Found Elsewhere")
        XCTAssertEqual(m.message, "Kabba shows: Bon Aqua\nFound at: Waverly")
        XCTAssertEqual(m.confirmTitle, "Record Where It Was Found…")

        guard case .mismatch(let offSite) = EquipmentAuditRouting.primaryTap(row(b, "SS-4"), workingStoreId: bonAqua, board: b) else {
            return XCTFail("an Off-Site unit in the yard is a discrepancy to record")
        }
        XCTAssertEqual(offSite.observedStore, "Bon Aqua")
        XCTAssertEqual(EquipmentAuditRouting.primaryTap(row(b, "SS-4"), workingStoreId: nil, board: b), .choose)
        XCTAssertEqual(EquipmentAuditRouting.primaryTap(row(b, "SS-110"), workingStoreId: bonAqua, board: b), .choose, "a rental is a deliberate choice")
    }

    func testAnUnresolvedUnitOpensItsInvestigation() throws {
        let b = try board()
        XCTAssertEqual(EquipmentAuditRouting.primaryTap(row(b, "SS-8"), workingStoreId: bonAqua, board: b), .investigation(id: 2))
        XCTAssertEqual(EquipmentAuditRouting.menu(row(b, "SS-8"), workingStoreId: bonAqua, board: b), [.viewInvestigation(id: 2)])
    }

    func testAnUnresolvedUnitFromBeforeInvestigationsIsDocumentedNow() throws {
        let b = try board(editing: "SS-8") { row in
            var unresolved = row["unresolved"] as! [String: Any]
            unresolved["legacy"] = true
            unresolved["investigation"] = NSNull()
            row["unresolved"] = unresolved
            var actions = row["actions"] as! [String: Any]
            actions["view_investigation"] = false
            actions["open_investigation"] = true
            row["actions"] = actions
        }
        XCTAssertEqual(EquipmentAuditRouting.primaryTap(row(b, "SS-8"), workingStoreId: bonAqua, board: b), .openInvestigation)
        XCTAssertEqual(EquipmentAuditPresentation.rowDetail(row(b, "SS-8")), "Unresolved · No investigation recorded")
    }

    func testTheRowMenuOffersOnlyWhatTheServerAllows() throws {
        let b = try board()
        let mismatch = EquipmentAuditRouting.mismatch(row(b, "TAK-SS-14"), observedStoreId: waverly, board: b)!

        XCTAssertEqual(EquipmentAuditRouting.menu(row(b, "TAK-SS-14"), workingStoreId: waverly, board: b),
                       [.verifyAtSystemStore(storeId: bonAqua, store: "Bon Aqua"), .foundAtWorkingStore(mismatch), .foundAtAnotherStore,
                        .foundAtCustomer, .foundOffSite, .moveToUnresolved, .changeVerifier])
        XCTAssertEqual(EquipmentAuditRouting.menu(row(b, "TAK-SS-14"), workingStoreId: bonAqua, board: b),
                       [.verifyAtSystemStore(storeId: bonAqua, store: "Bon Aqua"), .foundAtAnotherStore, .foundAtCustomer, .foundOffSite,
                        .moveToUnresolved, .changeVerifier])
        XCTAssertEqual(EquipmentAuditRouting.menu(row(b, "SS-110"), workingStoreId: bonAqua, board: b),
                       [.confirmWithCustomer, .foundAtWorkingStore(EquipmentAuditRouting.mismatch(row(b, "SS-110"), observedStoreId: bonAqua, board: b)!),
                        .foundAtAnotherStore, .foundAtCustomer, .foundOffSite, .moveToUnresolved, .changeVerifier],
                       "a rental found in the yard is a discrepancy, never Unresolved")
        XCTAssertEqual(EquipmentAuditRouting.menu(row(b, "SS-4"), workingStoreId: nil, board: b),
                       [.confirmOffSite, .foundAtAnotherStore, .foundAtCustomer, .moveToUnresolved, .changeVerifier])
        XCTAssertEqual(EquipmentAuditRouting.menu(row(b, "SS-1"), workingStoreId: bonAqua, board: b), [.moveToUnresolved],
                       "a verified unit can still be moved to Unresolved (the server offers it)")
        XCTAssertTrue(EquipmentAuditMenuItem.moveToUnresolved.isDestructive)
    }

    func testAnAccountTheServerOffersNothingSeesNothing() throws {
        let b = try board(editing: "TAK-SS-14") { row in
            row["actions"] = ["verify": false, "verify_type": "physical", "observe": false, "move_to_unresolved": false,
                              "open_investigation": false, "view_investigation": false, "change_verifier": false]
        }
        XCTAssertEqual(EquipmentAuditRouting.primaryTap(row(b, "TAK-SS-14"), workingStoreId: waverly, board: b), .none)
        XCTAssertEqual(EquipmentAuditRouting.menu(row(b, "TAK-SS-14"), workingStoreId: waverly, board: b), [])
    }

    func testNoFlowMovesEquipment() throws {
        let b = try board()
        for r in b.sections.flatMap(\.rows) {
            for working in [nil, bonAqua, waverly] {
                for item in EquipmentAuditRouting.menu(r, workingStoreId: working, board: b) {
                    XCTAssertFalse(item.title.contains("Move to Waverly") || item.title.contains("Move Off-Site") || item.title.contains("Return On-Site"),
                                   "\(r.equipment.equipmentId): \(item.title)")
                }
            }
        }
        let source = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("RentnKing/Sync/Core/EquipmentAudit.swift"))
        XCTAssertFalse(source.contains("\"correct-location\""))
        XCTAssertFalse(source.contains("\"off-site\""))
    }

    // MARK: Failures — never promise a retry that will not happen

    func testAFailedAuditWriteSaysWhatHappenedAndNeverPromisesARetry() {
        let offline = EquipmentAuditPresentation.failureMessage(statusCode: nil, transport: .offline, serverMessage: "")
        XCTAssertTrue(offline.contains("nothing was recorded"))
        let dropped = EquipmentAuditPresentation.failureMessage(statusCode: nil, transport: .connectionLost, serverMessage: "")
        XCTAssertTrue(dropped.contains("Pull to refresh to see whether it was recorded"))
        for status in [500, 502, 503, 429] {
            let message = EquipmentAuditPresentation.failureMessage(statusCode: status, transport: nil, serverMessage: "Kabba is temporarily unavailable. Will retry.")
            XCTAssertTrue(message.contains("nothing was recorded"), "\(status)")
            XCTAssertFalse(message.lowercased().contains("will retry"))
        }
        XCTAssertEqual(EquipmentAuditPresentation.failureMessage(statusCode: 409, transport: nil, serverMessage: "Audit Closure Blocked — …"),
                       "Audit Closure Blocked — …", "Kabba's own refusal is shown as worded")
    }

    // MARK: Commands

    func testVerifyAndTheVerifierCommands() throws {
        let b = try board()
        let unit = row(b, "TAK-SS-14")

        let verify = EquipmentAuditCommands.verify(audit: b.audit.uniqueId, row: unit, observedStoreId: bonAqua, performedBy: 6, operationId: "EA-0000000000000001")
        XCTAssertEqual(verify.path, "equipment-audits/\(b.audit.uniqueId)/verify")
        XCTAssertEqual(verify.operationId, "EA-0000000000000001")
        XCTAssertEqual(verify.body, .object([
            "equipment": .string(unit.equipment.uniqueId),
            "expected_key": .string(unit.expectedKey),
            "performed_by": .number(6),
            "verification_type": .string("physical"),
            "observed_store_id": .number(Double(bonAqua)),
        ]))

        XCTAssertEqual(EquipmentAuditCommands.assignVerifier(audit: "A", row: unit, employeeId: nil).body["employee_id"], .null)
        XCTAssertEqual(EquipmentAuditCommands.assignSectionAuditor(audit: "A", sectionKey: "store:3", employeeId: 6).body["section_key"], .string("store:3"))
        XCTAssertNotNil(EquipmentAuditCommands.newOperationId().range(of: "^[A-Za-z0-9-]{16,64}$", options: .regularExpression))
        XCTAssertNotEqual(EquipmentAuditCommands.newOperationId(), EquipmentAuditCommands.newOperationId())
    }

    func testAnObservationSendsWhereItWasFoundAndHow() throws {
        let b = try board()
        let unit = row(b, "TAK-SS-14")

        var form = EquipmentAuditObservationForm(place: .store, storeId: waverly)
        form.method = "physical_inspection"
        form.orderNumber = "ignored for a store"
        form.notes = "  Behind the wash bay "
        let atStore = EquipmentAuditCommands.observe(audit: "A", row: unit, form: form, confirmDiscrepancy: true, performedBy: 6)
        XCTAssertEqual(atStore.path, "equipment-audits/A/verify")
        XCTAssertEqual(atStore.body, .object([
            "equipment": .string(unit.equipment.uniqueId), "expected_key": .string(unit.expectedKey), "performed_by": .number(6),
            "location_type": .string("store"), "observed_store_id": .number(Double(waverly)),
            "verification_method": .string("physical_inspection"), "notes": .string("Behind the wash bay"),
            "confirm_discrepancy": .bool(true),
        ]))
        XCTAssertNil(atStore.body["verification_type"], "an observation is named by location_type")

        var customer = EquipmentAuditObservationForm(place: .customer)
        customer.orderNumber = " #77002 "
        customer.detail = "Jane Renter's farm"
        let atCustomer = EquipmentAuditCommands.observe(audit: "A", row: unit, form: customer, confirmDiscrepancy: false, performedBy: 6)
        XCTAssertEqual(atCustomer.body["location_type"], .string("customer"))
        XCTAssertEqual(atCustomer.body["observed_order_number"], .string("#77002"))
        XCTAssertEqual(atCustomer.body["observed_detail"], .string("Jane Renter's farm"))
        XCTAssertNil(atCustomer.body["observed_store_id"])
        XCTAssertNil(atCustomer.body["confirm_discrepancy"], "first ask: the server decides whether it is a discrepancy")
        XCTAssertNil(atCustomer.body["verification_method"], "nothing filled in for the employee — the server says what it needs")

        var offSite = EquipmentAuditObservationForm(place: .offSite)
        offSite.detail = "Smith Farm"
        XCTAssertEqual(EquipmentAuditCommands.observe(audit: "A", row: unit, form: offSite, confirmDiscrepancy: false, performedBy: 6).body["location_type"],
                       .string("off_site"))
    }

    func testMoveToUnresolvedSendsTheFullDocumentationAndNoSeenAt() throws {
        let b = try board()
        let unit = row(b, "TAK-SS-14")
        var form = EquipmentAuditUnresolvedForm()
        form.reason = "not_found_anywhere"
        form.circumstances = " Not on the lot. "
        form.attempted = "Walked both yards."
        form.followUpActions = "Call the last renter."
        form.responsibleId = 14
        form.dueDate = "2026-12-09"

        let command = EquipmentAuditCommands.moveToUnresolved(audit: "A", row: unit, form: form, performedBy: 6)
        XCTAssertEqual(command.path, "equipment-audits/A/unresolved")
        XCTAssertEqual(command.body, .object([
            "equipment": .string(unit.equipment.uniqueId), "expected_key": .string(unit.expectedKey), "performed_by": .number(6),
            "reason": .string("not_found_anywhere"), "notes": .string("Not on the lot."), "attempted": .string("Walked both yards."),
            "follow_up_actions": .string("Call the last renter."), "responsible_employee_id": .number(14), "due_date": .string("2026-12-09"),
        ]), "a unit that was seen somewhere is located (Verified — Discrepancy): Move to Unresolved has no seen-at")

        // An empty form is still sent: Laravel answers with its own per-field messages.
        let empty = EquipmentAuditCommands.moveToUnresolved(audit: "A", row: unit, form: EquipmentAuditUnresolvedForm(), performedBy: 6)
        XCTAssertEqual(empty.body["notes"], .string(""))
        XCTAssertNil(empty.body["reason"])
    }

    func testInvestigationWorkAndClosureCommands() throws {
        let entry = EquipmentAuditCommands.addInvestigationEntry(audit: "A", investigation: 5, kind: "investigation_finding", text: " Seen at the fair. ", performedBy: 15)
        XCTAssertEqual(entry.path, "equipment-audits/A/investigations/5/entries")
        XCTAssertEqual(entry.body, .object(["kind": .string("investigation_finding"), "notes": .string("Seen at the fair."), "performed_by": .number(15)]))

        let reassign = EquipmentAuditCommands.reassignInvestigation(audit: "A", investigation: 5, responsibleId: 15, dueDate: "2026-12-10", reason: "Yard Walker is out.")
        XCTAssertEqual(reassign.path, "equipment-audits/A/investigations/5/reassign")
        XCTAssertEqual(reassign.body, .object(["responsible_employee_id": .number(15), "due_date": .string("2026-12-10"), "reason": .string("Yard Walker is out.")]))

        var found = EquipmentAuditObservationForm(place: .store, storeId: 10)
        found.method = "physical_inspection"
        let resolve = EquipmentAuditCommands.resolveInvestigation(audit: "A", investigation: 5, expectedKey: "store:10", form: found, findings: "Back in its bay.", confirmedBy: 15)
        XCTAssertEqual(resolve.path, "equipment-audits/A/investigations/5/resolve")
        XCTAssertEqual(resolve.body, .object([
            "expected_key": .string("store:10"), "location_type": .string("store"), "observed_store_id": .number(10),
            "verification_method": .string("physical_inspection"), "findings": .string("Back in its bay."), "performed_by": .number(15),
        ]))

        XCTAssertEqual(EquipmentAuditCommands.replaceInvestigationTask(audit: "A", investigation: 5).path, "equipment-audits/A/investigations/5/task")

        let complete = EquipmentAuditCommands.complete(audit: "A", closedBy: 15, notes: "  ")
        XCTAssertEqual(complete.path, "equipment-audits/A/complete")
        XCTAssertEqual(complete.body, .object(["performed_by": .number(15)]))
        let incomplete = EquipmentAuditCommands.closeIncomplete(audit: "A", closedBy: 15, notes: "Starting fresh.")
        XCTAssertEqual(incomplete.path, "equipment-audits/A/close-incomplete")
        XCTAssertEqual(incomplete.body["notes"], .string("Starting fresh."))

        XCTAssertEqual(EquipmentAuditCommands.closurePath("A"), "equipment-audits/A/closure")
        XCTAssertEqual(EquipmentAuditCommands.investigationPath("A", 5), "equipment-audits/A/investigations/5")
    }
}

extension EquipmentAuditTests {

    // MARK: Lost / Stolen (server-only addition, 2026-12-07) — what the uploaded 1.0.33 (1021) does with it

    func testALostStolenUnitWithAnOpenInvestigationStaysUnresolvedAndOpensItsInvestigation() throws {
        let b = try EquipmentAuditDecoding.decode(EquipmentAuditBoard.self, envelope: fixtureData("equipment_audit_board_lost_stolen"))
        let row = try XCTUnwrap(b.sections.flatMap(\.rows).first { $0.equipment.equipmentId == "SS-8" })
        XCTAssertEqual(row.state, .unresolved, "a location change never clears an investigation")
        XCTAssertEqual(EquipmentAuditPresentation.indicator(row), .unresolved)
        XCTAssertEqual(row.system.kind, "off_site")
        XCTAssertEqual(row.system.label, "Lost / Stolen")
        XCTAssertEqual(row.unresolved?.departedReason, "Designated Lost / Stolen in Equipment since it was moved to Unresolved")
        guard case .investigation = EquipmentAuditRouting.primaryTap(row, workingStoreId: 3, board: b) else {
            return XCTFail("the row opens its investigation")
        }
    }

    func testAnInvestigationResolvedAsLostStolenIsNeverShownAsVerified() throws {
        let i = try EquipmentAuditDecoding.decode(EquipmentAuditInvestigation.self, envelope: fixtureData("equipment_audit_investigation_lost_stolen"))
        XCTAssertFalse(i.isOpen)
        XCTAssertNil(i.resolution, "1.0.33 renders any resolution as Verified; a loss determination never arrives there")
        XCTAssertEqual(i.history.last?.label, "Resolved — Determined Lost / Stolen")
        XCTAssertEqual(i.history.last?.detail, "Designated Lost / Stolen — not physically verified")
        XCTAssertEqual(i.can, EquipmentAuditInvestigation.Can(addEntry: false, reassign: false, resolve: false, replaceTask: false))
    }

    fileprivate func fixtureData(_ name: String) throws -> Data {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("Fixture \(name).json not synced") }
        return try Data(contentsOf: url)
    }
}

private extension JSONEncoder {
    static var snake: JSONEncoder {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }
}
