//
//  QueueLineViewController.swift
//  RentnKing
//
//  Queue Line — yard staging board (DESIGN ONLY).
//  Uses the app's dark theme + standard navigation header (like the Schedule screen).
//  No data / networking / logic wired yet — static sample UI only.
//

import UIKit

final class QueueLineViewController: UIViewController, UIGestureRecognizerDelegate {

    // MARK: - Palette (app dark theme)
    private enum Palette {
        static let page     = UIColor.background
        static let laneBG   = UIColor(hex: 0x0E141C)
        static let card     = UIColor(hex: 0x141C26)
        static let border   = UIColor(hex: 0x2A3542)
        static let ink      = UIColor.primary
        static let subtle   = UIColor(hex: 0x9AA4B2)
        static let cyan     = UIColor.secondary
        static let amber    = UIColor.secondaryText
        static let blue     = UIColor(hex: 0x1B6EC2)
        static let green    = UIColor(hex: 0x1FA155)
        static let red      = UIColor(hex: 0xC0392B)
        static let grayHead = UIColor(hex: 0x334155)
        static let navyBar  = UIColor(hex: 0x22303F)
    }

    private let headerStack = UIStackView()   // fixed header (tabs + day filter) — does NOT scroll
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    // Segmented tabs (Pending / Staged / Completed)
    private let tabTitles = ["Pending", "Staged", "Completed"]
    private var tabButtons: [UIButton] = []
    private var laneContents: [UIView] = []
    private var selectedTab = 0

    // Data
    var arrQueueLine: [QueueLineModel] = []

    // Phase 4 — local sync state overlaid on the server/cached items (Pending Sync / Sync Issue),
    // plus the freshness line that tells server-confirmed data from a saved list.
    private var syncOverlay = QueueLineLocalOverlay()
    // Assembly Review (2026-09-14): this phone's durable availability confirmations,
    // so a Not Available demotes a card BEFORE Laravel confirms (grouping itself is the server's).
    private var assemblyOverlay = AssemblyLocalOverlay()
    private let freshnessLabel = UILabel()
    private var syncObserver: NSObjectProtocol?

    // Shimmer skeleton shown while the first load is in progress (same Placeholder lib as Dispatch).
    private let queuePlaceholder = Placeholder()
    private var isShowingSkeleton = false

    // Day filter (single-select)
    private let dayTitles = ["Today", "Tomorrow", "All"]
    private var dayChips: [UIButton] = []

    // Update button (2026-09-13): a tap is acknowledged on the button itself BEFORE the
    // checklist push starts, and only ONE navigation can be in flight — rapid taps during
    // the push delay can never open the Delivery Checklist twice.
    private var isOpeningChecklist = false
    private weak var inFlightUpdateButton: QueueLineUpdateButton?

    // Order links (MOBILE-QUALITY-01, item 07): where the board was when an order was opened
    // from it — restored on the re-render that follows the return, for the same tab.
    private var scrollToRestore: (tab: Int, offset: CGPoint)?
    /// One Order Details at a time from a card (a double tap never pushes it twice).
    private var isOpeningOrder = false

    // Filters (2026-09-13): Delivery Store is sticky (UserDefaults), Type is per visit.
    // Applied at render time over the ONE cached feed — never a second feed per store.
    private var filter = QueueLineFilter()
    private var filterStoreName = QueueLineStoreMemory.allName
    private var storeCatalog: [QueueLineFilterStore] = []
    private var didLoadStoreCatalog = false
    private let storeFilterLabel = UILabel()
    private let showFilterLabel = UILabel()
    private let typeFilterLabel = UILabel()
    // The three filters on one row where they fit, else Store on the first line and
    // Show | Type on the second (decided from the labels' own widths in viewDidLayoutSubviews).
    private let filterRow = UIStackView()
    private let filterRowFirstSeparator = UILabel()
    /// Shown only when this Kabba served its original list for All or Today Only.
    private let showNoticeLabel = UILabel()
    /// Only the newest load renders (Show switches start a new one).
    private var loadSerial = 0
    /// The board's server read for a Show window (hosted tests inject; production calls the API).
    var queueLineRequest: ((QueueLineShowFilter, @escaping (Bool) -> Void) -> Void)?

    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = Palette.page
        setupScaffold()

        // FIXED HEADER (does not scroll): active filters, then Pending / Staged / Completed tabs.
        restoreRememberedStore()
        headerStack.addArrangedSubview(buildFilterLine())
        headerStack.setCustomSpacing(10, after: headerStack.arrangedSubviews.last!)
        headerStack.addArrangedSubview(buildTabs())

        // Freshness line (Phase 4): "Updated just now" / "Offline · showing the list saved at 10:42 AM".
        freshnessLabel.font = .systemFont(ofSize: 12, weight: .medium)
        freshnessLabel.textColor = Palette.subtle
        freshnessLabel.numberOfLines = 1
        freshnessLabel.textAlignment = .center
        headerStack.addArrangedSubview(freshnessLabel)
        headerStack.setCustomSpacing(6, after: freshnessLabel)
        updateFreshnessLine()

        // The employee scrolling takes over: a pending restore never jumps them back.
        scrollView.panGestureRecognizer.addTarget(self, action: #selector(boardWasScrolled(_:)))

        // Re-render when a queued staging command changes state (synced, needs attention…).
        syncObserver = NotificationCenter.default.addObserver(forName: .kabbaSyncQueueChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self = self, !self.arrQueueLine.isEmpty else { return }
            self.renderLanes()
        }

        // Show the first tab (Pending) as selected immediately — before data loads — instead
        // of leaving all three tabs looking unselected during the shimmer.
        selectTab(selectedTab)
    }

    deinit {
        if let observer = syncObserver { NotificationCenter.default.removeObserver(observer) }
    }

    private func updateFreshnessLine() {
        // Pending changes = staging Saves still syncing + availability / grouping decisions still syncing.
        // Freshness is the shown window's own (each Show window is its own server list).
        let scope = filter.show.storageScope
        freshnessLabel.text = KabbaQueueLineSync.freshnessLine(pendingCount: syncOverlay.pendingStage.count + assemblyOverlay.pendingCount,
                                                               scope: scope)
        freshnessLabel.textColor = KabbaQueueLineSync.lastRefreshFailed(scope: scope) ? Palette.amber : Palette.subtle
        refreshShowNotice()
    }

    // MARK: - Data
    private func loadQueueLine() {
        // Show (1.0.32): the window chosen NOW decides which saved list and which server list
        // this load reads. A load started for another window (the employee switched Show while
        // it was out) never renders: its cards would sit under the wrong heading.
        let show = filter.show
        loadSerial += 1
        let serial = loadSerial

        // Parse the cached list OFF the main thread, then render on main — but only if it has
        // content, so an empty cache doesn't replace the shimmer skeleton with an empty state
        // before the API returns.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let cached = self.getQueueLineData(show: show)
            DispatchQueue.main.async {
                guard serial == self.loadSerial else { return }
                self.arrQueueLine = cached
                if !cached.isEmpty {
                    self.restoreRememberedStore()
                    self.renderLanes()
                }
            }
        }

        // On API completion (success or failure) render the latest persisted data. This hides
        // the skeleton and shows the genuine empty state only once we've actually heard back.
        let request = queueLineRequest ?? { [weak self] show, done in self?.callQueueLineAPI(show: show, completion: done) }
        request(show) { [weak self] _ in
            guard let self = self else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                let fresh = self.getQueueLineData(show: show)
                DispatchQueue.main.async {
                    guard serial == self.loadSerial else { return }
                    self.arrQueueLine = fresh
                    self.restoreRememberedStore()
                    self.renderLanes()
                    self.scrollToRestore = nil   // the refreshed list is in place; the employee scrolls from here
                }
            }
        }
    }

    /// Splits items into the three lanes and rebuilds the scrolling content.
    func renderLanes() {
        hideSkeletonLoading()   // stop the shimmer before showing real cards
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        laneContents.removeAll()

        // Local-first overlay (checklist-driven staging, 2026-09): lane
        // membership = server truth ∨ durable local checklist evidence. A
        // complete checklist Save moves the card to Staged NOW; a signed
        // completion moves it to Completed NOW — and a stale feed replace can
        // never reinsert it, because the evidence outlives the feed. Server
        // truth is never overwritten in the cache; this is display-time only.
        syncOverlay = KabbaQueueLineSync.overlay()
        assemblyOverlay = KabbaAssemblySync.overlay()
        updateFreshnessLine()

        // Assembly Review (2026-09-14): ONE card per Queue Line entity (a dependent
        // assembly or a line on its own — the server's derived key). The
        // lane is the assembly's DERIVED stage — its least-advanced visible
        // member — so a bundle never moves to Staged because one member's
        // checklist was saved, and a split-out member classifies on its own.
        // Store AND Type apply per member, over the complete feed.
        let visible = filter.apply(arrQueueLine)
        let groups = QueueLineBoardAssembly.groups(visible, queue: syncOverlay, assembly: assemblyOverlay)
        let pendingItems   = groups.filter { $0.lane == "pending" }
        let stagedItems    = groups.filter { $0.lane == "staged" }
        let completedItems = groups.filter { $0.lane == "completed" }

        let pending = makeLaneContent(cards(for: pendingItems,
            empty: filter.emptyMessage(lane: "pending", storeName: filterStoreName)
                ?? "Nothing pending — every machine has a completed, saved Delivery Checklist."))
        let staged = makeLaneContent(cards(for: stagedItems,
            empty: filter.emptyMessage(lane: "staged", storeName: filterStoreName)
                ?? "Nothing staged yet. Open a Pending card's Delivery Checklist, complete it, and Save to stage the machine."))
        let completed = makeLaneContent(cards(for: completedItems,
            empty: filter.emptyMessage(lane: "completed today", storeName: filterStoreName)
                ?? "Nothing has left the yard yet today."))

        laneContents = [pending, staged, completed]
        laneContents.forEach { contentStack.addArrangedSubview($0) }
        selectTab(selectedTab)
        restoreScrollIfNeeded()
    }

    /// Back from an order opened on this board: the same tab, at the same place (clamped to
    /// what the refreshed list now holds). Filters and the store are the screen's own state
    /// and never changed.
    private func restoreScrollIfNeeded() {
        guard let restore = scrollToRestore, restore.tab == selectedTab else { return }
        view.layoutIfNeeded()
        let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom)
        let y = min(max(restore.offset.y, -scrollView.adjustedContentInset.top), maxY)
        scrollView.setContentOffset(CGPoint(x: restore.offset.x, y: y), animated: false)
    }

    // MARK: - Shimmer skeleton (loading placeholder)

    /// Fills the board with shimmering skeleton cards while the first load runs.
    private func showSkeletonLoading() {
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        queuePlaceholder.remove()

        var boxes: [UIView] = []
        for _ in 0..<6 {
            contentStack.addArrangedSubview(makeSkeletonCard(collecting: &boxes))
        }
        isShowingSkeleton = true

        // Register + animate once the boxes have real frames (the shield is sized from bounds).
        view.layoutIfNeeded()
        queuePlaceholder.register(boxes)
        queuePlaceholder.startAnimation()
    }

    private func hideSkeletonLoading() {
        guard isShowingSkeleton else { return }
        isShowingSkeleton = false
        queuePlaceholder.remove()
    }

    /// One skeleton card that mirrors the real card layout; collects its shimmer boxes.
    private func makeSkeletonCard(collecting boxes: inout [UIView]) -> UIView {
        func box(_ w: CGFloat, _ h: CGFloat) -> UIView {
            let v = UIView()
            v.backgroundColor = Palette.card
            v.layer.cornerRadius = 5
            v.translatesAutoresizingMaskIntoConstraints = false
            v.heightAnchor.constraint(equalToConstant: h).isActive = true
            v.widthAnchor.constraint(equalToConstant: w).isActive = true
            boxes.append(v)
            return v
        }

        // Header: id + customer ........ Update button
        let header = UIStackView(arrangedSubviews: [box(56, 14), box(130, 18), UIView(), box(84, 34)])
        header.axis = .horizontal; header.spacing = 8; header.alignment = .center

        // Machine row: image + (name / code / badge)
        let info = UIStackView(arrangedSubviews: [box(170, 18), box(120, 13), box(90, 22)])
        info.axis = .vertical; info.spacing = 8; info.alignment = .leading
        let machineRow = UIStackView(arrangedSubviews: [box(64, 64), info, UIView()])
        machineRow.axis = .horizontal; machineRow.spacing = 12; machineRow.alignment = .top

        // Footer: store ........ time
        let footer = UIStackView(arrangedSubviews: [box(150, 14), UIView(), box(120, 14)])
        footer.axis = .horizontal; footer.spacing = 8; footer.alignment = .center

        let stack = UIStackView(arrangedSubviews: [header, machineRow, footer])
        stack.axis = .vertical; stack.spacing = 12
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 4, left: 0, bottom: 14, right: 0)

        let line = UIView(); line.backgroundColor = Palette.border
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true

        let card = UIStackView(arrangedSubviews: [stack, line])
        card.axis = .vertical
        return card
    }

    private func cards(for groups: [QueueLineBoardGroup], empty: String) -> [UIView] {
        guard !groups.isEmpty else { return [makeEmptyState(empty)] }
        return groups.map { makeCard(for: $0) }
    }

    // MARK: - Update → Assembly Review → the ONE Delivery Checklist
    //
    // Assembly Review (2026-09-13): a card's single Update action — for Pending
    // AND Staged assemblies, single-member ones included — opens the order's
    // Assembly Review, where every member's unit, ordered Product Options,
    // availability and checklist state sit together. Each member's "Continue to
    // Checklist" opens the SAME main Delivery Checklist every other entry point
    // uses; a 100%-complete checklist + Save is still the only road to Staged.
    @objc private func updateTapped(_ sender: QueueLineUpdateButton) {
        guard let item = sender.item, !isOpeningChecklist else { return }
        isOpeningChecklist = true
        inFlightUpdateButton = sender
        // Acknowledge the tap NOW (solid → hollow, disabled) …
        sender.beginLoading()
        // … and let that frame render before the push begins.
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if !self.openAssemblyReview(for: item) {
                self.finishOpeningChecklist()
            }
        }
    }

    /// Opens the order's Assembly Review focused on the tapped member. Returns
    /// false when nothing could be pushed so the caller can re-arm the button.
    @discardableResult
    private func openAssemblyReview(for item: QueueLineModel) -> Bool {
        ChecklistEntry.openAssemblyReview(on: self.navigationController,
                                          orderUniqueId: item.itemOrderUniqueId,
                                          orderNumber: item.order_number ?? "",
                                          focusOrderProductUniqueId: item.itemOrderProductUniqueId,
                                          focusAssemblyKey: item.assemblyKey,
                                          origin: .queueLine) != nil
    }

    /// Clears the in-flight state — also on every return to this screen.
    private func finishOpeningChecklist() {
        inFlightUpdateButton?.reset()
        inFlightUpdateButton = nil
        isOpeningChecklist = false
    }

    @objc private func boardWasScrolled(_ pan: UIPanGestureRecognizer) {
        if pan.state == .began { scrollToRestore = nil }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        finishOpeningChecklist()   // back on the board: the Update button is tappable again
        isOpeningOrder = false     // … and so are the order links
        AppUtility.PortraitMode()
        self.view.backgroundColor = Palette.page
        setNeedsStatusBarAppearanceUpdate()

        self.navigationController?.setNavigationBarHidden(false, animated: animated)
        self.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        self.navigationController?.interactivePopGestureRecognizer?.delegate = self
        self.tabBarController?.tabBar.isHidden = true

        configureNavigationBar()

        // Show the shimmer skeleton NOW (cheap to build) so it's visible instantly with the
        // transition — the heavy data parsing still happens off-main in viewDidAppear.
        if arrQueueLine.isEmpty {
            showSkeletonLoading()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Heavy cache parsing runs AFTER the push animation so navigation feels instant.
        loadQueueLine()             // parses cache off-main, then renders + refreshes from API
        loadStoreCatalogOnce()      // active stores for the filter sheet + remembered-store validation
    }

    // MARK: - Filters

    /// App-standard header (back + filter), like the Orders screen: the filter icon
    /// carries the badge while a Store or Type filter narrows the board.
    private func configureNavigationBar() {
        setNavigationBarForButtons(controller: self, title: "Queue Line", isTransperent: true,
                                   hideShadowImage: true, leftIcon: "icon_back",
                                   rightIcon: ["icon_Filter"], isFilter: filter.isActive) { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        } rightActionHandler: { [weak self] _, _ in
            self?.openFilterSheet()
        }
    }

    private func openFilterSheet() {
        let sheet = QueueLineFilterViewController()
        sheet.filter = filter
        sheet.stores = storeCatalog
        sheet.onApply = { [weak self] chosen, storeName in self?.applyFilter(chosen, storeName: storeName) }
        present(sheet, animated: false) { sheet.showPopup() }
    }

    /// Applies a choice from the sheet: the Store is remembered (All included), Type and
    /// Show are not; the line, the icon badge and the lanes all follow at once.
    func applyFilter(_ chosen: QueueLineFilter, storeName: String) {
        let windowChanged = chosen.show != filter.show
        filter = chosen
        filterStoreName = chosen.storeUniqueId == nil ? QueueLineStoreMemory.allName : storeName
        QueueLineStoreMemory.remember(storeUniqueId: chosen.storeUniqueId, name: filterStoreName)
        refreshFilterLine()
        configureNavigationBar()
        if windowChanged {
            // Another Show window is another server list: load it (its saved copy first), and
            // never leave the previous window's cards under the new heading meanwhile.
            arrQueueLine = []
            scrollToRestore = nil
            updateFreshnessLine()
            showSkeletonLoading()
            loadQueueLine()
        } else {
            renderLanes()
        }
    }

    /// Re-reads the remembered store against the best store list known right now:
    /// the active-store catalog when loaded, else the names the cached feed carries.
    /// A remembered store that the live catalog no longer lists falls back to All.
    private func restoreRememberedStore() {
        let memory = QueueLineStoreMemory.remembered()
        let resolved = QueueLineStoreMemory.resolve(rememberedId: memory.id, rememberedName: memory.name,
                                                    stores: storeCatalog, feedStores: feedStores())
        filter.storeUniqueId = resolved.storeUniqueId
        filterStoreName = resolved.name
        if resolved.forgotten {
            QueueLineStoreMemory.remember(storeUniqueId: nil, name: QueueLineStoreMemory.allName)
        }
        refreshFilterLine()
        if isViewLoaded, navigationController != nil { configureNavigationBar() }
    }

    /// Unique (id, name) pairs the cached feed carries — enough to name a remembered
    /// store while offline, never a substitute for the active-store catalog.
    private func feedStores() -> [QueueLineFilterStore] {
        var seen = Set<String>()
        return arrQueueLine.compactMap { item in
            guard let id = item.store?.unique_id, !id.isEmpty, !seen.contains(id) else { return nil }
            seen.insert(id)
            return QueueLineFilterStore(uniqueId: id, name: item.store?.name ?? id)
        }
    }

    /// Loads the active stores once per visit (cached list first, then the stores
    /// endpoint), OFF the main thread, then re-validates the remembered store.
    private func loadStoreCatalogOnce() {
        guard !didLoadStoreCatalog else { return }
        didLoadStoreCatalog = true
        DispatchQueue.global(qos: .utility).async {
            getStoreList { list in
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    var seen = Set<String>()
                    let catalog: [QueueLineFilterStore] = list.compactMap { s in
                        guard let id = s.unique_id, !id.isEmpty, !seen.contains(id) else { return nil }
                        seen.insert(id)
                        return QueueLineFilterStore(uniqueId: id, name: s.name ?? id)
                    }
                    guard !catalog.isEmpty else { return }
                    self.storeCatalog = catalog
                    let before = self.filter
                    self.restoreRememberedStore()
                    if before != self.filter, !self.arrQueueLine.isEmpty { self.renderLanes() }
                }
            }
        }
    }

    /// "Delivery Store: All | Show: + Tomorrow | Type: All", always visible under the header —
    /// the APPLIED filters (a choice in the sheet shows here only after Apply). One row where it
    /// fits; on a narrower phone the store takes the first line and Show | Type the second,
    /// so nothing is cut.
    private func buildFilterLine() -> UIView {
        for label in [storeFilterLabel, showFilterLabel, typeFilterLabel] {
            label.numberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
        }
        storeFilterLabel.accessibilityIdentifier = "queueLineFilter.storeLine"
        showFilterLabel.accessibilityIdentifier = "queueLineFilter.showLine"
        typeFilterLabel.accessibilityIdentifier = "queueLineFilter.typeLine"
        for label in [showFilterLabel, typeFilterLabel] {
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        storeFilterLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        func separator(_ label: UILabel) -> UILabel {
            label.attributedText = attr("|", Palette.subtle, rFont(GlobalMainConstants.APP_FONT_Roboto_Medium, 14))
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.isAccessibilityElement = false
            return label
        }
        let showAndType = UIStackView(arrangedSubviews: [showFilterLabel, separator(UILabel()), typeFilterLabel])
        showAndType.axis = .horizontal
        showAndType.spacing = 8
        showAndType.alignment = .center

        filterRow.addArrangedSubview(storeFilterLabel)
        filterRow.addArrangedSubview(separator(filterRowFirstSeparator))
        filterRow.addArrangedSubview(showAndType)
        filterRow.axis = .horizontal
        filterRow.spacing = 8
        filterRow.alignment = .center

        showNoticeLabel.numberOfLines = 0
        showNoticeLabel.font = .systemFont(ofSize: 12, weight: .medium)
        showNoticeLabel.textColor = Palette.amber
        showNoticeLabel.accessibilityIdentifier = "queueLineFilter.showNotice"
        showNoticeLabel.isHidden = true

        let container = UIStackView(arrangedSubviews: [filterRow, showNoticeLabel])
        container.axis = .vertical
        container.alignment = .leading
        container.spacing = 4
        refreshFilterLine()
        return container
    }

    private func refreshFilterLine() {
        storeFilterLabel.attributedText = filterLineText(QueueLineFilter.storeLine(name: filterStoreName))
        showFilterLabel.attributedText = filterLineText(filter.showLine)
        typeFilterLabel.attributedText = filterLineText(filter.typeLine)
        refreshShowNotice()
        view.setNeedsLayout()   // the store name's width may change the one-row / two-row choice
    }

    /// The one honest line when this Kabba answered All / Today Only with its original list.
    private func refreshShowNotice() {
        let show = filter.show
        let offered = show == .standard || QueueLineViewController.lastAnswerHonoured(show) != false
        showNoticeLabel.text = offered ? nil : show.notOfferedNotice
        showNoticeLabel.isHidden = offered
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutFilterRow()
    }

    /// One row when the three filters fit the header's width, two otherwise — measured from the
    /// labels' own widths, so the choice never depends on the layout it changes.
    private func layoutFilterRow() {
        // The header stack is pinned to the view, so its width is already current here; the
        // filter line spans it (its own frame is only set later, in the stack's layout pass).
        let available = headerStack.bounds.width
        guard available > 0 else { return }
        let oneRowSpacing: CGFloat = 8
        let store = storeFilterLabel.intrinsicContentSize.width
        let separator = filterRowFirstSeparator.intrinsicContentSize.width
        let rest = (filterRow.arrangedSubviews.last?.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width) ?? 0
        let fitsOneRow = store + separator + rest + 2 * oneRowSpacing <= available
        let axis: NSLayoutConstraint.Axis = fitsOneRow ? .horizontal : .vertical
        guard filterRow.axis != axis else { return }
        filterRow.axis = axis
        filterRow.alignment = fitsOneRow ? .center : .leading
        filterRow.spacing = fitsOneRow ? oneRowSpacing : 4
        filterRowFirstSeparator.isHidden = !fitsOneRow
    }

    /// "Key: " in cyan, the value in ink — the same key/value styling the card's store row uses.
    private func filterLineText(_ line: String) -> NSAttributedString {
        let f = rFont(GlobalMainConstants.APP_FONT_Roboto_Medium, 14)
        guard let colon = line.firstIndex(of: ":") else { return attr(line, Palette.ink, f) }
        let key = String(line[...colon]) + " "
        let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        let s = NSMutableAttributedString(string: key, attributes: [.foregroundColor: Palette.cyan, .font: f])
        s.append(NSAttributedString(string: value, attributes: [.foregroundColor: Palette.ink, .font: rFont(GlobalMainConstants.APP_FONT_Roboto_Bold, 14)]))
        return s
    }

    // MARK: - Scaffold
    private func setupScaffold() {
        // Fixed header
        headerStack.axis = .vertical
        headerStack.spacing = 12
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerStack)

        // Scrolling content (cards only)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            headerStack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 14),
            headerStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            headerStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),

            scrollView.topAnchor.constraint(equalTo: headerStack.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 14),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -14),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
        ])
    }

    // MARK: - Banner
    private func makeBanner(_ text: String) -> UIView {
        let container = UIView()
        container.backgroundColor = Palette.green.withAlphaComponent(0.14)
        container.layer.cornerRadius = 10
        container.layer.borderWidth = 1
        container.layer.borderColor = Palette.green.withAlphaComponent(0.55).cgColor

        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = UIColor(hex: 0x59D08A)
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
        ])
        return container
    }

    // MARK: - Filter bar (horizontally scrollable, cyan chips)
    private func makeFilterBar() -> UIView {
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 8
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false

        row.addArrangedSubview(makeSegment(["All", "Today Only"], selected: 0))
        row.addArrangedSubview(makeDropdown("All Stores"))
        row.addArrangedSubview(makeSegment(["All", "Truck", "In-Store"], selected: 0))
        row.addArrangedSubview(makeSegment(["All", "Paid", "Pending"], selected: 0))
        row.addArrangedSubview(makeDropdown("All Categories"))
        row.addArrangedSubview(makeDropdown("All Products"))
        row.addArrangedSubview(makeTextChip("Wall Board View"))

        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: scroll.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            row.heightAnchor.constraint(equalTo: scroll.heightAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 34),
        ])
        return scroll
    }

    /// Segmented pill group — selected = cyan fill (black text), others = cyan outline.
    private func makeSegment(_ options: [String], selected: Int) -> UIView {
        let container = UIStackView()
        container.axis = .horizontal
        container.spacing = 0
        container.layer.cornerRadius = 8
        container.layer.borderWidth = 1
        container.layer.borderColor = Palette.cyan.cgColor
        container.clipsToBounds = true

        for (i, opt) in options.enumerated() {
            let label = PaddedLabel()
            label.text = opt
            label.font = .systemFont(ofSize: 13, weight: .semibold)
            label.insets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
            if i == selected {
                label.backgroundColor = Palette.cyan
                label.textColor = Palette.page
            } else {
                label.backgroundColor = .clear
                label.textColor = Palette.cyan
            }
            container.addArrangedSubview(label)
        }
        return container
    }

    /// Dropdown-style chip (cyan outline + chevron).
    private func makeDropdown(_ title: String) -> UIView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 10)
        stack.layer.cornerRadius = 8
        stack.layer.borderWidth = 1
        stack.layer.borderColor = Palette.cyan.cgColor

        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = Palette.ink

        let chevron = UIImageView(image: UIImage(systemName: "chevron.down"))
        chevron.tintColor = Palette.cyan
        chevron.contentMode = .scaleAspectFit
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.widthAnchor.constraint(equalToConstant: 10).isActive = true

        stack.addArrangedSubview(label)
        stack.addArrangedSubview(chevron)
        return stack
    }

    private func makeTextChip(_ title: String) -> UIView {
        let label = PaddedLabel()
        label.text = title
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = Palette.cyan
        label.insets = UIEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        return label
    }

    // MARK: - Tabs (Pending / Staged / Completed)
    private func buildTabs() -> UIView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 10
        stack.distribution = .fillEqually

        for (i, title) in tabTitles.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
            button.layer.cornerRadius = 10
            button.layer.borderWidth = 1.5
            button.layer.borderColor = Palette.cyan.cgColor
            button.tag = i
            button.heightAnchor.constraint(equalToConstant: 40).isActive = true
            button.addTarget(self, action: #selector(tabTapped(_:)), for: .touchUpInside)
            tabButtons.append(button)
            stack.addArrangedSubview(button)
        }
        return stack
    }

    @objc private func tabTapped(_ sender: UIButton) {
        selectTab(sender.tag)
        loadQueueLine()   // refresh the list from the API on each tab tap
    }

    private func selectTab(_ index: Int) {
        selectedTab = index
        for (i, button) in tabButtons.enumerated() {
            let on = (i == index)
            button.backgroundColor = on ? Palette.cyan : .clear
            button.setTitleColor(on ? Palette.page : Palette.cyan, for: .normal)
        }
        for (i, content) in laneContents.enumerated() {
            content.isHidden = (i != index)
        }
    }

    // MARK: - Day filter row (truck/store checkboxes + Today / Tomorrow / All)
    private func makeDayFilterRow() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 10
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false

        row.addArrangedSubview(CheckToggleView(iconName: "icon_delivery_pending", tint: Palette.cyan)) // check + truck
        row.addArrangedSubview(CheckToggleView(iconName: "icon_store", tint: Palette.cyan))            // check + store

        for (i, title) in dayTitles.enumerated() {
            let chip = makeDayChip(title, selected: i == 0)
            chip.tag = i
            chip.addTarget(self, action: #selector(dayTapped(_:)), for: .touchUpInside)
            dayChips.append(chip)
            row.addArrangedSubview(chip)
        }

        // Horizontal scroll so it never clips on narrow screens.
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: scroll.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            row.heightAnchor.constraint(equalTo: scroll.heightAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 40),
        ])
        return scroll
    }

    /// Pill chip for the day filter — Today selected (cyan fill), others cyan outline.
    private func makeDayChip(_ title: String, selected: Bool) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: .bold)
        button.contentEdgeInsets = UIEdgeInsets(top: 7, left: 16, bottom: 7, right: 16)
        button.layer.cornerRadius = 16
        button.clipsToBounds = true
        button.layer.borderWidth = 1.5
        button.layer.borderColor = Palette.cyan.cgColor
        applyDayStyle(button, selected: selected)
        return button
    }

    private func applyDayStyle(_ button: UIButton, selected: Bool) {
        button.backgroundColor = selected ? Palette.cyan : .clear
        button.setTitleColor(selected ? Palette.page : Palette.cyan, for: .normal)
    }

    @objc private func dayTapped(_ sender: UIButton) {
        for (i, chip) in dayChips.enumerated() {
            applyDayStyle(chip, selected: i == sender.tag)
        }
    }

    // MARK: - Lane content (shown for the selected tab)
    private func makeLaneContent(_ body: [UIView]) -> UIView {
        // Clean container — no border/background/hint (blends into the page).
        let card = UIView()
        card.backgroundColor = .clear

        let bodyStack = UIStackView(arrangedSubviews: body)
        bodyStack.axis = .vertical
        bodyStack.spacing = 12
        bodyStack.isLayoutMarginsRelativeArrangement = true
        bodyStack.layoutMargins = UIEdgeInsets(top: 2, left: 0, bottom: 0, right: 0)
        bodyStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(bodyStack)
        NSLayoutConstraint.activate([
            bodyStack.topAnchor.constraint(equalTo: card.topAnchor),
            bodyStack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            bodyStack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            bodyStack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        ])
        return card
    }

    private func pillCount(_ text: String, color: UIColor) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 12, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.backgroundColor = color
        label.layer.cornerRadius = 11
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 24).isActive = true
        label.heightAnchor.constraint(equalToConstant: 22).isActive = true
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }

    // MARK: - Card (data-driven) — one card per assembly; the primary member carries the imagery
    private func makeCard(for group: QueueLineBoardGroup) -> UIView {
        let item = group.primary
        let bold = GlobalMainConstants.APP_FONT_Roboto_Bold
        let medium = GlobalMainConstants.APP_FONT_Roboto_Medium
        let regular = GlobalMainConstants.APP_FONT_Roboto_Regular

        // No border/box — flat like the Order List cell, with a single separator line at the end.
        let card = UIView()
        card.backgroundColor = .clear

        let stack = UIStackView()   // padded content
        stack.axis = .vertical
        stack.spacing = 12
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 4, left: 0, bottom: 14, right: 0)

        let bottomLine = UIView()
        bottomLine.backgroundColor = Palette.border
        bottomLine.heightAnchor.constraint(equalToConstant: 1).isActive = true

        let outer = UIStackView(arrangedSubviews: [stack, bottomLine])
        outer.axis = .vertical
        outer.spacing = 0
        outer.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(outer)
        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: card.topAnchor),
            outer.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            outer.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            outer.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        ])

        // 1) Header: order#  customer .......... 👍 count  (styled like the Order List page)
        // The order number opens that order's Order Details (MOBILE-QUALITY-01, item 07) —
        // same size as before, so the card never grows.
        let idLabel = orderLink(for: item, font: rFont(regular, 14))

        let customer = UILabel()
        customer.attributedText = attr(item.customer_name ?? "", Palette.ink, rFont(bold, 16))
        customer.numberOfLines = 1
        customer.lineBreakMode = .byTruncatingTail
        customer.setContentHuggingPriority(.required, for: .horizontal)
        // A long customer name truncates before the Update button or a badge ever gets squeezed.
        customer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        var headerViews: [UIView] = [idLabel, customer, UIView()]
        if (item.urgency ?? "").lowercased() == "rush" {
            headerViews.append(makeBadge("RUSH", bg: .redText, text: .white, bordered: false))
        }
        // Local sync state (never implies the server confirmed anything).
        let productKey = item.itemOrderProductUniqueId
        if syncOverlay.isPendingStage(productKey) {
            headerViews.append(makeBadge("Pending Sync", bg: .clear, text: Palette.amber, bordered: true))
        } else if syncOverlay.attentionReason(productKey) != nil {
            headerViews.append(makeBadge("Sync Issue", bg: .clear, text: .redText, bordered: true))
        }

        // In Transit (2026-09): derived from the canonical dispatch On My Way
        // state (server) ∨ this phone's durable driver evidence. Prepared
        // equipment currently traveling — disappears on trip reset/delivery.
        let isCompletedForBadges = (item.status ?? "") == "completed" || item.completed == true
        if !isCompletedForBadges, item.in_transit == true || syncOverlay.isInTransitLocally(productKey) {
            headerViews.append(makeBadge("In Transit", bg: Palette.cyan, text: .white, bordered: false))
        }

        // Completed cards: no action. Show a FAST TRACK tag when flagged.
        let isCompleted = (item.status ?? "") == "completed" || item.completed == true
        if isCompleted {
            if item.is_fast_track == true {
                headerViews.append(makeBadge("FAST TRACK", bg: Palette.amber, text: Palette.page, bordered: false))
            }
        } else {
            // The ONE way to update / confirm this item from the board (Pending AND Staged):
            // Update → the main Delivery Checklist.
            let update = QueueLineUpdateButton(fill: Palette.cyan, ink: Palette.page)
            update.item = item
            update.addTarget(self, action: #selector(updateTapped(_:)), for: .touchUpInside)
            headerViews.append(update)
        }

        let header = UIStackView(arrangedSubviews: headerViews)
        header.axis = .horizontal
        header.spacing = 8
        header.alignment = .center
        stack.addArrangedSubview(header)

        // 1b) Assembly context (compact — the detail lives on Assembly Review):
        //     how many items travel in this assembly, how many are past Pending,
        //     the other members' names, and a "Split out" mark on a singleton.
        if let line = QueueLineBoardAssembly.contextLine(for: group) {
            let assemblyLabel = UILabel()
            assemblyLabel.numberOfLines = 2
            assemblyLabel.lineBreakMode = .byTruncatingTail
            assemblyLabel.attributedText = labelValue("Assembly: ", line)
            assemblyLabel.accessibilityIdentifier = "queueLineAssembly.\(group.key)"
            stack.addArrangedSubview(assemblyLabel)
        }


        // 2) Machine row: product image + name / equipment code / status badge
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.backgroundColor = .white
        imageView.layer.cornerRadius = 8
        imageView.layer.borderWidth = 1
        imageView.layer.borderColor = Palette.border.cgColor
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.widthAnchor.constraint(equalToConstant: 64).isActive = true
        imageView.heightAnchor.constraint(equalToConstant: 64).isActive = true
        if let url = item.product?.image_url, !url.isEmpty {
            imageView.setImage(strImg: url)
        } else {
            imageView.image = UIImage(systemName: "photo")
            imageView.tintColor = Palette.subtle.withAlphaComponent(0.6)
            imageView.contentMode = .center
        }

        let name = UILabel()
        name.numberOfLines = 0
        name.attributedText = attr(item.product?.name ?? "", Palette.ink, rFont(bold, 18))

        // The unit as the yard names it — a machine switched on this phone through the
        // canonical reassignment shows here before the feed catches up (same overlay
        // Assembly Review reads; nothing is stored twice).
        var eqName = item.equipment?.name ?? ""
        var eqId = item.equipment?.display_id.map { "#\($0)" } ?? ""
        if let local = syncOverlay.pendingEquipment(for: item.itemOrderProductUniqueId), local.uniqueId != item.equipment?.unique_id {
            eqName = local.name ?? ""
            eqId = local.displayId.map { "#\($0)" } ?? (local.name == nil ? "#\(local.uniqueId)" : "")
        }
        let codeText = [eqName, eqId].filter { !$0.isEmpty }.joined(separator: "   ·   ")
        let code = UILabel()
        code.numberOfLines = 0
        code.attributedText = attr(codeText, UIColor(hex: 0xC7CED8), rFont(medium, 13))

        var machineViews: [UIView] = [name, code]
        // The machine's status and Paid / Pending side by side (MOBILE-QUALITY-01, item 08): every
        // card shows exactly one payment classification, with or without equipment.
        let statusRow = UIStackView(arrangedSubviews: (statusBadge(for: item).map { [$0] } ?? []) + [paymentBadge(for: item), UIView()])
        statusRow.axis = .horizontal
        statusRow.spacing = 8
        statusRow.alignment = .center
        machineViews.append(statusRow)
        if let wrong = wrongLocationBadge(for: item) { machineViews.append(leftAlign(wrong)) }
        // (No "Checklist Prepared" badge: a prepared, saved checklist IS the Staged lane —
        //  the lifecycle tab already says it. Badge removed 2026-09-13.)
        let info = UIStackView(arrangedSubviews: machineViews)
        info.axis = .vertical
        info.spacing = 6
        info.alignment = .fill

        let machineRow = UIStackView(arrangedSubviews: [imageView, info])
        machineRow.axis = .horizontal
        machineRow.spacing = 12
        machineRow.alignment = .top
        stack.addArrangedSubview(machineRow)


        // 3) Delivery / In Store (left) + date/time (right) on one line. Truck → truck icon,
        //    In-Store → store icon — the pairing Schedule, Dispatch and Order Details already
        //    use; icon and label come from ONE rule so they can never disagree.
        let storeName = item.store?.name ?? ""
        let transportMode = item.delivery?.transport_mode
        let deliveryLabel = QueueLineTransportPresentation.label(for: transportMode)
        // On Completed cards the Delivery / In Store icon + label match the time row (cyan icon, ink text).
        let storeLabelColor = isCompleted ? Palette.ink : Palette.cyan
        let storeIconTint = isCompleted ? Palette.cyan : Palette.amber
        let storeLeft = iconRowAsset(QueueLineTransportPresentation.icon(for: transportMode), storeIconTint,
                                     labelValue(deliveryLabel, storeName, labelColor: storeLabelColor))
        let timeText = formatDeliveryDateTime(date: item.delivery?.date, time: item.delivery?.time)
        let timeRight = iconRow("clock", Palette.cyan, attr(timeText, Palette.ink, rFont(medium, 13)))
        let infoLine = UIStackView(arrangedSubviews: [storeLeft, UIView(), timeRight])
        infoLine.axis = .horizontal
        infoLine.spacing = 8
        infoLine.alignment = .center
        stack.addArrangedSubview(infoLine)

        return card
    }

    /// The machine's status in the colors it has everywhere else: green Available, blue Rented,
    /// amber Maint. Hold (tappable while the card is open), red Damaged.
    private func statusBadge(for item: QueueLineModel) -> UIView? {
        guard let unit = item.equipment, let status = QueueLineUnitStatus.of(unit) else { return nil }
        let label = status.label(unit)
        let badge: UIView
        switch status {
        case .available:
            badge = makeBadge(label, bg: Palette.green, text: .white, bordered: false)
        case .rented:
            badge = makeBadge(label, bg: Palette.blue, text: .white, bordered: false)
        case .damaged:
            badge = makeBadge(label, bg: Palette.red, text: .white, bordered: false)
        case .maintenance:
            let isCompleted = (item.status ?? "") == "completed" || item.completed == true
            badge = isCompleted ? makeBadge(label, bg: .clear, text: Palette.amber, bordered: true) : maintHoldBadge(text: label, item: item)
        }
        badge.accessibilityIdentifier = "queueLine.status.\(item.itemOrderProductUniqueId)"
        return badge
    }

    /// A red "Wrong Location — at <place>" when the machine is at the wrong store.
    private func wrongLocationBadge(for item: QueueLineModel) -> UIView? {
        guard let eq = item.equipment, eq.wrong_location == true else { return nil }
        let loc = eq.location ?? ""
        let text = loc.isEmpty ? "Wrong Location" : "Wrong Location — at \(loc)"
        return makeBadge(text, bg: .clear, text: .redText, bordered: true)
    }

    /// Paid (green outline) or Pending (amber outline) — always exactly one. A payment Kabba
    /// flagged for review reads "Pending ⚠︎" and says why to VoiceOver. Display only.
    private func paymentBadge(for item: QueueLineModel) -> UIView {
        let payment = item.paymentBadge
        let badge = makeBadge(payment.needsReview ? "Pending ⚠︎" : payment.text, bg: .clear,
                              text: payment.isPaid ? Palette.green : Palette.amber, bordered: true)
        badge.isAccessibilityElement = true
        badge.accessibilityLabel = payment.accessibilityLabel
        badge.accessibilityIdentifier = "queueLine.payment.\(item.itemOrderProductUniqueId)"
        return badge
    }

    /// The order number as a link to that order's existing Order Details (item 07). Not a
    /// browser, no new screen: the board stays underneath, so Back returns to the same tab,
    /// filters, store and scroll position. The Update button is unchanged.
    private func orderLink(for item: QueueLineModel, font: UIFont) -> UIView {
        let button = QueueMenuButton(type: .system)
        button.item = item
        let title = item.order_number ?? ""
        button.setAttributedTitle(NSAttributedString(string: title, attributes: [
            .font: font, .foregroundColor: Palette.cyan, .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]), for: .normal)
        // Without an order to open it reads as plain text, not a link.
        button.setAttributedTitle(NSAttributedString(string: title, attributes: [.font: font, .foregroundColor: Palette.ink]), for: .disabled)
        // A finger-sized target inside the header's existing height (the Update button sets it).
        button.contentEdgeInsets = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 4)
        button.setContentHuggingPriority(.required, for: .horizontal)
        // The customer name gives way first; the RUSH / sync / transit badges are never squeezed by it.
        button.setContentCompressionResistancePriority(UILayoutPriority(760), for: .horizontal)
        button.accessibilityLabel = "Open order \(title)"
        button.accessibilityIdentifier = "queueLine.order.\(item.itemOrderProductUniqueId)"
        button.isEnabled = !item.itemOrderUniqueId.isEmpty
        button.addTarget(self, action: #selector(orderNumberTapped(_:)), for: .touchUpInside)
        return button
    }

    @objc private func orderNumberTapped(_ sender: UIButton) {
        guard let item = (sender as? QueueMenuButton)?.item, !isOpeningChecklist, !isOpeningOrder else { return }
        if openOrderDetails(for: item) != nil { isOpeningOrder = true }
    }

    /// Opens the order's existing Order Details over the board (the same screen the Orders
    /// list and Machine Profile push; Kabba's own authorization applies to what it loads).
    @discardableResult
    func openOrderDetails(for item: QueueLineModel) -> OrderDetailsViewController? {
        let uid = item.itemOrderUniqueId
        guard !uid.isEmpty, let nav = navigationController,
              let details = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
                .instantiateViewController(withIdentifier: "OrderDetailsViewController") as? OrderDetailsViewController else { return nil }
        details.strOrderUniqueId = uid
        details.strOrderID = item.order_number ?? ""
        scrollToRestore = (tab: selectedTab, offset: scrollView.contentOffset)
        nav.pushViewController(details, animated: CustomerSiteNavigation.animated(nav))
        return details
    }

    /// Tappable "Maint. Hold" badge (amber outline). Calls `maintHoldTapped`.
    private func maintHoldBadge(text: String, item: QueueLineModel) -> UIView {
        let button = QueueMenuButton(type: .system)
        button.item = item
        button.setTitle(text, for: .normal)
        button.setTitleColor(Palette.amber, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        button.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        button.layer.cornerRadius = 6
        button.layer.borderWidth = 1
        button.layer.borderColor = Palette.amber.withAlphaComponent(0.6).cgColor
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.addTarget(self, action: #selector(maintHoldTapped(_:)), for: .touchUpInside)
        return button
    }

    @objc private func maintHoldTapped(_ sender: QueueMenuButton) {
        guard let item = sender.item else { return }
        // TODO: handle Maintenance Hold tap for `item` here.
        _ = item
        
        
        
        //MOVE FORGOT SCREEN
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.EQUIPMENT_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "MachineDetailsViewController") as? MachineDetailsViewController{
            newViewController.isQueueLine = true
            newViewController.objRentalReadyData = item.equipment_collection
            newViewController.strID = item.equipment_collection?.unique_id ?? ""
            newViewController.strTitleName = "\(item.equipment_collection?.equipment_name ?? "") (\(item.equipment_collection?.equipment_id ?? ""))"
            newViewController.arrRentalReady = item.equipment_collection?.arrAnswerRentalCheckList ?? []
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
    }

    /// "2026-07-07" + "09:00:00" → "Tue Jul 7  ·  9:00 AM".
    private func formatDeliveryDateTime(date: String?, time: String?) -> String {
        guard let date = date, !date.isEmpty else { return "" }
        let hasTime = (time != nil && !(time ?? "").isEmpty)
        let inFmt = DateFormatter()
        inFmt.locale = Locale(identifier: "en_US_POSIX")
        inFmt.dateFormat = hasTime ? "yyyy-MM-dd HH:mm:ss" : "yyyy-MM-dd"
        let combined = hasTime ? "\(date) \(time ?? "")" : date
        guard let parsed = inFmt.date(from: combined) else { return combined }
        let outFmt = DateFormatter()
        outFmt.locale = Locale(identifier: "en_US_POSIX")
        outFmt.dateFormat = hasTime ? "EEE MMM d  ·  h:mm a" : "EEE MMM d"
        return outFmt.string(from: parsed)
    }

    /// Same as iconRow but with an asset image (e.g. the app's icon_store), template-tinted.
    private func iconRowAsset(_ asset: String, _ tint: UIColor, _ text: NSAttributedString) -> UIView {
        let iv = UIImageView(image: UIImage(named: asset)?.withRenderingMode(.alwaysTemplate))
        iv.tintColor = tint
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.widthAnchor.constraint(equalToConstant: 16).isActive = true
        iv.heightAnchor.constraint(equalToConstant: 16).isActive = true
        iv.setContentHuggingPriority(.required, for: .horizontal)

        let label = UILabel()
        label.attributedText = text
        label.numberOfLines = 1

        let row = UIStackView(arrangedSubviews: [iv, label])
        row.axis = .horizontal
        row.spacing = 8
        row.alignment = .center
        return row
    }

    // MARK: - Card helpers
    private func rFont(_ name: String, _ size: Double) -> UIFont {
        SetTheFont(fontName: name, size: size)
    }

    private func attr(_ text: String, _ color: UIColor, _ font: UIFont) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.foregroundColor: color, .font: font])
    }

    private func labelValue(_ label: String, _ value: String, labelColor: UIColor = Palette.cyan) -> NSAttributedString {
        let f = rFont(GlobalMainConstants.APP_FONT_Roboto_Medium, 13)
        let s = NSMutableAttributedString(string: label, attributes: [.foregroundColor: labelColor, .font: f])
        s.append(NSAttributedString(string: value, attributes: [.foregroundColor: Palette.ink, .font: f]))
        return s
    }

    private func makeDivider() -> UIView {
        let v = UIView()
        v.backgroundColor = Palette.border
        v.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return v
    }

    private func iconRow(_ symbol: String, _ tint: UIColor, _ text: NSAttributedString) -> UIView {
        let iv = UIImageView(image: UIImage(systemName: symbol))
        iv.tintColor = tint
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.widthAnchor.constraint(equalToConstant: 16).isActive = true
        iv.heightAnchor.constraint(equalToConstant: 16).isActive = true
        iv.setContentHuggingPriority(.required, for: .horizontal)

        let label = UILabel()
        label.attributedText = text
        label.numberOfLines = 0

        let row = UIStackView(arrangedSubviews: [iv, label])
        row.axis = .horizontal
        row.spacing = 8
        row.alignment = .center
        return row
    }

    // MARK: - Empty state
    private func makeEmptyState(_ text: String) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 13, weight: .regular)
        label.textColor = Palette.subtle
        label.numberOfLines = 0
        label.textAlignment = .center
        let container = UIView()
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 24),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -24),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
        ])
        return container
    }

    // MARK: - Small builders
    private func makeBadge(_ text: String, bg: UIColor, text textColor: UIColor, bordered: Bool) -> UIView {
        let label = PaddedLabel()
        label.text = text
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = textColor
        label.backgroundColor = bg
        label.insets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        label.layer.cornerRadius = 6
        label.clipsToBounds = true
        if bordered {
            label.layer.borderWidth = 1
            label.layer.borderColor = textColor.withAlphaComponent(0.6).cgColor
        }
        return label
    }

    private func makeSquareBadge(_ text: String) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 13, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.backgroundColor = UIColor.white.withAlphaComponent(0.22)
        label.layer.cornerRadius = 4
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 22).isActive = true
        label.heightAnchor.constraint(equalToConstant: 22).isActive = true
        return label
    }

    private func makeCountBadge(_ text: String) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 12, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.backgroundColor = UIColor.white.withAlphaComponent(0.22)
        label.layer.cornerRadius = 11
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 22).isActive = true
        label.heightAnchor.constraint(equalToConstant: 22).isActive = true
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }

    private func leftAlign(_ view: UIView) -> UIView {
        let row = UIStackView(arrangedSubviews: [view, UIView()])
        row.axis = .horizontal
        row.alignment = .center
        return row
    }

    private func attributed(_ a: String, _ ac: UIColor, _ aw: UIFont.Weight,
                            _ b: String, _ bc: UIColor, _ bw: UIFont.Weight, size: CGFloat) -> NSAttributedString {
        let s = NSMutableAttributedString(string: a, attributes: [
            .foregroundColor: ac, .font: UIFont.systemFont(ofSize: size, weight: aw)])
        s.append(NSAttributedString(string: b, attributes: [
            .foregroundColor: bc, .font: UIFont.systemFont(ofSize: size, weight: bw)]))
        return s
    }
}

// MARK: - Board assemblies (dependent-assembly model, 2026-09-14)

/// One board card: a Queue Line entity — a dependent assembly (persisted
/// bundle / related-product edges) or a line on its own — with the members
/// visible under the current filter.
struct QueueLineBoardGroup {
    let key: String
    /// Visible members, feed order (urgency-sorted by the server).
    let members: [QueueLineModel]
    /// Each visible member's stage after the local overlays (parallel to `members`).
    let memberStages: [AssemblyStage]
    /// The assembly's stage = its least-advanced visible member.
    let stage: AssemblyStage
    /// Every member the server knows in this assembly, visible or not.
    let totalMembers: Int

    var lane: String { stage.lane }
    /// The member the card leads with: the first one AT the assembly's stage —
    /// i.e. what is holding the assembly back (a Pending rake on a Pending
    /// assembly), so the card's imagery matches its lane.
    var primary: QueueLineModel { members[memberStages.firstIndex(of: stage) ?? 0] }
    var beyondPending: Int { memberStages.filter { $0 != .pending }.count }
}

enum QueueLineBoardAssembly {

    /// A member's stage after this phone's durable evidence: the same rule the
    /// Assembly Review uses (AssemblyPolicy.memberStage).
    static func memberStage(_ item: QueueLineModel, queue: QueueLineLocalOverlay, assembly: AssemblyLocalOverlay) -> AssemblyStage {
        AssemblyPolicy.memberStage(serverStage: item.lifecycleStage, product: item.itemOrderProductUniqueId,
                                   queue: queue, assembly: assembly)
    }

    /// Groups the visible items into entities by the server's derived key —
    /// the phone never regroups (true dependencies cannot be unbundled, and
    /// independent lines are already independent). Separate orders never
    /// merge. Card order = the feed order of each entity's first member.
    static func groups(_ items: [QueueLineModel], queue: QueueLineLocalOverlay, assembly: AssemblyLocalOverlay) -> [QueueLineBoardGroup] {
        var order: [String] = []
        var members: [String: [(QueueLineModel, AssemblyStage)]] = [:]

        for item in items {
            let key = item.assemblyKey
            if members[key] == nil { order.append(key) }
            members[key, default: []].append((item, memberStage(item, queue: queue, assembly: assembly)))
        }

        return order.map { key in
            let rows = members[key] ?? []
            let items = rows.map(\.0)
            let stages = rows.map(\.1)
            let serverCount = items.map(\.assemblyMemberCount).max() ?? items.count
            return QueueLineBoardGroup(key: key,
                                       members: items,
                                       memberStages: stages,
                                       stage: AssemblyPolicy.stage(forMemberStages: stages),
                                       totalMembers: max(serverCount, items.count))
        }
    }

    /// The compact one-liner under the card header — nil for a line on its
    /// own, so those cards look exactly as before.
    static func contextLine(for group: QueueLineBoardGroup) -> String? {
        guard group.totalMembers > 1 else { return nil }
        var parts = ["\(group.totalMembers) items", "\(group.beyondPending) of \(group.totalMembers) staged"]
        let lead = group.primary.itemOrderProductUniqueId
        let others = group.members.filter { $0.itemOrderProductUniqueId != lead }.compactMap { $0.product?.name }.filter { !$0.isEmpty }
        if !others.isEmpty { parts.append("with " + others.joined(separator: ", ")) }
        if group.members.count < group.totalMembers { parts.append("showing \(group.members.count) of \(group.totalMembers)") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Helpers

/// Card control that remembers which item it belongs to (the tappable Maint. Hold badge).
private final class QueueMenuButton: UIButton {
    var item: QueueLineModel?
}

/// A tappable checkbox (icon_Check / icon_unCheck) next to a truck/store icon.
private final class CheckToggleView: UIView {
    private let checkView = UIImageView()
    private let tint: UIColor
    var isChecked = true { didSet { refresh() } }

    init(iconName: String, tint: UIColor) {
        self.tint = tint
        super.init(frame: .zero)

        checkView.contentMode = .scaleAspectFit
        checkView.translatesAutoresizingMaskIntoConstraints = false
        checkView.widthAnchor.constraint(equalToConstant: 22).isActive = true
        checkView.heightAnchor.constraint(equalToConstant: 22).isActive = true

        let icon = UIImageView(image: UIImage(named: iconName)?.withRenderingMode(.alwaysTemplate))
        icon.tintColor = tint
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 28).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 24).isActive = true

        let stack = UIStackView(arrangedSubviews: [checkView, icon])
        stack.axis = .horizontal
        stack.spacing = 4
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])

        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toggle)))
        refresh()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func toggle() { isChecked.toggle() }

    private func refresh() {
        checkView.image = UIImage(named: isChecked ? "icon_Check" : "icon_unCheck")?
            .withRenderingMode(.alwaysTemplate)
        checkView.tintColor = tint
    }
}

/// Label with configurable content insets (used for chips / bars / badges).
private final class PaddedLabel: UILabel {
    var insets = UIEdgeInsets.zero
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right,
                      height: s.height + insets.top + insets.bottom)
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                  green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                  blue: CGFloat(hex & 0xFF) / 255.0,
                  alpha: 1.0)
    }
}
