//
//  ManualDispatchCreate.swift
//  RentnKing — Sync Core (Foundation only)
//
//  Creating a Manual Dispatch from the phone (1.0.35). The phone fills in the same
//  form as Kabba on the web and sends the same fields to the same service, through
//  api/admin/v1/dispatch/manual/…. Kabba decides; every rule the phone checks here is
//  checked again on the server, and a refusal is shown as Kabba wrote it.
//
//  Online only, on purpose: an Inventory Transfer is never queued on the phone.
//

import Foundation

// MARK: - Contract

struct ManualDispatchOption: Codable, Equatable {
    let value: String
    let label: String
}

/// GET dispatch/manual/form. A person who may not create one gets `can` and nothing else.
struct ManualDispatchForm: Decodable, Equatable {

    struct Can: Codable, Equatable {
        let create: Bool
        let transfer: Bool?
    }

    struct TaskType: Codable, Equatable {
        let id: Int
        let name: String
        let isSystem: Bool?
        let isInventoryTransfer: Bool?
        let isOther: Bool?
    }

    struct Named: Codable, Equatable {
        let id: Int
        let name: String
    }

    struct Category: Codable, Equatable {
        let id: Int
        let title: String
        let depth: Int?
    }

    struct Store: Codable, Equatable {
        let id: Int
        let name: String
        let address: String?
        let isPrimary: Bool?
    }

    struct Supplier: Decodable, Equatable {
        let id: Int
        let name: String
        let locationName: String?
        let address: String?
        let city: String?
        let stateId: Int?
        let zipCode: String?
        let contactName: String?
        let contactPhone: String?

        private enum CodingKeys: String, CodingKey { case id, name, locationName, address, city, stateId, zipCode, contactName, contactPhone }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(Int.self, forKey: .id)
            name = try c.decode(String.self, forKey: .name)
            locationName = c.lenientString(.locationName)
            address = c.lenientString(.address)
            city = c.lenientString(.city)
            stateId = c.lenientInt(.stateId)
            zipCode = c.lenientString(.zipCode)
            contactName = c.lenientString(.contactName)
            contactPhone = c.lenientString(.contactPhone)
        }
    }

    struct Limits: Codable, Equatable {
        let items: Int?
    }

    let can: Can
    let taskContexts: [ManualDispatchOption]?
    let types: [TaskType]?
    let descriptions: [Named]?
    let transferDescription: String?
    let categories: [Category]?
    let stores: [Store]?
    let defaultStoreId: Int?
    let drivers: [Named]?
    let suppliers: [Supplier]?
    let states: [Named]?
    let locationSources: [ManualDispatchOption]?
    let defaultLocationSource: String?
    let returnModes: [ManualDispatchOption]?
    let limits: Limits?

    var itemLimit: Int { limits?.items ?? 40 }
    /// The library types a person picks from. The system Inventory Transfer type is not one of
    /// them: Task Relates To → Inventory Transfer already says what the task is.
    var pickableTypes: [TaskType] { (types ?? []).filter { !($0.isInventoryTransfer ?? false) } }
}

/// A machine as the form shows it: ID, name and where it is.
struct ManualDispatchUnit: Codable, Equatable {

    struct Category: Codable, Equatable {
        let id: Int?
        let name: String?
    }

    struct Status: Codable, Equatable {
        let value: String?
        let label: String?
    }

    struct Location: Codable, Equatable {
        let label: String?
        let storeId: Int?
    }

    let id: Int
    let equipmentId: String?
    let name: String?
    let label: String
    let category: Category?
    let status: Status?
    let location: Location?
}

/// GET dispatch/manual/equipment
struct ManualDispatchEquipmentList: Codable, Equatable {
    let equipment: [ManualDispatchUnit]
    let limit: Int?
}

/// Another active transfer that holds a unit: number, route, date and driver, and where to open it.
struct ManualDispatchTransferFacts: Codable, Equatable {
    let uniqueId: String
    let status: String?
    let originStoreName: String?
    let destinationStoreName: String?
    let dispatchDate: String?
    let dateLabel: String?
    let driverName: String?
    let url: String?

    /// "MDT-… · HQ → Waverly · Dec 22, 2026 · Driver: Mike" — the facts Kabba sent, nothing more.
    var line: String {
        let route = [originStoreName, destinationStoreName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " → ")
        return [uniqueId, route.isEmpty ? nil : route, dateLabel ?? dispatchDate, "Driver: " + ((driverName ?? "").isEmpty ? "not assigned" : driverName!)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// Only a web address Kabba gave, and only http(s).
    var link: URL? {
        guard let url, let address = URL(string: url), ["http", "https"].contains(address.scheme?.lowercased() ?? "") else { return nil }
        return address
    }
}

/// GET dispatch/manual/transfer-preview: where the unit is now and where it may go.
struct ManualDispatchTransferPreview: Decodable, Equatable {

    struct Place: Codable, Equatable {
        let id: Int
        let name: String
        let address: String?
    }

    let unit: ManualDispatchUnit?
    let movable: Bool
    let reason: String?
    let origin: Place?
    let destinations: [Place]
    let originEquipmentIds: [Int]
    let activeTransfer: ManualDispatchTransferFacts?
    /// Units held by another active transfer, by equipment id. Kabba sends `[]` when there are none.
    let heldEquipment: [String: ManualDispatchTransferFacts]

    private enum CodingKeys: String, CodingKey { case unit, movable, reason, origin, destinations, originEquipmentIds, activeTransfer, heldEquipment }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unit = try c.decodeIfPresent(ManualDispatchUnit.self, forKey: .unit)
        movable = try c.decode(Bool.self, forKey: .movable)
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
        origin = try c.decodeIfPresent(Place.self, forKey: .origin)
        destinations = try c.decodeIfPresent([Place].self, forKey: .destinations) ?? []
        originEquipmentIds = try c.decodeIfPresent([Int].self, forKey: .originEquipmentIds) ?? []
        activeTransfer = try c.decodeIfPresent(ManualDispatchTransferFacts.self, forKey: .activeTransfer)
        heldEquipment = (try? c.decodeIfPresent([String: ManualDispatchTransferFacts].self, forKey: .heldEquipment)) ?? [:]
    }

    init(unit: ManualDispatchUnit?, movable: Bool, reason: String?, origin: Place?, destinations: [Place],
         originEquipmentIds: [Int] = [], activeTransfer: ManualDispatchTransferFacts? = nil, heldEquipment: [String: ManualDispatchTransferFacts] = [:]) {
        self.unit = unit
        self.movable = movable
        self.reason = reason
        self.origin = origin
        self.destinations = destinations
        self.originEquipmentIds = originEquipmentIds
        self.activeTransfer = activeTransfer
        self.heldEquipment = heldEquipment
    }
}

/// POST dispatch/manual/create → 201
struct ManualDispatchCreated: Decodable, Equatable {

    struct Task: Decodable, Equatable {
        struct Store: Codable, Equatable {
            let id: Int
            let name: String?
        }

        let uniqueId: String
        let type: String?
        let description: String?
        let status: String?
        let dispatchSubtype: String?
        let originStore: Store?
        let destinationStore: Store?
        let driver: String?

        private enum CodingKeys: String, CodingKey { case uniqueId, type, description, status, dispatchSubtype, originStore, destinationStore, driver }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            uniqueId = try c.decode(String.self, forKey: .uniqueId)
            type = c.lenientString(.type)
            description = c.lenientString(.description)
            status = c.lenientString(.status)
            dispatchSubtype = c.lenientString(.dispatchSubtype)
            originStore = try? c.decodeIfPresent(Store.self, forKey: .originStore)
            destinationStore = try? c.decodeIfPresent(Store.self, forKey: .destinationStore)
            // The driver is a name, or an object with one, depending on the payload version.
            if let name = c.lenientString(.driver) {
                driver = name
            } else if let named = try? c.decodeIfPresent(ManualDispatchForm.Named.self, forKey: .driver) {
                driver = named.name
            } else {
                driver = nil
            }
        }

        var isTransfer: Bool { dispatchSubtype == "inventory_transfer" }
    }

    let task: Task

    /// What the phone says once Kabba saved it.
    var confirmation: String {
        (task.isTransfer ? "Inventory Transfer " : "Manual Dispatch ") + task.uniqueId + " created."
    }
}

/// Location Source = Customer: a customer found by name or phone, and their saved job sites.
struct ManualDispatchCustomerList: Codable, Equatable {
    struct Customer: Codable, Equatable {
        let id: Int
        let label: String
    }
    let customers: [Customer]
}

struct ManualDispatchCustomerAddresses: Decodable, Equatable {

    struct Customer: Decodable, Equatable {
        let id: Int
        let name: String?
        let contactName: String?
        let phone: String?

        private enum CodingKeys: String, CodingKey { case id, name, contactName, phone }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(Int.self, forKey: .id)
            name = c.lenientString(.name)
            contactName = c.lenientString(.contactName)
            phone = c.lenientString(.phone)
        }
    }

    struct Address: Decodable, Equatable {
        let id: Int
        let label: String
        let address: String?
        let city: String?
        let stateId: Int?
        let zipCode: String?
        let contactName: String?
        let phone: String?

        private enum CodingKeys: String, CodingKey { case id, label, address, city, stateId, zipCode, contactName, phone }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(Int.self, forKey: .id)
            label = c.lenientString(.label) ?? "Address \(id)"
            address = c.lenientString(.address)
            city = c.lenientString(.city)
            stateId = c.lenientInt(.stateId)
            zipCode = c.lenientString(.zipCode)
            contactName = c.lenientString(.contactName)
            phone = c.lenientString(.phone)
        }
    }

    let customer: Customer
    let defaultAddressId: Int?
    let addresses: [Address]
}

enum ManualDispatchPaths {
    static let form = "dispatch/manual/form"
    static let create = "dispatch/manual/create"

    static func equipment(search: String, categoryId: Int?) -> String {
        var query = [("search", search)]
        if let categoryId { query.append(("category_id", String(categoryId))) }
        return "dispatch/manual/equipment" + string(query)
    }

    static func transferPreview(equipmentId: Int) -> String {
        "dispatch/manual/transfer-preview" + string([("equipment_id", String(equipmentId))])
    }

    static func customers(search: String) -> String { "dispatch/manual/customers" + string([("q", search)]) }
    static func customerAddresses(_ id: Int) -> String { "dispatch/manual/customers/\(id)/addresses" }

    private static func string(_ query: [(String, String)]) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        return "?" + query.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }.joined(separator: "&")
    }
}

/// The 409 TRANSFER_ACTIVE body states the other transfer at `data.existing_transfer`.
enum ManualDispatchRefusal {
    static func existingTransfer(in body: Data?) -> ManualDispatchTransferFacts? {
        guard let root = JSONValue.parse(body), let facts = root["data"]?["existing_transfer"], case .object = facts,
              let data = try? facts.serialized() else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(ManualDispatchTransferFacts.self, from: data)
    }
}

// MARK: - The form, as the person fills it in

enum ManualDispatchRelatesTo: String, CaseIterable, Equatable {
    case general
    case equipment
    case inventoryTransfer = "inventory_transfer"

    var label: String {
        switch self {
        case .general: return "General / No Equipment"
        case .equipment: return "Equipment"
        case .inventoryTransfer: return "Inventory Transfer"
        }
    }

    var needsUnit: Bool { self != .general }
}

/// One more machine or item carried on the same dispatch.
struct ManualDispatchItem: Equatable {
    var unit: ManualDispatchUnit?
    var label: String = ""
    var instructions: String = ""

    var isEmpty: Bool { unit == nil && label.formTrimmed.isEmpty }
}

/// Where the form was opened from, and what it starts with.
struct ManualDispatchStart: Equatable {
    var relatesTo: ManualDispatchRelatesTo = .general
    var categoryId: Int?
    /// The machine's ID ("KUB-SS-4") — looked up on Kabba; never guessed.
    var equipmentCode: String?
    /// The store the machine is at.
    var storeId: Int?
    /// Opened from a machine's page: the task is about this machine, so General / No Equipment is not offered.
    var machineContext = false
    /// 1.0.35, from an action plan's Move to Service Center: "supplier" starts on the supplier list.
    /// Used only when Kabba offers it.
    var locationSource: String?
}

/// Everything on the form. Pure: the screen draws it, Kabba checks it again.
struct ManualDispatchDraft: Equatable {

    enum Field: String, Equatable {
        case equipment, destination, type, customType, supplier, customer, returnDate, dispatchDate, driver, items, route
    }

    private(set) var relatesTo: ManualDispatchRelatesTo = .general
    /// Opened from a machine's page: Equipment or Inventory Transfer only, never a task without the machine.
    private(set) var machineContext = false
    /// nil = All Categories. A search aid only: never sent.
    private(set) var categoryId: Int?
    private(set) var unit: ManualDispatchUnit?
    /// The route shown for `unit`. A transfer is only sent with the route the person saw.
    private(set) var preview: ManualDispatchTransferPreview?
    private(set) var destinationStoreId: Int?
    /// Kabba refused the route: the new route must be looked at and the destination chosen again.
    private(set) var routeNotice: String?

    var storeId: Int?
    var typeId: Int?
    var customTypeTitle = ""
    var saveType = false
    var descriptionId: Int?
    var customDescription = ""
    var saveDescription = false
    var locationSource = "manual"
    var supplierId: Int?
    var customerId: Int?
    var customerLabel: String?
    var customerAddressId: Int?
    var locationName = ""
    var address = ""
    var city = ""
    var stateId: Int?
    var zipCode = ""
    var contactName = ""
    var phone = ""
    var instructions = ""
    var returnMode = "none"
    var returnDate: String?
    var returnTime = ""
    var dispatchDate: String
    var dispatchTime = ""
    var driverId: Int?
    var items: [ManualDispatchItem] = []

    init(today: String, start: ManualDispatchStart = ManualDispatchStart(), form: ManualDispatchForm? = nil) {
        dispatchDate = today
        machineContext = start.machineContext
        relatesTo = start.machineContext && !start.relatesTo.needsUnit ? .equipment : start.relatesTo
        categoryId = start.categoryId
        locationSource = form?.defaultLocationSource ?? "manual"
        if let wanted = start.locationSource, relatesTo != .inventoryTransfer,
           form?.locationSources?.contains(where: { $0.value == wanted }) ?? false {
            locationSource = wanted
        }
        let stores = form?.stores ?? []
        if let id = start.storeId, stores.contains(where: { $0.id == id }) {
            storeId = id
        } else {
            storeId = form?.defaultStoreId
        }
        if relatesTo == .inventoryTransfer, let words = form?.transferDescription { customDescription = words }
    }

    var isTransfer: Bool { relatesTo == .inventoryTransfer }

    // MARK: Choices that can make another one stale

    /// A unit belongs to Equipment and Inventory Transfer; its route belongs to one selection only.
    mutating func choose(_ relatesTo: ManualDispatchRelatesTo, form: ManualDispatchForm?) {
        guard relatesTo != self.relatesTo, !(machineContext && !relatesTo.needsUnit) else { return }
        let wasTransfer = isTransfer
        self.relatesTo = relatesTo
        if !relatesTo.needsUnit { unit = nil }
        forgetRoute()
        let transferWords = form?.transferDescription ?? ""
        if relatesTo == .inventoryTransfer, customDescription.formTrimmed.isEmpty, descriptionId == nil {
            customDescription = transferWords
        } else if wasTransfer, !transferWords.isEmpty, customDescription.formTrimmed == transferWords {
            customDescription = ""
        }
    }

    /// A saved description replaces the automatic transfer wording; words a person typed stay.
    mutating func chooseDescription(_ id: Int?, form: ManualDispatchForm?) {
        descriptionId = id
        guard isTransfer, let words = form?.transferDescription, !words.isEmpty else { return }
        if id != nil, customDescription.formTrimmed == words {
            customDescription = ""
        } else if id == nil, customDescription.formTrimmed.isEmpty {
            customDescription = words
        }
    }

    /// Another category: a machine of another category is no longer the one meant.
    mutating func choose(categoryId: Int?) {
        self.categoryId = categoryId
        guard let categoryId, let unit, let has = unit.category?.id, has != categoryId else { return }
        self.unit = nil
        forgetRoute()
    }

    mutating func choose(_ unit: ManualDispatchUnit?) {
        guard unit?.id != self.unit?.id else { return }
        self.unit = unit
        forgetRoute()
    }

    /// The route Kabba sent for the selected unit. An answer about another unit is dropped.
    @discardableResult
    mutating func take(_ preview: ManualDispatchTransferPreview, forUnit id: Int) -> Bool {
        guard isTransfer, unit?.id == id, (preview.unit?.id ?? id) == id else { return false }
        self.preview = preview
        if let chosen = destinationStoreId, !preview.destinations.contains(where: { $0.id == chosen }) { destinationStoreId = nil }
        return true
    }

    mutating func chooseDestination(_ id: Int?) {
        guard let id else { destinationStoreId = nil; return }
        guard let preview, preview.destinations.contains(where: { $0.id == id }) else { return }
        destinationStoreId = id
        routeNotice = nil
    }

    /// TRANSFER_ROUTE_CHANGED (or TRANSFER_ACTIVE): the route is loaded again and the destination
    /// is chosen again by the person; it is never filled in for them.
    mutating func routeChanged(_ message: String?) {
        forgetRoute()
        routeNotice = message
    }

    private mutating func forgetRoute() {
        preview = nil
        destinationStoreId = nil
        routeNotice = nil
    }

    var destination: ManualDispatchTransferPreview.Place? {
        guard let destinationStoreId else { return nil }
        return preview?.destinations.first { $0.id == destinationStoreId }
    }

    /// Whether the transfer route must be asked for (a unit is chosen and its route is not here).
    var needsRoute: Bool { isTransfer && unit != nil && preview == nil }

    // MARK: Checking before sending (Kabba checks again)

    func problems(_ form: ManualDispatchForm) -> [(Field, String)] {
        var out: [(Field, String)] = []
        if relatesTo.needsUnit, unit == nil {
            out.append((.equipment, isTransfer ? "Select the equipment to transfer." : "Select the equipment."))
        }
        if isTransfer {
            if unit != nil {
                if let preview {
                    if !preview.movable { out.append((.route, preview.reason ?? "This unit cannot be transferred right now.")) }
                    else if destination == nil { out.append((.destination, "Select the destination store.")) }
                } else {
                    out.append((.route, "Still checking where this unit is. Try again in a moment."))
                }
            }
        } else {
            let type = form.types?.first { $0.id == typeId }
            if type == nil { out.append((.type, "Choose the type.")) }
            if type?.isOther ?? false, customTypeTitle.formTrimmed.isEmpty { out.append((.customType, "Type the custom title.")) }
            if locationSource == "supplier", supplierId == nil { out.append((.supplier, "Choose the drivable supplier.")) }
            if locationSource == "customer", customerId == nil { out.append((.customer, "Choose the customer.")) }
            if returnMode == "date", (returnDate ?? "").isEmpty { out.append((.returnDate, "Choose the return date.")) }
        }
        if dispatchDate.isEmpty { out.append((.dispatchDate, "Choose the dispatch date.")) }
        if items.filter({ !$0.isEmpty }).count > form.itemLimit { out.append((.items, "At most \(form.itemLimit) additional items.")) }
        if isTransfer, let preview, preview.movable {
            let atOrigin = Set(preview.originEquipmentIds)
            for item in items {
                guard let id = item.unit?.id else { continue }
                if !atOrigin.isEmpty, !atOrigin.contains(id) {
                    out.append((.items, "\(item.unit?.label ?? "A unit") is not at \(preview.origin?.name ?? "the origin") right now. Every unit on one transfer leaves from the same store. Remove it, or move it on its own transfer."))
                } else if let held = preview.heldEquipment[String(id)] {
                    out.append((.items, "\(item.unit?.label ?? "A unit") is already on Inventory Transfer \(held.uniqueId). A unit can be on only one active transfer at a time. Remove it from this load."))
                }
            }
        }
        return out
    }

    /// The same fields as the web form sends (manual-dispatch-modal, create mode).
    func payload(_ form: ManualDispatchForm) -> [String: JSONValue] {
        let type = form.types?.first { $0.id == typeId }
        let isOther = !isTransfer && (type?.isOther ?? false)
        // Whatever was typed for an ordinary destination before switching to a transfer is not part of it.
        func dest(_ text: String) -> JSONValue { isTransfer ? .null : text.formJSON }
        let source = locationSource
        var body: [String: JSONValue] = [
            "store_id": isTransfer ? .null : storeId.formJSON,
            "task_context": relatesTo.needsUnit ? .string("equipment") : .string("general"),
            "equipment_id": relatesTo.needsUnit ? (unit?.id).formJSON : .null,
            "location_source": isTransfer ? .string("store") : .string(source),
            "supplier_id": !isTransfer && source == "supplier" ? supplierId.formJSON : .null,
            "customer_id": !isTransfer && source == "customer" ? customerId.formJSON : .null,
            "customer_address_id": !isTransfer && source == "customer" ? customerAddressId.formJSON : .null,
            "dispatch_subtype": isTransfer ? .string("inventory_transfer") : .null,
            "destination_store_id": isTransfer ? destinationStoreId.formJSON : .null,
            "expected_origin_store_id": isTransfer ? (preview?.origin?.id).formJSON : .null,
            "manual_dispatch_type_id": isTransfer ? .null : typeId.formJSON,
            "custom_type_title": isOther ? customTypeTitle.formJSON : .null,
            "save_type": .bool(isOther && saveType),
            "manual_dispatch_description_id": descriptionId.formJSON,
            "custom_description": customDescription.formJSON,
            "save_description": .bool(saveDescription),
            "location_name": dest(locationName),
            "address": dest(address),
            "city": dest(city),
            "state_id": isTransfer ? .null : stateId.formJSON,
            "zip_code": dest(zipCode),
            "contact_name": dest(contactName),
            "phone": dest(phone),
            "instructions": instructions.formJSON,
            "dispatch_date": .string(dispatchDate),
            "dispatch_time": dispatchTime.formJSON,
            "driver_id": driverId.formJSON,
            "return_mode": .string(isTransfer ? "none" : returnMode),
            "return_date": !isTransfer && returnMode == "date" ? (returnDate ?? "").formJSON : .null,
            "return_time": !isTransfer && returnMode == "date" ? returnTime.formJSON : .null,
        ]
        body["items"] = .array(items.filter { !$0.isEmpty }.map { item in
            .object([
                "id": .null,
                "equipment_id": (item.unit?.id).formJSON,
                "label": item.unit == nil ? item.label.formJSON : .null,
                "instructions": item.instructions.formJSON,
            ])
        })
        return body
    }

    /// Supplier chosen: its address fills the destination, which stays editable for this dispatch.
    mutating func fillFrom(_ supplier: ManualDispatchForm.Supplier) {
        supplierId = supplier.id
        locationName = supplier.locationName ?? supplier.name
        address = supplier.address ?? ""
        city = supplier.city ?? ""
        stateId = supplier.stateId
        zipCode = supplier.zipCode ?? ""
        contactName = supplier.contactName ?? ""
        phone = supplier.contactPhone ?? ""
    }

    /// A customer's saved job site fills the destination.
    mutating func fillFrom(_ customer: ManualDispatchCustomerAddresses.Customer, address chosen: ManualDispatchCustomerAddresses.Address?) {
        customerId = customer.id
        customerAddressId = chosen?.id
        locationName = customer.name ?? ""
        address = chosen?.address ?? ""
        city = chosen?.city ?? ""
        stateId = chosen?.stateId
        zipCode = chosen?.zipCode ?? ""
        contactName = (chosen?.contactName).flatMap { $0.isEmpty ? nil : $0 } ?? customer.contactName ?? ""
        phone = (chosen?.phone).flatMap { $0.isEmpty ? nil : $0 } ?? customer.phone ?? ""
    }
}

// MARK: - Dates and times as the form shows them

enum ManualDispatchDates {
    /// Today on this phone, as Kabba takes a date: 2026-12-22.
    static func today(_ now: Date = Date()) -> String { formatter("yyyy-MM-dd").string(from: now) }

    /// "12/22/2026" from "2026-12-22".
    static func show(_ ymd: String?) -> String? {
        guard let ymd, let date = formatter("yyyy-MM-dd").date(from: String(ymd.prefix(10))) else { return nil }
        return formatter("MM/dd/yyyy").string(from: date)
    }

    static func date(_ ymd: String?) -> Date? { ymd.flatMap { formatter("yyyy-MM-dd").date(from: String($0.prefix(10))) } }
    static func ymd(_ date: Date) -> String { formatter("yyyy-MM-dd").string(from: date) }

    /// The web form's time: 24-hour "HH:mm", every 5 minutes.
    static func hhmm(_ date: Date) -> String { formatter("HH:mm").string(from: date) }
    static func time(_ hhmm: String) -> Date? { formatter("HH:mm").date(from: hhmm) }

    /// "9:30 AM" from "09:30".
    static func showTime(_ hhmm: String) -> String? {
        guard let date = time(hhmm) else { return nil }
        return formatter("h:mm a").string(from: date)
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = format
        return f
    }
}

// MARK: - Small helpers

private extension String {
    var formTrimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Empty text is sent as null, as the web form does.
    var formJSON: JSONValue { formTrimmed.isEmpty ? .null : .string(formTrimmed) }
}

private extension Optional where Wrapped == Int {
    var formJSON: JSONValue { map { .number(Double($0)) } ?? .null }
}

extension KeyedDecodingContainer {
    /// A text field that may come as text, a number, or null.
    func lenientString(_ key: Key) -> String? {
        if let text = try? decodeIfPresent(String.self, forKey: key) { return text }
        if let number = try? decodeIfPresent(Int.self, forKey: key) { return String(number) }
        if let number = try? decodeIfPresent(Double.self, forKey: key) { return String(number) }
        return nil
    }

    /// An id that may come as a number, text, or null.
    func lenientInt(_ key: Key) -> Int? {
        if let number = try? decodeIfPresent(Int.self, forKey: key) { return number }
        if let text = try? decodeIfPresent(String.self, forKey: key) { return Int(text) }
        return nil
    }
}
