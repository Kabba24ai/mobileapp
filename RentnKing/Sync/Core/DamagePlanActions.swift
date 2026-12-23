//
//  DamagePlanActions.swift
//  RentnKing — Equipment, Damages (1.0.35)
//
//  The ordered action plan, Manage Location and the hand-off from Report Damage to the
//  service ticket form: the contract and the plain rules the screens follow. Kabba checks
//  everything again when it is saved.
//
//  Nothing here does anything by itself. An action on the plan is a plan item: it opens the
//  existing flow only when a person taps it. Manage Location records where a unit already is;
//  it never schedules a move. A service ticket is created only by the ticket form's own submit.
//

import Foundation

// MARK: - Ordered action plan

/// One planned action, in the order the plan lists it.
struct DamagePlanAction: Codable, Equatable {
    var id: String?
    var kind: String
    var label: String
    var detail: String?
    var status: String
    var statusLabel: String?
    /// A plan saved before 1.0.35: its one line, read as an action.
    var legacy: Bool?

    init(id: String? = nil, kind: String, label: String, detail: String? = nil, status: String = DamagePlanActionList.pending,
         statusLabel: String? = nil, legacy: Bool? = nil) {
        self.id = id
        self.kind = kind
        self.label = label
        self.detail = detail
        self.status = status
        self.statusLabel = statusLabel
        self.legacy = legacy
    }

    var isOther: Bool { kind == DamagePlanActionKind.other.rawValue }
    var isCompleted: Bool { status == DamagePlanActionList.completed }
}

enum DamagePlanActionKind: String, CaseIterable {
    case serviceTicket = "service_ticket"
    case serviceCenter = "service_center"
    case moveLocations = "move_locations"
    case billCustomer = "bill_customer"
    case contactCustomer = "contact_customer"
    case orderParts = "order_parts"
    case other
}

/// What Kabba offers for the plan (options.plan_actions). Absent from older servers.
struct DamagePlanActionCatalog: Codable, Equatable {
    struct Kind: Codable, Equatable {
        let code: String
        let label: String
        let opens: String?
    }
    struct Status: Codable, Equatable {
        let code: String
        let label: String
    }
    struct Saved: Codable, Equatable {
        let id: Int
        let label: String
    }

    let kinds: [Kind]
    let statuses: [Status]
    let saved: [Saved]?
    let max: Int?

    func kind(_ code: String) -> Kind? { kinds.first { $0.code == code } }
    func statusLabel(_ code: String) -> String { statuses.first { $0.code == code }?.label ?? code }
}

/// The list on the Action plan screen. Pure: the screen draws it, Kabba checks it again.
struct DamagePlanActionList: Equatable {
    static let pending = "pending"
    static let inProgress = "in_progress"
    static let completed = "completed"
    static let labelMax = 120
    /// With labelMax, the 500 characters a plan's one line has always held.
    static let detailMax = 380

    private(set) var rows: [DamagePlanAction]
    /// Other wording to keep for the company, by row position.
    private(set) var keep: Set<Int> = []
    let max: Int

    init(plan: DamagePlan?, max: Int? = nil) {
        self.max = max ?? 12
        if let actions = plan?.actions, !actions.isEmpty {
            rows = actions
        } else if let line = plan?.nextAction?.trimmingCharacters(in: .whitespacesAndNewlines), !line.isEmpty {
            // An older Kabba, or a plan from before: its one line is the first action.
            let split = Self.split(line)
            rows = [DamagePlanAction(id: nil, kind: DamagePlanActionKind.other.rawValue, label: split.label, detail: split.detail, legacy: true)]
        } else {
            rows = []
        }
    }

    init(rows: [DamagePlanAction], max: Int = 12) {
        self.rows = rows
        self.max = max
    }

    /// An AI plan draft the person accepted: each step is an "Other" action, pending.
    static func fromDraft(_ steps: [String], max: Int = 12) -> DamagePlanActionList {
        let rows = steps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(max).map { step -> DamagePlanAction in
            let split = split(step)
            return DamagePlanAction(kind: DamagePlanActionKind.other.rawValue, label: split.label, detail: split.detail)
        }
        return DamagePlanActionList(rows: Array(rows), max: max)
    }

    var isFull: Bool { rows.count >= max }

    /// After what is planned already, as far as the plan has room.
    mutating func append(_ more: [DamagePlanAction]) {
        for action in more where !isFull { rows.append(action) }
    }

    mutating func add(_ kind: String, label: String) {
        guard !isFull else { return }
        rows.append(DamagePlanAction(kind: kind, label: kind == DamagePlanActionKind.other.rawValue ? "" : label))
    }

    mutating func remove(at index: Int) {
        guard rows.indices.contains(index) else { return }
        rows.remove(at: index)
        keep = Set(keep.compactMap { $0 == index ? nil : ($0 > index ? $0 - 1 : $0) })
    }

    mutating func move(from: Int, to: Int) {
        guard rows.indices.contains(from), rows.indices.contains(to), from != to else { return }
        let row = rows.remove(at: from)
        rows.insert(row, at: to)
        let kept = keep.contains(from)
        var moved = Set(keep.filter { $0 != from }.map { i -> Int in
            if from < to, i > from, i <= to { return i - 1 }
            if from > to, i >= to, i < from { return i + 1 }
            return i
        })
        if kept { moved.insert(to) }
        keep = moved
    }

    mutating func setKind(_ kind: String, label: String, at index: Int) {
        guard rows.indices.contains(index), rows[index].kind != kind else { return }
        rows[index].kind = kind
        rows[index].label = kind == DamagePlanActionKind.other.rawValue ? "" : label
        rows[index].legacy = nil
        keep.remove(index)
    }

    mutating func setStatus(_ status: String, label: String?, at index: Int) {
        guard rows.indices.contains(index) else { return }
        rows[index].status = status
        rows[index].statusLabel = label
    }

    mutating func setLabel(_ text: String, at index: Int) {
        guard rows.indices.contains(index), rows[index].isOther else { return }
        rows[index].label = String(text.prefix(Self.labelMax))
    }

    mutating func setDetail(_ text: String, at index: Int) {
        guard rows.indices.contains(index) else { return }
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        rows[index].detail = words.isEmpty ? nil : String(words.prefix(Self.detailMax))
    }

    mutating func setKeep(_ on: Bool, at index: Int) {
        guard rows.indices.contains(index), rows[index].isOther else { return }
        if on { keep.insert(index) } else { keep.remove(index) }
    }

    func keeps(_ index: Int) -> Bool { keep.contains(index) }

    /// The first thing that stops it being saved: (row, words), row nil = the whole list.
    var problem: (row: Int?, words: String)? {
        if rows.isEmpty { return (nil, "Add at least one next action.") }
        if rows.count > max { return (nil, "Keep the plan to \(max) actions or fewer.") }
        if let index = rows.firstIndex(where: { $0.isOther && $0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return (index, "Say what the \"Other\" action is.")
        }
        return nil
    }

    /// `actions` as Kabba takes it. The label is sent for "Other" only: Kabba names the rest.
    var body: JSONValue {
        .array(rows.enumerated().map { index, row in
            var item: [String: JSONValue] = ["kind": .string(row.kind), "status": .string(row.status)]
            if let id = row.id, row.legacy != true { item["id"] = .string(id) }
            if row.isOther { item["label"] = .string(row.label.trimmingCharacters(in: .whitespacesAndNewlines)) }
            if let detail = row.detail, !detail.isEmpty { item["detail"] = .string(detail) }
            if row.isOther, keep.contains(index) { item["save_to_list"] = .bool(true) }
            return .object(item)
        })
    }

    /// One line of up to 500 characters as a label and a detail, cut at a space where there is
    /// one, so no word is lost.
    static func split(_ text: String) -> (label: String, detail: String?) {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard line.count > labelMax else { return (line, nil) }
        let head = String(line.prefix(labelMax + 1))
        var cut = labelMax
        if let space = head.lastIndex(of: " ") {
            let at = head.distance(from: head.startIndex, to: space)
            if at >= 40 { cut = at }
        }
        let label = String(line.prefix(cut)).trimmingCharacters(in: .whitespaces)
        let rest = String(line.dropFirst(cut)).trimmingCharacters(in: .whitespacesAndNewlines)
        return (label, rest.isEmpty ? nil : String(rest.prefix(detailMax)))
    }

    /// "1. Move Locations — Waverly → Bon Aqua" for the plan card.
    static func line(_ action: DamagePlanAction, number: Int) -> String {
        "\(number). " + action.label + (action.detail.map { " — \($0)" } ?? "")
    }
}

// MARK: - Manage Location

/// Where the unit is and what may be recorded from there (GET units/{id}/location).
struct DamageLocationFeed: Codable, Equatable {
    struct Place: Codable, Equatable {
        let state: String
        let stateLabel: String?
        let label: String?
        let placeName: String?
        let lostStolen: Bool?
        let store: DamageNamed?
        let since: String?
    }
    struct Operation: Codable, Equatable {
        let code: String
        let label: String
        let explains: String?
    }
    /// Why nothing may be recorded right now: an active transfer, a rental, Lost / Stolen.
    struct Conflict: Codable, Equatable {
        let code: String
        let message: String
        let link: String?
    }
    struct Supplier: Codable, Equatable {
        let id: Int
        let uniqueId: String?
        let name: String
        let city: String?
    }
    struct Reason: Codable, Equatable {
        let code: String
        let label: String
    }

    let location: Place
    /// Sent back when saving: a different location by then is refused as stale.
    let version: String
    let operations: [Operation]
    let conflict: Conflict?
    let stores: [DamageNamed]
    let suppliers: [Supplier]
    let reasons: [Reason]

    var placeName: String { location.placeName ?? location.label ?? location.stateLabel ?? "Unknown" }
    func operation(_ code: String?) -> Operation? { operations.first { $0.code == code } }
}

struct DamageLocationRecorded: Codable, Equatable {
    let changed: Bool
    let result: String?
    let location: DamageLocationFeed?
}

/// What the person chose on Manage Location. Pure.
struct DamageLocationChoice: Equatable {
    static let moveToStore = "move_to_store"
    static let assignStore = "assign_store"
    static let moveOffSite = "move_off_site"
    static let returnOnSite = "return_on_site"
    static let noteMax = 500

    enum Field: Equatable { case operation, store, supplier, reason, note }

    var operation: String?
    var storeId: Int?
    var supplierId: Int?
    var reason: String?
    var note = ""

    init(feed: DamageLocationFeed? = nil) {
        // One thing to do: it is chosen already.
        if let only = feed?.operations, only.count == 1 { operation = only[0].code }
    }

    var needsStore: Bool { [Self.moveToStore, Self.assignStore, Self.returnOnSite].contains(operation ?? "") }
    var needsSupplier: Bool { operation == Self.moveOffSite }

    mutating func choose(_ operation: String) {
        guard operation != self.operation else { return }
        self.operation = operation
        if !needsStore { storeId = nil }
        if !needsSupplier { supplierId = nil }
    }

    func problems(_ feed: DamageLocationFeed) -> [(field: Field, words: String)] {
        var out: [(Field, String)] = []
        if feed.operation(operation) == nil { out.append((.operation, "Choose what happened.")) }
        if needsStore, storeId == nil || !feed.stores.contains(where: { $0.id == storeId }) { out.append((.store, "Choose the store where the unit is now.")) }
        if needsSupplier, supplierId == nil || !feed.suppliers.contains(where: { $0.id == supplierId }) { out.append((.supplier, "Choose the supplier the unit is at.")) }
        if reason == nil { out.append((.reason, "Choose the reason.")) }
        let words = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if reason == "other", words.isEmpty { out.append((.note, "Explain the reason in the note.")) }
        if words.count > Self.noteMax { out.append((.note, "Keep the note to \(Self.noteMax) characters.")) }
        return out
    }

    /// The place being recorded, in words.
    func destination(_ feed: DamageLocationFeed) -> String? {
        if needsStore { return feed.stores.first { $0.id == storeId }?.name }
        if needsSupplier { return feed.suppliers.first { $0.id == supplierId }?.name }
        return nil
    }

    /// Said before anything is saved: what will be recorded and what it means.
    func confirmation(_ feed: DamageLocationFeed, unit: String) -> String {
        let to = destination(feed) ?? "the new location"
        var words = "\(unit) will be recorded at \(to)."
        if needsStore, storeId == feed.location.store?.id, feed.location.state == "at_store" {
            words = "\(unit) is already recorded at \(to). Nothing will change."
        }
        if let explains = feed.operation(operation)?.explains { words += "\n\n" + explains }
        return words
    }

    func body(_ feed: DamageLocationFeed) -> [String: JSONValue] {
        var body: [String: JSONValue] = ["operation": .string(operation ?? ""), "version": .string(feed.version)]
        if needsStore, let storeId { body["store_id"] = .number(Double(storeId)) }
        if needsSupplier, let supplierId { body["supplier_id"] = .number(Double(supplierId)) }
        if let reason { body["reason"] = .string(reason) }
        let words = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty { body["note"] = .string(words) }
        return body
    }
}

// MARK: - Report Damage → service ticket

enum DamageRepairAssessment: String, CaseIterable {
    case none
    case assess
    case serviceTicket = "service_ticket"

    var label: String {
        switch self {
        case .none: return "No service ticket needed"
        case .assess: return "Needs further assessment"
        case .serviceTicket: return "Create Service Ticket"
        }
    }
}

/// Kabba's answer to a report that asked for a service ticket: the open ticket already linked,
/// or the existing ticket form, prefilled from the damage. Nothing is created until that form
/// is submitted.
struct DamageServiceTicketHandoff: Codable, Equatable {
    let state: String
    let ticket: DamageTicketRef?
    let url: String?

    var isLinked: Bool { state == "linked" }

    var webURL: URL? {
        guard let url = url.flatMap(URL.init(string:)), ["http", "https"].contains(url.scheme ?? "") else { return nil }
        return url
    }

    /// From the acknowledgment the Sync Engine kept for the report.
    static func from(_ data: JSONValue?) -> DamageServiceTicketHandoff? {
        guard let value = data?["service_ticket"], case .object = value,
              let decoded = try? DamageDecoding.decoder().decode(DamageServiceTicketHandoff.self, from: value.serialized()) else { return nil }
        return decoded
    }
}

/// Where a report that asked for a service ticket stands on this phone. The ticket form opens
/// only once Kabba has the damage; nothing is sent twice.
enum DamageTicketHandoffState: Equatable {
    /// Saved on this phone; sent when there is a connection.
    case waiting
    /// Being sent now.
    case sending
    /// The last try failed; it is tried again by itself.
    case retrying(String)
    /// Kabba refused it or a person must decide. Not sent again by itself.
    case needsAttention(String)
    /// Kabba has the damage: the linked ticket, or the ticket form to continue to.
    case ready(DamageServiceTicketHandoff)
    /// Kabba has the damage but answered without a hand-off (an older Kabba).
    case noHandoff
    /// The report is no longer on this phone.
    case unknown

    static func of(_ operation: SyncOperation?) -> DamageTicketHandoffState {
        guard let operation else { return .unknown }
        switch operation.state {
        case .pending:
            if operation.attempts.attemptCount > 0, let words = operation.attempts.lastErrorMessage, !words.isEmpty { return .retrying(words) }
            return .waiting
        case .syncing: return .sending
        case .needsAttention: return .needsAttention(operation.attempts.lastErrorMessage ?? "Kabba did not accept the report.")
        case .superseded: return .unknown
        case .synced: return DamageServiceTicketHandoff.from(operation.acknowledgment?.data).map(DamageTicketHandoffState.ready) ?? .noHandoff
        }
    }
}
