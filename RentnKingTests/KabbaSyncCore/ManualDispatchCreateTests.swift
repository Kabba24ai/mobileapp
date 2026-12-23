//
//  ManualDispatchCreateTests.swift
//  KabbaSyncCoreTests
//
//  Creating a Manual Dispatch from the phone (1.0.35): the phone reads exactly what the
//  server's contract fixtures (manual_dispatch_*.json, checked by the Laravel tests) contain,
//  sends the web form's fields, and never keeps a stale machine, route or destination.
//

import XCTest
@testable import KabbaSyncCore

final class ManualDispatchCreateTests: XCTestCase {

    private func fixture(_ name: String) throws -> Data {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json")
        return try Data(contentsOf: url)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try DamageDecoding.decode(type, envelope: try fixture(name))
    }

    private func form() throws -> ManualDispatchForm { try decode(ManualDispatchForm.self, "manual_dispatch_form") }

    private func unit(id: Int = 1, code: String = "KUB-SS-4", category: Int? = 1, store: Int? = 1) -> ManualDispatchUnit {
        ManualDispatchUnit(id: id, equipmentId: code, name: "Kubota SVL75", label: "Kubota SVL75 — \(code)",
                           category: .init(id: category, name: "Skid Steer Rental"), status: .init(value: "available", label: "Available"),
                           location: .init(label: "HQ", storeId: store))
    }

    private func preview(for unit: ManualDispatchUnit, movable: Bool = true, origin: Int = 1, destinations: [Int] = [2, 3],
                         atOrigin: [Int] = [1], held: [String: ManualDispatchTransferFacts] = [:]) -> ManualDispatchTransferPreview {
        ManualDispatchTransferPreview(unit: unit, movable: movable, reason: movable ? nil : "Already on another transfer.",
                                      origin: .init(id: origin, name: "HQ", address: ""),
                                      destinations: destinations.map { .init(id: $0, name: "Store \($0)", address: "\($0) Road") },
                                      originEquipmentIds: atOrigin, heldEquipment: held)
    }

    private func transferDraft(_ form: ManualDispatchForm) -> ManualDispatchDraft {
        var draft = ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .inventoryTransfer), form: form)
        let kubota = unit()
        draft.choose(kubota)
        draft.take(preview(for: kubota), forUnit: kubota.id)
        return draft
    }

    // MARK: The contract

    func test_the_form_decodes_every_web_field_list() throws {
        let form = try form()
        XCTAssertTrue(form.can.create)
        XCTAssertEqual(form.can.transfer, true)
        XCTAssertEqual(form.taskContexts?.map(\.value), ["general", "equipment", "inventory_transfer"])
        XCTAssertEqual(form.types?.count, 8)
        XCTAssertFalse(form.pickableTypes.contains { $0.isInventoryTransfer ?? false }, "Task Relates To says Inventory Transfer; the type list does not")
        XCTAssertEqual(form.types?.first { $0.isOther ?? false }?.name, "Other")
        XCTAssertFalse(form.descriptions?.isEmpty ?? true)
        XCTAssertEqual(form.transferDescription, "Rebalance store inventory")
        XCTAssertEqual(form.categories?.first?.title, "Skid Steer Rental")
        XCTAssertEqual(form.stores?.map(\.name), ["HQ", "Waverly"])
        XCTAssertEqual(form.defaultStoreId, 1)
        XCTAssertEqual(form.drivers?.first?.name, "Mike Driver")
        XCTAssertEqual(form.suppliers?.first?.address, "1 Test Road")
        XCTAssertEqual(form.locationSources?.map(\.value), ["supplier", "manual", "customer"], "Kabba Store is for a transfer only")
        XCTAssertEqual(form.defaultLocationSource, "manual")
        XCTAssertEqual(form.returnModes?.map(\.value), ["none", "date", "pending"])
        XCTAssertEqual(form.itemLimit, 40)
    }

    func test_a_person_who_may_not_create_one_gets_nothing_else() throws {
        let form = try decode(ManualDispatchForm.self, "manual_dispatch_form_not_allowed")
        XCTAssertFalse(form.can.create)
        XCTAssertNil(form.types)
        XCTAssertNil(form.stores)
    }

    func test_the_equipment_search_shows_id_name_and_place() throws {
        let list = try decode(ManualDispatchEquipmentList.self, "manual_dispatch_equipment")
        let unit = try XCTUnwrap(list.equipment.first)
        XCTAssertEqual(unit.equipmentId, "KUB-SS-4")
        XCTAssertEqual(unit.name, "Kubota SVL75")
        XCTAssertEqual(unit.category?.id, 1)
        XCTAssertEqual(unit.location?.label, "HQ")
        XCTAssertEqual(unit.status?.label, "Available")
        XCTAssertEqual(list.limit, 40)
    }

    func test_a_route_with_nothing_held_comes_as_an_empty_list() throws {
        let preview = try decode(ManualDispatchTransferPreview.self, "manual_dispatch_transfer_preview")
        XCTAssertTrue(preview.movable)
        XCTAssertEqual(preview.origin?.name, "HQ")
        XCTAssertEqual(preview.destinations.map(\.name), ["Waverly"])
        XCTAssertEqual(preview.originEquipmentIds, [1])
        XCTAssertTrue(preview.heldEquipment.isEmpty)
        XCTAssertNil(preview.activeTransfer)
    }

    func test_a_held_unit_names_the_other_transfer() throws {
        let preview = try decode(ManualDispatchTransferPreview.self, "manual_dispatch_transfer_preview_held")
        XCTAssertFalse(preview.movable)
        XCTAssertTrue(preview.reason?.contains("MDT-") ?? false)
        let facts = try XCTUnwrap(preview.activeTransfer)
        XCTAssertEqual(preview.heldEquipment.values.first?.uniqueId, facts.uniqueId)
        XCTAssertEqual(facts.line, "\(facts.uniqueId) · HQ → Waverly · Dec 22, 2026 · Driver: not assigned")
        XCTAssertEqual(facts.link?.scheme, "http")
    }

    func test_what_kabba_created() throws {
        let plain = try decode(ManualDispatchCreated.self, "manual_dispatch_created")
        XCTAssertFalse(plain.task.isTransfer)
        XCTAssertEqual(plain.confirmation, "Manual Dispatch \(plain.task.uniqueId) created.")
        let transfer = try decode(ManualDispatchCreated.self, "manual_dispatch_transfer_created")
        XCTAssertTrue(transfer.task.isTransfer)
        XCTAssertEqual(transfer.task.originStore?.name, "HQ")
        XCTAssertEqual(transfer.task.destinationStore?.name, "Waverly")
        XCTAssertEqual(transfer.confirmation, "Inventory Transfer \(transfer.task.uniqueId) created.")
        // The server's own sentence says the same.
        let message = try XCTUnwrap(JSONValue.parse(try fixture("manual_dispatch_transfer_created"))?["message"]?.stringValue)
        XCTAssertEqual(message, transfer.confirmation)
    }

    func test_the_refusals_keep_kabbas_words_and_the_other_transfer() throws {
        let active = try fixture("manual_dispatch_error_transfer_active")
        let error = APIErrorClassifier.classify(statusCode: 409, body: active)
        XCTAssertEqual(error.code, "TRANSFER_ACTIVE")
        XCTAssertTrue(error.message.contains("only one active transfer"))
        let facts = try XCTUnwrap(ManualDispatchRefusal.existingTransfer(in: active))
        XCTAssertTrue(facts.uniqueId.hasPrefix("MDT-"))
        XCTAssertEqual(facts.originStoreName, "HQ")
        XCTAssertEqual(facts.destinationStoreName, "Waverly")
        XCTAssertNotNil(facts.dateLabel)
        XCTAssertNotNil(facts.link)

        let moved = try fixture("manual_dispatch_error_route_changed")
        XCTAssertEqual(APIErrorClassifier.classify(statusCode: 409, body: moved).code, "TRANSFER_ROUTE_CHANGED")
        XCTAssertNil(ManualDispatchRefusal.existingTransfer(in: moved))

        let invalid = APIErrorClassifier.classify(statusCode: 422, body: try fixture("manual_dispatch_error_validation"))
        XCTAssertEqual(invalid.code, "VALIDATION_FAILED")
        XCTAssertNotNil(invalid.validationErrors["equipment_id"])
        XCTAssertNotNil(invalid.validationErrors["dispatch_date"])
    }

    func test_paths() {
        XCTAssertEqual(ManualDispatchPaths.equipment(search: "KUB SS&4", categoryId: 7), "dispatch/manual/equipment?search=KUB%20SS%264&category_id=7")
        XCTAssertEqual(ManualDispatchPaths.equipment(search: "", categoryId: nil), "dispatch/manual/equipment?search=")
        XCTAssertEqual(ManualDispatchPaths.transferPreview(equipmentId: 12), "dispatch/manual/transfer-preview?equipment_id=12")
        XCTAssertEqual(ManualDispatchPaths.customers(search: "Ann +1"), "dispatch/manual/customers?q=Ann%20%2B1")
        XCTAssertEqual(ManualDispatchPaths.customerAddresses(5), "dispatch/manual/customers/5/addresses")
    }

    // MARK: Nothing stale is kept

    func test_general_drops_the_machine() throws {
        let form = try form()
        var draft = ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .equipment), form: form)
        draft.choose(unit())
        draft.choose(.general, form: form)
        XCTAssertNil(draft.unit)
        draft.choose(.equipment, form: form)
        XCTAssertNil(draft.unit, "a machine chosen before is not brought back")
    }

    func test_another_category_drops_a_machine_of_another_category() throws {
        var draft = ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .equipment), form: try form())
        draft.choose(unit(category: 1))
        draft.choose(categoryId: nil)
        XCTAssertNotNil(draft.unit, "All Categories still holds it")
        draft.choose(categoryId: 1)
        XCTAssertNotNil(draft.unit)
        draft.choose(categoryId: 2)
        XCTAssertNil(draft.unit)
    }

    func test_a_route_belongs_to_one_machine() throws {
        let form = try form()
        var draft = transferDraft(form)
        XCTAssertNotNil(draft.preview)
        draft.chooseDestination(2)
        XCTAssertEqual(draft.destination?.id, 2)

        // Another machine: its route must be asked for; the destination is chosen again.
        let other = unit(id: 9, code: "BOB-1")
        draft.choose(other)
        XCTAssertNil(draft.preview)
        XCTAssertNil(draft.destination)
        XCTAssertTrue(draft.needsRoute)

        // A late answer about the first machine is dropped.
        XCTAssertFalse(draft.take(preview(for: unit()), forUnit: 1))
        XCTAssertNil(draft.preview)
        XCTAssertTrue(draft.take(preview(for: other), forUnit: other.id))

        // Only a store the route offers can be the destination.
        draft.chooseDestination(42)
        XCTAssertNil(draft.destination)

        // Equipment and back keeps the machine, never its route.
        draft.chooseDestination(3)
        draft.choose(.equipment, form: form)
        XCTAssertEqual(draft.unit?.id, other.id)
        XCTAssertNil(draft.preview)
        XCTAssertNil(draft.destinationStoreId)
    }

    func test_a_refused_route_is_loaded_again_and_never_filled_in() throws {
        var draft = transferDraft(try form())
        draft.chooseDestination(2)
        draft.routeChanged("The unit is now at Waverly. Review the updated route and save again.")
        XCTAssertNil(draft.preview)
        XCTAssertNil(draft.destinationStoreId)
        XCTAssertEqual(draft.routeNotice, "The unit is now at Waverly. Review the updated route and save again.")
        XCTAssertTrue(draft.needsRoute)

        // The new route arrives: the destination stays empty until the person chooses one again.
        let kubota = unit()
        draft.take(preview(for: kubota, origin: 2, destinations: [1, 3]), forUnit: kubota.id)
        XCTAssertNil(draft.destinationStoreId)
        XCTAssertEqual(draft.problems(try form()).first?.0, .destination)
        draft.chooseDestination(1)
        XCTAssertNil(draft.routeNotice)
    }

    func test_the_transfer_description_comes_and_goes_with_the_transfer() throws {
        let form = try form()
        var draft = ManualDispatchDraft(today: "2026-12-22", form: form)
        XCTAssertEqual(draft.customDescription, "")
        draft.choose(.inventoryTransfer, form: form)
        XCTAssertEqual(draft.customDescription, "Rebalance store inventory")
        draft.choose(.general, form: form)
        XCTAssertEqual(draft.customDescription, "")

        // Words a person typed are theirs.
        draft.customDescription = "Move for the weekend job"
        draft.choose(.inventoryTransfer, form: form)
        draft.choose(.equipment, form: form)
        XCTAssertEqual(draft.customDescription, "Move for the weekend job")

        // A saved description replaces the automatic wording, and back.
        var transfer = ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .inventoryTransfer), form: form)
        XCTAssertEqual(transfer.customDescription, "Rebalance store inventory")
        transfer.chooseDescription(2, form: form)
        XCTAssertEqual(transfer.customDescription, "")
        transfer.chooseDescription(nil, form: form)
        XCTAssertEqual(transfer.customDescription, "Rebalance store inventory")
    }

    func test_the_prefill_takes_the_machines_store_only_when_it_is_an_active_store() throws {
        let form = try form()
        XCTAssertEqual(ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .equipment, storeId: 2), form: form).storeId, 2)
        XCTAssertEqual(ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .equipment, storeId: 99), form: form).storeId, 1)
    }

    /// From a machine's damage page the task is about that machine: Equipment or Inventory Transfer, never General.
    func test_a_machine_context_never_becomes_a_general_task() throws {
        let form = try form()
        var draft = ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .equipment, equipmentCode: "TL-0031", machineContext: true), form: form)
        XCTAssertTrue(draft.machineContext)
        draft.choose(.general, form: form)
        XCTAssertEqual(draft.relatesTo, .equipment, "General / No Equipment is not offered here")
        draft.choose(.inventoryTransfer, form: form)
        XCTAssertEqual(draft.relatesTo, .inventoryTransfer)
        XCTAssertEqual(ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .general, machineContext: true), form: form).relatesTo, .equipment)
        var direct = ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .equipment), form: form)
        direct.choose(.general, form: form)
        XCTAssertEqual(direct.relatesTo, .general, "from the Dispatch list every choice stays open")
    }

    // MARK: What is checked before sending

    func test_what_a_transfer_needs() throws {
        let form = try form()
        var draft = ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .inventoryTransfer), form: form)
        XCTAssertEqual(draft.problems(form).map { $0.0 }, [.equipment])
        let kubota = unit()
        draft.choose(kubota)
        XCTAssertEqual(draft.problems(form).map { $0.0 }, [.route], "still checking where it is")
        draft.take(preview(for: kubota, movable: false), forUnit: kubota.id)
        XCTAssertEqual(draft.problems(form).first?.1, "Already on another transfer.")
        draft.take(preview(for: kubota), forUnit: kubota.id)
        XCTAssertEqual(draft.problems(form).map { $0.0 }, [.destination])
        draft.chooseDestination(2)
        XCTAssertTrue(draft.problems(form).isEmpty, "no type needed: the transfer is the type")
    }

    func test_extra_units_on_a_transfer_leave_from_the_same_store_and_are_not_held() throws {
        let form = try form()
        let kubota = unit()
        var draft = ManualDispatchDraft(today: "2026-12-22", start: ManualDispatchStart(relatesTo: .inventoryTransfer), form: form)
        draft.choose(kubota)
        let held = ManualDispatchTransferFacts(uniqueId: "MDT-HELD", status: "Assigned", originStoreName: "HQ", destinationStoreName: "Waverly",
                                               dispatchDate: nil, dateLabel: nil, driverName: nil, url: nil)
        draft.take(preview(for: kubota, atOrigin: [1, 5, 6], held: ["6": held]), forUnit: kubota.id)
        draft.chooseDestination(2)
        draft.items = [ManualDispatchItem(unit: unit(id: 5, code: "OK-5"))]
        XCTAssertTrue(draft.problems(form).isEmpty)
        draft.items.append(ManualDispatchItem(unit: unit(id: 7, code: "AWAY-7")))
        XCTAssertTrue(draft.problems(form).first?.1.contains("not at HQ") ?? false)
        draft.items = [ManualDispatchItem(unit: unit(id: 6, code: "HELD-6"))]
        XCTAssertTrue(draft.problems(form).first?.1.contains("MDT-HELD") ?? false)
    }

    func test_what_an_ordinary_dispatch_needs() throws {
        let form = try form()
        var draft = ManualDispatchDraft(today: "2026-12-22", form: form)
        XCTAssertEqual(draft.problems(form).map { $0.0 }, [.type])
        let other = try XCTUnwrap(form.types?.first { $0.isOther ?? false })
        draft.typeId = other.id
        XCTAssertEqual(draft.problems(form).map { $0.0 }, [.customType])
        draft.customTypeTitle = "Fetch a trailer"
        draft.locationSource = "supplier"
        XCTAssertEqual(draft.problems(form).map { $0.0 }, [.supplier])
        draft.fillFrom(try XCTUnwrap(form.suppliers?.first))
        XCTAssertEqual(draft.locationName, "Example Dealer")
        XCTAssertEqual(draft.address, "1 Test Road")
        draft.returnMode = "date"
        XCTAssertEqual(draft.problems(form).map { $0.0 }, [.returnDate])
        draft.returnDate = "2026-12-23"
        XCTAssertTrue(draft.problems(form).isEmpty)
        draft.choose(.equipment, form: form)
        XCTAssertEqual(draft.problems(form).map { $0.0 }, [.equipment])
    }

    // MARK: What is sent (the web form's fields)

    func test_a_transfer_sends_the_route_it_showed_and_nothing_of_an_ordinary_destination() throws {
        let form = try form()
        var draft = transferDraft(form)
        draft.chooseDestination(2)
        draft.locationName = "typed before switching"
        draft.typeId = 3
        draft.returnMode = "date"
        draft.returnDate = "2026-12-30"
        draft.driverId = 2
        draft.dispatchTime = "09:30"
        let body = draft.payload(form)
        XCTAssertEqual(body["task_context"], .string("equipment"))
        XCTAssertEqual(body["equipment_id"], .number(1))
        XCTAssertEqual(body["location_source"], .string("store"))
        XCTAssertEqual(body["dispatch_subtype"], .string("inventory_transfer"))
        XCTAssertEqual(body["destination_store_id"], .number(2))
        XCTAssertEqual(body["expected_origin_store_id"], .number(1))
        XCTAssertEqual(body["store_id"], .null)
        XCTAssertEqual(body["manual_dispatch_type_id"], .null, "Kabba resolves the transfer type itself")
        XCTAssertEqual(body["custom_description"], .string("Rebalance store inventory"))
        XCTAssertEqual(body["location_name"], .null)
        XCTAssertEqual(body["return_mode"], .string("none"))
        XCTAssertEqual(body["return_date"], .null)
        XCTAssertEqual(body["return_time"], .null)
        XCTAssertEqual(body["dispatch_date"], .string("2026-12-22"))
        XCTAssertEqual(body["dispatch_time"], .string("09:30"))
        XCTAssertEqual(body["driver_id"], .number(2))
        XCTAssertEqual(body["items"], .array([]))
    }

    func test_an_ordinary_dispatch_sends_what_the_web_form_sends() throws {
        let form = try form()
        var draft = ManualDispatchDraft(today: "2026-12-22", form: form)
        draft.typeId = 1
        draft.customTypeTitle = "left over"      // only for Other
        draft.saveType = true
        draft.locationName = "  Job site  "
        draft.returnMode = "pending"
        draft.returnDate = "2026-12-23"          // only for a return date
        draft.items = [ManualDispatchItem(label: "Bucket", instructions: "Strap it"), ManualDispatchItem()]
        let body = draft.payload(form)
        XCTAssertEqual(body["task_context"], .string("general"))
        XCTAssertEqual(body["equipment_id"], .null)
        XCTAssertEqual(body["store_id"], .number(1))
        XCTAssertEqual(body["location_source"], .string("manual"))
        XCTAssertEqual(body["manual_dispatch_type_id"], .number(1))
        XCTAssertEqual(body["custom_type_title"], .null)
        XCTAssertEqual(body["save_type"], .bool(false))
        XCTAssertEqual(body["location_name"], .string("Job site"))
        XCTAssertEqual(body["dispatch_subtype"], .null)
        XCTAssertEqual(body["expected_origin_store_id"], .null)
        XCTAssertEqual(body["return_mode"], .string("pending"))
        XCTAssertEqual(body["return_date"], .null)
        XCTAssertEqual(body["items"], .array([.object(["id": .null, "equipment_id": .null, "label": .string("Bucket"), "instructions": .string("Strap it")])]))
    }

    func test_dates_and_times_as_shown_and_as_sent() {
        XCTAssertEqual(ManualDispatchDates.show("2026-12-22"), "12/22/2026")
        XCTAssertNil(ManualDispatchDates.show(nil))
        XCTAssertEqual(ManualDispatchDates.showTime("09:30"), "9:30 AM")
        XCTAssertEqual(ManualDispatchDates.showTime("17:05"), "5:05 PM")
        XCTAssertNil(ManualDispatchDates.showTime(""))
        let date = ManualDispatchDates.time("17:05")!
        XCTAssertEqual(ManualDispatchDates.hhmm(date), "17:05")
    }
}
