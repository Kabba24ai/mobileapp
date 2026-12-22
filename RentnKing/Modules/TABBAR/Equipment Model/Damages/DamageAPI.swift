//
//  DamageAPI.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  The online half of Damages: api/admin/v1/damage-management through the canonical
//  KabbaAPIClient (real HTTP status, X-Request-Id, the signed-in session, 401 and
//  426 handling).
//
//  Reads and the manager's decisions are online only. What a person captures at the
//  machine (reports, photos, videos, parts) never comes through here: it goes through
//  the Sync Engine (KabbaDamageSync), so it survives a yard without reception.
//

import Foundation

/// Whether this company and person have Damages, remembered on the phone.
enum DamageFeature {

    /// Posted when the answer changed.
    static let didChange = Notification.Name("EquipmentDamageAvailabilityDidChange")

    /// Seams for tests.
    static var memory = DamageAvailabilityMemory(
        read: { SDKUserDefault.getData(for: $0) },
        write: { SDKUserDefault.save($1 ?? Data(), for: $0) })
    static var identity: () -> (tenant: String?, userId: Int?) = { (KabbaTenantScope.currentKey, Int(UserDefaults.standard.user?.id ?? "")) }

    static var current: DamageAvailability {
        let who = identity()
        return memory.load(tenant: who.tenant, userId: who.userId)
    }

    /// Asks Kabba. No answer (no connection, a server fault) keeps what is remembered.
    static func refresh(api: DamageAPI = .shared, completion: @escaping (DamageAvailability) -> Void = { _ in }) {
        let asked = identity()
        api.options { result in
            // Somebody else signed in meanwhile: the answer is about the previous person.
            guard asked == identity() else { return }
            let answer: DamageAvailability?
            switch result {
            case .success(let options): answer = .from(statusCode: 200, options: options)
            case .failure(let error): answer = .from(statusCode: error.statusCode, options: nil)
            }
            let before = current
            // What was refused while the module was off can go now.
            if case .on = answer { KabbaDamageSync.moduleIsOn() }
            if let answer, answer != before {
                memory.save(answer, tenant: asked.tenant, userId: asked.userId)
                NotificationCenter.default.post(name: didChange, object: nil)
            }
            completion(answer ?? before)
        }
    }
}

final class DamageAPI {

    static let shared = DamageAPI()

    typealias Reply<T> = (Result<T, APIError>) -> Void

    /// Seam for tests.
    var clientProvider: () -> KabbaAPIClient? = { KabbaSync.client }

    // MARK: Reads

    func options(_ completion: @escaping Reply<DamageOptions>) { get(DamagePaths.options, completion) }

    func units(_ query: [(String, String)], _ completion: @escaping Reply<DamageUnitPage>) { get(DamagePaths.units(query), completion) }

    /// The last answer is kept for a yard without reception.
    func story(_ unit: String, _ completion: @escaping Reply<DamageStory>) { get(DamagePaths.unit(unit), keepAs: "story-\(unit).json", completion) }
    func keptStory(_ unit: String) -> DamageStory? { kept("story-\(unit).json") }

    func events(_ unit: String, page: Int, _ completion: @escaping Reply<DamageTimeline>) { get(DamagePaths.events(unit, page: page), completion) }

    func reportForm(_ unit: String, _ completion: @escaping Reply<DamageReportForm>) { get(DamagePaths.reportForm(unit), keepAs: "form-\(unit).json", completion) }
    func keptReportForm(_ unit: String) -> DamageReportForm? { kept("form-\(unit).json") }

    func tickets(_ unit: String, search: String, _ completion: @escaping Reply<DamageTicketList>) { get(DamagePaths.tickets(unit, search: search), completion) }

    // MARK: Decisions

    /// One operation id per decision: a connection that drops is retried once, and Kabba
    /// answers the second request with what the first one did.
    func post(_ path: String, _ body: [String: JSONValue], operationId: String, _ completion: @escaping Reply<DamageCommandResult>) {
        send(path, .object(body), operationId: operationId, retriesLeft: 1, completion)
    }

    // MARK: Next Step Needed and Analyze Damage (1.0.35)

    /// The person's own instructions. `version` is the one the story showed.
    func saveNextStep(_ unit: String, text: String, version: Int, fromAnalysis: Bool, suggestionCode: String?, operationId: String,
                      _ completion: @escaping Reply<DamageNextStepSaveResult>) {
        var body: [String: JSONValue] = ["text": .string(text), "version": .number(Double(version)),
                                         "source": .string(fromAnalysis ? "analysis_draft" : "person")]
        if let suggestionCode { body["suggestion_code"] = .string(suggestionCode) }
        send(DamagePaths.nextStep(unit), .object(body), operationId: operationId, retriesLeft: 1, completion)
    }

    /// Slow by nature: allowed 90 seconds, and never sent twice on its own. Another tap while it
    /// runs is refused by Kabba (409 ANALYSIS_RUNNING) and the same record gets the same draft.
    func analyze(_ unit: String, operationId: String, _ completion: @escaping Reply<DamageAnalysisResult>) {
        send(DamagePaths.analyze(unit), .object(["confirmed": .bool(true)]), operationId: operationId, retriesLeft: 0, timeout: Self.analysisTimeout, completion)
    }

    static let analysisTimeout: TimeInterval = 90

    // MARK: Manage Location (1.0.35)

    /// Where the unit is, what may be recorded from there, and why not when it may not.
    func location(_ unit: String, _ completion: @escaping Reply<DamageLocationFeed>) { get(DamagePaths.location(unit), completion) }

    /// Online only, never queued: where a unit is has to be true when it is saved. `version` in
    /// the body is the location the person saw; a different one by then is refused as stale.
    func recordLocation(_ unit: String, _ body: [String: JSONValue], operationId: String, _ completion: @escaping Reply<DamageLocationRecorded>) {
        send(DamagePaths.location(unit), .object(body), operationId: operationId, retriesLeft: 1, completion)
    }

    // MARK: Plumbing

    private func get<T: Decodable>(_ path: String, keepAs name: String? = nil, _ completion: @escaping Reply<T>) {
        guard let client = clientProvider() else { return finish(completion, .failure(Self.noConnection)) }
        client.send(method: "GET", path: path) { [weak self] result in
            let answer: Result<T, APIError> = Self.decode(result)
            if let name, case .success = answer, case .success(let response) = result, let body = response.body {
                DispatchQueue.main.async { DamageCache.write(body, name) }
            }
            self?.finish(completion, answer)
        }
    }

    private func kept<T: Decodable>(_ name: String) -> T? {
        DamageCache.read(name).flatMap { try? DamageDecoding.decode(T.self, envelope: $0) }
    }

    private func send<T: Decodable>(_ path: String, _ body: JSONValue, operationId: String, retriesLeft: Int, timeout: TimeInterval? = nil, _ completion: @escaping Reply<T>) {
        guard let client = clientProvider() else { return finish(completion, .failure(Self.noConnection)) }
        client.send(method: "POST", path: path, jsonBody: body, operationId: operationId, timeout: timeout) { [weak self] result in
            if case .failure(let error) = result, retriesLeft > 0, error.isTransportFailure, [.timeout, .connectionLost].contains(error.transport ?? .other) {
                self?.send(path, body, operationId: operationId, retriesLeft: retriesLeft - 1, timeout: timeout, completion)
                return
            }
            self?.finish(completion, Self.decode(result))
        }
    }

    private static func decode<T: Decodable>(_ result: Result<SyncHTTPResponse, APIError>) -> Result<T, APIError> {
        switch result {
        case .failure(let error):
            return .failure(error)
        case .success(let response):
            guard response.isSuccessStatus else {
                return .failure(APIErrorClassifier.classify(statusCode: response.statusCode, body: response.body, headers: response.headers))
            }
            do {
                return .success(try DamageDecoding.decode(T.self, envelope: response.body ?? Data()))
            } catch {
                return .failure(APIError(kind: .decoding, statusCode: nil, message: "Kabba answered in an unexpected format. Update the app, then try again.",
                                         underlyingDescription: String(describing: error)))
            }
        }
    }

    private static let noConnection = APIError(kind: .transport, message: DamageWords.offline, transport: .offline)

    private func finish<T>(_ completion: @escaping Reply<T>, _ result: Result<T, APIError>) {
        if Thread.isMainThread { completion(result) } else { DispatchQueue.main.async { completion(result) } }
    }
}

/// The pages of the Damages list. An answer to an older question is dropped.
final class DamageListFeed {

    private(set) var units: [DamageUnit] = []
    private(set) var counts: DamageCounts?
    private(set) var isLoading = false
    /// What went wrong with the last request, in plain words.
    private(set) var problem: String?
    private(set) var hasLoaded = false
    private var pagination: DamagePagination?
    private var question = 0
    private let api: DamageAPI

    var onChange: (() -> Void)?

    init(api: DamageAPI = .shared) { self.api = api }

    var hasMore: Bool { pagination?.hasMore ?? false }

    /// `keeping`: the list stays on screen while the same question is asked again.
    func load(_ filters: EquipmentListFilters, canListAll: Bool, keeping: Bool = false) {
        if !keeping { units = []; hasLoaded = false }
        pagination = nil
        ask(filters, page: 1, canListAll: canListAll)
    }

    func loadMore(_ filters: EquipmentListFilters, canListAll: Bool) {
        guard !isLoading, let pagination, pagination.hasMore else { return }
        ask(filters, page: pagination.currentPage + 1, canListAll: canListAll)
    }

    private func ask(_ filters: EquipmentListFilters, page: Int, canListAll: Bool) {
        question += 1
        let mine = question
        isLoading = true
        problem = nil
        onChange?()
        api.units(filters.damageQuery(page: page, canListAll: canListAll)) { [weak self] result in
            guard let self, mine == self.question else { return }
            self.isLoading = false
            self.hasLoaded = true
            switch result {
            case .success(let answer):
                self.units = page == 1 ? answer.units : self.units + answer.units.filter { new in !self.units.contains { $0.uniqueId == new.uniqueId } }
                self.pagination = answer.pagination
                self.counts = answer.counts ?? self.counts
            case .failure(let error):
                self.problem = DamageWords.failure(error)
            }
            self.onChange?()
        }
    }
}
