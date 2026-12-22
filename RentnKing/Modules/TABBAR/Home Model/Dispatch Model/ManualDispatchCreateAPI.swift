//
//  ManualDispatchCreateAPI.swift
//  RentnKing — Dispatch (1.0.35)
//
//  Creating a Manual Dispatch from the phone, through the canonical KabbaAPIClient:
//  api/admin/v1/dispatch/manual/…. Kabba's own Manual Dispatch service saves it; the phone
//  only fills in the form. Online only: nothing here is queued.
//

import Foundation

/// May this person create a Manual Dispatch here? Remembered per company and person, so the
/// button does not come and go with the connection. A server without the phone's Manual
/// Dispatch answers 404: no button, and nothing else is created instead.
enum ManualDispatchFeature {

    enum Answer: String {
        /// This person may create one.
        case yes
        /// Kabba has it; this person may not (a contract driver, an AI agent).
        case no
        /// An older Kabba without it, or never asked yet.
        case unsupported
    }

    static let didChange = Notification.Name("ManualDispatchAvailabilityDidChange")

    /// Seams for tests.
    static var store: UserDefaults = .standard
    static var identity: () -> (tenant: String?, userId: Int?) = { (KabbaTenantScope.currentKey, Int(UserDefaults.standard.user?.id ?? "")) }

    private static func key(_ who: (tenant: String?, userId: Int?)) -> String? {
        guard let tenant = who.tenant, let user = who.userId else { return nil }
        return "kabba.manualDispatch.canCreate.\(tenant).\(user)"
    }

    static var answer: Answer {
        guard let key = key(identity()), let text = store.string(forKey: key) else { return .unsupported }
        return Answer(rawValue: text) ?? .unsupported
    }

    static var canCreate: Bool { answer == .yes }
    /// Kabba has Manual Dispatch on the phone: the Dispatch button of a damage page is shown,
    /// and enabled only for a person who may use it.
    static var isOffered: Bool { answer != .unsupported }

    /// Asks Kabba. No answer (no connection, a server fault) keeps what is remembered.
    static func refresh(api: ManualDispatchCreateAPI = .shared, completion: @escaping (Bool) -> Void = { _ in }) {
        let asked = identity()
        api.form { result in
            guard asked == identity(), let key = key(asked) else { return }
            let now: Answer?
            switch result {
            case .success(let form): now = form.can.create ? .yes : .no
            case .failure(let error):
                // An older Kabba answers 404; a refusal is 403. Anything else says nothing new.
                switch error.statusCode {
                case 404: now = .unsupported
                case 403: now = .no
                default: now = nil
                }
            }
            let before = answer
            if let now, now != before {
                store.set(now.rawValue, forKey: key)
                NotificationCenter.default.post(name: didChange, object: nil)
            }
            completion((now ?? before) == .yes)
        }
    }
}

final class ManualDispatchCreateAPI {

    static let shared = ManualDispatchCreateAPI()

    typealias Reply<T> = (Result<T, ManualDispatchFailure>) -> Void

    var clientProvider: () -> KabbaAPIClient? = { KabbaSync.client }

    func form(_ completion: @escaping (Result<ManualDispatchForm, APIError>) -> Void) {
        get(ManualDispatchPaths.form) { completion($0.mapError(\.error)) }
    }

    func equipment(search: String, categoryId: Int?, _ completion: @escaping Reply<ManualDispatchEquipmentList>) {
        get(ManualDispatchPaths.equipment(search: search, categoryId: categoryId), completion)
    }

    func transferPreview(equipmentId: Int, _ completion: @escaping Reply<ManualDispatchTransferPreview>) {
        get(ManualDispatchPaths.transferPreview(equipmentId: equipmentId), completion)
    }

    func customers(search: String, _ completion: @escaping Reply<ManualDispatchCustomerList>) {
        get(ManualDispatchPaths.customers(search: search), completion)
    }

    func customerAddresses(_ id: Int, _ completion: @escaping Reply<ManualDispatchCustomerAddresses>) {
        get(ManualDispatchPaths.customerAddresses(id), completion)
    }

    /// Never sent twice on its own: the same operation id is sent again only when the person
    /// presses Save again with the same form, so Kabba answers with the same task.
    func create(_ body: [String: JSONValue], operationId: String, _ completion: @escaping Reply<ManualDispatchCreated>) {
        guard let client = clientProvider() else { return finish(completion, .failure(.offline)) }
        client.send(method: "POST", path: ManualDispatchPaths.create, jsonBody: .object(body), operationId: operationId) { [weak self] result in
            self?.finish(completion, Self.decode(result))
        }
    }

    // MARK: Plumbing

    private func get<T: Decodable>(_ path: String, _ completion: @escaping Reply<T>) {
        guard let client = clientProvider() else { return finish(completion, .failure(.offline)) }
        client.send(method: "GET", path: path) { [weak self] result in
            self?.finish(completion, Self.decode(result))
        }
    }

    private static func decode<T: Decodable>(_ result: Result<SyncHTTPResponse, APIError>) -> Result<T, ManualDispatchFailure> {
        switch result {
        case .failure(let error):
            return .failure(ManualDispatchFailure(error: error))
        case .success(let response):
            guard response.isSuccessStatus else {
                let error = APIErrorClassifier.classify(statusCode: response.statusCode, body: response.body, headers: response.headers)
                return .failure(ManualDispatchFailure(error: error, existingTransfer: ManualDispatchRefusal.existingTransfer(in: response.body)))
            }
            do {
                return .success(try DamageDecoding.decode(T.self, envelope: response.body ?? Data()))
            } catch {
                return .failure(ManualDispatchFailure(error: APIError(kind: .decoding, statusCode: nil, message: "Kabba answered in an unexpected format. Update the app, then try again.",
                                                                      underlyingDescription: String(describing: error))))
            }
        }
    }

    private func finish<T>(_ completion: @escaping Reply<T>, _ result: Result<T, ManualDispatchFailure>) {
        if Thread.isMainThread { completion(result) } else { DispatchQueue.main.async { completion(result) } }
    }
}

/// Kabba's refusal, and the other transfer it named when it was TRANSFER_ACTIVE.
struct ManualDispatchFailure: Error {
    let error: APIError
    var existingTransfer: ManualDispatchTransferFacts? = nil

    static let offline = ManualDispatchFailure(error: APIError(kind: .transport, message: ManualDispatchWords.offline, transport: .offline))

    var code: String? { error.code }

    /// In plain words: Kabba's own sentence for its business refusals.
    var words: String {
        if error.isTransportFailure { return ManualDispatchWords.offline }
        switch error.code {
        case "TRANSFER_ACTIVE", "TRANSFER_ROUTE_CHANGED", "MANUAL_DISPATCH_REFUSED":
            if !error.message.isEmpty { return error.message }
        case "VALIDATION_FAILED":
            let first = error.validationErrors.sorted { $0.key < $1.key }.compactMap { $0.value.first }.first
            return first ?? "Check the form and try again."
        default: break
        }
        if error.statusCode == 403 { return "Your account may not create a Manual Dispatch." }
        if error.statusCode == 404 { return "This Kabba does not offer Manual Dispatch on the phone yet." }
        return error.message.isEmpty ? "Kabba did not save it. Try again." : error.message
    }
}

enum ManualDispatchWords {
    static let offline = "No connection. A Manual Dispatch is created online only. Nothing was saved."
}
