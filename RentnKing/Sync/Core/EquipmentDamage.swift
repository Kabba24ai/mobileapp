//
//  EquipmentDamage.swift
//  RentnKing — Sync Core (Foundation only)
//
//  Equipment damage (2026-12-18): the contract of api/admin/v1/damage-management
//  (Codable, the server's own shape), the request paths, what this phone knows
//  about the module (on, off, no access), the filters of the two Equipment modes
//  and the wording. Everything here is testable without UIKit; the screens live
//  in Modules/TABBAR/Equipment Model/Damages.
//
//  The phone never works out a rule of its own: `can` and `actions` say what this
//  person may do, and saving checks again on the server. Amounts and customer
//  names exist here only when the server sent them.
//

import Foundation

// MARK: - Contract: small pieces

struct DamageOption: Codable, Equatable {
    let value: String
    let label: String
}

struct DamageNamed: Codable, Equatable {
    let id: Int
    let name: String
}

struct DamageCan: Codable, Equatable {
    let view: Bool
    let report: Bool
    let manage: Bool
    let verify: Bool
    let billing: Bool

    static let none = DamageCan(view: false, report: false, manage: false, verify: false, billing: false)
}

struct DamagePagination: Codable, Equatable {
    let currentPage: Int
    let lastPage: Int
    let perPage: Int
    let total: Int

    var hasMore: Bool { currentPage < lastPage }
}

// MARK: - Contract: options

struct DamageProductOption: Codable, Equatable {
    let id: Int
    let name: String
    /// The product's unique id, which the Rental Ready list filters by. nil on a server that does not send it.
    let uniqueId: String?
    let categories: [Int]
}

struct DamageFilterOptions: Codable, Equatable {
    let categories: [DamageOption]
    let products: [DamageProductOption]
    let locations: [DamageOption]
    let statuses: [DamageOption]

    /// The products of one category; all of them without a category.
    func products(inCategory category: String?) -> [DamageProductOption] {
        guard let category, let id = Int(category) else { return category == nil ? products : [] }
        return products.filter { $0.categories.contains(id) }
    }
}

struct DamageUploadLimits: Codable, Equatable {
    let photoMaxBytes: Int64
    let videoMaxBytes: Int64
}

struct DamageOptions: Codable, Equatable {
    let filters: DamageFilterOptions
    let observedImpacts: [DamageOption]
    let upload: DamageUploadLimits?
    let mediaPurposes: [DamageOption]
    let partNumberConfidences: [DamageOption]
    let employees: [DamageNamed]
    let routes: [DamageOption]
    let returnStores: [DamageOption]
    let eligibilities: [DamageOption]
    let billingReviewOutcomes: [DamageOption]
    let can: DamageCan
    let contract: Int?
    let features: [String]?
    /// 1.0.35: what an action on the plan can be. Managers only; absent from older servers.
    let planActions: DamagePlanActionCatalog?

    func supports(_ feature: String) -> Bool { features?.contains(feature) ?? false }
    /// Every machine can be listed, damaged or not.
    var canListAllEquipment: Bool { supports("scope_all") }

    /// Purposes for a photo of the damage, and those for a part.
    var damagePurposes: [DamageOption] { mediaPurposes.filter { !$0.value.hasPrefix("part_") } }
    var partPurposes: [DamageOption] { mediaPurposes.filter { $0.value.hasPrefix("part_") } }
}

// MARK: - Contract: a machine

struct DamageUnitLocation: Codable, Equatable {
    /// store, off_site, customer, lost_stolen
    let type: String
    let label: String
    let storeId: Int?
}

struct DamageHeadline: Codable, Equatable {
    let findingId: Int
    let reference: String?
    let summary: String
    let section: String?
    let observedImpact: DamageOption?
}

struct DamageTicketRef: Codable, Equatable {
    let id: Int
    let number: String?
}

struct DamageSupplierRef: Codable, Equatable {
    let uniqueId: String
    let name: String
}

struct DamagePlan: Codable, Equatable {
    let id: Int
    /// nil: the plan for the whole machine.
    let findingId: Int?
    let version: Int
    let route: DamageOption
    let nextAction: String?
    let ownerId: Int?
    let ownerName: String?
    let dueOn: String?
    let isOverdue: Bool
    let serviceTicket: DamageTicketRef?
    let supplier: DamageSupplierRef?
    /// 1.0.35: the ordered plan. Absent from older servers; a plan from before reads as its next action.
    let actions: [DamagePlanAction]?
}

struct DamageBooking: Codable, Equatable {
    let date: String?
    let orderNumber: String?
    let softAssigned: Bool?
    let atRisk: Bool?
}

struct DamageAttention: Codable, Equatable {
    let code: String
    let label: String
}

struct DamageBillingItem: Codable, Equatable {
    let stage: String
    let label: String
    let findingId: Int?
    let ownerName: String?
    let dueOn: String?
    let chargeId: String?
    let customerName: String?
    /// Text, as the office sees it. The phone never adds money up.
    let amount: String?
}

struct DamageBilling: Codable, Equatable {
    let needed: Bool
    let paymentOutstanding: Bool
    /// Only for people who may see billing.
    let items: [DamageBillingItem]?
    /// This machine on the office's website, for people who may see billing.
    let webUrl: String?
}

/// One machine as the Damages list shows it.
struct DamageUnit: Codable, Equatable {
    let uniqueId: String
    let equipmentId: String
    let name: String
    let brand: String?
    let model: String?
    let status: DamageOption?
    let category: DamageNamed?
    let product: DamageNamed?
    let location: DamageUnitLocation
    /// nil: no damage recorded (the All equipment list).
    let bucket: DamageOption?
    let reconcileReason: String?
    let openFindings: Int
    let blockingFindings: Int?
    let rentalBlocked: Bool?
    let openSince: String?
    let headline: DamageHeadline?
    let plan: DamagePlan?
    let dealerStage: String?
    let nextBooking: DamageBooking?
    let attention: [DamageAttention]?
    let billing: DamageBilling?

    var isRented: Bool { status?.value == "rented" }
    var isWithCustomer: Bool { location.type == "customer" }
}

struct DamageBillingTile: Codable, Equatable {
    let count: Int?
    let needed: Int?
    let unpaid: Int?
    let paymentOutstanding: Int?
}

struct DamageTiles: Codable, Equatable {
    let billing: DamageBillingTile?
}

struct DamageCounts: Codable, Equatable {
    let tiles: DamageTiles?
}

struct DamageUnitPage: Codable, Equatable {
    let units: [DamageUnit]
    let pagination: DamagePagination
    let counts: DamageCounts?
    let asOf: String?
    let can: DamageCan

    var billingNeededCount: Int? { counts?.tiles?.billing?.needed }
    var paymentOutstandingCount: Int? { counts?.tiles?.billing?.paymentOutstanding }
}

// MARK: - Contract: the story

struct DamageDecision: Codable, Equatable {
    let at: String?
    let byName: String?
    let reason: String?
    let note: String?
}

struct DamageEvidence: Codable, Equatable {
    let complete: Bool
    let missing: String?
    let reason: String?
    let ownerId: Int?
    let ownerName: String?
    let dueOn: String?
}

struct DamageObservation: Codable, Equatable {
    let id: Int
    let note: String
    let occurredAt: String?
    let actorName: String?
    let capturedByName: String?
    let origin: DamageOption?
    let sourceRemoved: Bool?
    let hourReading: String?
    let locationNote: String?

    private enum CodingKeys: String, CodingKey {
        case id, note, occurredAt, actorName, capturedByName, origin, sourceRemoved, hourReading, locationNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        note = try c.decode(String.self, forKey: .note)
        occurredAt = try c.decodeIfPresent(String.self, forKey: .occurredAt)
        actorName = try c.decodeIfPresent(String.self, forKey: .actorName)
        capturedByName = try c.decodeIfPresent(String.self, forKey: .capturedByName)
        origin = try c.decodeIfPresent(DamageOption.self, forKey: .origin)
        sourceRemoved = try c.decodeIfPresent(Bool.self, forKey: .sourceRemoved)
        locationNote = try c.decodeIfPresent(String.self, forKey: .locationNote)
        // A decimal travels as text or as a number, depending on the server's cast.
        if let text = try? c.decodeIfPresent(String.self, forKey: .hourReading) {
            hourReading = text
        } else if let number = try? c.decodeIfPresent(Double.self, forKey: .hourReading) {
            hourReading = number == number.rounded() ? String(Int(number)) : String(number)
        } else {
            hourReading = nil
        }
    }
}

struct DamageMedia: Codable, Equatable {
    let id: String
    let mediaId: Int?
    /// damage, or return: the driver's own return photo.
    let source: String?
    let kind: String
    let mimeType: String?
    let purpose: DamageOption?
    let caption: String?
    let takenAt: String?
    let byName: String?
    let capturedByName: String?
    let url: String
    let thumbnailUrl: String?
    let requiresSignIn: Bool?
    let byteSize: Int64?
    /// Of the stored file. Nil from a Kabba that does not say it.
    var sha256: String? = nil
    let width: Int?
    let height: Int?
    let durationSeconds: Double?

    var isVideo: Bool { kind == "video" }
    var needsSignIn: Bool { requiresSignIn ?? true }
}

struct DamageLinkTicket: Codable, Equatable {
    let id: Int
    let number: String?
    let status: DamageOption?
    let isRunning: Bool?
    let assignedTo: [String]?
    let partsOutstanding: Int?
    let partsExpectedOn: String?
}

struct DamageLink: Codable, Equatable {
    let id: Int
    let kind: String
    let kindLabel: String
    let label: String?
    let ticket: DamageLinkTicket?
    let canUnlink: Bool?
}

struct DamageFinding: Codable, Equatable {
    let id: Int
    let reference: String
    let version: Int
    let isOpen: Bool
    let status: DamageOption
    let eligibility: DamageOption?
    let isBlocking: Bool?
    let observedImpact: DamageOption?
    let origin: DamageOption?
    let summary: String
    let section: String?
    let questionId: Int?
    let question: String?
    let detectedAt: String?
    let reportedByName: String?
    let assessment: DamageDecision?
    let resolution: DamageDecision?
    let evidence: DamageEvidence?
    let observations: [DamageObservation]
    let media: [DamageMedia]
    let links: [DamageLink]
    let actions: [String]

    func may(_ action: DamageAction) -> Bool { actions.contains(action.rawValue) }
    var photoCount: Int { media.filter { !$0.isVideo }.count }
    var videoCount: Int { media.filter(\.isVideo).count }
}

struct DamagePartLine: Codable, Equatable {
    let id: Int
    let ticketNumber: String?
    let orderStatus: String?
    let expectedOn: String?
}

struct DamagePartConfirmation: Codable, Equatable {
    let supplierName: String?
    let partNumber: String?
    let at: String?
}

struct DamagePart: Codable, Equatable {
    let id: Int
    let version: Int
    let findingId: Int?
    let workingName: String
    let partNumber: String?
    let partNumberConfidence: DamageOption?
    let quantity: Double?
    let locationOnMachine: String?
    let dimensions: String?
    let fitmentNotes: String?
    let confirmed: DamagePartConfirmation?
    let serviceTicketPart: DamagePartLine?
    let media: [DamageMedia]
    let actions: [String]

    var quantityText: String? {
        guard let quantity else { return nil }
        return quantity == quantity.rounded() ? String(Int(quantity)) : String(quantity)
    }
}

struct DamageOffSite: Codable, Equatable {
    let externalLocationId: Int
    let name: String?
    let departedAt: String?
}

struct DamageRelease: Codable, Equatable {
    let allowed: Bool
    let reason: String?
}

/// What a person may do to the record in front of them (the server's own words).
enum DamageAction: String {
    case report, addMedia = "add_media", documentPart = "document_part", plan, release
    case confirmDeparture = "confirm_departure", confirmReturn = "confirm_return"
    case addObservation = "add_observation", evidence, assess, resolve, invalidate, reopen, link
    case billingReview = "billing-review", billingReviewClose = "billing-review-close"
    /// 1.0.35: write the Next Step instructions; ask for an AI draft; record where the unit is.
    case nextStep = "next_step", analyze, manageLocation = "manage_location"
}

// MARK: - Contract: Next Step Needed and Analyze Damage (1.0.35)

/// The one step Kabba's rules suggest from the record. No AI.
struct DamageNextStepSuggestion: Codable, Equatable {
    let code: String
    let title: String
    let detail: String
}

/// The instructions a person saved. A new suggestion never replaces them.
struct DamageNextStepSaved: Codable, Equatable {
    let text: String
    /// `person`, or `analysis_draft` when the words came from an AI draft.
    let source: String?
    let byName: String?
    let at: String?

    var cameFromAnalysis: Bool { source == "analysis_draft" }
}

struct DamageNextStep: Codable, Equatable {
    let suggested: DamageNextStepSuggestion
    let saved: DamageNextStepSaved?
    /// Sent back when saving; 0 = nothing saved yet.
    let version: Int
    let canEdit: Bool?
}

/// What the AI wrote. A draft: nothing in it has been done or decided.
struct DamageAnalysisDraft: Codable, Equatable {
    let observed: [String]
    let possibleCauses: [String]
    let missingInformation: [String]
    let nextStep: String
    let actionPlan: [String]
    let partsToInvestigate: [String]
    let insufficientEvidence: Bool
}

/// One stored photo or video and what of it was sent: `photo`, `preview`, `video_still` or nil.
struct DamageAnalysisMediaUse: Codable, Equatable {
    let id: String
    let kind: String
    let used: String?
    let note: String?
}

/// Exactly what the draft is based on.
struct DamageAnalysisCoverage: Codable, Equatable {
    let text: [String]
    let brainBoxItems: Int
    let photosSent: Int
    let photosTotal: Int
    let videoFramesSent: Int
    let videosTotal: Int
    let media: [DamageAnalysisMediaUse]
    let notes: [String]
}

struct DamageAnalysis: Codable, Equatable {
    let id: String
    /// The record changed after the draft was made.
    let isStale: Bool
    let simulated: Bool?
    let requestedAt: String?
    let requestedByName: String?
    let draft: DamageAnalysisDraft
    let coverage: DamageAnalysisCoverage
    let disclaimer: String
}

struct DamageAnalysisBlock: Codable, Equatable {
    /// This installation has it on and this person may ask.
    let available: Bool
    /// What is sent, shown before anything is sent.
    let notice: String?
    let latest: DamageAnalysis?
}

struct DamageAnalysisResult: Codable, Equatable {
    let analysis: DamageAnalysis
}

struct DamageNextStepSaveResult: Codable, Equatable {
    struct Saved: Codable, Equatable {
        let version: Int
        let text: String?
    }
    let nextStep: Saved
}

struct DamageStoryDetails: Codable, Equatable {
    let findings: [DamageFinding]
    let plans: [DamagePlan]
    let parts: [DamagePart]
    let media: [DamageMedia]
    let offSite: DamageOffSite?
    let release: DamageRelease?
    let actions: [String]
    /// 1.0.35; absent from older servers.
    let nextStep: DamageNextStep?
    let analysis: DamageAnalysisBlock?
}

struct DamageChange: Codable, Equatable {
    let label: String
    let from: String?
    let to: String?

    init(label: String, from: String?, to: String?) { self.label = label; self.from = from; self.to = to }

    private enum CodingKeys: String, CodingKey { case label, from, to }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decode(String.self, forKey: .label)
        from = Self.text(try c.decodeIfPresent(JSONValue.self, forKey: .from))
        to = Self.text(try c.decodeIfPresent(JSONValue.self, forKey: .to))
    }

    private static func text(_ value: JSONValue?) -> String? {
        switch value {
        case .string(let s): return s
        case .number(let n): return n == n.rounded() ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "Yes" : "No"
        default: return nil
        }
    }
}

struct DamageEvent: Codable, Equatable {
    let id: Int
    let type: DamageOption
    let findingId: Int?
    let summary: String?
    let note: String?
    let changes: [DamageChange]
    let occurredAt: String?
    let actorName: String?
    let channel: String?
}

struct DamageTimeline: Codable, Equatable {
    let events: [DamageEvent]
    let pagination: DamagePagination
}

/// One machine's whole story. The row and the details share one JSON object.
struct DamageStory: Codable, Equatable {
    let unit: DamageUnit
    let details: DamageStoryDetails
    let timeline: DamageTimeline
    let asOf: String?
    let can: DamageCan

    private enum CodingKeys: String, CodingKey { case unit, timeline, asOf, can }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unit = try c.decode(DamageUnit.self, forKey: .unit)
        details = try c.decode(DamageStoryDetails.self, forKey: .unit)
        timeline = try c.decode(DamageTimeline.self, forKey: .timeline)
        asOf = try c.decodeIfPresent(String.self, forKey: .asOf)
        can = try c.decode(DamageCan.self, forKey: .can)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(unit, forKey: .unit)
        try c.encode(timeline, forKey: .timeline)
        try c.encodeIfPresent(asOf, forKey: .asOf)
        try c.encode(can, forKey: .can)
    }

    func may(_ action: DamageAction) -> Bool { details.actions.contains(action.rawValue) }
    /// The plan for the whole machine.
    var unitPlan: DamagePlan? { details.plans.first { $0.findingId == nil } ?? unit.plan }
    var openFindings: [DamageFinding] { details.findings.filter(\.isOpen) }
    /// Every photo and video of this machine, with what it belongs to.
    var allMedia: [(media: DamageMedia, context: String)] {
        details.media.map { ($0, "Machine") }
            + details.findings.flatMap { f in f.media.map { ($0, f.headline) } }
            + details.parts.flatMap { p in p.media.map { ($0, p.workingName) } }
    }
}

extension DamageFinding {
    /// The first line of the report: what the list shows.
    var headline: String { summary.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? summary }
}

// MARK: - Contract: the report form

struct DamageQuestion: Codable, Equatable {
    let id: Int
    let name: String
}

struct DamageSection: Codable, Equatable {
    let sectionId: Int?
    let section: String
    let questions: [DamageQuestion]
}

struct DamageEvidenceKinds: Codable, Equatable {
    let photo: Bool
    let video: Bool
}

struct DamageOpenFinding: Codable, Equatable {
    let id: Int
    let reference: String
    let summary: String
    let section: String?
    let detectedAt: String?
    let questionId: Int?
    let observedImpact: DamageOption?
    let eligibility: DamageOption?
    let evidence: DamageEvidenceKinds?
    let lastObservedAt: String?
}

struct DamageUnitIdentity: Codable, Equatable {
    let uniqueId: String
    let equipmentId: String
    let name: String
    let status: DamageOption?
}

struct DamageReportForm: Codable, Equatable {
    let unit: DamageUnitIdentity
    let sections: [DamageSection]
    let openFindings: [DamageOpenFinding]
    let withCustomer: Bool

    /// Open damage like the one being reported: the same checklist item first, then the same section.
    /// Reporting under "Other / unknown" (no question) shows all of it: nobody can tell.
    func similar(toQuestion questionId: Int?) -> [DamageOpenFinding] {
        guard let questionId else { return openFindings }
        let section = sections.first { $0.questions.contains { $0.id == questionId } }?.section
        let same = openFindings.filter { $0.questionId == questionId }
        let near = openFindings.filter { $0.questionId != questionId && $0.section != nil && $0.section == section }
        return same + near
    }
}

// MARK: - Contract: pickers and answers

struct DamageTicketChoice: Codable, Equatable {
    let id: Int
    let number: String?
    let status: DamageOption?
    let equipment: String?
    let issues: [String]
    let assignedTo: [String]
    let canChoose: Bool
    let reason: String?
}

struct DamageTicketList: Codable, Equatable { let tickets: [DamageTicketChoice] }

struct DamageCommandResult: Codable, Equatable {
    let unit: DamageUnit?
    let version: Int?
}

/// A driver's return row (Dispatch): the machine on this rental has known open damage.
struct DamageReturnAttention: Codable, Equatable {
    struct Item: Codable, Equatable {
        let findingId: Int?
        let reference: String?
        let summary: String
        /// "stop_use" here, or {value, label}: the server's choice.
        let observedImpact: JSONValue?
    }

    let openFindings: Int
    let stopUse: Bool
    let findings: [Item]

    /// From the legacy Dispatch row dictionary. nil when absent or empty.
    static func from(any: Any?) -> DamageReturnAttention? {
        guard let any, let value = JSONValue(any: any), case .object = value,
              let data = try? value.serialized(),
              let attention = try? DamageDecoding.decoder().decode(DamageReturnAttention.self, from: data),
              attention.openFindings > 0 else { return nil }
        return attention
    }

    var title: String { stopUse ? "Known damage: stop using" : "Known damage" }

    /// One short line per damage for the driver. No money, no customer.
    var lines: [String] { findings.map { $0.summary.split(separator: "\n").first.map(String.init) ?? $0.summary } }

    var spoken: String { ([title] + lines).joined(separator: ". ") }
}

/// What a Rental Ready save answers while open damage keeps the machine off rent.
struct DamageHold: Codable, Equatable {
    let held: Bool
    let status: String?
    let statusLabel: String?
    let openFindings: Int?
    let message: String?

    static func from(any: Any?) -> DamageHold? {
        guard let any, let value = JSONValue(any: any), case .object = value, let data = try? value.serialized(),
              let hold = try? DamageDecoding.decoder().decode(DamageHold.self, from: data), hold.held else { return nil }
        return hold
    }

    var text: String {
        if let message, !message.isEmpty { return message }
        return "Inspection saved. This machine stays on hold because of open damage."
    }
}

enum DamageDecoding {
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

// MARK: - Is the module on?

/// What the server last said about Damage Management for this company and person.
enum DamageAvailability: Equatable {
    /// Not asked yet.
    case unknown
    /// Off, or a server without the module: no pill, Rental Ready works alone.
    case off
    /// The module is on, and this person may not see it.
    case noAccess
    case on(DamageOptions)

    var options: DamageOptions? { if case .on(let options) = self { return options } else { return nil } }
    var showsPill: Bool { options?.can.view ?? false }

    /// nil: the answer says nothing about the module (no connection, a server fault). Keep what is remembered.
    static func from(statusCode: Int?, options: DamageOptions?) -> DamageAvailability? {
        switch statusCode {
        case 404: return .off
        case 403: return .noAccess
        case .some(200..<300): return options.map { $0.can.view ? .on($0) : .noAccess }
        default: return nil
        }
    }
}

/// The remembered answer, per company and person, so the pill is right without a connection.
struct DamageAvailabilityMemory {
    let read: (String) -> Data?
    let write: (String, Data?) -> Void

    /// nil without a company or a person: nothing is remembered for nobody.
    static func key(tenant: String?, userId: Int?) -> String? {
        guard let tenant, !tenant.isEmpty, let userId, userId > 0 else { return nil }
        return "equipmentDamage.availability.\(tenant).\(userId)"
    }

    func load(tenant: String?, userId: Int?) -> DamageAvailability {
        guard let key = Self.key(tenant: tenant, userId: userId), let data = read(key),
              let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return .unknown }
        switch stored.state {
        case "on": return stored.options.map(DamageAvailability.on) ?? .unknown
        case "off": return .off
        case "no_access": return .noAccess
        default: return .unknown
        }
    }

    func save(_ availability: DamageAvailability, tenant: String?, userId: Int?) {
        guard let key = Self.key(tenant: tenant, userId: userId) else { return }
        let stored: Stored
        switch availability {
        case .unknown: write(key, nil); return
        case .off: stored = Stored(state: "off", options: nil)
        case .noAccess: stored = Stored(state: "no_access", options: nil)
        case .on(let options): stored = Stored(state: "on", options: options)
        }
        write(key, try? JSONEncoder().encode(stored))
    }

    private struct Stored: Codable {
        let state: String
        let options: DamageOptions?
    }
}

// MARK: - Filters

enum EquipmentMode: Int, CaseIterable, Equatable {
    case rentalReady, damages

    var title: String { self == .rentalReady ? "Rental Ready" : "Damages" }
}

/// The filters of the Equipment list. Category, product and search belong to both
/// modes and carry across; everything else is remembered by its own mode.
struct EquipmentListFilters: Equatable {

    struct Choice: Equatable {
        let value: String
        let label: String
    }

    struct Product: Equatable {
        let id: Int
        let uniqueId: String?
        let name: String
    }

    // Both modes
    var search = ""
    var category: Choice?
    var product: Product?

    // Rental Ready
    var storeId = ""
    var storeName = ""
    var status = "All"

    // Damages
    var damageLocation: Choice?
    var damageStatus: Choice?
    /// Every machine, damaged or not. false: damaged machines only.
    var allEquipment = true
    var billingNeeded = false
    var paymentOutstanding = false

    /// A product outside the chosen category cannot stay chosen.
    mutating func choose(category: Choice?, products: [DamageProductOption]) {
        self.category = category
        guard let product, let category, let id = Int(category.value) else { return }
        if !products.contains(where: { $0.id == product.id && $0.categories.contains(id) }) { self.product = nil }
    }

    /// Customer Billing Needed and Payment outstanding are different questions: one at a time.
    mutating func toggleBillingNeeded() {
        billingNeeded.toggle()
        if billingNeeded { paymentOutstanding = false }
    }

    mutating func togglePaymentOutstanding() {
        paymentOutstanding.toggle()
        if paymentOutstanding { billingNeeded = false }
    }

    /// Reset: nothing chosen in this mode, every machine listed. The other mode keeps its own choices.
    mutating func reset(_ mode: EquipmentMode) {
        search = ""
        category = nil
        product = nil
        switch mode {
        case .rentalReady:
            storeId = ""; storeName = ""; status = "All"
        case .damages:
            damageLocation = nil; damageStatus = nil
            billingNeeded = false; paymentOutstanding = false; allEquipment = true
        }
    }

    /// The category this mode can ask for. "No category" exists in Damages only.
    func category(for mode: EquipmentMode) -> Choice? {
        guard let category, mode == .damages || Int(category.value) != nil else { return nil }
        return category
    }

    /// The product this mode can ask for. Rental Ready asks by the product's unique id.
    func product(for mode: EquipmentMode) -> Product? {
        guard let product, mode == .damages || !(product.uniqueId ?? "").isEmpty else { return nil }
        return product
    }

    /// The funnel shows that something in it is chosen. Customer Billing Needed has its own button.
    func isActive(_ mode: EquipmentMode) -> Bool {
        if category(for: mode) != nil || product(for: mode) != nil { return true }
        switch mode {
        case .rentalReady: return (!storeId.isEmpty && storeId != "0") || (status != "All" && !status.isEmpty)
        // 1.0.35: in Damages the ID / name search sits in the Filters panel, so it counts as a filter there.
        case .damages: return damageLocation != nil || damageStatus != nil || paymentOutstanding || !search.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    /// What is chosen, in words, for the line under the search field.
    func summary(_ mode: EquipmentMode) -> String? {
        var parts = [category(for: mode)?.label, product(for: mode)?.name].compactMap { $0 }
        switch mode {
        case .rentalReady:
            if !storeId.isEmpty, storeId != "0", !storeName.isEmpty { parts.append(storeName) }
            if status != "All", !status.isEmpty { parts.append(status) }
        case .damages:
            let words = search.trimmingCharacters(in: .whitespaces)
            if !words.isEmpty { parts.insert("“\(words)”", at: 0) }
            parts += [damageLocation?.label, damageStatus?.label].compactMap { $0 }
            if paymentOutstanding { parts.append("Payment outstanding") }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The Damages list's query. Filters combine; without `view` a billing filter covers every classification.
    /// An older server lists damaged machines only, and is never asked for more.
    func damageQuery(page: Int, perPage: Int = 25, canListAll: Bool) -> [(String, String)] {
        var query: [(String, String)] = []
        if allEquipment, canListAll { query.append(("scope", "all")) }
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty { query.append(("search", term)) }
        if let category { query.append(("category", category.value)) }
        if let product { query.append(("product", String(product.id))) }
        if let damageLocation { query.append(("location", damageLocation.value)) }
        if let damageStatus { query.append(("status", damageStatus.value)) }
        if billingNeeded { query.append(("billing", "needed")) } else if paymentOutstanding { query.append(("billing", "unpaid")) }
        query.append(("page", String(page)))
        query.append(("per_page", String(perPage)))
        return query
    }
}

// MARK: - Paths

enum DamagePaths {
    private static let root = "damage-management"
    static let options = root + "/options"

    static func units(_ query: [(String, String)]) -> String { root + "/units" + string(query) }
    static func unit(_ id: String) -> String { root + "/units/" + escape(id) }
    static func events(_ id: String, page: Int, perPage: Int = 50) -> String { unit(id) + "/events?page=\(page)&per_page=\(perPage)" }
    static func reportForm(_ id: String) -> String { unit(id) + "/report-form" }
    static func tickets(_ id: String, search: String) -> String {
        unit(id) + "/tickets" + string(search.isEmpty ? [] : [("search", search)])
    }
    static func finding(_ id: String, _ finding: Int, _ action: DamageAction) -> String { unit(id) + "/findings/\(finding)/\(action.rawValue)" }
    static func command(_ id: String, _ name: String) -> String { unit(id) + "/" + name }
    static func nextStep(_ id: String) -> String { command(id, "next-step") }
    static func analyze(_ id: String) -> String { command(id, "analyze") }
    static func location(_ id: String) -> String { command(id, "location") }

    private static func string(_ query: [(String, String)]) -> String {
        query.isEmpty ? "" : "?" + query.map { "\($0.0)=\(escape($0.1))" }.joined(separator: "&")
    }

    private static func escape(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? ""
    }
}

// MARK: - Wording and dates

enum DamageWords {
    static let offline = "No connection to Kabba."
    static let needsConnection = "This needs a connection. Nothing was changed."

    static func count(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n) \(n == 1 ? one : (many ?? one + "s"))" }

    static func mediaSummary(photos: Int, videos: Int) -> String { count(photos, "photo") + " · " + count(videos, "video") }

    /// What an AI draft was based on, in one line: "2 photos reviewed; 1 video: 1 still frame only."
    static func coverage(_ c: DamageAnalysisCoverage) -> String {
        var parts: [String] = []
        if c.photosTotal == 0 {
            parts.append("No photos")
        } else {
            parts.append(c.photosSent == c.photosTotal ? count(c.photosSent, "photo") + " reviewed" : "\(c.photosSent) of \(count(c.photosTotal, "photo")) reviewed")
        }
        if c.videosTotal > 0 {
            parts.append(c.videoFramesSent == 0 ? count(c.videosTotal, "video") + " not analyzed"
                                                : count(c.videosTotal, "video") + ": " + count(c.videoFramesSent, "still frame") + " only")
        }
        return parts.joined(separator: "; ") + "."
    }

    /// Everything the draft is based on, and every file that was not used and why. Shown in full, never shortened.
    static func coverageDetails(_ c: DamageAnalysisCoverage) -> [String] {
        var lines: [String] = []
        if !c.text.isEmpty { lines.append("From the record: " + c.text.joined(separator: ", ") + ".") }
        if c.brainBoxItems > 0 { lines.append("Brain Box: " + count(c.brainBoxItems, "approved note") + " for this product.") }
        for item in c.media {
            guard let note = item.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty else { continue }
            lines.append("\(item.kind == "video" ? "Video" : "Photo") \(item.id): \(note)")
        }
        return lines + c.notes.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// "Damages (2)": the open count on the pill of a machine.
    static func damagesTab(open: Int?) -> String {
        guard let open, open > 0 else { return EquipmentMode.damages.title }
        return "\(EquipmentMode.damages.title) (\(open))"
    }

    /// How far a record from this phone is. "Received" only after Kabba confirmed it, "Stored"
    /// for a photo or video only when its stored copy is the same file.
    static func state(_ status: DamageSyncItem.Status) -> String {
        switch status {
        case .waiting: return "Waiting to send"
        case .uploading(let part): return part > 0 ? "Sending \(Int((part * 100).rounded()))%" : "Sending"
        case .failed: return "Not sent yet"
        case .needsAttention: return "Needs you"
        case .received: return "Received"
        case .stored: return "Stored in Kabba"
        }
    }

    /// Why it is not there yet.
    static func why(_ status: DamageSyncItem.Status) -> String? {
        switch status {
        case .failed(let reason), .needsAttention(let reason): return reason
        case .waiting, .uploading, .received, .stored: return nil
        }
    }

    /// The warning directly above the buttons of one damage. nil when nothing is missing.
    static func missingMedia(_ finding: DamageFinding) -> String? {
        guard finding.isOpen, let evidence = finding.evidence, !evidence.complete else { return nil }
        var text: String
        switch evidence.missing?.lowercased() {
        case .some(let m) where m.contains("photo") && m.contains("video"): text = "Photo and video missing. Add them, or say why not."
        case .some(let m) where m.contains("video"): text = "Video missing. Add it, or say why not."
        case .some(let m) where m.contains("photo"): text = "Photo missing. Add it, or say why not."
        default: text = "Photo or video missing. Add it, or say why not."
        }
        if let reason = evidence.reason, !reason.isEmpty { text += "\nReason given: \(reason)" }
        if let owner = evidence.ownerName, !owner.isEmpty {
            text += "\n\(owner)" + (DamageDates.day(evidence.dueOn).map { " by \($0)" } ?? "")
        }
        return text
    }

    /// A refusal in the employee's terms. The server's own sentence first; it knows the record.
    static func failure(_ error: APIError) -> String {
        if error.isTransportFailure {
            return [.timeout, .connectionLost].contains(error.transport ?? .other)
                ? "The connection dropped before Kabba answered. Check the machine before trying again." : offline
        }
        switch error.code {
        case "DAMAGE_MANAGEMENT_OFF": return "Damages is switched off for your company."
        case "STALE_RECORD": return "Somebody changed this first. The newest version is shown now. Check it and try again."
        case "FINDING_CLOSED": return "This damage is already closed. Report it as new damage instead."
        // Analyze Damage: Kabba's own sentence says what to do.
        case "ANALYSIS_OFF", "ANALYSIS_RUNNING", "ANALYSIS_UNAVAILABLE", "NOTHING_TO_ANALYZE":
            if !error.message.isEmpty { return error.message }
        default: break
        }
        if error.statusCode == 403 { return error.message.isEmpty ? "Your account may not do this." : error.message }
        if let status = error.statusCode, status >= 500 || status == 429 { return "Kabba couldn't answer right now. Try again in a moment." }
        if error.statusCode == 422, let first = error.validationErrors.sorted(by: { $0.key < $1.key }).first?.value.first { return first }
        return error.message.isEmpty ? "Kabba could not save this. Try again." : error.message
    }
}

enum DamageDates {
    private static func formatter(_ format: String, _ timeZone: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = format
        return f
    }

    static func parse(_ iso: String?) -> Date? {
        guard let iso, !iso.isEmpty else { return nil }
        let f = ISO8601DateFormatter()
        if let date = f.date(from: iso) { return date }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: iso)
    }

    /// "Dec 15, 2:40 PM" on this phone's clock; the year only when it is another one.
    static func moment(_ iso: String?, now: Date = Date(), timeZone: TimeZone = .current) -> String? {
        guard let date = parse(iso) else { return nil }
        return moment(date, now: now, timeZone: timeZone)
    }

    static func moment(_ date: Date, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        let year = formatter("yyyy", timeZone)
        let format = year.string(from: date) == year.string(from: now) ? "MMM d, h:mm a" : "MMM d, yyyy, h:mm a"
        return formatter(format, timeZone).string(from: date)
    }

    /// "Dec 17" from "2026-12-17". A calendar day has no time zone.
    static func day(_ ymd: String?, now: Date = Date()) -> String? {
        guard let ymd, let utc = TimeZone(identifier: "UTC"), let date = formatter("yyyy-MM-dd", utc).date(from: String(ymd.prefix(10))) else { return nil }
        let year = formatter("yyyy", utc)
        return formatter(year.string(from: date) == year.string(from: now) ? "MMM d" : "MMM d, yyyy", utc).string(from: date)
    }

    static func ymd(_ date: Date, timeZone: TimeZone = .current) -> String { formatter("yyyy-MM-dd", timeZone).string(from: date) }

    static func date(ymd: String?, timeZone: TimeZone = .current) -> Date? {
        guard let ymd else { return nil }
        return formatter("yyyy-MM-dd", timeZone).date(from: String(ymd.prefix(10)))
    }
}


// MARK: - Equipment history on the page (1.0.35)

/// 1.0.35: Equipment history comes last on the page and shows the three latest events in full. Show more opens
/// the rest in place, Show less closes it again, and Show older (the server's next page) is offered once it is open.
struct DamageHistoryShown: Equatable {
    static let collapsed = 3
    let count: Int
    let showMore: Bool
    let showLess: Bool
    let showOlder: Bool

    init(events: Int, expanded: Bool, hasMore: Bool) {
        let foldable = events > Self.collapsed || hasMore
        let open = expanded || !foldable
        count = open ? events : min(events, Self.collapsed)
        showMore = !open
        showLess = open && foldable
        showOlder = open && hasMore
    }
}


// MARK: - Next Step Needed: what the panel shows (1.0.35)

/// Saved words first; then a current AI draft's step, marked as not accepted; then Kabba's rules.
struct DamageNextStepPanel: Equatable {
    enum Source: Equatable { case saved, analysis, rules }

    let source: Source
    let headline: String
    let detail: String?
    /// Who saved it and when, or that an AI suggestion is not accepted yet.
    let footer: String?
    /// The rules' step, when saved words are shown and it says something else.
    let suggestedNow: String?
    /// What the editor starts with.
    let editText: String
    let suggestionCode: String?

    init?(_ step: DamageNextStep?, analysis: DamageAnalysis?, now: Date = Date()) {
        guard let step else { return nil }
        if let saved = step.saved, !saved.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = saved.text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            source = .saved
            headline = lines[0]
            detail = lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespacesAndNewlines) : nil
            footer = ["Saved by \(saved.byName ?? "an employee")", DamageDates.moment(saved.at, now: now), saved.cameFromAnalysis ? "from an AI draft" : nil]
                .compactMap { $0 }.joined(separator: " · ")
            suggestedNow = saved.text.localizedCaseInsensitiveContains(step.suggested.title) ? nil : step.suggested.title
            editText = saved.text
            suggestionCode = step.suggested.code
        } else if let analysis, !analysis.isStale, !analysis.draft.nextStep.isEmpty {
            source = .analysis
            headline = analysis.draft.nextStep
            detail = nil
            footer = "AI suggestion · not yet accepted"
            suggestedNow = nil
            editText = analysis.draft.nextStep
            suggestionCode = step.suggested.code
        } else {
            source = .rules
            headline = step.suggested.title
            detail = step.suggested.detail
            footer = nil
            suggestedNow = nil
            editText = step.suggested.title + ". " + step.suggested.detail
            suggestionCode = step.suggested.code
        }
    }
}
