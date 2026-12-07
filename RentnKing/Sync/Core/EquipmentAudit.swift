//
//  EquipmentAudit.swift
//  RentnKing — Sync Core (Foundation only)
//
//  The mobile Equipment Audit: the yard workflow over the web audit engine —
//  open the assigned audit, land on your section, tap Verify, move on — plus,
//  from 1.0.33 (server contract 2, 2026-12-07), recording where a unit was
//  ACTUALLY found (Verified — Discrepancy), Unresolved investigations with
//  their Task Manager task, and closing the audit (Complete / Close
//  Incomplete).
//
//  Laravel is the ONLY authority. The board (sections, AuditSort order, each
//  unit's derived state and episode validity, the Section Auditor and default
//  Verified By, the actions this account may take on each unit, the closure
//  rules and the option lists) comes from the server. Nothing here re-derives
//  a state, a sort, a section, a rule or a permission. What lives here is
//  presentation (row lines, headers, the default filter, search), the choice
//  of which screen a tap opens, and building request bodies.
//
//  COMPATIBILITY: an app and a server release independently. Every contract-2
//  field is optional; `capabilities` (absent on an older server) switches the
//  app between the contract-2 workflows and the older server's own (one-tap
//  verify, a note-only Unresolved). The audit never moves equipment on either
//  — the former Verify & Move / Move Off-Site were removed (owner decision
//  2026-12-07).
//
//  Writes are ONLINE ONLY (no Sync Engine queue). A verification records the
//  unit's movement episode at the moment it is written; a queued one written
//  hours later could count against an episode nobody looked at. Each tap
//  carries an operation id so a dropped connection retries without
//  recording twice.
//

import Foundation

// MARK: - Contract (api/admin/v1/equipment-audits)

struct EquipmentAuditPerson: Codable, Equatable {
    let id: Int
    let name: String?

    /// "John" from "John Yard" — the compact row form.
    var firstName: String { (name ?? "").split(separator: " ").first.map(String.init) ?? (name ?? "") }
}

struct EquipmentAuditCounts: Codable, Equatable {
    let total: Int
    let verified: Int
    let needsVerification: Int
    let unresolved: Int
    /// Contract 2: Verified — Discrepancy units (a subset of `verified`).
    var discrepancies: Int? = nil
    /// Contract 2: verified ÷ total, 0–100.
    var percentage: Double? = nil
}

struct EquipmentAuditCompletion: Codable, Equatable {
    let ready: Bool
    let needsVerification: Int
    let unresolved: Int
    let completeOn: String
    // Contract 2 — the server's own closure rules.
    var canComplete: Bool? = nil
    var canCloseIncomplete: Bool? = nil
    var blockedByUnresolved: Bool? = nil
    var blockedReason: String? = nil
}

/// What the server supports (contract 2). Absent on an older server.
struct EquipmentAuditCapabilities: Codable, Equatable {
    let contract: Int
    let observations: Bool
    let investigations: Bool
    let closure: Bool
    var recordChangingActions: Bool? = nil
}

struct EquipmentAuditCategory: Codable, Equatable {
    let id: Int
    let title: String
}

/// What this account may do anywhere in the module (EquipmentAuditPermissions::forUser).
struct EquipmentAuditCan: Codable, Equatable {
    let view: Bool
    let start: Bool
    let verify: Bool
    /// Kept by the server for older builds; enables nothing since 2026-12-07.
    let correctLocation: Bool
    let complete: Bool
    let history: Bool
    let assignLead: Bool
    let assignWork: Bool
}

struct EquipmentAuditMe: Codable, Equatable {
    let id: Int
    let uniqueId: String?
    let name: String
    /// Whether this account can itself be recorded as Verified By.
    let isEmployee: Bool
}

struct EquipmentAuditHeader: Codable, Equatable {
    let uniqueId: String
    let reference: String
    let title: String
    let category: EquipmentAuditCategory
    let status: String
    let startedAt: String?
    let lead: EquipmentAuditPerson?
    let summary: EquipmentAuditCounts
    let completion: EquipmentAuditCompletion
}

struct EquipmentAuditSectionHeader: Codable, Equatable {
    let key: String
    let label: String
    let kind: String
    let storeId: Int?
    let auditor: EquipmentAuditPerson?
    let assignedToMe: Bool
    let counts: EquipmentAuditCounts
    /// Units Kabba places in this section that are waiting in the Unresolved queue.
    let unresolvedElsewhere: Int
}

/// A server-owned choice (a reason, a method, a location type…): value + label, already in display order.
struct EquipmentAuditOption: Codable, Equatable {
    let value: String
    let label: String
}

struct EquipmentAuditOptions: Codable, Equatable {
    let unresolvedReasons: [EquipmentAuditOption]
    let verificationMethods: [EquipmentAuditOption]
    let locationTypes: [EquipmentAuditOption]
}

/// An investigation as lists show it (a row, My Investigations).
struct EquipmentAuditInvestigationSummary: Codable, Equatable {
    struct AuditRef: Codable, Equatable {
        let uniqueId: String
        let reference: String
        let title: String
        let active: Bool
    }
    struct Unit: Codable, Equatable {
        let uniqueId: String?
        let equipmentId: String?
        let name: String?
    }

    let id: Int
    let reference: String
    let status: String
    let audit: AuditRef?
    let equipment: Unit
    let reason: EquipmentAuditOption
    let followUpActions: String?
    let responsible: EquipmentAuditPerson?
    let dueDate: String?
    let overdue: Bool
    let taskId: Int?
    let taskOpen: Bool?
}

struct EquipmentAuditListItem: Codable, Equatable {
    let uniqueId: String
    let reference: String
    let title: String
    let category: EquipmentAuditCategory
    let status: String
    let startedAt: String?
    let lead: EquipmentAuditPerson?
    let summary: EquipmentAuditCounts
    let completion: EquipmentAuditCompletion
    let mySections: [EquipmentAuditSectionHeader]
}

struct EquipmentAuditIndex: Codable, Equatable {
    let me: EquipmentAuditMe
    let can: EquipmentAuditCan
    let audits: [EquipmentAuditListItem]
    var capabilities: EquipmentAuditCapabilities? = nil
    /// Contract 2: open investigations this employee is responsible for.
    var myInvestigations: [EquipmentAuditInvestigationSummary]? = nil
}

enum EquipmentAuditRowState: String, Codable, Equatable {
    case verified
    case needsVerification = "needs_verification"
    case unresolved
}

struct EquipmentAuditRow: Codable, Equatable {
    struct Unit: Codable, Equatable {
        struct Status: Codable, Equatable { let value: String; let label: String }
        let uniqueId: String
        let equipmentId: String
        let name: String
        let status: Status?
    }

    struct System: Codable, Equatable {
        /// store | customer_rentals | off_site | no_location
        let kind: String
        let label: String
        let storeId: Int?
        let sectionKey: String
    }

    struct Verification: Codable, Equatable {
        let type: String?
        let observedLabel: String?
        let by: EquipmentAuditPerson?
        let enteredBy: EquipmentAuditPerson?
        let at: String?
        let locationCorrected: Bool
        let notes: String?
        // Contract 2
        var discrepancy: Bool? = nil
        var method: String? = nil
        var methodLabel: String? = nil
        var locationType: String? = nil
        var expectedLabel: String? = nil
        var investigationResolved: Bool? = nil
    }

    struct Unresolved: Codable, Equatable {
        let note: String?
        let by: EquipmentAuditPerson?
        let at: String?
        let systemThen: String?
        let seenAt: String?
        // Contract 2
        var legacy: Bool? = nil
        var departedReason: String? = nil
        var investigation: EquipmentAuditInvestigationSummary? = nil
    }

    struct Rental: Codable, Equatable {
        let orderNumber: String?
        let customerName: String?
        let dueBack: String?
        let overdue: Bool
    }

    /// Decided by Laravel per account and unit — the phone hides what is false.
    struct Actions: Codable, Equatable {
        let verify: Bool
        /// physical | customer_rental | off_site — what Verify confirms.
        let verifyType: String?
        let foundAtStore: Bool
        let correctLocation: Bool
        let moveOffSite: Bool
        let markUnresolved: Bool
        let changeVerifier: Bool
        // Contract 2
        var observe: Bool? = nil
        var moveToUnresolved: Bool? = nil
        var openInvestigation: Bool? = nil
        var viewInvestigation: Bool? = nil
    }

    let equipment: Unit
    /// The stale-screen guard: sent back with every action on this unit.
    let expectedKey: String
    let sectionKey: String
    let system: System
    let state: EquipmentAuditRowState
    let stateLabel: String
    let verification: Verification?
    let unresolved: Unresolved?
    let path: String?
    let discrepancy: String?
    let verifiedByDefault: EquipmentAuditPerson?
    let verifierOverride: Bool
    let rental: Rental?
    let actions: Actions
    /// Contract 2: verified | discrepancy | needs_verification | attention.
    var indicator: String? = nil
}

struct EquipmentAuditSection: Codable, Equatable {
    let key: String
    let label: String
    let kind: String
    let storeId: Int?
    let auditor: EquipmentAuditPerson?
    let assignedToMe: Bool
    let counts: EquipmentAuditCounts
    let unresolvedElsewhere: Int
    let rows: [EquipmentAuditRow]

    func with(rows: [EquipmentAuditRow]) -> EquipmentAuditSection {
        EquipmentAuditSection(key: key, label: label, kind: kind, storeId: storeId, auditor: auditor, assignedToMe: assignedToMe,
                              counts: counts, unresolvedElsewhere: unresolvedElsewhere, rows: rows)
    }
}

struct EquipmentAuditStore: Codable, Equatable {
    let id: Int
    let name: String
}

struct EquipmentAuditBoard: Codable, Equatable {
    let audit: EquipmentAuditHeader
    let me: EquipmentAuditMe
    let can: EquipmentAuditCan
    let mySectionKeys: [String]
    let sections: [EquipmentAuditSection]
    let stores: [EquipmentAuditStore]
    let employees: [EquipmentAuditPerson]
    let generatedAt: String?
    var capabilities: EquipmentAuditCapabilities? = nil
    var options: EquipmentAuditOptions? = nil

    func section(_ key: String) -> EquipmentAuditSection? { sections.first { $0.key == key } }

    func row(equipmentUniqueId: String) -> EquipmentAuditRow? {
        for section in sections {
            if let row = section.rows.first(where: { $0.equipment.uniqueId == equipmentUniqueId }) { return row }
        }
        return nil
    }

    func store(_ id: Int?) -> EquipmentAuditStore? { id.flatMap { id in stores.first { $0.id == id } } }
    func employee(_ id: Int?) -> EquipmentAuditPerson? { id.flatMap { id in employees.first { $0.id == id } } }

    /// The same board with one unit's row and the audit header replaced (after a write).
    func replacing(_ fresh: EquipmentAuditRow, audit header: EquipmentAuditHeader) -> EquipmentAuditBoard {
        var copy = EquipmentAuditBoard(audit: header, me: me, can: can, mySectionKeys: mySectionKeys,
                                       sections: sections.map { section in
                                           section.with(rows: section.rows.map { $0.equipment.uniqueId == fresh.equipment.uniqueId ? fresh : $0 })
                                       },
                                       stores: stores, employees: employees, generatedAt: generatedAt)
        copy.capabilities = capabilities
        copy.options = options
        return copy
    }
}

/// GET …/investigations/{id} — one Unresolved unit's investigation.
struct EquipmentAuditInvestigation: Codable, Equatable {
    struct Original: Codable, Equatable {
        let locationLabel: String?
        let statusLabel: String?
        let orderNumber: String?
        let customerName: String?
        let seenAt: String?
    }
    struct Current: Codable, Equatable {
        let locationLabel: String
        let kind: String
        let storeId: Int?
        let statusLabel: String?
        let expectedKey: String
    }
    struct Task: Codable, Equatable {
        let id: Int
        let title: String
        let status: String
        let statusLabel: String
        let assignedTo: EquipmentAuditPerson?
    }
    struct Resolution: Codable, Equatable {
        let result: String?
        let locationLabel: String?
        let locationType: String?
        let method: String?
        let findings: String?
        let confirmedBy: String?
        let at: String?
    }
    struct HistoryEntry: Codable, Equatable {
        let id: Int
        let type: String
        let label: String
        let detail: String?
        let notes: String?
        let at: String?
        let by: EquipmentAuditPerson?
        let enteredBy: EquipmentAuditPerson?
    }
    struct Can: Codable, Equatable {
        let addEntry: Bool
        let reassign: Bool
        let resolve: Bool
        let replaceTask: Bool
    }

    // The summary fields
    let id: Int
    let reference: String
    let status: String
    let audit: EquipmentAuditInvestigationSummary.AuditRef?
    let equipment: EquipmentAuditInvestigationSummary.Unit
    let reason: EquipmentAuditOption
    let followUpActions: String?
    let responsible: EquipmentAuditPerson?
    let dueDate: String?
    let overdue: Bool
    let taskId: Int?
    let taskOpen: Bool?
    // The detail
    let circumstances: String?
    let attempted: String?
    let openedAt: String?
    let openedBy: EquipmentAuditPerson?
    let adoptedLegacy: Bool?
    let original: Original?
    let current: Current?
    let departedReason: String?
    let task: Task?
    let taskUnavailable: Bool
    let resolution: Resolution?
    let history: [HistoryEntry]
    let can: Can
    let entryKinds: [EquipmentAuditOption]
    let options: EquipmentAuditOptions
    let stores: [EquipmentAuditStore]
    let employees: [EquipmentAuditPerson]

    var isOpen: Bool { status == "open" }
    var isDiscrepancyResolution: Bool { resolution?.result == "discrepancy" }
}

/// GET …/closure — what Complete / Close Incomplete would conclude, and whether each is allowed.
struct EquipmentAuditClosure: Codable, Equatable {
    struct Discrepancies: Codable, Equatable { let found: Int; let corrected: Int; let open: Int }
    struct Line: Codable, Equatable {
        let equipmentName: String?
        let equipmentId: String?
        let section: String?
        let responsible: String?
        let dueDate: String?
    }

    let canComplete: Bool
    let canCloseIncomplete: Bool
    let blockedReason: String?
    let summary: EquipmentAuditCounts
    let discrepancies: Discrepancies
    let needsVerification: [Line]
    let unresolved: [Line]
    let lead: EquipmentAuditPerson?
    let startedAt: String?
    let employees: [EquipmentAuditPerson]
}

/// The frozen result of Complete / Close Incomplete.
struct EquipmentAuditClosedAudit: Codable, Equatable {
    let uniqueId: String
    let reference: String
    let status: String
    let statusLabel: String
    let closedAt: String?
    let summary: EquipmentAuditCounts
}

struct EquipmentAuditClosedResult: Codable, Equatable {
    let audit: EquipmentAuditClosedAudit
}

struct EquipmentAuditActionResult: Codable, Equatable {
    let eventId: Int?
    let replayed: Bool
    let audit: EquipmentAuditHeader
    let unit: EquipmentAuditRow?
    /// Contract 2: the investigation as it now stands (Move to Unresolved, investigation work).
    var investigation: EquipmentAuditInvestigation? = nil
}

enum EquipmentAuditDecoding {
    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }

    /// Decodes the canonical envelope's `data`.
    static func decode<T: Decodable>(_ type: T.Type, envelope data: Data) throws -> T {
        guard let root = JSONValue.parse(data), let payload = root["data"], case .object = payload else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "No data object in the response"))
        }
        return try decoder().decode(type, from: payload.serialized())
    }
}

// MARK: - Presentation

/// What a row's indicator shows from across the yard.
enum EquipmentAuditIndicator: Equatable {
    case verified        // green check
    case discrepancy     // yellow check: found, but not where Kabba says
    case needsVerification // red X
    case unresolved      // amber warning

    var label: String {
        switch self {
        case .verified: return "Verified"
        case .discrepancy: return "Verified — Discrepancy"
        case .needsVerification: return "Needs Verification"
        case .unresolved: return "Unresolved"
        }
    }
}

enum EquipmentAuditPresentation {

    static let unresolvedSectionKey = "unresolved"

    /// The server supports observations, investigations and closure (contract 2).
    static func supportsContract2(_ capabilities: EquipmentAuditCapabilities?) -> Bool {
        guard let c = capabilities else { return false }
        return c.contract >= 2 && c.observations && c.investigations
    }

    static func supportsClosure(_ capabilities: EquipmentAuditCapabilities?) -> Bool {
        supportsContract2(capabilities) && capabilities?.closure == true
    }

    static func indicator(_ row: EquipmentAuditRow) -> EquipmentAuditIndicator {
        if row.indicator == "discrepancy" || (row.state == .verified && row.verification?.discrepancy == true) { return .discrepancy }
        switch row.state {
        case .verified: return .verified
        case .unresolved: return .unresolved
        case .needsVerification: return .needsVerification
        }
    }

    /// Sections shown by default: the employee's own (and the shared Unresolved
    /// work queue), or every section when nothing is assigned to them.
    static func defaultVisibleSectionKeys(_ board: EquipmentAuditBoard) -> [String] {
        guard !board.mySectionKeys.isEmpty else { return board.sections.map(\.key) }
        let wanted = Set(board.mySectionKeys + [unresolvedSectionKey])
        return board.sections.map(\.key).filter { wanted.contains($0) }
    }

    /// The employee's sections first, then the rest — each group in the web board's order.
    static func orderedSections(_ board: EquipmentAuditBoard, visible: Set<String>) -> [EquipmentAuditSection] {
        let shown = board.sections.filter { visible.contains($0.key) }
        return shown.filter(\.assignedToMe) + shown.filter { !$0.assignedToMe }
    }

    /// Where this employee is physically auditing: their first assigned store section.
    static func defaultWorkingStoreId(_ board: EquipmentAuditBoard) -> Int? {
        board.sections.first { $0.assignedToMe && $0.kind == "store" }?.storeId
    }

    /// A remembered working store that no longer exists falls back to the default.
    static func resolveWorkingStoreId(remembered: Int?, board: EquipmentAuditBoard) -> Int? {
        if let id = remembered, board.store(id) != nil { return id }
        return defaultWorkingStoreId(board)
    }

    // Section headers

    /// "Bon Aqua — John Yard" / "Waverly — No Section Auditor".
    static func sectionTitle(_ section: EquipmentAuditSection) -> String {
        "\(section.label) — \(section.auditor?.name ?? "No Section Auditor")"
    }

    /// "12 Verified (1 Discrepancy) · 3 Need Verification · 1 Unresolved". A location
    /// section's Unresolved units wait in the Unresolved queue, so they are counted from there.
    static func sectionProgress(_ section: EquipmentAuditSection) -> String {
        let unresolved = section.key == unresolvedSectionKey ? section.counts.unresolved : section.unresolvedElsewhere
        var verified = "\(section.counts.verified) Verified"
        if let d = section.counts.discrepancies, d > 0 { verified += " (\(d) \(d == 1 ? "Discrepancy" : "Discrepancies"))" }
        var parts = [verified, "\(section.counts.needsVerification) Need Verification"]
        if unresolved > 0 { parts.append("\(unresolved) Unresolved") }
        return parts.joined(separator: " · ")
    }

    /// "12 of 16 Verified".
    static func overallProgress(_ summary: EquipmentAuditCounts) -> String {
        "\(summary.verified) of \(summary.total) Verified"
    }

    static func overallDetail(_ summary: EquipmentAuditCounts) -> String {
        var parts = ["\(summary.needsVerification) Need Verification"]
        if summary.unresolved > 0 { parts.append("\(summary.unresolved) Unresolved") }
        if let d = summary.discrepancies, d > 0 { parts.append("\(d) \(d == 1 ? "Discrepancy" : "Discrepancies")") }
        return parts.joined(separator: " · ")
    }

    /// The five summary tiles, in the web board's order: Total, Verified, Needs Verification, Unresolved, Discrepancies.
    static func tiles(_ summary: EquipmentAuditCounts) -> [(label: String, value: Int)] {
        [("Total Units", summary.total), ("Verified", summary.verified), ("Needs Verification", summary.needsVerification),
         ("Unresolved", summary.unresolved), ("Discrepancies", summary.discrepancies ?? 0)]
    }

    /// "69%" — the board's rounding.
    static func percentageLabel(_ summary: EquipmentAuditCounts) -> String {
        let pct = summary.percentage ?? (summary.total > 0 ? Double(summary.verified) / Double(summary.total) * 100 : 0)
        return "\(Int(pct.rounded()))%"
    }

    /// The closure line under the summary.
    static func completionLine(_ completion: EquipmentAuditCompletion, contract2: Bool) -> String {
        guard contract2 else {
            // An older server: closure stays on the web.
            if completion.ready { return "Ready to complete — finish it on the web." }
            var blockers: [String] = []
            if completion.needsVerification > 0 { blockers.append("\(completion.needsVerification) Need Verification") }
            if completion.unresolved > 0 { blockers.append("\(completion.unresolved) Unresolved") }
            return "Not ready to complete: " + blockers.joined(separator: " · ")
        }
        if let reason = completion.blockedReason, !reason.isEmpty { return reason }
        if completion.canComplete == true || completion.ready { return "Every unit is verified — ready to complete." }
        if completion.canCloseIncomplete == true {
            return "\(completion.needsVerification) still \(completion.needsVerification == 1 ? "needs" : "need") verification. Complete it when done, or Close Incomplete to archive it and start fresh."
        }
        return "Not ready to complete."
    }

    /// Closure is blocked by an Unresolved unit (contract 2).
    static func isClosureBlocked(_ completion: EquipmentAuditCompletion) -> Bool {
        completion.blockedByUnresolved == true || completion.unresolved > 0
    }

    /// "Skid Steer Audit · EA-00002".
    static func auditTitle(_ header: EquipmentAuditHeader) -> String { "\(header.title) · \(header.reference)" }

    // Rows

    /// "Cab - Tak TL8 — TAK-SS-14".
    static func rowTitle(_ row: EquipmentAuditRow) -> String {
        "\(row.equipment.name) — \(row.equipment.equipmentId)"
    }

    /// The second line, by state:
    ///   Needs Verification · System: Bon Aqua
    ///   Verified · Bon Aqua · John · 9:42 AM
    ///   Discrepancy · Found: Bon Aqua · Kabba: Waverly · John
    ///   Unresolved · Due Dec 9 · Riley Finder
    static func rowDetail(_ row: EquipmentAuditRow, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        switch row.state {
        case .verified:
            let v = row.verification
            if indicator(row) == .discrepancy {
                return ["Discrepancy",
                        v?.observedLabel.map { "Found: \($0)" },
                        (v?.expectedLabel ?? row.system.label).isEmpty ? nil : "Kabba: \(v?.expectedLabel ?? row.system.label)",
                        v?.by?.firstName]
                    .compactMap { $0?.isEmpty == false ? $0 : nil }
                    .joined(separator: " · ")
            }
            return ["Verified",
                    v?.observedLabel ?? row.system.label,
                    v?.by?.firstName,
                    v?.at.flatMap { timeLabel($0, now: now, timeZone: timeZone) }]
                .compactMap { $0?.isEmpty == false ? $0 : nil }
                .joined(separator: " · ")
        case .unresolved:
            if let investigation = row.unresolved?.investigation {
                return "Unresolved · " + investigationDueLine(investigation, now: now, timeZone: timeZone)
            }
            let note = row.unresolved?.note?.trimmingCharacters(in: .whitespacesAndNewlines)
            if row.unresolved?.legacy == true { return "Unresolved · No investigation recorded" }
            return note?.isEmpty == false ? "Unresolved · \(note!)" : "Unresolved"
        case .needsVerification:
            var line: String
            switch row.system.kind {
            case "store":
                line = "Needs Verification · System: \(row.system.label)"
            case "customer_rentals":
                // Whether it is overdue (first, so it never truncates), then who has it.
                line = "Needs Verification · " + (row.rental?.overdue == true ? "OVERDUE · " : "")
                    + "With \(row.rental?.customerName ?? "Customer")"
            default:
                line = "Needs Verification · \(row.system.label)"   // "Off-Site — County Fair", "No Location"
            }
            if row.verifierOverride, let by = row.verifiedByDefault?.firstName, !by.isEmpty { line += " · By \(by)" }
            return line
        }
    }

    /// "OVERDUE · Due Dec 9 · Riley Finder" / "Due Dec 9 · Riley Finder".
    static func investigationDueLine(_ i: EquipmentAuditInvestigationSummary, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        var parts: [String] = []
        if i.overdue { parts.append("OVERDUE") }
        if let due = i.dueDate.flatMap({ dayLabel($0, now: now, timeZone: timeZone) }) { parts.append("Due \(due)") }
        if let who = i.responsible?.name, !who.isEmpty { parts.append(who) }
        return parts.joined(separator: " · ")
    }

    /// "Dec 9" this year, "Dec 9, 2027" otherwise, from "2026-12-09".
    static func dayLabel(_ ymd: String, now: Date = Date(), timeZone: TimeZone = .current) -> String? {
        let parse = DateFormatter()
        parse.locale = Locale(identifier: "en_US_POSIX")
        parse.timeZone = timeZone
        parse.dateFormat = "yyyy-MM-dd"
        guard let date = parse.date(from: String(ymd.prefix(10))) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = calendar.component(.year, from: date) == calendar.component(.year, from: now) ? "MMM d" : "MMM d, yyyy"
        return f.string(from: date)
    }

    /// "2026-12-09" for a date picker value.
    static func ymd(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// "9:42 AM" today, "Oct 3, 9:42 AM" otherwise.
    static func timeLabel(_ iso: String, now: Date = Date(), timeZone: TimeZone = .current) -> String? {
        guard let date = KabbaISO8601.date(from: iso) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = calendar.isDate(date, inSameDayAs: now) ? "h:mm a" : "MMM d, h:mm a"
        return f.string(from: date)
    }

    // Search — by equipment name or ID, across EVERY section (the unit may be
    // standing in front of you while Kabba places it somewhere else).

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init).joined()
    }

    static func matches(_ row: EquipmentAuditRow, query: String) -> Bool {
        let q = normalized(query)
        guard !q.isEmpty else { return true }
        return normalized(row.equipment.equipmentId).contains(q) || normalized(row.equipment.name).contains(q)
    }

    /// Sections holding at least one match, each with only its matching rows.
    static func search(_ board: EquipmentAuditBoard, query: String) -> [EquipmentAuditSection] {
        board.sections.compactMap { section in
            let rows = section.rows.filter { matches($0, query: query) }
            guard !rows.isEmpty else { return nil }
            return section.with(rows: rows)
        }
    }

    // Verified By

    /// Who an action on the row is recorded for: the row's own default (its
    /// override, else its Section Auditor); for a unit in a section nobody
    /// owns, the employee this phone was told is verifying, else the signed-in
    /// employee when they are a Section Auditor on this audit (the one walking
    /// the yard); else nobody — the phone then asks once.
    ///
    /// A unit found at a store Kabba does NOT show was seen by whoever audits
    /// THAT store, so its Section Auditor is the default there — not the
    /// auditor of the place Kabba shows. A per-unit Verified By override always wins.
    static func verifier(for row: EquipmentAuditRow, board: EquipmentAuditBoard, fallbackEmployeeId: Int?,
                         foundAtStoreId: Int? = nil) -> EquipmentAuditPerson? {
        if row.verifierOverride, let chosen = row.verifiedByDefault { return chosen }
        if let store = foundAtStoreId,
           let auditor = board.sections.first(where: { $0.kind == "store" && $0.storeId == store })?.auditor {
            return auditor
        }
        return row.verifiedByDefault ?? unassignedSectionVerifier(board, fallbackEmployeeId: fallbackEmployeeId)
    }

    /// The default Verified By for sections without a Section Auditor.
    static func unassignedSectionVerifier(_ board: EquipmentAuditBoard, fallbackEmployeeId: Int?) -> EquipmentAuditPerson? {
        if let chosen = board.employee(fallbackEmployeeId) { return chosen }
        guard board.me.isEmployee, !board.mySectionKeys.isEmpty else { return nil }
        return board.employee(board.me.id) ?? EquipmentAuditPerson(id: board.me.id, name: board.me.name)
    }

    static let offlineMessage = "No connection to Kabba. Equipment Audit needs a connection to record work — nothing was recorded. Reconnect and try again."

    /// What an audit write that did not succeed tells the employee. Audit
    /// writes are never queued or retried in the background, so nothing here
    /// may promise a retry (the app-wide wording does — it belongs to the
    /// Sync Engine). Server refusals (409/410/422/403…) keep Kabba's own message.
    static func failureMessage(statusCode: Int?, transport: TransportFailure?, serverMessage: String) -> String {
        if let transport = transport {
            switch transport {
            case .timeout, .connectionLost:
                // The request may have reached Kabba before the connection dropped.
                return "Kabba didn't confirm this before the connection dropped. Pull to refresh to see whether it was recorded."
            default:
                return offlineMessage
            }
        }
        if let status = statusCode, status >= 500 || status == 429 {
            return "Kabba couldn't record this right now — nothing was recorded. Try again in a moment."
        }
        return serverMessage
    }
}

// MARK: - Tap routing (which screen opens — never a rule)

/// Found at a store while Kabba shows the unit somewhere else.
struct EquipmentAuditMismatch: Equatable {
    let systemLocation: String
    let observedStoreId: Int
    let observedStore: String
    /// Contract 2: recorded as Verified — Discrepancy (Kabba unchanged). An
    /// older server can only record it as Unresolved, seen at the store.
    let recordsDiscrepancy: Bool

    var title: String { recordsDiscrepancy ? "Found Elsewhere" : "Location Mismatch" }

    var message: String { "Kabba shows: \(systemLocation)\nFound at: \(observedStore)" }

    var confirmTitle: String { recordsDiscrepancy ? "Record Where It Was Found…" : "Mark Unresolved…" }
}

enum EquipmentAuditTap: Equatable {
    /// The normal case — Kabba's store is where it was found: one tap.
    case verifyHere(storeId: Int)
    /// Found at the working store while Kabba shows another place.
    case mismatch(EquipmentAuditMismatch)
    /// A rental, an Off-Site unit or a unit with no location: a deliberate choice.
    case choose
    /// An Unresolved unit: its investigation (contract 2).
    case investigation(id: Int)
    /// An Unresolved unit from before investigations: document it now (contract 2).
    case openInvestigation
    case none
}

enum EquipmentAuditMenuItem: Equatable {
    case verifyAtSystemStore(storeId: Int, store: String)
    case foundAtWorkingStore(EquipmentAuditMismatch)
    case foundAtAnotherStore
    case confirmWithCustomer
    case confirmOffSite
    /// Contract 2: found at a customer's location (a different one, for a rental).
    case foundAtCustomer
    /// Contract 2: found somewhere off-site.
    case foundOffSite
    /// An older server: a rented unit standing in the yard is marked Unresolved, seen at the store.
    case rentalFoundInYard(storeId: Int, store: String)
    /// Contract 2: Move to Unresolved — opens the investigation form.
    case moveToUnresolved
    /// An older server's note-only Unresolved.
    case markUnresolved
    case openInvestigation
    case viewInvestigation(id: Int)
    case changeVerifier

    var title: String {
        switch self {
        case .verifyAtSystemStore(_, let store): return "Verify at \(store)"
        case .foundAtWorkingStore(let m): return "Found at \(m.observedStore)…"
        case .foundAtAnotherStore: return "Found at another store…"
        case .confirmWithCustomer: return "Confirm With Customer"
        case .confirmOffSite: return "Confirm Off-Site"
        case .foundAtCustomer: return "Found at a customer location…"
        case .foundOffSite: return "Found Off-Site…"
        case .rentalFoundInYard(_, let store): return "Found at \(store) — Mark Unresolved…"
        case .moveToUnresolved: return "Move to Unresolved…"
        case .markUnresolved: return "Mark Unresolved…"
        case .openInvestigation: return "Open Investigation…"
        case .viewInvestigation: return "View Investigation"
        case .changeVerifier: return "Verified By…"
        }
    }

    /// Moving a unit to Unresolved is a deliberate, accountable step — shown in red.
    var isDestructive: Bool {
        switch self {
        case .moveToUnresolved, .markUnresolved, .rentalFoundInYard: return true
        default: return false
        }
    }
}

enum EquipmentAuditRouting {

    /// What the row's primary button does for an employee working at `workingStoreId`.
    static func primaryTap(_ row: EquipmentAuditRow, workingStoreId: Int?, board: EquipmentAuditBoard) -> EquipmentAuditTap {
        let a = row.actions

        guard EquipmentAuditPresentation.supportsContract2(board.capabilities) else {
            return legacyPrimaryTap(row, workingStoreId: workingStoreId, board: board)
        }

        if row.state == .unresolved {
            if a.viewInvestigation == true, let id = row.unresolved?.investigation?.id { return .investigation(id: id) }
            if a.openInvestigation == true { return .openInvestigation }
            return .none
        }

        let mayObserve = a.observe == true
        guard a.verify || mayObserve else { return .none }

        switch row.system.kind {
        case "store", "off_site", "no_location":
            if mayObserve, let mismatch = mismatch(row, observedStoreId: workingStoreId, board: board) {
                return .mismatch(mismatch)
            }
            if row.system.kind == "store", a.verify, let store = row.system.storeId { return .verifyHere(storeId: store) }
            return .choose
        default:
            return .choose
        }
    }

    /// An older server: its 1.0.32 behaviour, except that a mismatch can only be
    /// recorded as Unresolved, seen at the store (the app no longer moves
    /// equipment). When even that is not offered, the menu shows what is.
    private static func legacyPrimaryTap(_ row: EquipmentAuditRow, workingStoreId: Int?, board: EquipmentAuditBoard) -> EquipmentAuditTap {
        let a = row.actions
        guard a.verify || a.foundAtStore || a.markUnresolved else { return .none }

        switch row.system.kind {
        case "store", "off_site", "no_location":
            if a.foundAtStore, let mismatch = mismatch(row, observedStoreId: workingStoreId, board: board) {
                return a.markUnresolved ? .mismatch(mismatch) : .choose
            }
            if row.system.kind == "store", a.verify, let store = row.system.storeId { return .verifyHere(storeId: store) }
            return .choose
        default:
            return .choose
        }
    }

    /// The mismatch for finding the row's unit at `observedStoreId`, or nil when
    /// that is where Kabba already shows it (or no store was given).
    static func mismatch(_ row: EquipmentAuditRow, observedStoreId: Int?, board: EquipmentAuditBoard) -> EquipmentAuditMismatch? {
        guard let id = observedStoreId, let store = board.store(id) else { return nil }
        if row.system.kind == "store", row.system.storeId == id { return nil }
        return EquipmentAuditMismatch(systemLocation: row.system.label, observedStoreId: id, observedStore: store.name,
                                      recordsDiscrepancy: EquipmentAuditPresentation.supportsContract2(board.capabilities))
    }

    /// Every deliberate action the account may take on the row (the "…" menu).
    static func menu(_ row: EquipmentAuditRow, workingStoreId: Int?, board: EquipmentAuditBoard) -> [EquipmentAuditMenuItem] {
        EquipmentAuditPresentation.supportsContract2(board.capabilities)
            ? contract2Menu(row, workingStoreId: workingStoreId, board: board)
            : legacyMenu(row, workingStoreId: workingStoreId, board: board)
    }

    private static func contract2Menu(_ row: EquipmentAuditRow, workingStoreId: Int?, board: EquipmentAuditBoard) -> [EquipmentAuditMenuItem] {
        let a = row.actions
        var items: [EquipmentAuditMenuItem] = []

        if row.state == .unresolved {
            if a.viewInvestigation == true, let id = row.unresolved?.investigation?.id { items.append(.viewInvestigation(id: id)) }
            if a.openInvestigation == true { items.append(.openInvestigation) }
            return items
        }

        switch row.system.kind {
        case "store":
            if a.verify, let id = row.system.storeId { items.append(.verifyAtSystemStore(storeId: id, store: row.system.label)) }
        case "customer_rentals":
            if a.verify { items.append(.confirmWithCustomer) }
        case "off_site":
            if a.verify { items.append(.confirmOffSite) }
        default:
            break
        }

        if a.observe == true {
            if let mismatch = mismatch(row, observedStoreId: workingStoreId, board: board) { items.append(.foundAtWorkingStore(mismatch)) }
            items.append(.foundAtAnotherStore)
            items.append(.foundAtCustomer)
            if row.system.kind != "off_site" { items.append(.foundOffSite) }
        }
        if a.moveToUnresolved == true { items.append(.moveToUnresolved) }
        if a.changeVerifier { items.append(.changeVerifier) }
        return items
    }

    /// An older server (no capabilities): its own one-tap verify and note-only
    /// Unresolved. The audit never moves equipment, whatever the server offers.
    private static func legacyMenu(_ row: EquipmentAuditRow, workingStoreId: Int?, board: EquipmentAuditBoard) -> [EquipmentAuditMenuItem] {
        let a = row.actions
        var items: [EquipmentAuditMenuItem] = []

        switch row.system.kind {
        case "store":
            if a.verify, let id = row.system.storeId { items.append(.verifyAtSystemStore(storeId: id, store: row.system.label)) }
        case "customer_rentals":
            if a.verify { items.append(.confirmWithCustomer) }
            if a.markUnresolved, let id = workingStoreId, let store = board.store(id) {
                items.append(.rentalFoundInYard(storeId: id, store: store.name))
            }
        case "off_site":
            if a.verify { items.append(.confirmOffSite) }
        default:
            break
        }

        // Found at a store Kabba does not show: recorded as Unresolved, seen there.
        if a.foundAtStore && a.markUnresolved {
            if let mismatch = mismatch(row, observedStoreId: workingStoreId, board: board) { items.append(.foundAtWorkingStore(mismatch)) }
            items.append(.foundAtAnotherStore)
        }
        if a.markUnresolved { items.append(.markUnresolved) }
        if a.changeVerifier { items.append(.changeVerifier) }
        return items
    }

    /// Stores the unit could have been found at instead of where Kabba shows it.
    static func otherStores(for row: EquipmentAuditRow, board: EquipmentAuditBoard) -> [EquipmentAuditStore] {
        board.stores.filter { !(row.system.kind == "store" && row.system.storeId == $0.id) }
    }
}

// MARK: - Forms (what the employee fills in)
//
// No completeness rules live here: every field is sent as entered and Laravel
// answers with its own per-field messages (422), shown beside the fields.

/// Where a unit was actually found (contract 2 observation / resolution).
struct EquipmentAuditObservationForm: Equatable {
    enum Place: String, CaseIterable { case store, customer, offSite = "off_site" }

    var place: Place
    var storeId: Int?
    var orderNumber = ""
    var detail = ""
    var method: String?
    var notes = ""

    var payload: [String: JSONValue] {
        var out: [String: JSONValue] = ["location_type": .string(place.rawValue)]
        if place == .store, let id = storeId { out["observed_store_id"] = .number(Double(id)) }
        func put(_ key: String, _ text: String) {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out[key] = .string(t) }
        }
        if place == .customer { put("observed_order_number", orderNumber) }
        if place != .store { put("observed_detail", detail) }
        if let m = method { out["verification_method"] = .string(m) }
        return out
    }
}

/// Move to Unresolved — the mandatory investigation documentation.
struct EquipmentAuditUnresolvedForm: Equatable {
    var reason: String?
    var circumstances = ""
    var attempted = ""
    var followUpActions = ""
    var responsibleId: Int?
    /// "yyyy-MM-dd"
    var dueDate: String?
    var seenAtStoreId: Int?

    var payload: [String: JSONValue] {
        var out: [String: JSONValue] = [
            "notes": .string(circumstances.trimmingCharacters(in: .whitespacesAndNewlines)),
            "attempted": .string(attempted.trimmingCharacters(in: .whitespacesAndNewlines)),
            "follow_up_actions": .string(followUpActions.trimmingCharacters(in: .whitespacesAndNewlines)),
        ]
        if let r = reason { out["reason"] = .string(r) }
        if let id = responsibleId { out["responsible_employee_id"] = .number(Double(id)) }
        if let d = dueDate { out["due_date"] = .string(d) }
        if let s = seenAtStoreId { out["observed_store_id"] = .number(Double(s)) }
        return out
    }
}

// MARK: - Commands (paths + JSON bodies)

struct EquipmentAuditCommand: Equatable {
    let path: String
    let body: JSONValue
    /// Stable for the life of one tap: a retry after a dropped connection replays it.
    let operationId: String
}

enum EquipmentAuditCommands {

    static let indexPath = "equipment-audits"

    static func boardPath(_ audit: String) -> String { "equipment-audits/\(audit)" }

    static func closurePath(_ audit: String) -> String { "equipment-audits/\(audit)/closure" }

    static func investigationPath(_ audit: String, _ id: Int) -> String { "equipment-audits/\(audit)/investigations/\(id)" }

    static func newOperationId() -> String { "EA-" + UUID().uuidString.replacingOccurrences(of: "-", with: "") }

    private static func unit(_ row: EquipmentAuditRow, performedBy: Int) -> [String: JSONValue] {
        ["equipment": .string(row.equipment.uniqueId),
         "expected_key": .string(row.expectedKey),
         "performed_by": .number(Double(performedBy))]
    }

    private static func make(_ audit: String, _ action: String, _ body: [String: JSONValue], _ operationId: String?) -> EquipmentAuditCommand {
        EquipmentAuditCommand(path: "equipment-audits/\(audit)/\(action)", body: .object(body), operationId: operationId ?? newOperationId())
    }

    /// Confirm what Kabba shows (verifyType from the row: physical at its store, customer_rental, off_site).
    static func verify(audit: String, row: EquipmentAuditRow, observedStoreId: Int?, performedBy: Int, operationId: String? = nil) -> EquipmentAuditCommand {
        var body = unit(row, performedBy: performedBy)
        body["verification_type"] = .string(row.actions.verifyType ?? "physical")
        if let store = observedStoreId { body["observed_store_id"] = .number(Double(store)) }
        return make(audit, "verify", body, operationId)
    }

    /// Contract 2: where it was actually found. `confirmDiscrepancy` after the
    /// employee confirmed that it contradicts Kabba (Verified — Discrepancy).
    static func observe(audit: String, row: EquipmentAuditRow, form: EquipmentAuditObservationForm, confirmDiscrepancy: Bool,
                        performedBy: Int, operationId: String? = nil) -> EquipmentAuditCommand {
        var body = unit(row, performedBy: performedBy).merging(form.payload) { current, _ in current }
        let notes = form.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty { body["notes"] = .string(notes) }
        if confirmDiscrepancy { body["confirm_discrepancy"] = .bool(true) }
        return make(audit, "verify", body, operationId)
    }

    /// Contract 2: Move to Unresolved with its investigation (or open one for a legacy mark).
    static func moveToUnresolved(audit: String, row: EquipmentAuditRow, form: EquipmentAuditUnresolvedForm, performedBy: Int, operationId: String? = nil) -> EquipmentAuditCommand {
        make(audit, "unresolved", unit(row, performedBy: performedBy).merging(form.payload) { current, _ in current }, operationId)
    }

    /// An older server's note-only Unresolved.
    static func markUnresolved(audit: String, row: EquipmentAuditRow, note: String, seenAtStoreId: Int?, performedBy: Int, operationId: String? = nil) -> EquipmentAuditCommand {
        var body = unit(row, performedBy: performedBy)
        body["notes"] = .string(note)
        if let store = seenAtStoreId { body["observed_store_id"] = .number(Double(store)) }
        return make(audit, "unresolved", body, operationId)
    }

    /// Verified By for this one unit; nil clears the override (back to the Section Auditor).
    static func assignVerifier(audit: String, row: EquipmentAuditRow, employeeId: Int?, operationId: String? = nil) -> EquipmentAuditCommand {
        make(audit, "verifier", ["equipment": .string(row.equipment.uniqueId),
                                 "employee_id": employeeId.map { .number(Double($0)) } ?? .null], operationId)
    }

    static func assignSectionAuditor(audit: String, sectionKey: String, employeeId: Int?, operationId: String? = nil) -> EquipmentAuditCommand {
        make(audit, "section-auditor", ["section_key": .string(sectionKey),
                                        "employee_id": employeeId.map { .number(Double($0)) } ?? .null], operationId)
    }

    // Investigation (contract 2)

    static func addInvestigationEntry(audit: String, investigation: Int, kind: String, text: String, performedBy: Int, operationId: String? = nil) -> EquipmentAuditCommand {
        make(audit, "investigations/\(investigation)/entries",
             ["kind": .string(kind), "notes": .string(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              "performed_by": .number(Double(performedBy))], operationId)
    }

    static func reassignInvestigation(audit: String, investigation: Int, responsibleId: Int, dueDate: String?, reason: String, operationId: String? = nil) -> EquipmentAuditCommand {
        var body: [String: JSONValue] = ["responsible_employee_id": .number(Double(responsibleId)),
                                         "reason": .string(reason.trimmingCharacters(in: .whitespacesAndNewlines))]
        if let d = dueDate { body["due_date"] = .string(d) }
        return make(audit, "investigations/\(investigation)/reassign", body, operationId)
    }

    static func resolveInvestigation(audit: String, investigation: Int, expectedKey: String, form: EquipmentAuditObservationForm, findings: String,
                                     confirmedBy: Int, operationId: String? = nil) -> EquipmentAuditCommand {
        var body = form.payload
        body["expected_key"] = .string(expectedKey)
        body["findings"] = .string(findings.trimmingCharacters(in: .whitespacesAndNewlines))
        body["performed_by"] = .number(Double(confirmedBy))
        return make(audit, "investigations/\(investigation)/resolve", body, operationId)
    }

    static func replaceInvestigationTask(audit: String, investigation: Int, operationId: String? = nil) -> EquipmentAuditCommand {
        make(audit, "investigations/\(investigation)/task", [:], operationId)
    }

    // Closure (contract 2)

    static func complete(audit: String, closedBy: Int, notes: String?, operationId: String? = nil) -> EquipmentAuditCommand {
        make(audit, "complete", closeBody(closedBy, notes), operationId)
    }

    static func closeIncomplete(audit: String, closedBy: Int, notes: String?, operationId: String? = nil) -> EquipmentAuditCommand {
        make(audit, "close-incomplete", closeBody(closedBy, notes), operationId)
    }

    private static func closeBody(_ closedBy: Int, _ notes: String?) -> [String: JSONValue] {
        var body: [String: JSONValue] = ["performed_by": .number(Double(closedBy))]
        if let n = notes?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty { body["notes"] = .string(n) }
        return body
    }
}
