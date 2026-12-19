//
//  DispatchListViewController.swift
//  RentnKing
//
//  Dispatch shows Deliveries + Returns combined for a driver, sorted by priority.
//  Differences from Schedule: no Delivery/Return toggle; combined list; Start/End point;
//  priority-based sort; Today/Tomorrow/All date chips; admin PIN to see all drivers.
//

import UIKit
import MessageUI
import Alamofire
import ObjectMapper

class DispatchListViewController: UIViewController, UIGestureRecognizerDelegate, DriverChecklistDelegate {

    //DECLARE VARIABLE
    @IBOutlet weak var tblView: UITableView!
    
    @IBOutlet weak var imgSelectDriver: UIImageView!
    @IBOutlet weak var lblSelectDriver: UILabel!

    @IBOutlet weak var viewDelivery: UIView!
    @IBOutlet weak var lblDelivery: UILabel!
    @IBOutlet weak var imgDelivery: UIImageView!
    @IBOutlet weak var imgSelectDelivery: UIImageView!

    @IBOutlet weak var viewPickup: UIView!
    @IBOutlet weak var lblPickup: UILabel!
    @IBOutlet weak var imgPickup: UIImageView!
    @IBOutlet weak var imgSelectPickup: UIImageView!

    @IBOutlet weak var viewTodayOnly: UIView!
    @IBOutlet weak var viewSelectDriver: UIView!

    
    @IBOutlet weak var objSearchIndicator: UIActivityIndicatorView!

    
    //SEARCH
    @IBOutlet weak var con_statusHeight: NSLayoutConstraint!
    @IBOutlet weak var con_searchTop: NSLayoutConstraint!
    @IBOutlet var viewSearch: UIView!
    @IBOutlet var viewSearchMain: UIView!
    @IBOutlet var txtSearch: UITextField!
    @IBOutlet var btnCancelSearch: UIButton!

   
    
    

    @IBOutlet var emptyDataView: EmptyDataView! {
        didSet {
            emptyDataView.noDataFound()
            emptyDataView.isHidden = true
        }
    }


    // MARK: - State
    var arrDispatchList : [SchedulesModel] = []

    // Dispatch parity (Phase 6A) — the mixed workday. arrManualList is the
    // driver's Manual Dispatch tasks (server truth, replaced on every page-1
    // refresh); arrRows weaves both sources by the web board's sort_key and is
    // the ONLY array the table renders. arrRenderedManuals is the
    // schedule-type-filtered manual list arrRows' manual indices point into.
    var arrManualList : [DispatchManualJob] = []
    var arrRenderedManuals : [DispatchManualJob] = []
    var arrRows : [DispatchRowRef] = []
    var serverLastPage = 1
    var lastDispatchServerSyncAt: Date?
    private let lblFreshness = UILabel()
    /// The offline/stale line, when there is one (see updateFreshnessLine).
    private var freshnessLineText: String?
    /// The shop stop on this phone (Next Stop); a seam for tests.
    var nextStopTrip: () -> NextStopState = { NextStopCoordinator.state() }
    /// Builds the Next Stop screen beginNextStopFlow shows; a seam for tests.
    var makeNextStop: () -> NextStopViewController = { NextStopViewController() }

    // Dispatch offline (Phase 3): Pending order legs render from the durable company-wide
    // working set (DispatchOfflineSync) — immediately, online or offline — while the one
    // reconciliation coordinator refreshes it in the background. Driver / leg / date /
    // category selection is local filtering over that cache and makes no request.
    typealias OrderSource = DispatchOfflineScreenPolicy.Source
    /// Package revision each rendered cache row came from (opuid → revision).
    var offlineRevisions: [String: String] = [:]
    /// This screen's local edits on top of a cached row (Ready to Go / Arrived, a driver
    /// change, a removal after completion), kept until that mission's package revision
    /// changes. Durable field truth stays in the Sync Engine / DriverChecklistLocalState.
    var offlineEdits: [String: (revision: String, row: SchedulesModel?)] = [:]
    var offlineThroughDate: String?
    /// Online with nothing downloaded yet: show loading, not "no results".
    var isAwaitingFirstDownload = false
    /// The live feed owns the list this time: Pending + All with a named driver once the feed
    /// answered (D3), or the fallback when this phone never downloaded and the download failed.
    var feedReplacedCache = false
    /// That replacement is the first-download fallback (nothing usable was downloaded yet):
    /// the screen returns to the cache as soon as the working set becomes presentable.
    var isFeedFallback = false
    /// When the server was asked for each rendered cache row (opuid → time), and for the feed
    /// rows shown (nil = an MMKV snapshot of unknown age): a driver step the server confirmed
    /// after that is not in the row yet (review F2).
    var offlineObservedAt: [String: Date] = [:]
    var feedObservedAt: Date?
    /// The driver's trip stage from durable Sync Engine steps (Load Map & Go / Arrived), per render.
    var driverStageOverlay = DriverStageOverlay.from([])
    /// Seams (hosted tests inject; production reads the shared engine and the cached review).
    var operationsSnapshot: () -> [SyncOperation] = { KabbaSync.engine?.snapshot() ?? [] }
    /// Next Stop test seam: how a RESOLVED order mission is opened — (order-product id,
    /// its index in THIS board's list, or nil when this board does not hold it).
    /// nil (production) = the real mission router.
    var openOrderMissionSeam: ((String, Int?) -> Void)?
    /// Next Stop: the SIGNED-IN driver, from the login session — never the driver
    /// selected on this board, which may be anyone (or All Drivers).
    var signedInDriverId: () -> Int? = { Int(UserDefaults.standard.user?.id ?? "").flatMap { $0 > 0 ? $0 : nil } }
    /// Next Stop seam: the signed-in driver's own Manual Dispatch list. nil (production)
    /// = this board's own cache slot for that driver's day (manualCacheKey "Today" + id).
    var nextStopManualJobs: ((Int) -> [DispatchManualJob])?
    /// Order missions Next Stop opened although THIS board's own filters hide them —
    /// the only ids the Assembly Review's Continue may resolve outside the board's list.
    var nextStopHostedIds: Set<String> = []
    var cachedAssemblyReview: (String) -> AssemblyReviewEnvelope? = { KabbaAssemblySync.cached(orderUniqueId: $0) }
    /// Release 2026-09-30 seams (hosted tests inject; production reads the network, the offline
    /// mission store and the MMKV feed snapshot).
    var isReachable: () -> Bool = { NetworkReachabilityManager()?.isReachable == true }
    var offlinePresentation: (DispatchOfflineQuery) -> DispatchOfflinePresentation? = { DispatchOfflineSync.presentation(for: $0) }
    var feedSnapshotOverride: ((String) -> [SchedulesModel])?
    /// Review F4: every live-feed / Manual Dispatch request is bound to the scope that started it.
    let feedRequests = DispatchFeedRequests()

    var isLoading = true
    var bool_Load = false
    var pageCount = 1
    var objRefresh: UIRefreshControl?
    var _loadingView: UIActivityIndicatorView!

    // Filters
    var isDeliverySelect : Bool = true
    var isReturnSelect : Bool = true


    var isSelectPickup : Bool = false
    var isSelectDelivery : Bool = true
    var selectDeliveryType : String = "Truck"

    private let segmentedControl: UISegmentedControl = {
        let control = UISegmentedControl(items: ["Today", "All"])
        control.selectedSegmentIndex = 0   // default: Today
        return control
    }()
    var strSelectDay = "Today"
    let dispatchPlaceholderMarker = Placeholder()


    var selectStatus: String = "1"
    var selectCategoryID : String = ""
    var arrCategoryList : [CategoryModel] = []
    var arrDriverEmployesList : [EmployeesModel] = []

    var selectDriver : String = "All Drivers"
    var selectDriverID : String = ""
    
    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        self.setSearchBar(isHide: true)

        //RESTORE TODAY'S SELECTED DRIVER (cleared automatically on a new day)
        self.restoreSelectedDriverForToday()

        
        // Do any additional setup after loading the view.
        //SET REFRSH CONTROL
        self.objRefresh = UIRefreshControl()
        let refreshView = UIView(frame: CGRect(x: 0, y: view.window?.windowScene?.statusBarManager?.statusBarFrame.height ?? 0, width: 0, height: 0))
        self.tblView.addSubview(refreshView)
        self.objRefresh?.tintColor = UIColor.primary
        self.objRefresh?.addTarget(self, action: #selector(self.pullToRefresh), for: .valueChanged)
        refreshView.addSubview(self.objRefresh!)
        

        
        //SET LOADING
        self.setupTableView()

        // Is Damage Management on? Asked quietly: only then may Kabba refuse a departure, and
        // only then Load Map & Go waits for its answer (DispatchDamageNotice).
        DamageFeature.refresh()

        //MANUAL DISPATCH CELL (programmatic — no storyboard prototype)
        self.tblView.register(ManualDispatchListCell.self, forCellReuseIdentifier: ManualDispatchListCell.reuseId)

        //FOREGROUND REFRESH — a phone left on this screen must learn about a
        //web-side reassignment when it comes back to the app.
        NotificationCenter.default.addObserver(self, selector: #selector(self.appDidBecomeActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)

        //LOCAL-FIRST RE-FILTER — a checklist completion saved into the Sync
        //Engine (or any queue change) drops its row from the working queue
        //immediately, without waiting for a server refresh.
        NotificationCenter.default.addObserver(self, selector: #selector(self.syncStateDidChange),
                                               name: .kabbaSyncQueueChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.syncStateDidChange),
                                               name: .updateCheckList, object: nil)

        //DISPATCH OFFLINE (Phase 3) — the durable working set changed (a wake / repair
        //reconciliation committed): re-render from local data, no spinner, no request.
        NotificationCenter.default.addObserver(self, selector: #selector(self.offlineCacheDidChange),
                                               name: .kabbaDispatchOfflineChanged, object: nil)
        //…and every reconciliation outcome (any trigger): a failure is never shown as current.
        NotificationCenter.default.addObserver(self, selector: #selector(self.offlineReconcileDidFinish(_:)),
                                               name: .kabbaDispatchOfflineReconciled, object: nil)

        //GET CATEGORY DATA
        getCategoryList { arr_data in
            self.arrCategoryList = arr_data
        }
        
        
         //GET EMPLOYEE LIST DATA
         getDriverEmployeeList { arr_data in
             self.arrDriverEmployesList = arr_data
             
             //ADD
             let map = Map(mappingType: .fromJSON, JSON: [:])
             var objDriver = EmployeesModel(map: map)
             objDriver?.name = "All Drivers"
             self.arrDriverEmployesList.insert(objDriver!, at: 0)
             
             self.setTheView()
         }
    }
    

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppUtility.PortraitMode()
//        self.getCategorys(CatrgoryParameater: CatrgoryParameater())

        //GET DATA
        self.refreshList()
        // A shop trip left under way (Next Stop → Main Menu / Back) is offered to continue.
        self.renderBoardHeader()
        
        
        //SET VIEW
        self.view.backgroundColor = .background
        setNeedsStatusBarAppearanceUpdate()
        
        //SET NAVIGAITON AND TABBAR
        self.navigationController?.setNavigationBarHidden(false, animated: animated)
        self.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        self.navigationController?.interactivePopGestureRecognizer?.delegate = self
        self.tabBarController?.tabBar.isHidden = true
        
        self.setNavigation()
    }
      
    
    func setNavigation(){
        //SET NAVIGATION BAR
        setNavigationBarForButtons(controller: self, title: str.strDispatchTitle, isTransperent: true, hideShadowImage: true, leftIcon: "icon_back", rightIcon: ["icon_HomeSelect"], isFilter: false) {
            
            //BACK SCREE
            self.navigationController?.popViewController(animated: true)

            
        } rightActionHandler: {sender, SelectTag  in
        
            if SelectTag == 1{
                // Home — Store List popup
                let vc = StoreListViewController()
                vc.view.backgroundColor = .clear
                vc.modalPresentationStyle = .overCurrentContext
                self.present(vc, animated: false) {
                    vc.showPopup()
                }
            }
            else{
                //FILTER
                let storyboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
                let view = storyboard.instantiateViewController(withIdentifier: "FilterViewController") as! FilterViewController
                view.delegate = self
                view.isScheduleScreen = true
                view.arrCategorys = self.arrCategoryList
                view.selectCategoryID = Int(self.selectCategoryID) ?? 0
                view.selectType = self.selectStatus == "1" ? "Pending" : "Completed"
                view.view.backgroundColor = UIColor.clear
                view.modalPresentationStyle = .overCurrentContext
                self.present(view, animated: false) {
                    view.view.backgroundColor = UIColor(red: 0 / 255.0, green: 0 / 255.0, blue: 0 / 255.0, alpha: 0.5)
                }
            }
        }
    }
  
    
    // MARK: - Refresh Action

    /// Screen open (viewWillAppear) / child-screen callbacks: render, and ask for a repair.
    @objc func refreshList() {
        self.reloadDispatch(reconcile: .dispatchScreenOpened)
    }

    /// Pull-to-refresh: an explicit repair that bypasses the freshness window.
    @objc func pullToRefresh() {
        self.reloadDispatch(reconcile: .manualRefresh)
    }

    /// Which source feeds the order legs (D3): Pending + Today = the durable cache only;
    /// Pending + All = the cache first, then — for a NAMED driver — the live All feed when
    /// online. With All Drivers the cache stays the source (D5): the mixed feed scopes a
    /// missing driver to the signed-in user and would replace the company with one person.
    /// Completed and Search = the existing online feed, unchanged.
    var orderSource: OrderSource {
        DispatchOfflineScreenPolicy.source(pending: self.selectStatus == "1", search: self.txtSearch?.text ?? "",
                                           day: self.strSelectDay, selectedDriverId: self.selectDriverID)
    }

    var isShowingOfflineCache: Bool {
        self.orderSource != .feed && !self.feedReplacedCache
    }

    func offlineQuery() -> DispatchOfflineQuery {
        let legs: DispatchOfflineQuery.Legs
        switch self.selectScheduleType() {
        case "Delivery": legs = .delivery
        case "Return":   legs = .return
        default:         legs = .all
        }
        // Company-wide on purpose: the driver filter runs in rebuildRows() AFTER this screen's
        // local edits, so a card reassigned here follows its NEW driver immediately.
        return DispatchOfflineQuery(selectedDriverId: nil,
                                    legs: legs,
                                    dates: self.strSelectDay == "Today" ? .today : .all,
                                    categoryId: Int(self.selectCategoryID))
    }

    /// `reconcile` nil = a pure filter change (driver, leg, day, category): local only.
    func reloadDispatch(reconcile trigger: DispatchOfflineTrigger?) {
        self.feedRequests.restart() // F4: every answer still in flight describes an older list
        self.feedReplacedCache = false
        self.isFeedFallback = false
        self.isAwaitingFirstDownload = false
        let online = self.isReachable()

        if self.orderSource != .feed, let presentation = self.offlinePresentation(self.offlineQuery()) {
            // Nothing ever downloaded and no connection (always the case while the server has no
            // offline endpoints): the last live list this phone saw, flagged not current, beats an
            // empty "not downloaded" screen that connecting cannot fix (release 2026-09-30).
            if presentation == .notDownloaded, !online,
               DispatchOfflineScreenPolicy.offlineShowsFeedSnapshot(presentation: presentation, online: online,
                                                                    hasFeedSnapshot: self.hasFeedSnapshot) {
                self.isFeedFallback = true
                self.stopAnimatingView()
                self.objRefresh?.endRefreshing()
                self.reloadFromFeed()
                // A pull-to-refresh still asks for a repair (reachability can misreport); its outcome
                // settles the screen like any other.
                if trigger == .manualRefresh { DispatchOfflineSync.trigger(.manualRefresh) }
                return
            }
            self.pageCount = 1
            self.serverLastPage = 1
            self.showOfflineCache(presentation)

            // Online with nothing downloaded yet, even a filter change needs the first download
            // (its outcome always settles the loading state).
            let trigger = trigger ?? (DispatchOfflineScreenPolicy.filterChangeNeedsFirstDownload(
                notDownloaded: presentation == .notDownloaded, online: online) ? .dispatchScreenOpened : nil)
            if let trigger = trigger, online || trigger == .manualRefresh {
                DispatchOfflineSync.trigger(trigger) { [weak self] result in
                    guard let self = self else { return }
                    self.objRefresh?.endRefreshing()
                    // A run's outcome arrives via .kabbaDispatchOfflineReconciled; a skipped
                    // request has none, so settle the screen here.
                    if case .skipped = result.status {
                        self.applyReconcileOutcome(failed: DispatchOfflineScreenPolicy.indicatesFailure(result))
                    }
                }
            } else {
                self.objRefresh?.endRefreshing()
            }

            if online {
                if self.orderSource == .offlineCache {
                    self.fetchManualRider()
                } else {
                    self.APICall() // D3: the live All feed may expand / replace the cached horizon
                }
            } else {
                self.updateOfflineFreshnessLine()
            }
            return
        }

        // Completed / Search stay on the live feed; the working set is still repaired behind it.
        if let trigger = trigger, online {
            DispatchOfflineSync.trigger(trigger)
        }
        self.reloadFromFeed()
    }

    /// The pre-Phase-3 path (Completed, Search, or signed out): MMKV snapshot, then the feed.
    func reloadFromFeed() {
        self.feedRequests.restart()
        self.feedObservedAt = nil // the MMKV snapshot below is of unknown age
        self.pageCount = 1
        self.serverLastPage = 1
        self.bool_Load = true
        self.isLoading = true
        self.arrDispatchList = []
        self.arrManualList = []
        self.rebuildRows()
        self.tblView.reloadData()
        self.setTheView()

        // Always show existing local data immediately (last-known server
        // snapshot; a successful refresh below REPLACES it).
        let localData = self.getDispatchOrderData(schedule_type: self.selectScheduleType())
        self.arrDispatchList = localData
        self.arrManualList = self.getDispatchManualData()
        self.rebuildRows()
        self.setTheView()

        if self.isReachable() {
            self.APICall()
        } else {
            // Offline: the cached snapshot is all we have — say so.
            self.updateFreshnessLine(refreshFailed: true)
        }
    }

    @objc func appDidBecomeActive() {
        guard self.viewIfLoaded?.window != nil else { return }
        // KabbaSync already asks for a .foreground repair; this only re-renders.
        self.reloadDispatch(reconcile: nil)
    }

    // MARK: - Dispatch offline (Phase 3)

    /// Renders the durable working set: cached rows (with this screen's local edits),
    /// the cached manual tasks, no pagination (the cache is complete).
    func showOfflineCache(_ presentation: DispatchOfflinePresentation) {
        switch presentation {
        case .notDownloaded:
            self.arrDispatchList = []
            self.offlineRevisions = [:]
            self.isAwaitingFirstDownload = self.isReachable()
            if self.isAwaitingFirstDownload {
                self.emptyDataView.noDataFound()
                self.startAnimatingView()
            } else {
                // Genuinely not downloaded — never pretend there is no Dispatch.
                self.emptyDataView.dispatchNotDownloaded()
            }
        case .ready(let rows, let freshness):
            self.isAwaitingFirstDownload = false
            self.stopAnimatingView()
            self.emptyDataView.noDataFound()
            self.lastDispatchServerSyncAt = freshness.lastManifestAt
            self.offlineThroughDate = freshness.throughDate

            var list: [SchedulesModel] = []
            var revisions: [String: String] = [:]
            var observed: [String: Date] = [:]
            for row in rows {
                guard let model = DispatchOfflineRowAdapter.schedulesModel(from: row.row) else { continue }
                revisions[row.orderProductUniqueId] = row.revision
                observed[row.orderProductUniqueId] = row.serverObservedAt
                if let edit = self.offlineEdits[row.orderProductUniqueId] {
                    if edit.revision == row.revision {
                        if let local = edit.row { list.append(local) } // nil = removed on this screen
                        continue
                    }
                    self.offlineEdits[row.orderProductUniqueId] = nil // newer server truth arrived
                }
                list.append(model)
            }
            self.offlineRevisions = revisions
            self.offlineObservedAt = observed
            self.arrDispatchList = list
        }

        self.arrManualList = self.getDispatchManualData()
        self.bool_Load = true
        self.isLoading = false
        self.rebuildRows()
        self.tblView.reloadData()
        self.setTheView()
    }

    /// A reconciliation committed (or finished): re-render from local data only.
    @objc func offlineCacheDidChange() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.viewIfLoaded?.window != nil else { return }
            // The first download finally produced usable Dispatch: leave the live-feed fallback for
            // the normal cached working set (its outcome notification then settles the header).
            if self.isFeedFallback, self.orderSource != .feed,
               let presentation = self.offlinePresentation(self.offlineQuery()),
               DispatchOfflineScreenPolicy.leavesFeedFallback(presentation: presentation) {
                self.reloadDispatch(reconcile: nil)
                return
            }
            guard self.isShowingOfflineCache,
                  let presentation = self.offlinePresentation(self.offlineQuery()) else { return }
            self.showOfflineCache(presentation)
            if !self.isReachable() {
                self.updateOfflineFreshnessLine()
            }
        }
    }

    @objc func offlineReconcileDidFinish(_ note: Notification) {
        let failed = (note.userInfo?["failed"] as? Bool) ?? true
        let tenant = note.userInfo?["tenantKey"] as? String
        DispatchQueue.main.async { [weak self] in
            // Review F3: another company's outcome (a sign-out/sign-in race) never settles this one.
            guard DispatchOfflineScreenPolicy.appliesReconcileOutcome(
                fromTenant: tenant, currentTenant: DispatchOfflineSync.currentSession()?.tenantKey) else { return }
            self?.applyReconcileOutcome(failed: failed)
        }
    }

    /// Settles the screen after a reconciliation: a failure (or offline) is flagged, a success
    /// clears the header — but never while any active mission is missing or stale (review F1).
    /// Never downloaded + the download failed online → the live feed, as before Phase 3 (the
    /// screen never sits on a spinner).
    func applyReconcileOutcome(failed: Bool) {
        guard self.viewIfLoaded?.window != nil, self.isShowingOfflineCache,
              let presentation = self.offlinePresentation(self.offlineQuery()) else { return }
        let online = self.isReachable()

        switch DispatchOfflineScreenPolicy.outcome(presentation: presentation, failed: failed, online: online,
                                                   hasFeedSnapshot: presentation == .notDownloaded && !online && self.hasFeedSnapshot) {
        case .fallBackToFeed:
            self.isAwaitingFirstDownload = false
            self.stopAnimatingView()
            // Online the live feed takes over. Offline it is the snapshot fallback: the screen keeps
            // listening, so the outcome of the run the returning connection starts reaches the feed.
            self.feedReplacedCache = online
            self.isFeedFallback = true
            self.reloadFromFeed()
        case .showNotDownloaded:
            self.showOfflineCache(presentation) // "isn't downloaded to this phone yet"
        case .flagOffline:
            self.showOfflineCache(presentation)
            self.updateOfflineFreshnessLine()
        case .flagNotCurrent:
            self.showOfflineCache(presentation)
            self.updateFreshnessLine(refreshFailed: true) // the list shown is the last saved one
        case .current:
            self.showOfflineCache(presentation)
            self.updateFreshnessLine(refreshFailed: false)
        }
    }

    /// Offline: Today says when the list was saved; All names the last downloaded day (D3).
    func updateOfflineFreshnessLine() {
        let text: String? = self.strSelectDay == "All"
            ? DispatchOfflineWorkingSet.offlineAllLine(throughDate: self.offlineThroughDate)
            : nil
        self.updateFreshnessLine(refreshFailed: true, text: text)
    }

    /// D4: manual tasks stay on the existing feed + cache (best effort, not offline-guaranteed).
    func fetchManualRider() {
        let params = self.currentFeedParams(page: "1", search: "")
        let ticket = self.feedRequests.ticket(for: params.feedScope)
        self.callAPIforDispatchManualRider(DispatchParameater: params, ticket: ticket) { [weak self] saved in
            DispatchQueue.main.async {
                // F4: another driver's (or day's, category's…) manual tasks never land on this view.
                guard let self = self, saved, self.isShowingOfflineCache, self.isCurrent(ticket) else { return }
                self.arrManualList = self.getDispatchManualData()
                self.rebuildRows()
                self.emptyDataView.isHidden = self.arrRows.count != 0 || self.isAwaitingFirstDownload
                self.tblView.reloadData()
            }
        }
    }

    /// Keeps a local change to a cached row until that mission's package revision changes.
    func rememberOfflineEdit(_ row: SchedulesModel, removed: Bool = false) {
        guard self.isShowingOfflineCache, let id = row.unique_id, let revision = self.offlineRevisions[id] else { return }
        self.offlineEdits[id] = (revision, removed ? nil : row)
    }

    /// Re-applies the local completion filter to the already-loaded rows and
    /// reloads the table (main thread; no network, no cache mutation).
    @objc func syncStateDidChange() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isLoading == false else { return }
            self.rebuildRows()
            self.emptyDataView.isHidden = self.arrRows.count != 0
            self.tblView.reloadData()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// Rebuilds the ONE rendered row list: order legs (server pagination
    /// order) woven with the driver's manual tasks by the web board's
    /// sort_key. Web-board rule: manual tasks belong to the Deliveries
    /// column, so Return-only hides them.
    func rebuildRows() {
        let scheduleType = self.selectScheduleType()
        self.arrRenderedManuals = DispatchWorkload.manualBelongs(inScheduleType: scheduleType) ? self.arrManualList : []
        var rows = DispatchWorkload.weave(
            orderSortKeys: self.arrDispatchList.map { $0.sort_key },
            manualSortKeys: self.arrRenderedManuals.map { $0.sort_key }
        )

        // Local-first: a leg durably completed on THIS phone leaves the Pending
        // working queue at display time. Only the rendered rows are filtered —
        // never arrDispatchList or its MMKV cache, so server truth underneath
        // stays intact — and the overlay outlives a page-1 feed replace, so the
        // row can never reinsert. Completed view stays unfiltered (retained
        // synced ops must not hide genuinely completed rows there).
        let operations = self.operationsSnapshot()
        self.driverStageOverlay = DriverStageOverlay.from(operations)
        if self.selectStatus == "1" {
            let overlay = EffectiveFieldState.CompletionOverlay.from(operations)
            if !overlay.isEmpty {
                rows = rows.filter { row in
                    guard case let .order(i) = row, i < self.arrDispatchList.count else { return true }
                    let objData = self.arrDispatchList[i]
                    return !overlay.isLegLocallyCompleted(orderProductUniqueId: objData.unique_id ?? "",
                                                          isDeliveryLeg: objData.is_delivered == false)
                }
            }
        }

        // Driver-filter reconciliation (2026-09): membership is DERIVED from
        // the row's ACTIVE leg on every rebuild — never sticky from cache. A
        // web reassignment updates the row's employee in the next feed; this
        // predicate makes the card leave the previous driver's rendered
        // workload on the SAME rebuild, whatever path updated the row. The
        // server applies the identical rule; caches and Sync Engine work are
        // never touched (display-time only). Phase 6 locked rule: only ASSIGNED
        // missions render — for a named driver AND for All Drivers, on both
        // tabs (the server ignores schedule_status, so each tab gets active
        // work) — so a row whose active leg has no driver never renders in a
        // normal Dispatch view.
        let selectedDriverId = Int(self.selectDriverID)   // "" (All Drivers) → nil
        rows = rows.filter { row in
            guard case let .order(i) = row, i < self.arrDispatchList.count else { return true }
            let objData = self.arrDispatchList[i]
            return DispatchWorkload.orderRowBelongs(selectedDriverId: selectedDriverId,
                                                    isDelivered: objData.is_delivered == true,
                                                    deliveryEmployeeId: objData.delivery_employee?.id,
                                                    pickupEmployeeId: objData.pickup_employee?.id)
        }
        self.arrRows = rows
    }

    /// The row as the card shows it: its copy with the driver's durable trip stage (Load Map &
    /// Go / Arrived saved on this phone) applied — review F2.
    func presentedRow(_ index: Int) -> SchedulesModel {
        let row = self.arrDispatchList[index]
        return DriverStagePresentation.applying(self.driverStageOverlay, to: row,
                                                serverObservedAt: self.serverObservedAt(for: row))
    }

    /// When the server was asked for the data this row shows (nil = unknown).
    func serverObservedAt(for row: SchedulesModel) -> Date? {
        self.isShowingOfflineCache ? self.offlineObservedAt[row.unique_id ?? ""] : self.feedObservedAt
    }

    /// Row → index into arrDispatchList, when the row is an order leg.
    func orderIndexForRow(_ row: Int) -> Int? {
        guard row < self.arrRows.count, case let .order(i) = self.arrRows[row], i < self.arrDispatchList.count else { return nil }
        return i
    }

    /// Row → the manual task, when the row is a manual card.
    func manualJobForRow(_ row: Int) -> DispatchManualJob? {
        guard row < self.arrRows.count, case let .manual(i) = self.arrRows[row], i < self.arrRenderedManuals.count else { return nil }
        return self.arrRenderedManuals[i]
    }

    /// Offline/stale indication (Phase 4 conventions): a cached list is never
    /// presented as current. Shown as a slim table header only when it says
    /// something (offline, or an aged snapshot).
    func updateFreshnessLine(refreshFailed: Bool, text override: String? = nil) {
        let text = override ?? QueueLineFreshness.line(lastServerSyncAt: self.lastDispatchServerSyncAt,
                                                       lastRefreshFailed: refreshFailed,
                                                       pendingCount: 0)
        let showsBanner = refreshFailed
        self.freshnessLineText = showsBanner ? text : nil
        self.renderBoardHeader()
    }

    /// The board's slim header, only when it has something to say: a shop trip still under
    /// way that Next Stop can continue (2026-10-21 — the driver left it with Main Menu or
    /// Back and has not confirmed the arrival), then the offline/stale line.
    func renderBoardHeader() {
        guard let table = self.tblView else { return }
        let width = table.frame.size.width > 0 ? table.frame.size.width : UIScreen.main.bounds.width
        let trip = self.nextStopTrip().tripToContinue(now: Date())
        guard trip != nil || self.freshnessLineText != nil else {
            table.tableHeaderView = nil
            return
        }

        let wrap = UIView(frame: CGRect(x: 0, y: 0, width: width, height: 0))
        var y: CGFloat = 0
        if let shop = trip {
            let resume = UIButton(type: .system)
            resume.setTitle("Heading to \(shop.name) · Continue Next Stop ›", for: .normal)
            resume.titleLabel?.font = SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, size: 14.0)
            resume.titleLabel?.adjustsFontSizeToFitWidth = true
            resume.titleLabel?.minimumScaleFactor = 0.8
            resume.setTitleColor(.secondary, for: .normal)
            resume.layer.borderWidth = 1
            resume.layer.borderColor = UIColor.secondary.cgColor
            resume.layer.cornerRadius = 8
            resume.accessibilityIdentifier = "dispatch.nextStop.continue"
            resume.frame = CGRect(x: 12, y: 6, width: width - 24, height: 36)
            resume.autoresizingMask = [.flexibleWidth]
            resume.addTarget(self, action: #selector(continueNextStopTapped), for: .touchUpInside)
            wrap.addSubview(resume)
            y = 48
        }
        if let text = self.freshnessLineText {
            self.lblFreshness.text = text
            self.lblFreshness.font = SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, size: 12.0)
            self.lblFreshness.textColor = .secondaryText
            self.lblFreshness.textAlignment = .center
            self.lblFreshness.frame = CGRect(x: 0, y: y, width: width, height: 26)
            self.lblFreshness.autoresizingMask = [.flexibleWidth]
            wrap.addSubview(self.lblFreshness)
            y += 26
        }
        wrap.frame.size.height = y
        table.tableHeaderView = wrap
    }

    /// Back into Next Stop for the trip under way: the arrival can be confirmed, or the next
    /// mission chosen. Nothing was completed here, so no mission is handed in.
    @objc func continueNextStopTapped() {
        self.beginNextStopFlow(completed: nil)
    }
    
    func selectScheduleType() -> String{
        if self.isDeliverySelect == true && self.isReturnSelect == false {
            return "Delivery"
        }
        else if self.isDeliverySelect == false && self.isReturnSelect == true {
            return "Return"
        }
        return "All"
    }

     
    func APICall() {
        let params = self.currentFeedParams(page: "\(self.pageCount)")
        self.fetchDispatchOrders(DispatchParameater: params, overrideLocal: true)
    }
    
    
    func setTheView(){
        self.objSearchIndicator.isHidden = true
        self.objSearchIndicator.stopAnimating()

        self.viewSelectDriver.backgroundColor = .clear

        // Today / All toggle (design only) — pinned to the right of the "All Driver" row
        if segmentedControl.superview == nil {
            segmentedControl.translatesAutoresizingMaskIntoConstraints = false
            segmentedControl.selectedSegmentIndex = 0   // default: Today
            segmentedControl.backgroundColor = .clear
            segmentedControl.selectedSegmentTintColor = .secondaryView
            segmentedControl.layer.borderWidth = 1
            segmentedControl.layer.borderColor = UIColor.secondaryView?.cgColor
            segmentedControl.layer.cornerRadius = 8
            segmentedControl.layer.masksToBounds = true
            segmentedControl.setTitleTextAttributes([
                .foregroundColor: UIColor.secondaryView ?? .cyan,
                .font: SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, size: 12.0)
            ], for: .normal)
            segmentedControl.setTitleTextAttributes([
                .foregroundColor: UIColor.black,
                .font: SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, size: 12.0)
            ], for: .selected)

            segmentedControl.addTarget(self, action: #selector(segmentDayChanged(_:)), for: .valueChanged)

            self.viewSelectDriver.addSubview(segmentedControl)

            NSLayoutConstraint.activate([
                segmentedControl.trailingAnchor.constraint(equalTo: self.viewSelectDriver.trailingAnchor, constant: -16),
                segmentedControl.centerYAnchor.constraint(equalTo: self.viewSelectDriver.centerYAnchor),
                segmentedControl.widthAnchor.constraint(equalToConstant: 116),
                segmentedControl.heightAnchor.constraint(equalToConstant: 28)
            ])
        }

        
        //SET IMAGE
        imgColor(imgColor: self.imgDelivery, colorHex: .secondary)
        imgColor(imgColor: self.imgPickup, colorHex: .secondary)
        self.setDeliveryType()
        
        //SET FONT
        self.lblDelivery.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 18, text: str.strDelivery)
        self.lblPickup.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 18, text: str.strPickup)
        
        self.setTheType()
        
        //SET DRIVER
        imgColor(imgColor: self.imgSelectDriver, colorHex: .secondary)
        self.lblSelectDriver.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: self.selectDriver)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1){
            //STOP LOADING
            self.stopLoading()
            self.isLoading = false
            
            //NO DATA — the rendered mixed workday (orders + manual tasks). Online with no
            //offline Dispatch downloaded yet is "loading", not "no results".
            self.emptyDataView.isHidden = true
            if self.arrRows.count == 0 && !self.isAwaitingFirstDownload {
                self.emptyDataView.isHidden = false
            }
            
            //RELOAD DATA
            self.tblView.reloadData()
        }

    }
    
    func setTheType(){
       
        
        self.lblDelivery.textColor = self.isDeliverySelect == true ? .background : .primary
        self.lblPickup.textColor = self.isReturnSelect == true ? .background : .primary

        //SET VIEW
        self.viewDelivery.viewCorneRadius(radius: 10.0, isRound: false)
        self.viewPickup.viewCorneRadius(radius: 10.0, isRound: false)
        self.viewDelivery.viewBorderCorneRadius(borderColour: .secondary)
        self.viewPickup.viewBorderCorneRadius(borderColour: .secondary)
        
        self.viewDelivery.backgroundColor = self.isDeliverySelect == true ? .secondary : .clear
        self.viewPickup.backgroundColor = self.isReturnSelect == true ? .secondary : .clear
        
    }
    
    func setDeliveryType(){
        
        
        self.imgSelectDelivery.image = UIImage(named: "icon_unCheck")
        self.imgSelectPickup.image = UIImage(named: "icon_unCheck")
        if self.isSelectDelivery && self.isSelectPickup{
            self.selectDeliveryType = "All"
            
            self.imgSelectDelivery.image = UIImage(named: "icon_Check")
            self.imgSelectPickup.image = UIImage(named: "icon_Check")
        }
        else if self.isSelectDelivery && !self.isSelectPickup{
            self.selectDeliveryType = "Truck"
            self.imgSelectDelivery.image = UIImage(named: "icon_Check")

        }
        else if self.isSelectPickup && !self.isSelectDelivery{
            self.selectDeliveryType = "Store"
            self.imgSelectPickup.image = UIImage(named: "icon_Check")
        }
    }
 
    
    func stopLoading(){
        indicatorHide()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1){
            self.dispatchPlaceholderMarker.remove()
        }
    }
    
    
    
    func setSearchBar(isHide : Bool){
        //SET VIEW
        self.viewSearchMain.backgroundColor = .background
        self.viewSearchMain.viewCorneRadius(radius: 0.0, isRound: true)
        self.viewSearchMain.viewBorderCorneRadius(borderColour: .secondary)

        self.btnCancelSearch.configureLable(bgColour: .clear, textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: "Cancel")
        self.txtSearch.configureText(bgColour: UIColor.clear, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14.0, text: "", placeholder: str.strSearch)
        self.txtSearch.clearButtonMode = .whileEditing
        self.txtSearch.text = ""
        
        //SET SEARCH TEXT
        self.txtSearch.addTarget(self, action: #selector(textFieldDidChangeSearch), for: .editingDidEndOnExit)
        
        self.viewSearch.isHidden = true
        self.viewDelivery.isHidden = false
        self.viewPickup.isHidden = false
        
        //SEARCH VIEW
        self.con_statusHeight.constant = 0
        self.con_searchTop.constant = -(self.viewSearch.frame.size.height)
        if isHide == false{
            self.con_statusHeight.constant = 0
            self.viewDelivery.isHidden = true
            self.viewPickup.isHidden = true
            UIView.animate(withDuration: 0.2) {
                self.viewSearch.isHidden = false
                self.con_searchTop.constant = 0
                self.txtSearch.becomeFirstResponder()
                self.view.layoutIfNeeded()
            }
        }
        
        
    }
    
    // MARK: - UITEXTFIELD
    @objc func textFieldDidChangeSearch() {
        let strSearch = self.txtSearch.text?.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines) ?? ""
        if strSearch.count <= 3{
            return
        }
        
        //GET STORE LIST
        self.objSearchIndicator.isHidden = true
        self.objSearchIndicator.stopAnimating()
        if strSearch != "" && strSearch.count >= 3{
            //CALL API
            self.callAPI(search: strSearch)
        }
        else{
            //CALL API
            self.callAPI(search: "")
        }
    }
    
    func callAPI(search: String){
        // Dispatch offline (Phase 3): a filter change with no search re-renders the cache locally.
        if search.isEmpty, self.orderSource != .feed {
            self.reloadDispatch(reconcile: nil)
            return
        }

        //CALL API
        self.feedRequests.restart() // F4: a new search / filter obsoletes every answer in flight
        self.feedObservedAt = nil
        self.objSearchIndicator.isHidden = false
        self.objSearchIndicator.startAnimating()
        self.pageCount = 1
        self.isLoading = true
        self.arrDispatchList = []
        self.emptyDataView.isHidden = true

        self.selectDeliveryType = self.selectDeliveryType == "" ? "All" : self.selectDeliveryType
        
        
        let params = self.currentFeedParams(page: "\(self.pageCount)", search: search)
        self.fetchDispatchOrders(DispatchParameater: params, overrideLocal: true)

        
        
        //RELOAD TABLE
        self.tblView.reloadData()
    }
}


extension DispatchListViewController : FilterProtocol{
    func SelectFilter(categoryID: Int, strStatus: String, strPaymentType: String, strDeliveryType: String, strNotificationType: String) {
        self.selectCategoryID = ""
        self.selectDeliveryType = ""

        if categoryID != 0{
            self.selectCategoryID = "\(categoryID)"
        }
        
        
        if strDeliveryType == "Pending"{
            self.selectStatus = "1"
        }
        else if strDeliveryType == "Completed"{
            self.selectStatus = "2"
        }
        
        
        //CALL API
        self.setDeliveryType()
        self.setNavigation()
        self.callAPI(search: self.txtSearch.text ?? "")
    }
}
// MARK: - Button Actions

extension DispatchListViewController {

    
    @IBAction func btnDeliveryClicked(_ sender: UIButton) {
        if self.isDeliverySelect == false{
            self.isDeliverySelect = true
        }
        else{
            self.isDeliverySelect = false
        }
        
        
        //SET VIEW
        self.setTheType()
        
        //CALL API
        self.reloadDispatch(reconcile: nil)
    }
    
    @IBAction func btnPickupClicked(_ sender: UIButton) {
        if self.isReturnSelect == false{
            self.isReturnSelect = true
        }
        else{
            self.isReturnSelect = false
        }
        
        //SET VIEW
        self.setTheType()

        //CALL API
        self.reloadDispatch(reconcile: nil)
    }
    
    @IBAction func btnSelectTypeClicked(_ sender: UIButton) {
        if sender.tag == 100{
            if self.isSelectDelivery{
                self.isSelectDelivery = false
            }
            else{
                self.isSelectDelivery = true
            }
        }
        else if sender.tag == 101{
            if self.isSelectPickup{
                self.isSelectPickup = false
            }
            else{
                self.isSelectPickup = true
            }
        }
        
        //SET DATA
        self.setDeliveryType()
        
        //CALL API
        self.callAPI(search: self.txtSearch.text ?? "")

    }
    
    
    @objc func segmentDayChanged(_ sender: UISegmentedControl) {
        self.strSelectDay = sender.selectedSegmentIndex == 0 ? "Today" : "All"
        self.reloadDispatch(reconcile: nil)
    }

    @IBAction func btnSelectDriverClicked(_ sender: UIButton) {
       // self.view.endEditing(true)
        
        if self.arrDriverEmployesList.count == 0{
            return
        }

        
        actionPicker(sender, strTitle: "Select Driver", arrData: self.arrDriverEmployesList.compactMap { $0.name}, selectValue: self.lblSelectDriver.text ?? "") { index, selectValue in
            
            self.selectDriver = selectValue
            self.lblSelectDriver.text = selectValue

            if selectValue == "All Drivers"{
                self.selectDriverID = ""
            }
            else{
                self.selectDriverID = "\(self.arrDriverEmployesList[index].id ?? 0)"
            }

            //SAVE SELECTED DRIVER FOR TODAY (auto-resets next day)
            self.saveSelectedDriverForToday(name: self.selectDriver, id: self.selectDriverID)

            //RELOAD — local filtering over the company-wide cache: no request (Phase 3)
            self.reloadDispatch(reconcile: nil)
        }
    }
}


//MARK: - LOCAL DATABASE MANAGE
extension DispatchListViewController{

    // MARK: - Selected Driver (per-day persistence)
    private var kDriverName: String { "dispatchSelectedDriverName" }
    private var kDriverID: String   { "dispatchSelectedDriverID" }
    private var kDriverDate: String { "dispatchSelectedDriverDate" }

    private func todayDateString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    /// Saves the selected driver with today's date.
    func saveSelectedDriverForToday(name: String, id: String) {
        let defaults = UserDefaults.standard
        defaults.set(name, forKey: kDriverName)
        defaults.set(id, forKey: kDriverID)
        defaults.set(todayDateString(), forKey: kDriverDate)
    }

    /// Dispatch parity (Phase 6A): the Dispatch screen is MY workday by
    /// default. The logged-in user is the default driver scope — sending an
    /// empty driver_id made the server return EVERY driver's jobs, which is
    /// why a reassignment away from this driver never reliably disappeared.
    /// "All Drivers" (and any other driver) remains selectable in the picker.
    private func loggedInDriverDefault() -> (name: String, id: String) {
        let user = UserDefaults.standard.user
        if let id = user?.id, !id.isEmpty {
            return (user?.full_name ?? "My Jobs", id)
        }
        return ("All Drivers", "")
    }

    /// Restores the saved driver only if it was chosen today; otherwise resets
    /// to the logged-in driver.
    func restoreSelectedDriverForToday() {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: kDriverDate) == todayDateString() {
            let fallback = self.loggedInDriverDefault()
            self.selectDriver   = defaults.string(forKey: kDriverName) ?? fallback.name
            self.selectDriverID = defaults.string(forKey: kDriverID) ?? fallback.id
        } else {
            // New day → clear the stored selection and default to MY jobs
            let fallback = self.loggedInDriverDefault()
            self.selectDriver   = fallback.name
            self.selectDriverID = fallback.id
            defaults.removeObject(forKey: kDriverName)
            defaults.removeObject(forKey: kDriverID)
            defaults.removeObject(forKey: kDriverDate)
        }
    }

    // MARK: - Fetch Orders (Main Controller)
    func fetchDispatchOrders(DispatchParameater : DispatchParameater, overrideLocal: Bool = false) {
        
        let params = DispatchParameater
        let ticket = self.feedRequests.ticket(for: params.feedScope)
        callAPIforGetDispatchList(DispatchParameater: params, ticket: ticket) { [weak self] isSaved in
            guard let self = self else { return }
            // Review F4: a late answer for a scope the employee has left — another driver, day,
            // leg, status, category, search or transport mode, or an older request generation —
            // never replaces what is on screen now. The feed must also still own the view.
            guard self.isCurrent(ticket), !self.isShowingOfflineCache || self.orderSource == .cacheThenFeed else { return }
            self.isAwaitingFirstDownload = false
            
            self.isLoading = false
            self.stopAnimatingView()
            self.objRefresh?.endRefreshing()
            if params.page == "1" {
                self.arrDispatchList = []
            }
            
            if isSaved {
                if params.page == "1" { self.feedObservedAt = ticket.startedAt }
                let localData = self.getDispatchOrderData(schedule_type: DispatchParameater.schedule_type)

                if overrideLocal {
                    // Replace all old data — server truth wins: a job
                    // reassigned to another driver is GONE after this.
                    self.arrDispatchList = localData
                } else {
                    // Append only new unique orders (later pages of the SAME
                    // server snapshot generation).
                    let newItems = localData.filter { newItem in
                        !self.arrDispatchList.contains(where: { $0.id == newItem.id })
                    }
                    self.arrDispatchList.append(contentsOf: newItems)
                }

                // Manual tasks are a page-1 rider; re-read the reconciled cache.
                self.arrManualList = self.getDispatchManualData()
                // Pending + All online (D3): the live feed now owns the list.
                if self.orderSource == .cacheThenFeed { self.feedReplacedCache = true }
                self.rebuildRows()

                // Pagination Control — the server's pagination block is
                // authoritative (the old accumulated-count heuristic locked
                // the screen into an append-only merge forever).
                if self.pageCount < self.serverLastPage {
                    self.bool_Load = false
                    self.pageCount += 1
                } else {
                    self.bool_Load = true
                }

                self.updateFreshnessLine(refreshFailed: false)
            } else {
                self.bool_Load = true
                if self.orderSource == .cacheThenFeed, !self.feedReplacedCache,
                   let presentation = self.offlinePresentation(self.offlineQuery()) {
                    // The All feed failed: keep showing the cached horizon, not an empty list.
                    self.showOfflineCache(presentation)
                    self.updateOfflineFreshnessLine()
                    return
                }
                self.updateFreshnessLine(refreshFailed: true)
            }

            DispatchQueue.main.async {
                self.setTheView()
            }
        }
    }
        
    /// The parameters for the list the screen shows now — ONE builder for every feed request
    /// (first page, next page, search, the Manual Dispatch rider) and for the current scope.
    func currentFeedParams(page: String, search: String? = nil) -> DispatchParameater {
        DispatchParameater(page: page, schedule_type: self.selectScheduleType(),
                           schedule_status: self.selectStatus == "1" ? "Pending" : "Completed",
                           category_id: self.selectCategoryID, search: search ?? (self.txtSearch?.text ?? ""),
                           transport_mode: self.selectDeliveryType, date_filter: self.strSelectDay,
                           driver_id: self.selectDriverID)
    }

    /// Review F4: the answer still belongs to the scope on screen, in the current request generation.
    func isCurrent(_ ticket: DispatchFeedRequests.Ticket) -> Bool {
        self.feedRequests.accepts(ticket, currentScope: self.currentFeedParams(page: "1").feedScope)
    }

    // MARK: - Get Local Data
    /// The last live Dispatch list this phone saw for the current tab (the MMKV feed snapshot).
    var hasFeedSnapshot: Bool { !self.getDispatchOrderData(schedule_type: self.selectScheduleType()).isEmpty }

    func getDispatchOrderData(schedule_type: String) -> [SchedulesModel] {
        if let override = self.feedSnapshotOverride { return override(schedule_type) }
        if let arr = SDKUserDefault.getMappableArray(SchedulesModel.self, for: "\(kFileStorageName.kDispatchJobList.rawValue)_\(schedule_type)_\(self.strSelectDay)_\(self.selectDriverID)") {
            return arr
        }
        return []
    }

    /// MMKV key for the driver's Manual Dispatch cache. Deliberately NOT
    /// keyed by schedule_type: the manual set is one list; the Delivery /
    /// Return rendering rule is applied at weave time.
    func manualCacheKey() -> String {
        return self.manualCacheKey(dateFilter: self.strSelectDay, driverId: self.selectDriverID)
    }

    /// The slot for one request's scope (F4: an answer is written where IT belongs, never
    /// wherever the screen happens to be when it lands).
    func manualCacheKey(dateFilter: String, driverId: String) -> String {
        return "kDispatchManualList_\(dateFilter)_\(driverId)"
    }

    func getDispatchManualData() -> [DispatchManualJob] {
        return self.getDispatchManualData(key: self.manualCacheKey())
    }

    func getDispatchManualData(key: String) -> [DispatchManualJob] {
        return SDKUserDefault.getCodableArray(DispatchManualJob.self, for: key) ?? []
    }

    /// Persists the in-memory order list back to its cache slot and re-weaves
    /// the rendered rows — the single write path every local mutation
    /// (checklist update, driver change, row removal) goes through, so the
    /// cache and the screen can never drift apart.
    func persistOrderListAndRebuild() {
        // Dispatch offline (Phase 3): the durable cache is the source — never write the
        // legacy MMKV slot from it (local edits live in offlineEdits).
        if self.isShowingOfflineCache {
            self.rebuildRows()
            return
        }
        SDKUserDefault.saveMappableArray(self.arrDispatchList, for: "\(kFileStorageName.kDispatchJobList.rawValue)_\(self.selectScheduleType())_\(self.strSelectDay)_\(self.selectDriverID)")
        self.rebuildRows()
    }
}



//MARK: -- TABLE CELL --
class DispatchListCell : UITableViewCell{
    @IBOutlet weak var lblOrderNumber: UILabel!
    @IBOutlet weak var lblName: UILabel!
    @IBOutlet weak var lblPhone: UILabel!
    @IBOutlet weak var viewLine: UIView!
    @IBOutlet weak var lblProductName: UILabel!
    @IBOutlet weak var imgCall: UIImageView!
    @IBOutlet weak var btnCall: UIButton!
    @IBOutlet weak var lblDateTime: UILabel!
    @IBOutlet weak var imgOrderType: UIImageView!
    @IBOutlet weak var lblStatus: UILabel!
    @IBOutlet weak var btnStatus: UIButton!
    @IBOutlet weak var viewStatus: UIView!


    @IBOutlet weak var lblAddress: UILabel!
    @IBOutlet weak var btnAddress: UIButton!

    @IBOutlet weak var lblReturnAddress: UILabel!
    @IBOutlet weak var btnReturnAddress: UIButton!
    
    @IBOutlet weak var lblDriver: UILabel!
    @IBOutlet weak var imgDriver: UIImageView!
    @IBOutlet weak var btnDriver: UIButton!

    /// Sets the customer name and, when overdue, prepends an inline red warning icon
    /// INSIDE the name label so the layout/spacing doesn't move.
    func setName(_ number: String, overdue: Bool) {
        let font = lblOrderNumber.font ?? UIFont.systemFont(ofSize: 14)
        let color = lblOrderNumber.textColor ?? .label

        guard overdue else {
            lblOrderNumber.text = number
            return
        }

        let attachment = NSTextAttachment()
        let cfg = UIImage.SymbolConfiguration(pointSize: font.pointSize, weight: .bold)
        attachment.image = UIImage(systemName: "exclamationmark.triangle.fill", withConfiguration: cfg)?
            .withTintColor(.systemRed, renderingMode: .alwaysOriginal)

        let result = NSMutableAttributedString(attachment: attachment)
        result.append(NSAttributedString(string: "  " + number,
                                         attributes: [.font: font, .foregroundColor: color]))
        lblOrderNumber.attributedText = result
    }

    func getAnimableSubviews() -> [UIView] {
        return [UIView](getAllSubviews())
    }
    
    private func getAllSubviews() -> [UIView] {
        return [
            lblName,
            viewStatus,
            lblPhone,
            imgCall,
            lblProductName,
            viewLine,
            lblAddress,
            lblReturnAddress,
            lblDateTime,
            imgOrderType,
            lblDriver,
            imgDriver
        ]
    }
}


//MARK: -- UITABEL DELEGATE --

extension DispatchListViewController : UITableViewDelegate, UITableViewDataSource, MFMessageComposeViewControllerDelegate , OrderDetailsDelegate, UpdateDriverDelegate{


    
    
    // MARK: - LODING VIEW
    func setupTableView() {
        let viewFooter = UIView(frame: CGRect(x: 0, y: 0, width: self.tblView.frame.size.width, height: 40))
        
        _loadingView = UIActivityIndicatorView(style: .medium)
        _loadingView.color = .primary
        viewFooter.addSubview(_loadingView)
        self.tblView.tableFooterView = viewFooter
        _loadingView.isHidden = true
        _loadingView.frame = CGRect(x: viewFooter.frame.size.width / 2 - 15 , y: 0, width: 30, height: 30)
        _loadingView.center = CGPoint(x: viewFooter.frame.size.width / 2, y: _loadingView.center.y)
    }
    
    func startAnimatingView() {
 
        _loadingView.center = CGPoint(x: self.tblView.frame.size.width / 2, y: _loadingView.center.y)
        _loadingView.startAnimating()
        _loadingView.isHidden = false
    }
    
    func stopAnimatingView() {
        _loadingView.stopAnimating()
        _loadingView.isHidden = true
    }
    
    
    //MARK: - Scrollview Delegate -
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.view.endEditing(true)
        
        guard scrollView == tblView else { return }
        
        let offsetY = scrollView.contentOffset.y
        let contentHeight = scrollView.contentSize.height
        let frameHeight = scrollView.frame.size.height
        
        if offsetY > contentHeight - frameHeight - 50, !bool_Load, !isLoading, txtSearch.text?.isEmpty == true {
            bool_Load = true
            isLoading = true
            
            //START LOADING
            startAnimatingView()
            
            //CALL API — the next page of the SAME list (same scope, same request generation)
            let params = self.currentFeedParams(page: "\(self.pageCount)")
            self.fetchDispatchOrders(DispatchParameater: params)

        }
    }
    
    
    //HEADER SECTION
    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if isLoading{
            return 10
        }
        else{
            return self.arrRows.count
        }
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return UITableView.automaticDimension
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        // MANUAL DISPATCH card (mixed workday — Phase 6A). Rendered from its
        // own programmatic cell; never forced through the order-shaped cell.
        if !isLoading, let manualJob = self.manualJobForRow(indexPath.row),
           let manualCell = tableView.dequeueReusableCell(withIdentifier: ManualDispatchListCell.reuseId) as? ManualDispatchListCell {
            // Combined dispatch: where this task sits in its group among the
            // rendered manual tasks, and its items with any durable local
            // confirmation applied.
            var placement: DispatchCombinedPlacement? = nil
            if indexPath.row < self.arrRows.count, case let .manual(manualIndex) = self.arrRows[indexPath.row] {
                placement = DispatchWorkload.combinedPlacement(at: manualIndex, in: self.arrRenderedManuals)
            }
            let items = DispatchManualItemProgress.effectiveItems(serverItems: manualJob.items ?? [],
                                                                  operations: KabbaSync.engine?.snapshot() ?? [],
                                                                  manualTaskUniqueId: manualJob.unique_id)
            manualCell.configure(with: manualJob, placement: placement, items: items)
            return manualCell
        }

        if let cell = tableView.dequeueReusableCell(withIdentifier: "DispatchListCell") as? DispatchListCell{
            cell.backgroundColor = UIColor.clear
            cell.viewLine.isHidden = false

            if isLoading {
                cell.viewLine.isHidden = true
                self.dispatchPlaceholderMarker.register(cell.getAnimableSubviews())
                self.dispatchPlaceholderMarker.startAnimation()
                return cell
            }

            guard let orderIndex = self.orderIndexForRow(indexPath.row) else {
                return cell
            }

            //GET DATA — with the driver's durable trip stage (F2)
            let objData = self.presentedRow(orderIndex)

            //OVERDUE FLAG — delivery rows use is_delivery_overdue, pickup rows use is_pickup_overdue
            let isRowOverdue = (objData.is_delivered == false) ? (objData.is_delivery_overdue ?? false) : (objData.is_pickup_overdue ?? false)

            //SET FONT
            cell.lblOrderNumber.configureLable(textAlignment: .right, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14, text: "#\(objData.order?.id ?? 0)")
            cell.setName("#\(objData.order?.id ?? 0)", overdue: isRowOverdue)

            cell.lblName.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "\(objData.order?.customer_name ?? "")")
            
//            #if DEBUG
//            cell.lblName.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "\(objData.id ?? 0) : \(objData.name ?? "")")
//            #endif
            cell.lblPhone.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "\(objData.order?.customer_phone ?? "")")
            imgColor(imgColor: cell.imgCall, colorHex: .secondary)
            
//            cell.lblDelivery.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strLinces)
            
            //SET ADDRESS
            cell.lblPhone.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "\(objData.order?.customer_phone ?? "")")
            cell.lblPhone.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "\(objData.order?.customer_phone ?? "")")
            cell.lblDriver.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "+ Assign")

            //SET ADDRESS
            //SET DATE
            var strDate : String = ""
            var strTime : String = ""
            
            imgColor(imgColor: cell.imgDriver, colorHex: .secondary)
            var textStart = "Start Point: Pending"
            var textEnd = "End Point: Pending"
            cell.btnAddress.isHidden = true
            cell.btnReturnAddress.isHidden = true
            
            cell.viewStatus.backgroundColor = .secondaryText
            cell.viewStatus.viewCorneRadius(radius: 10, isRound: false)

            // Button colour reflects driver progress: amber (pending) until the driver has saved a
            // Driver Checklist for this item, then green (started). Applies to delivery AND return.

            //CHECK STATUS
           
            
//            if objData.is_delivered == false {
//               
//            }
//            else{
//                //PICKUP CASE
//                is_arrived = objData.pickup_checklist?.is_arrived ?? false
//                ready_to_go_at = objData.pickup_checklist?.ready_to_go_at ?? ""
//                
//            }
//            
            if objData.is_delivered == false {
                //DELIVERY STATUS
//                let is_arrived: Bool = objData.delivery_checklist?.is_arrived ?? false
//                let ready_to_go_at: String = objData.delivery_checklist?.ready_to_go_at ?? ""
                let stringStatus : String = "Start Delivery"
//                if is_arrived == true{
//                    stringStatus = "Complete Delivery"
//                }
//                else if ready_to_go_at != ""{
//                    stringStatus = "Arrived Delivery"
//                }
//                
                
                //DELIVERY CASE — GREEN band = saved Driver Checklist progress for THIS
                //order product's delivery leg (local or server). Progress indicator only:
                //it never changes routing (Start always opens the Driver Checklist).
                let isDriverStarted = hasSavedDriverProgress(objData, leg: DriverChecklistLocalState.legDelivery)
                let ready_to_go_at: String = objData.delivery_checklist?.ready_to_go_at ?? ""

                cell.viewStatus.backgroundColor = hexStringToUIColor(hex: "4DA3FF")
                cell.viewStatus.viewBorderCorneRadius(borderColour: (ready_to_go_at != "" || isDriverStarted) ? .greenText : .clear, size: 4)
                cell.lblStatus.configureLable(textColor:  .background, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14, text: stringStatus)

                if let stack = cell.lblStatus.superview as? UIStackView,
                   let imgLogo = stack.arrangedSubviews.compactMap({ $0 as? UIImageView }).first {
                    stack.spacing = 8
                    imgLogo.transform = .identity
                    // Match the icon colour to the label (dark once ready to go). Reload the asset
                    // fresh as a template so the tint reliably applies.
                    imgLogo.image = UIImage(named: "icon_delivery_pending")?.withRenderingMode(.alwaysTemplate)
                    imgLogo.tintColor = ready_to_go_at != "" ? .primary : .background
                    stack.insertArrangedSubview(cell.lblStatus, at: 0)
                    stack.insertArrangedSubview(imgLogo, at: 1)
                }

                //SET DRIVER NAME
                if let objTransport = objData.delivery_employee, let name = objTransport.name{
                    cell.lblDriver.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: name)
                }
                
                //GET DELIVERY DATA
                strDate = "\(objData.delivery_date ?? "")"
                strTime = "\(objData.delivery_time ?? "")"
                
                //GET ADDRESS
                var locationDelivery : String = "Pending"
                if let objData = objData.objEquipment{
                    if let objDelivery = objData.equipment_store, let name = objDelivery.name{
                        locationDelivery = name
                    }
                }
                
                cell.lblAddress.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16, text: locationDelivery)
                
                cell.lblReturnAddress.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16, text: "\(objData.order?.objDeliveryAddress?.full_address ?? "")")
                cell.btnReturnAddress.isHidden = false

                textStart = "Start Point: \(locationDelivery)"
                textEnd = "End Point:\n\(objData.order?.objDeliveryAddress?.full_address ?? "")"

            }
            else {
                //PICKUP STATUS
//                let is_arrived: Bool = objData.pickup_checklist?.is_arrived ?? false
//                let ready_to_go_at: String = objData.pickup_checklist?.ready_to_go_at ?? ""
                let stringStatus : String = "Start Return"
//                if is_arrived == true{
//                    stringStatus = "Complete Return"
//                }
//                else if ready_to_go_at != ""{
//                    stringStatus = "Arrived Return"
//                }
                


                //RETURN CASE — GREEN band = saved Driver Checklist progress for THIS
                //order product's return leg (local or server). Progress indicator only:
                //it never changes routing (Start always opens the Driver Checklist).
                let isDriverStarted = hasSavedDriverProgress(objData, leg: DriverChecklistLocalState.legPickup)
                let ready_to_go_at: String = objData.pickup_checklist?.ready_to_go_at ?? ""

                cell.viewStatus.backgroundColor = .secondaryText
                cell.viewStatus.viewBorderCorneRadius(borderColour: (ready_to_go_at != "" || isDriverStarted) ? .greenText : .clear, size: 4)
                cell.lblStatus.configureLable(textColor: .background, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14, text: stringStatus)

                //RETURN BUTTON — flipped logo first then text; green only once the driver started
                if let stack = cell.lblStatus.superview as? UIStackView,
                   let imgLogo = stack.arrangedSubviews.compactMap({ $0 as? UIImageView }).first {
                    // Smaller gap: the flipped truck's speed-lines sit next to the text and add visual space
                    stack.spacing = 2
                    imgLogo.transform = CGAffineTransform(scaleX: -1, y: 1)
                    // Match the icon colour to the label (dark once ready to go). Reload the asset
                    // fresh as a template so the tint reliably applies.
                    imgLogo.image = UIImage(named: "icon_delivery_pending")?.withRenderingMode(.alwaysTemplate)
                    imgLogo.tintColor = ready_to_go_at != "" ? .primary : .background
                    stack.insertArrangedSubview(imgLogo, at: 0)
                    stack.insertArrangedSubview(cell.lblStatus, at: 1)
                }

                //SET DRIVER NAME
                if let objTransport = objData.pickup_employee, let name = objTransport.name{
                    cell.lblDriver.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: name)
                }
                
                //GET PICKUP DATA
                strDate = "\(objData.pickup_date ?? "")"
                strTime = "\(objData.pickup_time ?? "")"

                //GET ADDRESS
                var locationDelivery : String = "Pending"
                if let objData = objData.objEquipment{
                    if let objDelivery = objData.equipment_store, let name = objDelivery.name{
                        locationDelivery = name
                    }
                }

                cell.lblAddress.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16, text: "\(objData.order?.objDeliveryAddress?.full_address ?? "")")
                cell.btnAddress.isHidden = false

                cell.lblReturnAddress.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16, text: locationDelivery)

                textStart = "Start Point:\n\(objData.order?.objDeliveryAddress?.full_address ?? "") "
                textEnd = "End Point: \(locationDelivery)"

            }
            
            

            //START POINT
            let linkTextStartWithColor = "Start Point:"
            let rangeStart = (textStart as NSString).range(of: linkTextStartWithColor)
            let attributedStartString = NSMutableAttributedString(string:textStart)
            attributedStartString.addAttribute(NSAttributedString.Key.foregroundColor, value: UIColor.secondary , range: rangeStart)

            cell.lblAddress.attributedText = attributedStartString
            cell.lblAddress.numberOfLines = 2
            
            //END POINT
            let linkTextEndWithColor = "End Point:"
            let rangeEnd = (textEnd as NSString).range(of: linkTextEndWithColor)
            let attributedEndString = NSMutableAttributedString(string:textEnd)
            attributedEndString.addAttribute(NSAttributedString.Key.foregroundColor, value: UIColor.secondary , range: rangeEnd)

            cell.lblReturnAddress.attributedText = attributedEndString
            cell.lblReturnAddress.numberOfLines = 2
            
            
            //SET IMAGE
            if objData.delivery_transport_mode == "Truck"{
                cell.imgOrderType.image = UIImage(named: "icon_delivery_pending")
            }
            else{
                cell.imgOrderType.image = UIImage(named: "icon_store")
            }
            
            cell.lblDateTime.configureLable(textColor: .primary.withAlphaComponent(0.6), fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "\(strDate) \(strTime)")
            imgColor(imgColor: cell.imgOrderType, colorHex: .background)
            
          
            
            //SET STORE NAME
            cell.lblProductName.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 18, text: "\(objData.product_name ?? "")")
            // Known damage of a machine coming back, or why On My Way was refused.
            DispatchDamageNotice.apply(DispatchDamageNotice.notice(for: objData, operations: KabbaSync.engine?.snapshot() ?? []),
                                       name: objData.product_name ?? "", to: cell.lblProductName)
            
                    
            // BUTTON ACTION — tags carry the ORDER-ARRAY index (not the table
            // row): manual cards share the table, so row numbers no longer
            // line up with arrDispatchList, and every handler + child-screen
            // callback (checklist update, driver change, row removal) indexes
            // arrDispatchList.
            cell.btnCall.tag = orderIndex
            cell.btnCall.addTarget(self, action: #selector(self.btnCallClicked(_:)), for: .touchUpInside)

            cell.btnAddress.tag = orderIndex
            cell.btnAddress.addTarget(self, action: #selector(self.btnMapClicked(_:)), for: .touchUpInside)

            cell.btnReturnAddress.tag = orderIndex
            cell.btnReturnAddress.addTarget(self, action: #selector(self.btnMapClicked(_:)), for: .touchUpInside)

            cell.btnDriver.tag = orderIndex
            cell.btnDriver.addTarget(self, action: #selector(self.btnAssingDriverClicked(_:)), for: .touchUpInside)

            cell.btnStatus.tag = orderIndex
            cell.btnStatus.addTarget(self, action: #selector(self.btnStatusCallClicked(_:)), for: .touchUpInside)

            cell.layoutIfNeeded()
            return cell

        }
        return UITableViewCell()
    }
    
    
    func setFontAttributes(str : String, fontName: String , fontSize: Double) -> NSMutableAttributedString{
        let yourAttributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: UIColor.primary ,
            .font: SetTheFont(fontName: fontName, size: fontSize),
        ]

        
        let attributeString = NSMutableAttributedString(
            string: str,
            attributes: yourAttributes
        )

        return attributeString
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        // Manual card → Task Details (status progression lives there).
        if let manualJob = self.manualJobForRow(indexPath.row) {
            let detail = ManualDispatchDetailViewController()
            detail.item = manualJob
            detail.onChanged = { [weak self] in self?.refreshList() }
            let taskUniqueId = manualJob.unique_id ?? ""
            detail.onCompleted = { [weak self] in
                self?.beginNextStopFlow(completed: taskUniqueId.isEmpty ? nil : .manualTask(uniqueId: taskUniqueId))
            }
            self.navigationController?.pushViewController(detail, animated: true)
        }
    }
    
    @objc func btnStatusCallClicked(_ sender : UIButton) {
        if self.arrDispatchList.count == 0{
            return
        }
        guard sender.tag < self.arrDispatchList.count else { return }
        // The active leg's driver must be assigned before a mission can start.
        let objData = self.arrDispatchList[sender.tag]
        let driver = objData.is_delivered == false ? objData.delivery_employee : objData.pickup_employee
        let isDriverAssign = driver?.name != nil

        if isDriverAssign == false {
            self.strAssignDriver(index: sender.tag)
        }
        else {
            self.openMission(at: sender.tag)
        }
    }

    /// Start Delivery / Start Return: ONE derivation of where the driver is
    /// (DeliveryWorkflowStage, spec §3.3) from the durable stores this screen
    /// already has, then the screen that stage names (DeliveryWorkflowRouting,
    /// §5) — the Assembly Review with the driver origin, Screen 2, or Main Order
    /// after Arrived. Nothing here is stored; the stage IS the resume point.
    func openMission(at index: Int) {
        guard index < self.arrDispatchList.count else { return }
        let raw = self.arrDispatchList[index]
        self.openMission(row: raw, boardIndex: index, serverObservedAt: self.serverObservedAt(for: raw))
    }

    /// The ONE mission router, by row. `boardIndex` is the row's position in THIS board's
    /// list — or nil when the board does not hold it (Next Stop opened a mission this
    /// board's own filters hide). Then the same stage routing applies, but no screen is
    /// wired to write back into this board by position: there is no card here to update,
    /// and a position would name some OTHER mission.
    func openMission(row raw: SchedulesModel, boardIndex: Int?, serverObservedAt observedAt: Date?) {
        let isDeliveryLeg = raw.is_delivered == false
        let productId = raw.unique_id ?? ""
        let checklist = isDeliveryLeg ? raw.delivery_checklist : raw.pickup_checklist
        let serverTrip = DriverStagePresentation.serverState(checklist)

        // The ONE builder Dispatch, Screen 2 and the driver-origin review share. The leg's
        // completion is the ROW's flag (is_delivered / is_returned): the checklist block's
        // `is_delivered` is the server's Arrived latch (delivery_is_delivered), not completion.
        let stage = DriverMissionStage.stage(
            DriverMissionStage.Inputs(orderProductUniqueId: productId,
                                      isDeliveryLeg: isDeliveryLeg,
                                      serverTrip: serverTrip,
                                      serverObservedAt: observedAt,
                                      serverChecklist: checklist?.serverCopy,
                                      serverLegCompleted: isDeliveryLeg ? raw.is_delivered == true : raw.is_returned == true),
            review: self.cachedAssemblyReview(raw.order?.unique_id ?? "")?.data,
            operations: self.operationsSnapshot())

        switch DeliveryWorkflowRouting.destination(for: stage, isDeliveryLeg: isDeliveryLeg) {
        case .assemblyReview:
            ChecklistEntry.openAssemblyReview(
                on: self.navigationController,
                orderUniqueId: raw.order?.unique_id ?? "",
                orderNumber: "\(raw.order?.order_number ?? "")",
                focusOrderProductUniqueId: productId,
                origin: ChecklistEntry.Origin(kind: .driver(orderProductUniqueId: productId, enteredFrom: stage, isRevisit: false),
                                              selectIndex: boardIndex ?? 0, fromCheckListScreen: true,
                                              missionServerTrip: serverTrip, missionServerObservedAt: observedAt))
        case .driverChecklist:
            if let index = boardIndex {
                self.openDriverChecklist(at: index)
            } else {
                self.openDriverChecklist(offBoard: raw, serverObservedAt: observedAt)
            }
        case .mainOrder:
            if let details = Self.makeOrderDetails(for: raw, index: boardIndex ?? 0, serverObservedAt: observedAt) {
                self.navigationController?.pushViewController(details, animated: true)
            }
        case .none:
            break
        }
    }

    /// Screen 2 for the mission line — the Assembly Review's "Continue to Driver
    /// Checklist" finds the row by its id, never by a position that a refresh may
    /// have moved. Returns false when the line is no longer in this list.
    @discardableResult
    func openDriverChecklist(orderProductUniqueId: String) -> Bool {
        if let index = self.arrDispatchList.firstIndex(where: { $0.unique_id == orderProductUniqueId }) {
            self.openDriverChecklist(at: index)
            return true
        }
        // Next Stop opened this mission although this board's own filters hide it. Only
        // such a mission may be continued from outside the board's list, and only while it
        // is STILL the signed-in driver's remaining work — re-resolved now, never trusted
        // from when it was opened.
        guard self.nextStopHostedIds.contains(orderProductUniqueId),
              let mission = self.nextStopWorkday().orders.first(where: { $0.row.unique_id == orderProductUniqueId })
        else { return false }
        self.openDriverChecklist(offBoard: mission.row, serverObservedAt: mission.observedAt)
        return true
    }

    /// Screen 2 for the row — the same screen whatever stage it opens in
    /// (not started or On My Way); it derives its own state from the engine.
    func openDriverChecklist(at index: Int) {
        guard index < self.arrDispatchList.count else { return }
        // F2: the stage (button colour) comes from durable Sync Engine steps too.
        let objData = self.presentedRow(index)
        self.presentDriverChecklist(presented: objData, raw: self.arrDispatchList[index],
                                    serverObservedAt: self.serverObservedAt(for: objData), boardIndex: index)
    }

    /// Screen 2 for a mission this board does not hold (Next Stop; the board's filters hide
    /// it): the same screen, from the canonical row with this phone's durable trip stage
    /// applied, and NO write-back into this board.
    func openDriverChecklist(offBoard raw: SchedulesModel, serverObservedAt: Date?) {
        let presented = DriverStagePresentation.applying(DriverStageOverlay.from(self.operationsSnapshot()),
                                                         to: raw, serverObservedAt: serverObservedAt)
        self.presentDriverChecklist(presented: presented, raw: raw, serverObservedAt: serverObservedAt, boardIndex: nil)
    }

    /// `boardIndex` nil = no delegate: the checklist's answers are durable in the Sync
    /// Engine either way, and only a row this board holds has a card to refresh.
    private func presentDriverChecklist(presented objData: SchedulesModel, raw: SchedulesModel,
                                        serverObservedAt: Date?, boardIndex: Int?) {
        let isDeliveryLeg = objData.is_delivered == false
        let checklist = isDeliveryLeg ? objData.delivery_checklist : objData.pickup_checklist
        let ready_to_go_at = checklist?.ready_to_go_at ?? ""
        let isDriverStarted = hasSavedDriverProgress(objData, leg: isDeliveryLeg ? DriverChecklistLocalState.legDelivery : DriverChecklistLocalState.legPickup)
        let notStarted: UIColor = isDeliveryLeg ? hexStringToUIColor(hex: "4DA3FF") : .secondaryText
        let buttonColour = ready_to_go_at != "" ? hexStringToUIColor(hex: "128A4C") : (isDriverStarted ? hexStringToUIColor(hex: "3DDC6E") : notStarted)

        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.SCHEDULE_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "DriverChecklistViewController") as? DriverChecklistViewController{
            newViewController.delegate_Data = boardIndex == nil ? nil : self
            newViewController.buttonColour = buttonColour
            newViewController.objDispatch = raw
            newViewController.serverObservedAt = serverObservedAt
            newViewController.selectIndex = boardIndex ?? 0
            newViewController.strOrderUniqueId = objData.order?.unique_id ?? ""
            newViewController.strOrderID = "\(objData.order?.order_number ?? "")"
            newViewController.productUniqueId = objData.unique_id ?? ""
            newViewController.checklistType = isDeliveryLeg ? "delivery" : "pickup"
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
    }

    /// Main Order (Screen 3) for a dispatch row — the ONE construction, shared by
    /// Dispatch (an Arrived mission resumes here, D4) and Screen 2's Arrived tap.
    static func makeOrderDetails(for row: SchedulesModel, index: Int, serverObservedAt: Date?) -> OrderDetailsViewController? {
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
        guard let details = storyBoard.instantiateViewController(withIdentifier: "OrderDetailsViewController") as? OrderDetailsViewController else { return nil }
        let isDeliveryLeg = row.is_delivered == false
        details.isOrderScreen = true
        details.selectIndex = index
        details.strOrderUniqueId = row.order?.unique_id ?? ""
        details.strOrderID = "\(row.order?.order_number ?? "")"
        details.fromCheckListScreen = true
        details.strProductID = row.unique_id ?? ""
        // The leg being completed is the DISPATCH ROW's leg — explicit, so Order
        // Details never re-derives it from a feed that may already be stale
        // (a delivery completed locally must not flip the gate to Return rules).
        details.completionLeg = isDeliveryLeg ? .delivery : .return
        details.strComplateDelivery = "\(isDeliveryLeg ? "Delivery" : "Return") Complete - Next Mission"
        // The row's server copy of the trip: Main Order derives the mission's stage from
        // it plus the engine, exactly as Dispatch and Screen 2 do (DriverMissionStage).
        details.missionServerTrip = DriverStagePresentation.serverState(isDeliveryLeg ? row.delivery_checklist : row.pickup_checklist)
        details.missionServerObservedAt = serverObservedAt
        return details
    }
    
    /// Saved Driver Checklist progress for THIS order product + leg — local copy
    /// first, otherwise the state the server has accepted (so a reassigned
    /// driver or fresh install still sees the green band). Replaces the old
    /// order-scoped lookups that leaked one product's progress onto every
    /// line of a multi-line order. Drives the GREEN band only — never routing.
    func hasSavedDriverProgress(_ objData: SchedulesModel, leg: String) -> Bool {
        let key = DriverChecklistLocalState.key(orderProductUniqueId: objData.unique_id ?? "", leg: leg)
        if let local = DriverChecklistLocalState(dictionary: UserDefaults.standard.dictionary(forKey: key)),
           local.hasProgress {
            return true
        }

        let checklist = leg == DriverChecklistLocalState.legPickup ? objData.pickup_checklist : objData.delivery_checklist
        return DriverChecklistLocalState.serverHasProgress(driverChecks: checklist?.driver_checks,
                                                           callCustomer: checklist?.call_customer,
                                                           fuel: checklist?.equipment_fuel,
                                                           keys: checklist?.equipment_key_location,
                                                           addressVerified: checklist?.address_verified,
                                                           equipmentVerified: checklist?.equipment_verified,
                                                           unloadingSituation: checklist?.unloading_situation)
    }
    
    
    /// Screen 2 reports its answers back so the card's green band and the next
    /// restore agree without a round trip. ONLY the answers travel: the trip
    /// stage (ready_to_go_at / arrived_at / is_arrived / is_delivered / driver
    /// status) is derived from the Sync Engine at display time and is never
    /// written onto the row copy — so a stale copy can never route or colour
    /// a card on its own (spec §3.2, review F2).
    func data_updateInCurrentDic(index: Int, dicCheckList: CheckListResponeData?) {
        guard index < self.arrDispatchList.count, let answers = dicCheckList else { return }

        let isDeliveryLeg = self.arrDispatchList[index].is_delivered == false
        var merged = (isDeliveryLeg ? self.arrDispatchList[index].delivery_checklist : self.arrDispatchList[index].pickup_checklist)
            ?? Mapper<CheckListResponeData>().map(JSON: [:])
        guard merged != nil else { return }
        merged?.equipment_fuel = answers.equipment_fuel
        merged?.equipment_key_location = answers.equipment_key_location
        merged?.call_customer = answers.call_customer
        merged?.driver_checks = answers.driver_checks
        merged?.equipment_unique_id = answers.equipment_unique_id
        // Call Customer wizard (2026-09-29): the three verified steps travel too.
        merged?.address_verified = answers.address_verified
        merged?.equipment_verified = answers.equipment_verified
        merged?.unloading_situation = answers.unloading_situation
        merged?.unloading_note = answers.unloading_note

        if isDeliveryLeg {
            self.arrDispatchList[index].delivery_checklist = merged
        } else {
            self.arrDispatchList[index].pickup_checklist = merged
        }

        self.rememberOfflineEdit(self.arrDispatchList[index])
        self.persistOrderListAndRebuild()
    }
    
    
    func orderDetailsDidClose(with order: OrdersListModel, asOf: Date?) {}
    
    func getStoreAddress(arr : [ProductModel]) -> String{
        for objDetails in arr{
            if objDetails.storeAdderss != nil{
                return "\(objDetails.storeAdderss?.address ?? ""), \(objDetails.storeAdderss?.city ?? ""), \(objDetails.storeAdderss?.state ?? ""), \(objDetails.storeAdderss?.zip_code ?? "")"
            }
        }
        
        return ""
    }
    
    
    
    
    
    
    @objc func btnCallClicked(_ sender : UIButton) {
        // A card's tag indexes the list it was built from; a feed answer can replace that list
        // before the table reloads (release review 2026-09-30).
        guard sender.tag >= 0, sender.tag < self.arrDispatchList.count else { return }
        let objData = self.arrDispatchList[sender.tag]

    
        var getNumber = objData.order?.customer_phone ?? ""
        getNumber = getNumber.replacingOccurrences(of: "+1", with: "")
        
        let pickerAlert = UIAlertController.init(title: nil, message: nil, preferredStyle: .actionSheet)
        
      
        let cancel = UIAlertAction.init(title: "Cancel", style: UIAlertAction.Style.cancel, handler: { (action) in
            
            pickerAlert.dismiss(animated: true, completion: nil)
        })
        
        let call = UIAlertAction.init(title: "Call \(getNumber)", style: UIAlertAction.Style.default, handler: { (action) in
            
               guard let number = URL(string: "tel://+1\(getNumber)") else { return }
               UIApplication.shared.open(number)

        })
        
        let sendMessage = UIAlertAction.init(title: "Send Message", style: UIAlertAction.Style.default, handler: { (action) in
          
            if (MFMessageComposeViewController.canSendText()) {
                let controller = MFMessageComposeViewController()
                controller.body = ""
                controller.recipients = ["+1\(getNumber)"]
                controller.messageComposeDelegate = self
                self.present(controller, animated: true, completion: nil)
            }
        })
        
        
        
        pickerAlert.addAction(call)
        pickerAlert.addAction(sendMessage)
        pickerAlert.addAction(cancel)
        
        if UIDevice.current.userInterfaceIdiom == .pad {
            if let presenter = pickerAlert.popoverPresentationController {
                presenter.sourceView = self.view
                presenter.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1, height: 1)
                presenter.permittedArrowDirections = []

            }
        }

        self.present(pickerAlert, animated: true, completion: nil)
        

        
    }
    
    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        //... handle sms screen actions
        self.dismiss(animated: true, completion: nil)
    }

    
    
    @objc func btnMapClicked(_ sender : UIButton) {
        guard sender.tag >= 0, sender.tag < self.arrDispatchList.count else { return }

        let objData = self.arrDispatchList[sender.tag]
        
        let strAddress : String = objData.order?.objDeliveryAddress?.full_address ?? ""
        openAddressInMap(address: strAddress)
    }
    
    
    @objc func btnAssingDriverClicked(_ sender : UIButton) {
        self.strAssignDriver(index: sender.tag)
    }
    
    func strAssignDriver(index : Int){
        guard index >= 0, index < self.arrDispatchList.count else { return }

        let objData = self.arrDispatchList[index]

        
        var deliveryFrom = "From: Pending"
        var deliveryTo = "To: Pending"
        var returnFrom = "From: Pending"
        var returnTo = "To: Pending"
        //GET DELIVERY ADDRESS
        var locationDelivery : String = "Pending"
        if let objData = objData.objEquipment{
            if let objDelivery = objData.equipment_store, let name = objDelivery.name{
                locationDelivery = name
            }
        }
        
        deliveryFrom = "From: \(locationDelivery)"
        deliveryTo = "To:\n\(objData.order?.objDeliveryAddress?.full_address ?? "")"

        
        //GET RETURN ADDRESS
        var locationReturn : String = "Pending"
        if let objData = objData.objEquipment{
            if let objDelivery = objData.equipment_store, let name = objDelivery.name{
                locationReturn = name
            }
        }


        returnFrom = "From:\n\(objData.order?.objDeliveryAddress?.full_address ?? "") "
        returnTo = "To: \(locationReturn)"
        
        
        //TERMS AND CONDITION
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.SCHEDULE_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "AssignDriverViewController") as? AssignDriverViewController{
            newViewController.delegate = self
            newViewController.selectDispatchIndex = index
            newViewController.productUniqueId = objData.unique_id ?? ""
            newViewController.delivery_employee = objData.delivery_employee
            newViewController.pickup_employee = objData.pickup_employee
            newViewController.deliveryFrom = deliveryFrom
            newViewController.deliveryTo = deliveryTo
            newViewController.returnFrom = returnFrom
            newViewController.returnTo = returnTo
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
    }
    
    func updateDriver(delivery_employee: EmployeesModel?, pickup_employee: EmployeesModel?, index: Int) {
        guard index < self.arrDispatchList.count else { return }

        var objData = self.arrDispatchList[index]
        objData.delivery_employee = delivery_employee
        objData.pickup_employee = pickup_employee

        // Dispatch parity (Phase 6A): when this screen is scoped to one
        // driver and the job's ACTIVE leg was just handed to someone else,
        // the row leaves this driver's workload — the old behavior kept it
        // on screen (and only in memory) showing the new driver's name.
        let scopedDriverId = Int(self.selectDriverID)
        let activeLegDriverId = (objData.is_delivered == false)
            ? delivery_employee?.id
            : pickup_employee?.id
        let movedAway = scopedDriverId != nil && activeLegDriverId != scopedDriverId
        // Kept with the NEW driver: it leaves this driver's view and shows under All Drivers.
        self.rememberOfflineEdit(objData)

        DispatchQueue.main.async {
            // One main-queue hop later the list may have been replaced by a feed answer.
            guard index < self.arrDispatchList.count else { return }
            if movedAway {
                self.arrDispatchList.remove(at: index)
            } else {
                self.arrDispatchList.remove(at: index)
                self.arrDispatchList.insert(objData, at: index)
            }

            // Persist + re-weave so the cache can never resurrect the stale row.
            self.persistOrderListAndRebuild()
            self.tblView.reloadData()
        }
    }
    
}





extension String {
    
    func widthOfString(usingFont font: UIFont) -> CGFloat {
        let fontAttributes = [NSAttributedString.Key.font: font]
        let size = self.size(withAttributes: fontAttributes)
        return size.width
    }
}

// MARK: - StoreListViewController

class StoreListViewController: UIViewController {

    private let dimView = UIView()
    private let popupView = UIView()
    private let lblTitle = UILabel()
    private let btnClose = UIButton(type: .system)
    private let tblView = UITableView()
    private let objIndicator = UIActivityIndicatorView(style: .medium)
    private var arrStores: [StoreModel] = []
    private var tblHeightConstraint: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        loadStores()
    }

    private func setupUI() {
        // Dim background
        dimView.frame = view.bounds
        dimView.backgroundColor = UIColor.black.withAlphaComponent(0)
        dimView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(dimView)
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissPopup))
        dimView.addGestureRecognizer(tap)

        // Popup card
        popupView.translatesAutoresizingMaskIntoConstraints = false
        popupView.backgroundColor = .background
        popupView.layer.cornerRadius = 16
        popupView.clipsToBounds = true
        view.addSubview(popupView)

        // Close button (top right)
        btnClose.translatesAutoresizingMaskIntoConstraints = false
        btnClose.setImage(UIImage(systemName: "xmark"), for: .normal)
        btnClose.tintColor = .secondary
        btnClose.addTarget(self, action: #selector(dismissPopup), for: .touchUpInside)
        popupView.addSubview(btnClose)

        // Title centered
        lblTitle.translatesAutoresizingMaskIntoConstraints = false
        lblTitle.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 18, text: "Store List")
        lblTitle.textAlignment = .center
        popupView.addSubview(lblTitle)

        // Divider line
        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = .primary.withAlphaComponent(0.2)
        popupView.addSubview(divider)

        // Table
        tblView.translatesAutoresizingMaskIntoConstraints = false
        tblView.delegate = self
        tblView.dataSource = self
        tblView.backgroundColor = .clear
        tblView.separatorStyle = .none
        tblView.register(StoreListCell.self, forCellReuseIdentifier: "StoreListCell")
        popupView.addSubview(tblView)

        // Indicator
        objIndicator.translatesAutoresizingMaskIntoConstraints = false
        objIndicator.color = .secondary
        popupView.addSubview(objIndicator)

        let tblH = tblView.heightAnchor.constraint(equalToConstant: 60)
        tblHeightConstraint = tblH

        NSLayoutConstraint.activate([
            popupView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            popupView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            popupView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            popupView.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor, multiplier: 0.75),

            btnClose.topAnchor.constraint(equalTo: popupView.topAnchor, constant: 14),
            btnClose.trailingAnchor.constraint(equalTo: popupView.trailingAnchor, constant: -16),
            btnClose.widthAnchor.constraint(equalToConstant: 28),
            btnClose.heightAnchor.constraint(equalToConstant: 28),

            lblTitle.topAnchor.constraint(equalTo: popupView.topAnchor, constant: 14),
            lblTitle.leadingAnchor.constraint(equalTo: popupView.leadingAnchor, constant: 16),
            lblTitle.trailingAnchor.constraint(equalTo: popupView.trailingAnchor, constant: -16),
            lblTitle.heightAnchor.constraint(equalToConstant: 28),

            divider.topAnchor.constraint(equalTo: lblTitle.bottomAnchor, constant: 12),
            divider.leadingAnchor.constraint(equalTo: popupView.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: popupView.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1),

            tblView.topAnchor.constraint(equalTo: divider.bottomAnchor),
            tblView.leadingAnchor.constraint(equalTo: popupView.leadingAnchor),
            tblView.trailingAnchor.constraint(equalTo: popupView.trailingAnchor),
            tblView.bottomAnchor.constraint(equalTo: popupView.bottomAnchor, constant: -18),
            tblH,

            objIndicator.centerXAnchor.constraint(equalTo: popupView.centerXAnchor),
            objIndicator.centerYAnchor.constraint(equalTo: tblView.centerYAnchor)
        ])
    }

    func showPopup() {
        UIView.animate(withDuration: 0.25) {
            self.dimView.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        }
    }

    @objc private func dismissPopup() {
        UIView.animate(withDuration: 0.2, animations: {
            self.dimView.backgroundColor = .clear
        }) { _ in
            self.dismiss(animated: false)
        }
    }

    private func loadStores() {
        objIndicator.startAnimating()
        getStoreList { [weak self] stores in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.objIndicator.stopAnimating()
                self.arrStores = stores
                self.tblView.reloadData()
                self.tblView.layoutIfNeeded()
                self.tblHeightConstraint?.constant = self.tblView.contentSize.height
                UIView.animate(withDuration: 0.2) {
                    self.view.layoutIfNeeded()
                }
            }
        }
    }
}

extension StoreListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return arrStores.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "StoreListCell", for: indexPath) as! StoreListCell
        cell.configure(with: arrStores[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return UITableView.automaticDimension
    }

    func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat {
        return 80
    }
}

class StoreListCell: UITableViewCell {

    private let lblAddress = UILabel()
    private let imgLocation = UIImageView()
    private let divider = UIView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        setupUI()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        imgLocation.translatesAutoresizingMaskIntoConstraints = false
        imgLocation.image = UIImage(named: "icon_map")
        imgColor(imgColor: imgLocation, colorHex: .secondary)
        imgLocation.contentMode = .scaleAspectFit
        contentView.addSubview(imgLocation)

        lblAddress.translatesAutoresizingMaskIntoConstraints = false
        lblAddress.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14, text: "")
        lblAddress.numberOfLines = 0
        contentView.addSubview(lblAddress)

        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = .primary.withAlphaComponent(0.15)
        contentView.addSubview(divider)

        NSLayoutConstraint.activate([
            lblAddress.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            lblAddress.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            lblAddress.trailingAnchor.constraint(equalTo: imgLocation.leadingAnchor, constant: -10),
            lblAddress.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14),

            imgLocation.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            imgLocation.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            imgLocation.widthAnchor.constraint(equalToConstant: 20),
            imgLocation.heightAnchor.constraint(equalToConstant: 20),

            divider.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            divider.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            divider.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    func configure(with store: StoreModel) {
        lblAddress.text = store.name ?? ""
    }
}


// MARK: - Next Stop (2026-10-18): the driver's remaining workday, by stable identity

/// Which canonical Dispatch mission a Next Stop row points at. An identity, not
/// a copy: the mission itself stays owned by Dispatch.
enum NextStopMissionIdentity: Equatable {
    case orderProduct(String)
    case manualTask(String)
}

/// One row in the Next Customer / Mission picker. Presentation only — it holds
/// no assignment, no status and no completion authority.
struct NextStopMission: Equatable {
    let identity: NextStopMissionIdentity
    let kindLabel: String      // "Delivery" | "Return" | "Manual Dispatch"
    let primaryText: String    // customer, or the manual task's location
    let secondaryText: String  // product + order, or the manual description
    let sortKey: String
    /// An order line's Return leg (its Delivery is done) — route evidence names the leg.
    var isReturnLeg: Bool = false
}

extension DispatchListViewController {

    /// The signed-in driver's remaining workday.
    struct NextStopWorkday {
        /// Order legs: the copy to open, and when the server last vouched for it.
        var orders: [(row: SchedulesModel, observedAt: Date?)] = []
        var manuals: [DispatchManualJob] = []
        /// false = the order working set could not be read (never downloaded, or nobody
        /// signed in). Unknown — never to be presented as a finished day.
        var downloaded = false
    }

    /// Next Stop's OWN, fixed question to the working set: every leg, today's workday
    /// (end-only, so overdue work stays), no category. Company-wide on purpose, like the
    /// board's own offlineQuery(): this phone's local edits apply BEFORE the driver rule.
    /// Nothing the board happens to be filtered by — leg toggle, category, search,
    /// transport, day, Pending/Completed tab, selected driver — reaches this query.
    static let nextStopWorkdayQuery = DispatchOfflineQuery(selectedDriverId: nil, legs: .all,
                                                           dates: .today, categoryId: nil)

    /// The SIGNED-IN driver's entire remaining workday — Delivery, Return and Manual
    /// Dispatch — independent of how this board is filtered.
    ///
    /// Orders come from the company-wide Dispatch offline working set (the canonical,
    /// reconciled source the Pending board itself is built from), read the way the board
    /// reads it: this phone's local edits first, then the active-leg driver rule. Where
    /// this board's own list holds a line, that copy is the fresher truth and is used —
    /// so a reassignment or completion the live feed has already seen is honoured. It
    /// can only veto or refresh a candidate; it never adds one, so no board filter can
    /// shape the set.
    ///
    /// Manual tasks come from the signed-in driver's own slot (keyed by THAT driver,
    /// never the board's selection), less any task assigned elsewhere or effectively
    /// finished on this phone.
    func nextStopWorkday() -> NextStopWorkday {
        var workday = NextStopWorkday()
        guard let me = self.signedInDriverId() else { return workday }
        let operations = self.operationsSnapshot()
        let finishedHere = EffectiveFieldState.CompletionOverlay.from(operations)

        if let presentation = self.offlinePresentation(Self.nextStopWorkdayQuery),
           case let .ready(rows, _) = presentation {
            workday.downloaded = true
            var candidates: [(row: SchedulesModel, observedAt: Date?, position: Int)] = []
            for (position, row) in rows.enumerated() {
                let uid = row.orderProductUniqueId
                guard !uid.isEmpty, var model = DispatchOfflineRowAdapter.schedulesModel(from: row.row) else { continue }
                if let edit = self.offlineEdits[uid], edit.revision == row.revision {
                    guard let local = edit.row else { continue }   // removed on this screen
                    model = local
                }
                // Either copy saying "not yours" or "finished" vetoes; neither can make a
                // line yours. Which copy is newer is not always knowable, and opening another
                // driver's job is worse than offering a reassigned-to-you one a refresh late.
                guard Self.isOpenWork(model, for: me, finishedHere) else { continue }
                if let live = self.arrDispatchList.first(where: { $0.unique_id == uid }) {
                    guard Self.isOpenWork(live, for: me, finishedHere) else { continue }
                    model = live   // the copy the board itself would open, write-back included
                }
                candidates.append((model, row.serverObservedAt, position))
            }
            // The working set is sort_key-ordered; a fresher live copy may carry a newer key,
            // so restore the order (ties keep the working set's own sequence).
            workday.orders = candidates
                .sorted { ($0.row.sort_key ?? DispatchWorkload.openEndedSortKey, $0.position)
                        < ($1.row.sort_key ?? DispatchWorkload.openEndedSortKey, $1.position) }
                .map { ($0.row, $0.observedAt) }
        }

        let myManuals = self.nextStopManualJobs?(me)
            ?? self.getDispatchManualData(key: self.manualCacheKey(dateFilter: "Today", driverId: "\(me)"))
        let isOpenTask: (DispatchManualJob) -> Bool = { job in
            guard let uid = job.unique_id, !uid.isEmpty else { return false }
            if let assigned = job.driver?.id, assigned != me { return false }
            let status = DispatchManualStatus.effectiveStatus(serverStatus: job.status, operations: operations,
                                                              manualTaskUniqueId: uid)
            return !DispatchManualStatus.isTerminal(status)
        }
        // Same veto rule as the orders: a copy of the task on this board can only remove it.
        workday.manuals = myManuals.filter { job in
            guard isOpenTask(job) else { return false }
            if let live = self.arrManualList.first(where: { $0.unique_id == job.unique_id }) { return isOpenTask(live) }
            return true
        }
        return workday
    }

    /// Open work for this driver: their active leg, not completed on the server, not
    /// completed on this phone.
    fileprivate static func isOpenWork(_ leg: SchedulesModel, for driverId: Int,
                                       _ finishedHere: EffectiveFieldState.CompletionOverlay) -> Bool {
        return Self.isAssigned(leg, to: driverId)
            && !(leg.is_delivered == true && leg.is_returned == true)
            && !Self.isFinishedHere(finishedHere, leg)
    }

    /// The picker's rows: the workday woven by the board's own sort_key weave.
    func currentNextStopMissions() -> [NextStopMission] {
        let workday = self.nextStopWorkday()
        let refs = DispatchWorkload.weave(orderSortKeys: workday.orders.map { $0.row.sort_key },
                                          manualSortKeys: workday.manuals.map { $0.sort_key })
        return refs.map { ref in
            switch ref {
            case let .order(i):  return Self.nextStopMission(order: workday.orders[i].row)
            case let .manual(i): return Self.nextStopMission(manual: workday.manuals[i])
            }
        }
    }

    /// Whether the workday could be read at all — the picker keeps "finished" and
    /// "unknown" apart.
    func nextStopSourceState() -> MissionSourceState {
        return self.nextStopWorkday().downloaded ? .available : .notDownloaded
    }

    fileprivate static func nextStopMission(order leg: SchedulesModel) -> NextStopMission {
        // Active leg, the board's own rule: the delivery until it is delivered, then the return.
        let isDeliveryLeg = leg.is_delivered == false
        let orderNumber = "\(leg.order?.order_number ?? "")"
        return NextStopMission(
            identity: .orderProduct(leg.unique_id ?? ""),
            kindLabel: isDeliveryLeg ? "Delivery" : "Return",
            primaryText: leg.order?.customer_name ?? "—",
            secondaryText: [leg.product_name, orderNumber.isEmpty ? nil : "#" + orderNumber]
                .compactMap { ($0?.isEmpty == false) ? $0 : nil }.joined(separator: " · "),
            sortKey: leg.sort_key ?? DispatchWorkload.openEndedSortKey,
            isReturnLeg: !isDeliveryLeg)
    }

    fileprivate static func nextStopMission(manual: DispatchManualJob) -> NextStopMission {
        let place = [manual.location_name, manual.locationLine]
            .compactMap { ($0?.isEmpty == false) ? $0 : nil }.first
        return NextStopMission(
            identity: .manualTask(manual.unique_id ?? ""),
            kindLabel: "Manual Dispatch",
            primaryText: place ?? (manual.type ?? "Manual Dispatch"),
            secondaryText: [manual.type, manual.description]
                .compactMap { ($0?.isEmpty == false) ? $0 : nil }.joined(separator: " · "),
            sortKey: manual.sort_key ?? DispatchWorkload.openEndedSortKey)
    }

    /// The active leg's driver IS this driver — the board's own membership predicate.
    fileprivate static func isAssigned(_ leg: SchedulesModel, to driverId: Int) -> Bool {
        return DispatchWorkload.orderRowBelongs(selectedDriverId: driverId,
                                                isDelivered: leg.is_delivered == true,
                                                deliveryEmployeeId: leg.delivery_employee?.id,
                                                pickupEmployeeId: leg.pickup_employee?.id)
    }

    /// Has THIS phone durably completed the row's active leg?
    fileprivate static func isFinishedHere(_ overlay: EffectiveFieldState.CompletionOverlay,
                                           _ leg: SchedulesModel) -> Bool {
        guard !overlay.isEmpty, let uid = leg.unique_id, !uid.isEmpty else { return false }
        return overlay.isLegLocallyCompleted(orderProductUniqueId: uid,
                                             isDeliveryLeg: leg.is_delivered == false)
    }

    /// Opens an order mission by its order-product id, RE-RESOLVED against the
    /// signed-in driver's workday at the moment of the tap. false = it is no longer
    /// theirs (completed, or reassigned while the picker sat open) and NOTHING opens.
    ///
    /// When this board holds the line, it opens through exactly today's path, write-back
    /// included. When the board's own filters hide it, it opens through the same stage
    /// routing from the canonical row, with no write-back into this board.
    @discardableResult
    func openOrderMission(orderProductUniqueId: String) -> Bool {
        guard !orderProductUniqueId.isEmpty,
              let mission = self.nextStopWorkday().orders.first(where: { $0.row.unique_id == orderProductUniqueId })
        else { return false }

        if let index = self.arrDispatchList.firstIndex(where: { $0.unique_id == orderProductUniqueId }) {
            if let seam = self.openOrderMissionSeam { seam(orderProductUniqueId, index) } else { self.openMission(at: index) }
            return true
        }
        self.nextStopHostedIds.insert(orderProductUniqueId)
        if let seam = self.openOrderMissionSeam {
            seam(orderProductUniqueId, nil)
        } else {
            self.openMission(row: mission.row, boardIndex: nil, serverObservedAt: mission.observedAt)
        }
        return true
    }

    /// Opens a Manual Dispatch mission by its task id, re-resolved the same way, into
    /// the same Task Details screen the board pushes.
    @discardableResult
    func openManualMission(taskUniqueId: String) -> Bool {
        guard !taskUniqueId.isEmpty,
              let job = self.nextStopWorkday().manuals.first(where: { $0.unique_id == taskUniqueId })
        else { return false }
        let detail = ManualDispatchDetailViewController()
        detail.item = job
        detail.onChanged = { [weak self] in self?.refreshList() }
        detail.onCompleted = { [weak self] in self?.beginNextStopFlow(completed: .manualTask(uniqueId: taskUniqueId)) }
        self.navigationController?.pushViewController(detail, animated: true)
        return true
    }
}

extension DispatchListViewController {

    /// Enters the Next Stop workflow with THIS Dispatch screen as the anchor
    /// beneath it. Done as ONE navigation transition (setViewControllers) so the
    /// driver never sees a flash of the board before being asked the question —
    /// the board is where they'd otherwise be stranded, which is the whole point
    /// of the feature.
    ///
    /// Everything Next Stop needs about missions is handed in as a closure
    /// pointing back here, so Dispatch stays the single owner of what work is
    /// left, in what order, and whether a given mission is still this driver's.
    func beginNextStopFlow(completed: NextStopPlace? = nil) {
        guard let nav = self.navigationController else { return }

        let next = self.makeNextStop()
        // Where the driver is standing: the mission just finished (route evidence).
        next.completedMission = completed
        // A shop stop left from before this mission is over (never shown or recorded as current).
        next.endShopStopLeftBeforeCompletion()
        next.missions = { [weak self] in self?.currentNextStopMissions() ?? [] }
        next.openOrderMission = { [weak self] in self?.openOrderMission(orderProductUniqueId: $0) ?? false }
        next.openManualMission = { [weak self] in self?.openManualMission(taskUniqueId: $0) ?? false }
        next.refreshDispatch = { [weak self] in self?.refreshList() }
        // An empty workload means two different things and must never be
        // flattened: a finished day, or a workload this phone never received.
        // Read from the working set Next Stop offers — not this board's own list.
        next.missionSourceState = { [weak self] in self?.nextStopSourceState() ?? .notDownloaded }

        // Keep the stack up to and including this screen, then Next Stop on top.
        var stack = nav.viewControllers
        if let mine = stack.firstIndex(where: { $0 === self }) {
            stack = Array(stack.prefix(through: mine))
        } else {
            stack.append(self)
        }
        stack.append(next)
        // Animate only a transition the driver can actually see. UIKit drops an
        // animated setViewControllers on an off-screen navigation controller
        // entirely, which would leave the stack unchanged.
        nav.setViewControllers(stack, animated: nav.view.window != nil)
    }
}
