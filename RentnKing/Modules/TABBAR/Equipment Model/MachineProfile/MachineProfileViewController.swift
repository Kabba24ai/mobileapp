//
//  MachineProfileViewController.swift
//  RentnKing
//
//  Created by Jigar Khatri on 18/03/25.
//
//  Equipment (light since 2026-12-18): one list with two modes.
//
//    • Rental Ready: the list, its calls and its rules are the ones it always had.
//    • Damages: the machines of Damage Management. The mode exists only while Kabba
//      says the module is on and this person may see it; otherwise Rental Ready works
//      alone, under its own name.
//
//  Category, product and search carry across the modes. Every other filter belongs to
//  its mode and is still there when a person comes back to it.
//

import UIKit

class MachineProfileViewController: UIViewController, UIGestureRecognizerDelegate {

    // Screen
    let header = EquipmentListHeader()
    private(set) lazy var tblView = LightTable(head: header)
    private let emptyView = LightEmptyView()
    private let footer = UIActivityIndicatorView(style: .medium)
    private var pill: EquipmentModePill?
    private var funnel: LightRoundButton?
    var objRefresh: UIRefreshControl?

    // Both modes
    private(set) var mode: EquipmentMode = .rentalReady
    var filters = EquipmentListFilters()
    private(set) var availability: DamageAvailability = .unknown
    private var isPanelOpen = false

    // Rental Ready
    var int_CurrentlyAssignedTick: Int = 1
    var isLoading: Bool = true
    var arrMainMachineProfileList: [MachineModel] = []
    var arrMachineProfileList: [MachineModel] = []
    var arrCategoryList: [CategoryModel] = []
    var arrStoreList: [StoreModel] = []
    /// Kabba's names; "All" is no filter.
    static let statuses = ["All", "Available", "Damaged", "Maint. Hold", "Rented", "Service Due", "Service OverDue"]
    var bool_Load: Bool = false
    var pageCount: Int = 1
    private var readyProblem: String?
    /// Which request the Rental Ready list waits for: an answer to an older one is dropped.
    private var readyQuestion = 0
    /// The shared filters the Rental Ready list on screen was asked with.
    private var readyShared: String = ""

    // Damages
    let damages = DamageListFeed()
    private var damageShared: String = ""

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .light
        view.backgroundColor = LightTheme.page
        // Also what VoiceOver and the system call this screen while the pill stands in the header.
        navigationItem.title = EquipmentMode.rentalReady.title
        LightChrome.dress(navigationItem)

        buildTable()
        buildHeader()
        damages.onChange = { [weak self] in self?.damagesChanged() }

        //RESTORE SAVED STORE FILTER
        if let savedID = UserDefaults.standard.string(forKey: "savedMachineStoreID"), !savedID.isEmpty {
            filters.storeId = savedID
            filters.storeName = UserDefaults.standard.string(forKey: "savedMachineStoreName") ?? ""
        }

        availability = DamageFeature.current
        setNavigation()
        refreshHeader()

        DispatchQueue.main.async {
            //GET CATEGORY DATA
            getCategoryList { arr_data in
                self.arrCategoryList = arr_data
                self.refreshHeader()
            }

            //GET STORE LIST DATA FROM LOCAL
            getStoreList { arr_data in
                var stores = arr_data
                // "All Stores" at the top (this screen only)
                if var allStores = StoreModel(JSON: [:]) {
                    allStores.id = 0
                    allStores.name = str.strSelectStore
                    stores.insert(allStores, at: 0)
                }
                self.arrStoreList = stores
                self.refreshHeader()
            }

            //GET DATA
            self.refreshList()
            self.checkFeature()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(refreshList), name: .refreshMachineProfileList, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(damageRecordsChanged), name: .equipmentDamageChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppUtility.PortraitMode()
        syncEquipmentWithAPI()

        //SET NAVIGAITON AND TABBAR
        self.navigationController?.setNavigationBarHidden(false, animated: animated)
        self.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        self.navigationController?.interactivePopGestureRecognizer?.delegate = self
        self.tabBarController?.tabBar.isHidden = true
        LightChrome.enter(self)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        LightChrome.leave(self)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            refreshHeader()
            tblView.reloadData()
        }
    }

    // MARK: - The header

    private func setNavigation() {
        navigationItem.hidesBackButton = true
        navigationItem.leftBarButtonItem = LightChrome.barButton(LightRoundButton.back { [weak self] in
            setupKeyboard(true)
            self?.navigationController?.popViewController(animated: true)
        })
        if funnel == nil {
            let button = LightRoundButton.funnel { [weak self] in self?.toggleFilters() }
            funnel = button
            navigationItem.rightBarButtonItem = LightChrome.barButton(button)
        }
        if availability.showsPill {
            if pill == nil {
                let new = EquipmentModePill(selected: mode)
                new.onSelect = { [weak self] in self?.select($0) }
                pill = new
            }
            pill?.select(mode)
            navigationItem.titleView = pill
        } else {
            pill = nil
            navigationItem.titleView = nil
        }
    }

    private func checkFeature() {
        DamageFeature.refresh { [weak self] answer in
            guard let self, answer != self.availability else { return }
            self.availability = answer
            if !answer.showsPill, self.mode == .damages { self.select(.rentalReady) }
            self.setNavigation()
            self.refreshHeader()
        }
    }

    func select(_ new: EquipmentMode) {
        guard new != mode, new == .rentalReady || availability.showsPill else { return }
        view.endEditing(true)
        mode = new
        isPanelOpen = false
        pill?.select(new)
        refreshHeader()
        tblView.reloadData()
        tblView.setContentOffset(CGPoint(x: 0, y: -tblView.adjustedContentInset.top), animated: false)
        // Only what both modes share can have changed while the other one was in front.
        switch new {
        case .rentalReady: if readyShared != sharedKey { reloadReady() }
        case .damages: if !damages.hasLoaded || damageShared != sharedKey { reloadDamages() }
        }
        refreshState()
    }

    private var sharedKey: String {
        [filters.search, filters.category?.value ?? "", filters.product.map { String($0.id) } ?? ""].joined(separator: "|")
    }

    private var canListAll: Bool { availability.options?.canListAllEquipment ?? false }

    // MARK: - Rental Ready: the list

    @objc func refreshList() {
        self.pageCount = 1
        readyProblem = nil
        readyShared = "||"      // this call knows no search, category or product
        readyQuestion += 1
        let mine = readyQuestion
        //GET Equipment LIST DATA
        // Parse the equipment cache OFF the main thread (it maps many heavy MachineModel
        // objects); update the UI back on main. This stops the screen from freezing while
        // opening; the wait sign covers the brief wait.
        let store = filters.storeId
        DispatchQueue.global(qos: .userInitiated).async {
            getEquipmentList(strType: "RentalReady", strstoreid: store, failure: { [weak self] in
                DispatchQueue.main.async { self?.readyFailed(mine) }
            }) { arr_data in
                DispatchQueue.main.async {
                    guard mine == self.readyQuestion else { return }
                    self.isLoading = false
                    self.objRefresh?.endRefreshing()
                    self.sortData(arr_machine: arr_data)
                }
            }
        }
    }

    func sortData(arr_machine: [MachineModel]) {
        if self.pageCount == 1 {
            self.arrMachineProfileList = arr_machine
        } else {
            self.arrMachineProfileList.append(contentsOf: arr_machine)
        }
        self.arrMainMachineProfileList = self.arrMachineProfileList
        self.setTheView()
    }

    func setTheView() {
        isLoading = false
        stopAnimatingView()
        refreshState()
        if mode == .rentalReady { tblView.reloadData() }
    }

    func callAPI() {
        self.objRefresh?.isUserInteractionEnabled = true
        readyProblem = nil
        readyShared = sharedKey
        readyQuestion += 1
        let mine = readyQuestion

        //GET Equipment LIST DATA
        getFilterEquipmentList(strType: "RentalReady", str_search: filters.search, str_store_id: filters.storeId, int_assigned: self.int_CurrentlyAssignedTick, str_category: filters.category(for: .rentalReady)?.value ?? "", str_status: filters.status, str_product: filters.product(for: .rentalReady)?.uniqueId, pageCount: self.pageCount, failure: { [weak self] in
            DispatchQueue.main.async { self?.readyFailed(mine) }
        }) { arr_data in
            guard mine == self.readyQuestion else { return }
            if self.pageCount == 1 {
                self.arrMachineProfileList = []
            }
            self.stopAnimatingView()
            self.isLoading = false
            self.objRefresh?.endRefreshing()
            self.objRefresh?.isUserInteractionEnabled = true
            self.sortData(arr_machine: arr_data)

            // Pagination Control
            if arr_data.count >= Int(Application.PageOrderLimit) {
                self.bool_Load = false
                self.pageCount += 1
            } else {
                self.bool_Load = true
            }
        }
    }

    private func readyFailed(_ question: Int) {
        guard question == readyQuestion else { return }
        isLoading = false
        objRefresh?.endRefreshing()
        objRefresh?.isUserInteractionEnabled = true
        readyProblem = "Kabba did not answer. Check the connection."
        setTheView()
    }

    /// The first page again, with the filters as they are now.
    private func reloadReady() {
        self.isLoading = true
        self.arrMachineProfileList = []
        self.tblView.reloadData()
        self.objRefresh?.isUserInteractionEnabled = false
        self.pageCount = 1
        refreshState()
        self.callAPI()
    }

    // MARK: - Damages: the list

    private func reloadDamages(keeping: Bool = false) {
        damageShared = sharedKey
        damages.load(filters, canListAll: canListAll, keeping: keeping)
    }

    private func damagesChanged() {
        guard mode == .damages else { return }
        if !damages.isLoading { objRefresh?.endRefreshing() }
        if damages.isLoading && !damages.units.isEmpty { startAnimatingView() } else { stopAnimatingView() }
        refreshHeader()
        refreshState()
        tblView.reloadData()
    }

    /// A machine was changed on its own screen: the list asks again, without leaving the place.
    @objc private func damageRecordsChanged() {
        if damages.hasLoaded { reloadDamages(keeping: true) }
        refreshReady()
    }

    /// The same question again. With something chosen the plain list would not be the answer.
    private func refreshReady() {
        guard filters.isActive(.rentalReady) || !filters.search.isEmpty || int_CurrentlyAssignedTick == 0 else { return refreshList() }
        pageCount = 1
        callAPI()
    }

    // MARK: - What a person chooses

    private func toggleFilters() {
        view.endEditing(true)
        isPanelOpen.toggle()
        refreshHeader()
        if isPanelOpen {
            tblView.setContentOffset(CGPoint(x: 0, y: -tblView.adjustedContentInset.top), animated: true)
            UIAccessibility.post(notification: .layoutChanged, argument: header.panel)
        }
    }

    private func applyFilters() {
        // What stands in the search field counts, also when Search was not pressed.
        filters.search = header.search.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        refreshHeader()
        switch mode {
        case .rentalReady: reloadReady()
        case .damages: reloadDamages()
        }
    }

    private func chooseCategory() {
        view.endEditing(true)
        // Damages sends its own list ("No category" included); Rental Ready keeps the one it always had.
        let choices: [EquipmentListFilters.Choice] = mode == .damages
            ? (availability.options?.filters.categories ?? []).map { .init(value: $0.value, label: $0.label) }
            : arrCategoryList.filter { ($0.id ?? 0) != 0 }.map { .init(value: "\($0.id ?? 0)", label: $0.name?.capitalized ?? "") }
        pick("Category", all: "All categories", choices.map(\.label), selected: choices.firstIndex { $0.value == filters.category?.value }) { [weak self] index in
            guard let self else { return }
            self.filters.choose(category: index.map { choices[$0] }, products: self.availability.options?.filters.products ?? [])
            self.applyFilters()
        }
    }

    private func chooseProduct() {
        let products = selectableProducts
        pick("Product", all: "All products", products.map(\.name), selected: products.firstIndex { $0.id == filters.product?.id }) { [weak self] index in
            self?.filters.product = index.map { .init(id: products[$0].id, uniqueId: products[$0].uniqueId, name: products[$0].name) }
            self?.isPanelOpen = false
            self?.applyFilters()
        }
    }

    private func chooseStore() {
        let stores = arrStoreList.filter { ($0.id ?? 0) != 0 }
        pick("Store", all: str.strSelectStore, stores.map { $0.name ?? "" }, selected: stores.firstIndex { "\($0.id ?? 0)" == filters.storeId }) { [weak self] index in
            guard let self else { return }
            self.filters.storeId = index.map { "\(stores[$0].id ?? 0)" } ?? ""
            self.filters.storeName = index.map { stores[$0].name ?? "" } ?? ""
            self.rememberStore()
            self.applyFilters()
        }
    }

    private func chooseStatus() {
        let statuses = Self.statuses.dropFirst().map { $0 }
        pick("Status", all: "All", statuses.map(Self.statusLabel), selected: statuses.firstIndex(of: filters.status)) { [weak self] index in
            self?.filters.status = index.map { statuses[$0] } ?? "All"
            self?.applyFilters()
        }
    }

    private func chooseDamageLocation() {
        let choices = availability.options?.filters.locations ?? []
        pick("Location", all: "All locations", choices.map(\.label), selected: choices.firstIndex { $0.value == filters.damageLocation?.value }) { [weak self] index in
            self?.filters.damageLocation = index.map { .init(value: choices[$0].value, label: choices[$0].label) }
            self?.applyFilters()
        }
    }

    private func chooseDamageStatus() {
        let choices = availability.options?.filters.statuses ?? []
        pick("Status", all: "All", choices.map(\.label), selected: choices.firstIndex { $0.value == filters.damageStatus?.value }) { [weak self] index in
            self?.filters.damageStatus = index.map { .init(value: choices[$0].value, label: choices[$0].label) }
            self?.applyFilters()
        }
    }

    /// A list whose first row means "no filter": nil.
    private func pick(_ title: String, all: String, _ names: [String], selected: Int?, _ done: @escaping (Int?) -> Void) {
        LightPicker.present(from: self, title: title, items: ([all] + names).map { LightPickerItem(title: $0) }, selected: selected.map { $0 + 1 } ?? 0) { index in
            done(index == 0 ? nil : index - 1)
        }
    }

    private func resetFilters() {
        filters.reset(mode)
        header.search.text = ""
        if mode == .rentalReady { rememberStore() }
        applyFilters()
    }

    private func rememberStore() {
        if filters.storeId.isEmpty || filters.storeId == "0" {
            UserDefaults.standard.removeObject(forKey: "savedMachineStoreID")
            UserDefaults.standard.removeObject(forKey: "savedMachineStoreName")
        } else {
            UserDefaults.standard.set(filters.storeId, forKey: "savedMachineStoreID")
            UserDefaults.standard.set(filters.storeName, forKey: "savedMachineStoreName")
        }
    }

    private static func statusLabel(_ status: String) -> String { status == "Service OverDue" ? "Service Overdue" : status }

    /// Rental Ready can filter by product only where Kabba names the product's unique id.
    private var selectableProducts: [DamageProductOption] {
        let products = availability.options?.filters.products(inCategory: filters.category?.value) ?? []
        return mode == .damages ? products : products.filter { !($0.uniqueId ?? "").isEmpty }
    }

    private var offersProduct: Bool {
        guard let products = availability.options?.filters.products else { return false }
        return mode == .damages ? !products.isEmpty : products.contains { !($0.uniqueId ?? "").isEmpty }
    }


    private func toggleAssigned() {
        int_CurrentlyAssignedTick = int_CurrentlyAssignedTick == 1 ? 0 : 1
        refreshHeader()
        //GET Equipment LIST DATA
        reloadReady()
    }
}

// MARK: - Building the screen

extension MachineProfileViewController {

    private func buildTable() {
        tblView.dataSource = self
        tblView.delegate = self
        tblView.keyboardDismissMode = .onDrag
        tblView.estimatedRowHeight = 112
        tblView.accessibilityIdentifier = "equipment.list"
        tblView.register(EquipmentCardCell.self, forCellReuseIdentifier: EquipmentCardCell.reuse)
        tblView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tblView)
        NSLayoutConstraint.activate([
            tblView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tblView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tblView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tblView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let refresh = UIRefreshControl()
        refresh.tintColor = LightTheme.teal
        refresh.addTarget(self, action: #selector(pulled), for: .valueChanged)
        tblView.refreshControl = refresh
        objRefresh = refresh

        footer.color = LightTheme.teal
        footer.hidesWhenStopped = true
    }

    private func buildHeader() {
        header.search.delegate = self
        header.onAssigned = { [weak self] in self?.toggleAssigned() }
        header.onScope = { [weak self] all in
            guard let self, self.filters.allEquipment != all else { return }
            self.filters.allEquipment = all
            self.applyFilters()
        }
        header.onBilling = { [weak self] in
            self?.filters.toggleBillingNeeded()
            self?.applyFilters()
        }
    }

    /// What stands above the cards, for the mode in front.
    private func refreshHeader() {
        let isDamages = mode == .damages, options = availability.options, seesBilling = options?.can.billing ?? false
        funnel?.isOn = isPanelOpen || filters.isActive(mode)
        funnel?.accessibilityValue = filters.summary(mode).map { "On: \($0)" } ?? "Nothing chosen"

        header.placeSearch(inPanel: isDamages)
        header.panel.isHidden = !isPanelOpen
        if isPanelOpen {
            var choices: [EquipmentFilterPanel.Choice] = [
                .init(name: "Category", value: filters.category(for: mode)?.label ?? "All categories", isChosen: filters.category(for: mode) != nil, identifier: "equipment.filter.category") { [weak self] in self?.chooseCategory() },
            ]
            if offersProduct {
                choices.append(.init(name: "Product", value: filters.product(for: mode)?.name ?? "All products", isChosen: filters.product(for: mode) != nil, identifier: "equipment.filter.product") { [weak self] in self?.chooseProduct() })
            }
            if isDamages {
                choices.append(.init(name: "Location", value: filters.damageLocation?.label ?? "All locations", isChosen: filters.damageLocation != nil, identifier: "equipment.filter.location") { [weak self] in self?.chooseDamageLocation() })
                choices.append(.init(name: "Status", value: filters.damageStatus?.label ?? "All", isChosen: filters.damageStatus != nil, identifier: "equipment.filter.status") { [weak self] in self?.chooseDamageStatus() })
            } else {
                let hasStore = !filters.storeId.isEmpty && filters.storeId != "0"
                choices.append(.init(name: "Store", value: hasStore ? filters.storeName : str.strSelectStore, isChosen: hasStore, identifier: "equipment.filter.store") { [weak self] in self?.chooseStore() })
                choices.append(.init(name: "Status", value: Self.statusLabel(filters.status), isChosen: filters.status != "All", identifier: "equipment.filter.status") { [weak self] in self?.chooseStatus() })
            }
            header.panel.show(choices, search: isDamages ? header.search : nil, payment: isDamages && seesBilling ? filters.paymentOutstanding : nil, onPayment: { [weak self] in
                self?.filters.togglePaymentOutstanding()
                self?.applyFilters()
            }, onReset: { [weak self] in self?.resetFilters() })
        }
        let chosen = filters.summary(mode)
        header.summary.text = chosen.map { "\($0) · filter active" }
        header.summary.isHidden = chosen == nil

        header.assigned.isHidden = isDamages
        header.assigned.isOn = int_CurrentlyAssignedTick == 1

        header.scope.isHidden = !isDamages || !canListAll
        header.allEquipment.isOn = filters.allEquipment
        header.damagedOnly.isOn = !filters.allEquipment
        header.billing.isHidden = !isDamages || !seesBilling
        header.billing.isOn = filters.billingNeeded
        header.billing.set(title: "Customer Billing Needed"
            + (damages.counts?.tiles?.billing?.needed.map { " · \($0)" } ?? "")
            + (filters.billingNeeded ? " · Selected (tap to clear)" : ""))
        tblView.headChanged()
    }

    /// Waiting, nothing found, or a problem: below the header, never over it.
    private func refreshState() {
        let isDamages = mode == .damages
        let waiting = isDamages ? damages.isLoading && damages.units.isEmpty : isLoading
        let count = isDamages ? damages.units.count : arrMachineProfileList.count
        let problem = isDamages ? damages.problem : readyProblem

        if count > 0, let problem {
            header.problem.label.text = problem + " This list may be out of date."
            header.problem.isHidden = false
        } else {
            header.problem.isHidden = true
        }

        if waiting || count > 0 {
            emptyView.show(nil)
        } else if let problem {
            emptyView.show(problem) { [weak self] in self?.pulled() }
        } else {
            emptyView.show("No matching equipment.")
        }

        let below = UIView()
        if waiting {
            footer.startAnimating()
            let label = UILabel.light("Loading equipment…", size: 14, color: LightTheme.secondaryText)
            let stack = UIStackView.light([footer, label], spacing: 8, alignment: .center)
            stack.pin(to: below, insets: UIEdgeInsets(top: 24, left: 20, bottom: 24, right: 20))
        } else if !emptyView.isHidden {
            emptyView.pin(to: below)
        } else {
            footer.pin(to: below, insets: UIEdgeInsets(top: 4, left: 0, bottom: 16, right: 0))
        }
        let width = max(tblView.bounds.width, 1)
        let height = below.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
        below.frame = CGRect(x: 0, y: 0, width: width, height: height)
        tblView.tableFooterView = below
        tblView.headChanged()
    }

    func startAnimatingView() { footer.startAnimating() }

    func stopAnimatingView() { if !isLoading || mode == .damages { footer.stopAnimating() } }

    @objc private func pulled() {
        switch mode {
        case .rentalReady: refreshReady()
        case .damages: reloadDamages(keeping: !damages.units.isEmpty)
        }
        checkFeature()
    }
}

// MARK: - Search

extension MachineProfileViewController: UITextFieldDelegate {

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        applyFilters()
        return true
    }

    func textFieldShouldClear(_ textField: UITextField) -> Bool {
        DispatchQueue.main.async { self.applyFilters() }
        return true
    }
}

// MARK: - The cards

extension MachineProfileViewController: UITableViewDelegate, UITableViewDataSource {

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView == tblView, scrollView.contentOffset.y > 0 else { return }
        guard scrollView.contentOffset.y > scrollView.contentSize.height - scrollView.frame.size.height - 50 else { return }
        switch mode {
        case .rentalReady:
            if !bool_Load, !isLoading, header.search.text?.isEmpty == true {
                bool_Load = true
                startAnimatingView()
                self.callAPI()
            }
        case .damages:
            if damages.hasMore, damages.problem == nil { damages.loadMore(filters, canListAll: canListAll) }
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch mode {
        case .rentalReady: return isLoading ? 0 : arrMachineProfileList.count
        case .damages: return damages.units.count
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: EquipmentCardCell.reuse, for: indexPath)
        (cell as? EquipmentCardCell)?.show(mode == .damages ? EquipmentCard(damages.units[indexPath.row]) : EquipmentCard(arrMachineProfileList[indexPath.row]))
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        view.endEditing(true)
        switch mode {
        case .damages:
            guard indexPath.row < damages.units.count else { return }
            open(damages.units[indexPath.row])
        case .rentalReady:
            guard indexPath.row < arrMachineProfileList.count else { return }
            open(arrMachineProfileList[indexPath.row])
        }
    }

    private func open(_ unit: DamageUnit) {
        guard let details = MachineDetailsViewController.make() else { return }
        details.strID = unit.uniqueId
        details.strTitleName = "\(unit.name) (\(unit.equipmentId))"
        details.damageUnit = unit
        details.mode = .damages
        details.onMode = { [weak self] in self?.select($0) }
        navigationController?.pushViewController(details, animated: true)
    }

    private func open(_ machine: MachineModel) {
        // Without Damages there is nothing to open for a rented machine, so the app says why, as before.
        if machine.current_status == "Rented", machine.current_order_unique_id != "", !availability.showsPill {
            let order = formattedOrderID(machine.current_order_id)
            LightAlert.show(on: self, message: RentedMachine.explanation(name: machine.equipment_name ?? "", code: machine.equipment_id ?? "", order: order), actions: [
                .init(title: str.no),
                .init(title: str.moveToOrder) { [weak self] in RentedMachine.openOrder(machine, from: self?.navigationController) },
            ])
            return
        }

        guard let details = MachineDetailsViewController.make() else { return }
        details.objRentalReadyData = machine
        details.strID = machine.unique_id ?? ""
        details.strTitleName = "\(machine.equipment_name ?? "") (\(machine.equipment_id ?? ""))"
        details.arrRentalReady = machine.arrAnswerRentalCheckList ?? []
        details.onMode = { [weak self] in self?.select($0) }
        navigationController?.pushViewController(details, animated: true)
    }
}

/// What the app says and does about a machine that is out on rent.
enum RentedMachine {

    static func explanation(name: String, code: String, order: String) -> String {
        "This \(name) - ID: \(code) is currently Rented and cannot be updated in the Rental Ready system.\n\nIf the rental is completed, please update the order to close out the rental → \(order)"
    }

    /// The order to open; empty when Kabba names none.
    static func orderUniqueId(_ machine: MachineModel) -> String {
        machine.current_order_unique_id.isEmpty ? machine.location_order_unique_id : machine.current_order_unique_id
    }

    static func openOrder(_ machine: MachineModel, from navigation: UINavigationController?) {
        let storyBoard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
        guard let order = storyBoard.instantiateViewController(withIdentifier: "OrderDetailsViewController") as? OrderDetailsViewController else { return }
        order.strOrderUniqueId = orderUniqueId(machine)
        order.strOrderID = formattedOrderID(machine.current_order_id)
        navigation?.pushViewController(order, animated: true)
    }
}

extension EquipmentCard {

    init(_ machine: MachineModel) {
        let status = machine.current_status
        let rented = status == "Rented" && machine.current_order_id > 0
        self.init(code: machine.equipment_id ?? "",
                  date: machine.current_status_changed_at,
                  name: machine.equipment_name ?? "",
                  detail: [machine.objProductCategory?.title, machine.equipment_store?.name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                  badges: status.isEmpty ? [] : [.init(text: status, tone: .status(status))],
                  note: rented ? "Order ID: \(formattedOrderID(machine.current_order_id))" : nil)
    }

    init(_ unit: DamageUnit) {
        var badges: [Badge] = []
        if let bucket = unit.bucket { badges.append(.init(text: bucket.label, tone: .bucket(bucket.value))) }
        if let status = unit.status { badges.append(.init(text: status.label, tone: .status(status.label))) }
        let needed = unit.billing?.needed ?? false, unpaid = unit.billing?.paymentOutstanding ?? false
        self.init(code: unit.equipmentId, name: unit.name,
                  detail: [unit.category?.name, unit.location.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                  badges: badges,
                  billing: needed ? "Customer Billing Needed" : (unpaid ? "Payment outstanding" : nil),
                  note: unit.headline?.summary)
    }
}

extension Notification.Name {
    /// Something about a machine's damage was saved on Kabba from this phone.
    static let equipmentDamageChanged = Notification.Name("equipmentDamageChanged")
}
