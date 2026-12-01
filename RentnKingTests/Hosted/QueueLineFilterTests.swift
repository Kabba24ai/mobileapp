//
//  QueueLineFilterTests.swift
//  RentnKingHostedTests — runs inside the RentnKing app (Simulator or device)
//
//  Queue Line filters (2026-09-13): Delivery Store (sticky) AND Type; the
//  remembered store resolves against the live store list and falls back to
//  All when that store is gone; All itself is remembered.
//

import XCTest
@testable import RentnKing

final class QueueLineFilterTests: XCTestCase {

    private let bonAqua = QueueLineFilterStore(uniqueId: "STO-BA", name: "Bon Aqua")
    private let waverly = QueueLineFilterStore(uniqueId: "STO-WV", name: "Waverly")

    // MARK: - Type

    func testTypeUsesTheSamePredicateAsTheCardIcon() {
        XCTAssertTrue(QueueLineTypeFilter.truck.matches(transportMode: "Truck"))
        XCTAssertFalse(QueueLineTypeFilter.truck.matches(transportMode: "Store"))
        XCTAssertTrue(QueueLineTypeFilter.store.matches(transportMode: "Store"))
        XCTAssertFalse(QueueLineTypeFilter.store.matches(transportMode: "Truck"))
        // A feed that omitted the mode shows the truck icon, so the Truck filter keeps it.
        XCTAssertTrue(QueueLineTypeFilter.truck.matches(transportMode: nil))
        XCTAssertFalse(QueueLineTypeFilter.store.matches(transportMode: nil))
        for mode: String? in [nil, "Truck", "Store"] { XCTAssertTrue(QueueLineTypeFilter.all.matches(transportMode: mode)) }
        XCTAssertEqual(QueueLineTypeFilter.allCases.map(\.title), ["All", "Truck", "In Store"])
    }

    // MARK: - Store AND Type

    func testStoreAndTypeCombineWithAnd() {
        let bonAquaTruck = QueueLineFilter(storeUniqueId: "STO-BA", type: .truck)
        XCTAssertTrue(bonAquaTruck.includes(storeUniqueId: "STO-BA", transportMode: "Truck"))
        XCTAssertFalse(bonAquaTruck.includes(storeUniqueId: "STO-BA", transportMode: "Store"), "wrong type")
        XCTAssertFalse(bonAquaTruck.includes(storeUniqueId: "STO-WV", transportMode: "Truck"), "wrong store")
        XCTAssertFalse(bonAquaTruck.includes(storeUniqueId: nil, transportMode: "Truck"), "no store attribution never matches a store filter")

        let anyStoreTruck = QueueLineFilter(storeUniqueId: nil, type: .truck)
        XCTAssertTrue(anyStoreTruck.includes(storeUniqueId: "STO-WV", transportMode: "Truck"))
        XCTAssertFalse(anyStoreTruck.includes(storeUniqueId: "STO-WV", transportMode: "Store"))

        let waverlyStore = QueueLineFilter(storeUniqueId: "STO-WV", type: .store)
        XCTAssertTrue(waverlyStore.includes(storeUniqueId: "STO-WV", transportMode: "Store"))
        XCTAssertFalse(waverlyStore.includes(storeUniqueId: "STO-BA", transportMode: "Store"))

        let everything = QueueLineFilter()
        XCTAssertFalse(everything.isActive)
        XCTAssertTrue(everything.includes(storeUniqueId: nil, transportMode: nil))
        XCTAssertTrue(QueueLineFilter(storeUniqueId: "STO-BA", type: .all).isActive)
        XCTAssertTrue(QueueLineFilter(storeUniqueId: nil, type: .store).isActive)
    }

    // MARK: - Active-filter line + empty scope wording

    func testActiveFilterLineNamesBothFilters() {
        XCTAssertEqual(QueueLineFilter.storeLine(name: "Bon Aqua"), "Delivery Store: Bon Aqua")
        XCTAssertEqual(QueueLineFilter.storeLine(name: "All"), "Delivery Store: All")
        XCTAssertEqual(QueueLineFilter(storeUniqueId: nil, type: .store).typeLine, "Type: In Store")
        XCTAssertEqual(QueueLineFilter().typeLine, "Type: All")
    }

    func testEmptyScopeWordingSaysWhyTheLaneIsEmpty() {
        XCTAssertNil(QueueLineFilter().emptyMessage(lane: "pending", storeName: "All"), "no filter → the lane's own wording")
        XCTAssertEqual(QueueLineFilter(storeUniqueId: "STO-BA", type: .truck).emptyMessage(lane: "pending", storeName: "Bon Aqua"),
                       "Nothing pending for Bon Aqua · Truck. Change the filter to see other stores or types.")
        XCTAssertEqual(QueueLineFilter(storeUniqueId: nil, type: .store).emptyMessage(lane: "staged", storeName: "All"),
                       "Nothing staged for all stores · In Store. Change the filter to see other stores or types.")
        XCTAssertEqual(QueueLineFilter(storeUniqueId: "STO-WV", type: .all).emptyMessage(lane: "completed today", storeName: "Waverly"),
                       "Nothing completed today for Waverly. Change the filter to see other stores or types.")
    }

    // MARK: - Remembered store resolution

    func testNothingRememberedMeansAll() {
        for id: String? in [nil, ""] {
            let r = QueueLineStoreMemory.resolve(rememberedId: id, rememberedName: "stale", stores: [bonAqua, waverly])
            XCTAssertEqual(r, .init(storeUniqueId: nil, name: "All", forgotten: false))
        }
    }

    func testARememberedActiveStoreResolvesToItsCurrentName() {
        let r = QueueLineStoreMemory.resolve(rememberedId: "STO-WV", rememberedName: "Old Name", stores: [bonAqua, waverly])
        XCTAssertEqual(r, .init(storeUniqueId: "STO-WV", name: "Waverly", forgotten: false))
    }

    func testARememberedStoreMissingFromTheLiveListFallsBackToAll() {
        let r = QueueLineStoreMemory.resolve(rememberedId: "STO-GONE", rememberedName: "Closed Store", stores: [bonAqua, waverly])
        XCTAssertEqual(r, .init(storeUniqueId: nil, name: "All", forgotten: true))
    }

    func testWithNoStoreListYetTheRememberedStoreIsKeptAndNamedFromTheFeedOrMemory() {
        let fromFeed = QueueLineStoreMemory.resolve(rememberedId: "STO-BA", rememberedName: nil, stores: [], feedStores: [bonAqua])
        XCTAssertEqual(fromFeed, .init(storeUniqueId: "STO-BA", name: "Bon Aqua", forgotten: false))
        let fromMemory = QueueLineStoreMemory.resolve(rememberedId: "STO-BA", rememberedName: "Bon Aqua", stores: [], feedStores: [])
        XCTAssertEqual(fromMemory, .init(storeUniqueId: "STO-BA", name: "Bon Aqua", forgotten: false))
        let nameless = QueueLineStoreMemory.resolve(rememberedId: "STO-BA", rememberedName: nil, stores: [], feedStores: [])
        XCTAssertEqual(nameless, .init(storeUniqueId: "STO-BA", name: "Selected store", forgotten: false))
    }

    func testTwoStoresWithTheSameNameAreToldApartByTheirId() {
        let waverly2 = QueueLineFilterStore(uniqueId: "STO-WV2", name: "Waverly")
        let r = QueueLineStoreMemory.resolve(rememberedId: "STO-WV2", rememberedName: "Waverly", stores: [bonAqua, waverly, waverly2])
        XCTAssertEqual(r.storeUniqueId, "STO-WV2")
        XCTAssertTrue(QueueLineFilter(storeUniqueId: "STO-WV2", type: .all).includes(storeUniqueId: "STO-WV2", transportMode: "Truck"))
        XCTAssertFalse(QueueLineFilter(storeUniqueId: "STO-WV2", type: .all).includes(storeUniqueId: "STO-WV", transportMode: "Truck"))
    }

    // MARK: - Persistence (the app's UserDefaults convention)

    func testTheStoreChoiceIsRememberedByIdAndAllIsRememberedExplicitly() throws {
        let suite = "QueueLineFilterTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertNil(QueueLineStoreMemory.remembered(in: defaults).id, "never chosen")

        QueueLineStoreMemory.remember(storeUniqueId: "STO-BA", name: "Bon Aqua", in: defaults)
        var memory = QueueLineStoreMemory.remembered(in: defaults)
        XCTAssertEqual(memory.id, "STO-BA")
        XCTAssertEqual(memory.name, "Bon Aqua")

        QueueLineStoreMemory.remember(storeUniqueId: nil, name: "All", in: defaults)
        memory = QueueLineStoreMemory.remembered(in: defaults)
        XCTAssertEqual(memory.id, "", "All is an explicit, remembered choice — not an absent one")
        XCTAssertEqual(QueueLineStoreMemory.resolve(rememberedId: memory.id, rememberedName: memory.name, stores: [bonAqua]).storeUniqueId, nil)
    }

    // MARK: - Show (1.0.32): the web board's window, applied by Laravel

    func testShowOffersAllTodayOnlyAndPlusTomorrowInThatOrderWithPlusTomorrowTheDefault() {
        XCTAssertEqual(QueueLineShowFilter.allCases.map(\.title), ["All", "Today Only", "+ Tomorrow"])
        XCTAssertEqual(QueueLineFilter().show, .plusTomorrow, "the phone's original window stays the default")
        XCTAssertEqual(QueueLineShowFilter.standard, .plusTomorrow)
        XCTAssertFalse(QueueLineFilter().isActive, "the default window is not a narrowing: no filter badge")
        XCTAssertTrue(QueueLineFilter(show: .all).isActive)
        XCTAssertTrue(QueueLineFilter(show: .today).isActive)
    }

    func testEachChoiceAsksLaravelForTheWebBoardsOwnWindow() {
        // DispatchDateRangeMode values — the phone never computes a date window itself.
        XCTAssertEqual(QueueLineShowFilter.all.rangeValue, "all")
        XCTAssertEqual(QueueLineShowFilter.today.rangeValue, "today")
        XCTAssertEqual(QueueLineShowFilter.plusTomorrow.rangeValue, "2_days")
        for show in QueueLineShowFilter.allCases {
            XCTAssertTrue(QueueLineViewController.queueLineURLString(show).hasSuffix("queue-line?range=\(show.rangeValue)"))
        }
    }

    func testShowNeverNarrowsOnThePhoneStoreAndTypeStillDo() {
        let items = [QueueLineModel(JSON: ["order_product_unique_id": "A", "urgency": "tomorrow",
                                           "store": ["unique_id": "STO-BA", "name": "Bon Aqua"],
                                           "delivery": ["transport_mode": "Truck", "date": "2026-12-07"]])!]
        for show in QueueLineShowFilter.allCases {
            XCTAssertEqual(QueueLineFilter(show: show).apply(items).count, 1, "Laravel already applied \(show.title)")
        }
        XCTAssertEqual(QueueLineFilter(storeUniqueId: "STO-WV", show: .all).apply(items).count, 0)
    }

    func testTheHeaderLineAndEmptyWordingNameTheShowChoice() {
        XCTAssertEqual(QueueLineFilter().showLine, "Show: + Tomorrow")
        XCTAssertEqual(QueueLineFilter(show: .all).showLine, "Show: All")
        XCTAssertEqual(QueueLineFilter(show: .today).showLine, "Show: Today Only")
        XCTAssertEqual(QueueLineFilter(show: .today).emptyMessage(lane: "pending", storeName: "All"),
                       "Nothing pending for all stores · Today Only. Change the filter to see other stores, types or dates.")
        XCTAssertEqual(QueueLineFilter(storeUniqueId: "STO-BA", type: .truck, show: .all).emptyMessage(lane: "staged", storeName: "Bon Aqua"),
                       "Nothing staged for Bon Aqua · All · Truck. Change the filter to see other stores, types or dates.")
    }

    func testOnlyAKabbaThatEchoesTheWindowHonoursAllOrTodayOnly() {
        XCTAssertTrue(QueueLineShowFilter.all.isHonoured(byEcho: "all"))
        XCTAssertFalse(QueueLineShowFilter.all.isHonoured(byEcho: nil), "an older Kabba served its original list")
        XCTAssertFalse(QueueLineShowFilter.today.isHonoured(byEcho: "2_days"))
        XCTAssertTrue(QueueLineShowFilter.plusTomorrow.isHonoured(byEcho: nil), "+ Tomorrow IS the original list")
        XCTAssertEqual(QueueLineShowFilter.all.notOfferedNotice, "Show: All needs a newer Kabba. This list shows overdue, today and tomorrow.")
    }

    func testEachWindowKeepsItsOwnSavedListAndPlusTomorrowKeepsTheOriginalKey() {
        XCTAssertEqual(QueueLineViewController.queueLineStorageKey(.plusTomorrow), kFileStorageName.kQueueLineList.rawValue,
                       "a phone upgrading from 1.0.31 opens on its saved list")
        let keys = Set(QueueLineShowFilter.allCases.map { QueueLineViewController.queueLineStorageKey($0) })
        XCTAssertEqual(keys.count, 3, "one saved list per window — never another window's cards under this heading")
    }

    // MARK: - The filter sheet: SHOW between Type and Reset / Apply

    private func sheet(_ filter: QueueLineFilter, stores: [QueueLineFilterStore] = []) -> QueueLineFilterViewController {
        let vc = QueueLineFilterViewController()
        vc.filter = filter
        vc.stores = stores
        vc.loadViewIfNeeded()
        vc.view.frame = CGRect(x: 0, y: 0, width: 375, height: 667)
        vc.view.layoutIfNeeded()
        return vc
    }

    private func control(_ vc: UIViewController, _ id: String) -> UIButton? {
        func find(_ v: UIView) -> UIButton? {
            if let b = v as? UIButton, b.accessibilityIdentifier == id { return b }
            for s in v.subviews { if let hit = find(s) { return hit } }
            return nil
        }
        return find(vc.view)
    }

    private func tap(_ vc: UIViewController, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let b = control(vc, id) else { return XCTFail("no control \(id)", file: file, line: line) }
        b.sendActions(for: .touchUpInside)
    }

    func testTheSheetPlacesShowBelowTypeAndAboveResetAndApply() throws {
        let vc = sheet(QueueLineFilter())
        let type = try XCTUnwrap(control(vc, "queueLineFilter.type.truck")).convert(CGPoint.zero, to: vc.view).y
        let show = try XCTUnwrap(control(vc, "queueLineFilter.show.all")).convert(CGPoint.zero, to: vc.view).y
        let reset = try XCTUnwrap(control(vc, "queueLineFilter.reset")).convert(CGPoint.zero, to: vc.view).y
        XCTAssertGreaterThan(show, type)
        XCTAssertLessThan(show, reset)
        let xs = try ["all", "today", "tomorrow"].map { try XCTUnwrap(control(vc, "queueLineFilter.show.\($0)")).convert(CGPoint.zero, to: vc.view).x }
        XCTAssertEqual(xs, xs.sorted(), "All | Today Only | + Tomorrow, left to right")
        XCTAssertEqual(control(vc, "queueLineFilter.show.tomorrow")?.accessibilityTraits.contains(.selected), true, "+ Tomorrow selected by default")
        XCTAssertEqual(control(vc, "queueLineFilter.show.all")?.accessibilityTraits.contains(.selected), false)
    }

    func testOneShowChoiceAtATimeResetRestoresPlusTomorrowAndApplyAppliesAllThreeTogether() throws {
        let vc = sheet(QueueLineFilter(), stores: [bonAqua, waverly])
        var applied: [(QueueLineFilter, String)] = []
        vc.onApply = { applied.append(($0, $1)) }

        tap(vc, "queueLineFilter.show.all")
        tap(vc, "queueLineFilter.show.today")
        let selected = ["all", "today", "tomorrow"].filter { control(vc, "queueLineFilter.show.\($0)")?.accessibilityTraits.contains(.selected) == true }
        XCTAssertEqual(selected, ["today"], "only one Show option is selected")

        tap(vc, "queueLineFilter.type.truck")
        vc.tableView(UITableView(), didSelectRowAt: IndexPath(row: 1, section: 0))   // Bon Aqua
        tap(vc, "queueLineFilter.reset")
        XCTAssertEqual(control(vc, "queueLineFilter.show.tomorrow")?.accessibilityTraits.contains(.selected), true, "Reset → + Tomorrow")
        XCTAssertEqual(control(vc, "queueLineFilter.type.all")?.accessibilityTraits.contains(.selected), true, "Reset → Type All, as before")
        XCTAssertTrue(applied.isEmpty, "Reset applies nothing by itself")

        // A choice closed without Apply applies nothing (the header keeps the applied filters).
        let closed = sheet(QueueLineFilter())
        var closedApplied = 0
        closed.onApply = { _, _ in closedApplied += 1 }
        tap(closed, "queueLineFilter.show.all")
        tap(closed, "queueLineFilter.close")
        XCTAssertEqual(closedApplied, 0, "dismissing the window without Apply changes nothing")

        tap(vc, "queueLineFilter.show.all")
        tap(vc, "queueLineFilter.type.store")
        vc.tableView(UITableView(), didSelectRowAt: IndexPath(row: 2, section: 0))   // Waverly
        tap(vc, "queueLineFilter.apply")
        let (filter, name) = try XCTUnwrap(applied.last)
        XCTAssertEqual(filter, QueueLineFilter(storeUniqueId: "STO-WV", type: .store, show: .all), "Apply applies the three together")
        XCTAssertEqual(name, "Waverly")
    }
}
