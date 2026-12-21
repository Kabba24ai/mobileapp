//
//  CheckListViewController.swift
//  RentnKing
//
//  Created by Jigar Khatri on 10/09/24.
//

import UIKit
import ObjectMapper
import IQKeyboardManagerSwift
import IQKeyboardCore

protocol  CheckListDelegate : NSObject {
    func UpdateCheckListProduct(selectIndex: Int, arrUpdateCheckList : [NoteModel])
}

struct FuleTypes {
    let id: Int
    let name: String
}

let arrFlueDelivery : [FuleTypes] = [
    FuleTypes(id: 9, name: "Full"),
    FuleTypes(id: 8, name: "7/8"),
    FuleTypes(id: 7, name: "3/4"),
    FuleTypes(id: 6, name: "5/8"),
    FuleTypes(id: 5, name: "1/2"),
    FuleTypes(id: 4, name: "3/8"),
    FuleTypes(id: 3, name: "1/4"),
    FuleTypes(id: 2, name: "1/8"),
    FuleTypes(id: 1, name: "Empty")]

let arrCleaningDelivery : [FuleTypes] = [
    FuleTypes(id: 2, name: "Clean"),
    FuleTypes(id: 1, name: "Pre-Paid")
]

let arrCleaningReturn : [FuleTypes] = [
    FuleTypes(id: 5, name: "Extreme Clean"),
    FuleTypes(id: 4, name: "Moderate Clean"),
    FuleTypes(id: 3, name: "Std Clean"),
    FuleTypes(id: 2, name: "Clean"),
    FuleTypes(id: 1, name: "Pre-Paid")]


func getFlueName(strId : String) -> String{
    let MenuID = arrFlueDelivery.map{$0.id}
    if let index = MenuID.firstIndex(of: Int(strId) ?? 0){
        return arrFlueDelivery[index].name
    }
    return "Select"
}

func getCleaning(strId : String, isReturn : Bool) -> String{
    
    let arrData : [FuleTypes] = isReturn ? arrCleaningReturn : arrCleaningDelivery
    let MenuID = arrData.map{$0.id}
    if let index = MenuID.firstIndex(of: Int(strId) ?? 0){
        return isReturn ? arrCleaningReturn[index].name : arrCleaningDelivery[index].name
    }
    return "Select"
}


class CheckListViewController: UIViewController, UIGestureRecognizerDelegate{
    weak var delegate: CheckListDelegate?
    
    @IBOutlet weak var tblView: UITableView!
    @IBOutlet weak var con_tableView: NSLayoutConstraint!
    @IBOutlet weak var con_Submit: NSLayoutConstraint!
    @IBOutlet weak var viewSubmit: UIView!
    @IBOutlet weak var lblSubmit: UILabel!
    @IBOutlet weak var viewSave: UIView!
    @IBOutlet weak var lblSave: UILabel!

    @IBOutlet weak var con_SubmitBottom : NSLayoutConstraint!
    
    @IBOutlet weak var lblTotalChargeTitle: UILabel!
    @IBOutlet weak var lblTotalCharge: UILabel!
    @IBOutlet weak var lblCombine: UILabel!
    @IBOutlet weak var objCombineSwitch: UISwitch!
    @IBOutlet weak var con_table: NSLayoutConstraint!
    
    var isCombineChecklist: Bool = true
    // Shared convenience values stay outside the per-equipment drafts until Preview.
    var combinedOtherData = NoteModel()
    
    
    
    //LOADING
    let machinePlaceholderMarker = Placeholder()
    
    //OTHER
    var isLoading : Bool = true
    var isMachineUpdate : Bool = false
    
    var objOrderData : OrdersModel!
    //    var arrProductList : [ProductModel] = []
    var arrEmployesList : [EmployeesModel] = []
    var arrOtherData : [NoteModel] = []
    var arrMachineList : [MachineModel] = []
    var arrAllMachineList : [MachineModel] = []
    var arrCategoryList : [CategoryModel] = []
    var arrStoreList :[StoreModel] = []
    var sortedMachineList : [String : [MachineModel]] = [:]
    var arrPriceList : [PriceListModel] = []
    var arrProductSettingList : [PriceListModel] = []
    
    //    var objCheckListPrice : CheckListPriceModel!
    
    
    var selectIndex : Int = -1
    var strOrderID : String = ""
    var strOrderUniqueId : String = ""
    var strProductID : String = ""
    
    var strTotalCharge : Float = 0.0
    var isDeliveryType : Bool = false
    var selectEmployessID : String = ""
    var deliveryIndex : Int = 0
    var isOrderDetailsView : Bool = false
    var isUpdateMachineId : Bool = false
    var isUpdateMachineIdFirstTime : Bool = true
    var isQueueLine : Bool = false
    // Phase 4 — the EXACT Queue Line item this screen was opened for (multi-line orders): the
    // product to focus, the unit the yard staged, and the delivery checklist execution if the
    // board already knew it. Empty when opened from Orders.
    var focusOrderProductUniqueId : String = ""
    /// Queue Line Assembly Review entry (2026-09-14): the checklist was opened for
    /// ONE member. Its Save carries staging intent for that member only — a
    /// sibling on the same screen is never staged, restaged or refused because
    /// of it; a changed sibling gets a progress-only prepare. Explicit context,
    /// set by AssemblyReviewViewController — never inferred.
    var queueLineFocusedStaging = false
    /// Per product: the prepare fingerprint of the answers AS LOADED (server
    /// context + restored draft), so an untouched sibling is never resent.
    private var loadedFingerprint: [String: String] = [:]
    var queueLineEquipmentUniqueId : String = ""
    var queueLineChecklistExecutionId : String = ""
    var strSelectCategoty : String = ""
    var strSelectEquipment : String = ""
    var fromCheckListScreen: Bool = false
    
    //EQUIPMENT PICKER — the ONE selector, shared with Assembly Review (2026-09-14)
    private lazy var equipmentFlow = EquipmentAssignmentFlow(host: self)
    var selectProductIndex : Int = 0

    // Driver Delivery Process Flow (2026-09-27): the mission's stage as the opener knew it
    // (Main Order after departure hands it down); nil for yard entries. The screen floors
    // its own derivation under it — see `missionStage`.
    var driverStageFloor: DeliveryWorkflowStage?
    /// Seams (hosted tests inject; production reads the engine and the cached review).
    var operationsSnapshot: () -> [SyncOperation] = { KabbaSync.engine?.snapshot() ?? [] }
    var cachedAssemblyReview: (String) -> AssemblyReviewEnvelope? = { KabbaAssemblySync.cached(orderUniqueId: $0) }

    // Phase 3 — canonical checklist contexts (execution identity + questions in ONE id space),
    // keyed by order_product_unique_id. Loaded through KabbaSync.checklistContexts (server-first,
    // durable cache when offline). A product without a context falls back to the legacy shape.
    var checklistContexts: [String: ChecklistContext] = [:]
    /// When Laravel was asked for the order copy this screen loaded (nil: unknown).
    var orderCopyAsOf: Date?
    /// Dispatch offline Phase 4 (P4-D4): products whose canonical checklist needs a connection —
    /// the cached copy is the cycle a local substitution/restart replaced (or another unit), so it is
    /// never shown and nothing is saved against it until the server's new cycle arrives.
    var contextsNeedingConnection: Set<String> = []
    /// Compact destructive action offered when a non-final preparation exists
    /// ("Delete Checklist / Start Over"). Lives in the table footer so it never
    /// competes with the Save / Next bar.
    private var restartFooter: UIView?
    /// Table scroll position captured when an equipment pick is applied, so the reloads that
    /// follow don't jump the screen up. Only set during the picker flow (nil for the keyboard).
    private var pickerSavedOffset: CGPoint?
    /// Guards one-time installation of the delivery-only "Save" (prepare) button.
    private var didInstallSaveButton = false

    // Checklist-driven staging (2026-09) — local-first partial progress.
    /// True once the order + contexts have loaded; drafts are never persisted
    /// from an empty/unloaded screen.
    private var checklistLoaded = false
    private var isLoadingEmployeesForPicker = false
    /// The Delivered By / Returned By picker (a seam for hosted tests).
    var presentEmployeeChoices: (_ sender: UIButton, _ names: [String], _ current: String,
                                 _ picked: @escaping (_ index: Int, _ name: String) -> Void) -> Void = { sender, names, current, picked in
        actionPicker(sender, strTitle: "Select Employee", arrData: names, selectValue: current, completion: picked)
    }
    /// Set by Save/Preview before they push forward, so the leave-time partial
    /// sync doesn't double-fire on their navigations.
    private var didNavigateForward = false
    /// Per-product fingerprint of the last answers synced to the server, so a
    /// leave with no changes enqueues nothing.
    private var lastSyncedFingerprint: [String: String] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        //        setupCutomeKeyboard()
        // Do any additional setup after loading the view.
        setupKeyboard(false)
        
        
        //CALL API
        self.viewSubmit.isHidden = true
        //TEMP COMMENT//self.getEmployeesListAPI(CatrgoryParameater: CatrgoryParameater())
        //TEMP COMMENT//self.getEquipmentListAPI(EquipmentParameater: EquipmentParameater())
        //        self.getCategorys(CatrgoryParameater: CatrgoryParameater())
        //TEMP COMMENT//self.getStoreAddress()
        //
        //KEYBOARD METHOD
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow(notification:)), name: UIResponder.keyboardWillShowNotification , object:nil)

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide(notification:)), name: UIResponder.keyboardWillHideNotification , object:nil)

        // Local-first partial progress (2026-09): backgrounding the app (the
        // step before any force quit) durably snapshots the in-progress
        // answers, so partial checklist work always survives relaunch.
        NotificationCenter.default.addObserver(self, selector: #selector(appDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        
        //GET Equipment LIST DATA
        getEquipmentList { arr_data in
            self.arrMachineList = arr_data
            self.arrAllMachineList = self.arrMachineList
            
            //SET DATA
            self.getLocalOrderDetailData()
            
        }
        
        //GET CATEGORY DATA
        getCategoryList { arr_data in
            self.arrCategoryList = arr_data
        }
        
        //CALL API FOR EMPLOYEE LIST AND CHEKC LOCAL
        //GET EMPLOYEE LIST DATA
        getEmployeeList { arr_data in
            self.arrEmployesList = arr_data
            // Once the checklist is on screen, a refreshed list only renames and re-suggests the
            // Delivered By / Returned By employee: reloading the order here would rebuild every
            // line and drop a pick or an answer made in the meantime.
            if self.checklistLoaded {
                self.applyEmployeeDefaults()
                self.tblView.reloadData()
            } else {
                self.getLocalOrderDetailData()
            }
            //self.getOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId, product_id: self.strProductID))
        }
        
        //CALL API FOR Equipment LIST AND CHEKC LOCAL
        
        
        
        //GET STORE LIST DATA FROM LOCAL
        getStoreList { arr_data in
            self.arrStoreList = arr_data.map { obj in
                var updatedObj = obj
                updatedObj.fullAddress = [
                    obj.address,
                    obj.city,
                    obj.state,
                    obj.zip_code
                ]
                    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: ", ")
                return updatedObj
            }
        }
        
        //GET PRICE LIST
        // The total re-prices when the lists arrive (an empty cache used to leave fuel and
        // cleaning at $0 until something else recalculated).
        getPriceList { arr_data in
            self.arrPriceList = arr_data
            if self.objOrderData != nil { self.CalculatTotalCharge() }
        }
        
        getProductSettingList(completion: { arr_data in
            self.arrProductSettingList = arr_data
            if self.objOrderData != nil { self.CalculatTotalCharge() }
        })
    }
    
    // MARK: - GET LOCAL ORDER DETAILS DATA
    func getLocalOrderDetailData() {
        
        // Always show existing local data immediately
        //        if let localData = self.getOrderDetailData() {
        //            self.objOrderData = localData
        //            
        //            var arrProduct : [ProductModel] = []
        //            for obj in self.objOrderData.arrProduct{
        //                if obj.objProductData?.product_type != "Retail"{
        //                    arrProduct.append(obj)
        //                }
        //            }
        //            
        //            //UPDATE DATA
        //            self.objOrderData.arrProduct = arrProduct
        //            self.setupStaticData()
        //            self.setTheView()
        //        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            getOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId)) { dicData in
                if dicData != nil{
                    
                    self.objOrderData = dicData
                    self.orderCopyAsOf = DispatchOfflineSync.observedAt(.checklistOrder, orderUniqueId: self.strOrderUniqueId)
                    self.isLoading = false
                    
                    var arrProduct : [ProductModel] = []
                    for obj in self.objOrderData.arrProduct{
                        if obj.objProductData?.product_type != "Retail"{
                            arrProduct.append(obj)
                        }
                    }
                    
//                    var arrProduct : [ProductModel] = []
//                    for obj in self.objOrderData.arrProduct{
//                        if obj.objProductData?.product_type != "Retail"{
//                            var product = obj
//                            // Feed the UI's arrQuestions from the delivery or return set based on the flow.
//                            product.arrQuestions = self.isDeliveryType ? product.arrQuestionsDelivery : product.arrQuestionsReturn
//                            arrProduct.append(product)
//                        }
//                    }
                    
                    //UPDATE DATA
                    self.objOrderData.arrProduct = arrProduct
                    self.dropLinesAlreadyComplete()            // another phone may have finished some
                    self.setupStaticData()
                    self.setTheView()
                    self.prefillPendingCheckListIfNeeded()
                    self.dropLinesAlreadyComplete()            // ... after this phone saved its draft
                    self.applyEmployeeDefaults()               // Delivered By: a pick → the driver → the signed-in employee
                    self.tblView.reloadData()
                    self.focusQueueLineItemIfNeeded()
                    self.loadChecklistContexts()
                    self.checklistLoaded = true

                }
                
            }
        }
    }

    /// Queue Line hand-off (Phase 4): select and scroll to the order product the staged item IS,
    /// instead of defaulting to the first line of the order.
    private func focusQueueLineItemIfNeeded() {
        guard !focusOrderProductUniqueId.isEmpty, let order = self.objOrderData,
              let index = order.arrProduct.firstIndex(where: { $0.unique_id == focusOrderProductUniqueId }) else { return }
        self.selectProductIndex = index
        DispatchQueue.main.async {
            guard self.tblView.numberOfSections > index, self.tblView.numberOfRows(inSection: index) > 0 else { return }
            self.tblView.scrollToRow(at: IndexPath(row: 0, section: index), at: .top, animated: false)
        }
    }

    // MARK: - Prefill from pending draft
    private func prefillPendingCheckListIfNeeded() {
        let pending = getPendingCheckList(orderUniqueId: self.strOrderUniqueId, isDelivery: self.isDeliveryType)
        if pending == nil { return }
        self.objOrderData.arrProduct = pending?.order.arrProduct ?? []
        self.arrOtherData = pending?.other ?? []
        self.combinedOtherData = self.arrOtherData.last?.batchCopy() ?? NoteModel()
        if let convenience = getPendingCheckListConvenience(orderUniqueId: self.strOrderUniqueId, isDelivery: self.isDeliveryType) {
            self.combinedOtherData = convenience.other
            self.isCombineChecklist = convenience.combine
            self.objCombineSwitch.setOn(self.isCombineChecklist, animated: false)
        }
        self.objCombineSwitch.isHidden = self.arrOtherData.count < 2
        self.lblCombine.isHidden = self.arrOtherData.count < 2
        self.con_table.constant = self.arrOtherData.count < 2 ? 16 : 50
        self.reconcileFuelRows()
        self.CalculatTotalCharge()
        self.tblView.reloadData()
    }

    /// Every product's fuel rows against its machine's tank facts (the checklist context's live
    /// Equipment Management data when it is for the same unit, else the order line's machine),
    /// adding an owed DEF row to a draft saved by an older build. Readings are never changed.
    func reconcileFuelRows() {
        guard let order = self.objOrderData else { return }
        for index in order.arrProduct.indices {
            var product = self.objOrderData.arrProduct[index]
            let context = self.checklistContexts[product.unique_id ?? ""]
            let facts: FuelChecklistRows.TankFacts?
            if let context = context, context.equipment.hasUnit,
               context.equipment.equipmentUniqueId == (product.objMachine?.unique_id ?? context.equipment.equipmentUniqueId) {
                facts = FuelChecklistRows.TankFacts(equipment: context.equipment)
            } else if let machine = product.objMachine {
                facts = FuelChecklistRows.TankFacts(machine: machine)
            } else {
                facts = nil
            }
            guard let tank = facts else { continue }
            var questions = product.arrQuestions
            let other = index < self.arrOtherData.count ? self.arrOtherData[index] : nil
            if FuelChecklistRows.reconcile(&questions, facts: tank, product: product, other: other,
                                           defSupported: FuelChecklistRows.carriesDEFReadings(product: product, context: context)) {
                product.arrQuestions = questions
                self.objOrderData.arrProduct[index] = product
            }
        }
    }
    
    
    
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        //SET PORTRAIT MODE
        AppUtility.PortraitMode()
        
        //SET VIEW
        self.view.backgroundColor = .background
        setNeedsStatusBarAppearanceUpdate()
        
        //SET NAVIGAITON AND TABBAR
        self.navigationController?.setNavigationBarHidden(false, animated: animated)
        self.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        self.navigationController?.interactivePopGestureRecognizer?.delegate = self
        self.tabBarController?.tabBar.isHidden = true
        
        //SET NAVIGATION BAR
        setNavigationBarFor(controller: self, title: "Check List - \(self.isDeliveryType ? "Delivered" : "Returned")", isTransperent: true, hideShadowImage: true, leftIcon: "icon_back", rightIcon: "", isDetailsScree: true) {
            
            //BACK SCREE
            self.navigationController?.popViewController(animated: true)
            
            
        } rightActionHandler: {
            
            
        }
        
        self.con_tableView.constant = checkDeviceiPad() ? manageWidth(size: 450) : GlobalMainConstants.windowWidth
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        setupKeyboard(true)

        // Local-first partial progress (2026-09): leaving the screen — by any
        // route — durably keeps the answers (draft) and syncs them to the
        // server in the background WITHOUT staging. Save/Preview handle their
        // own persistence before navigating forward.
        persistDraftSnapshot()
        if !didNavigateForward {
            syncPartialProgress()
        }
        didNavigateForward = false
    }

    @objc private func appDidEnterBackground() {
        persistDraftSnapshot()
        syncPartialProgress()
    }

    /// Durable draft of the WHOLE screen state (all products, all rows), so a
    /// reopened checklist restores exactly what the employee left. Written on
    /// leave/background — a snapshot of untouched data is harmless (identical
    /// to what would be rebuilt), and completion clears the key.
    private func persistDraftSnapshot() {
        guard checklistLoaded, let order = self.objOrderData, !order.arrProduct.isEmpty else { return }
        _ = savePendingCheckList(orderUniqueId: self.strOrderUniqueId, isDelivery: self.isDeliveryType,
                                 objOrderData: order, arrOtherData: self.arrOtherData)
        savePendingCheckListConvenience(orderUniqueId: self.strOrderUniqueId, isDelivery: self.isDeliveryType,
                                        combine: self.isCombineChecklist, other: self.combinedOtherData)
    }

    /// Background partial-progress sync (checklist-driven staging, 2026-09):
    /// one durable prepare WITHOUT staging intent per touched product, so
    /// another device / the web sees the yard's progress. Never fires for a
    /// product whose answers are incomplete while the equipment is In Transit
    /// (the server refuses that edit — the last valid prepared state stands),
    /// and never re-enqueues unchanged answers.
    private func syncPartialProgress() {
        guard checklistLoaded, let engine = KabbaSync.engine, let order = self.objOrderData else { return }

        for (index, product) in order.arrProduct.enumerated() where index < self.arrOtherData.count {
            guard let uid = product.unique_id, let context = self.checklistContexts[uid],
                  product.objMachine != nil,
                  hasChecklistWork(product: product, other: self.arrOtherData[index]) else { continue }

            let capture = ChecklistCaptureFactory.make(context: context, product: product, other: self.batchOtherData([self.arrOtherData[index]])[0],
                                                       isDelivery: self.isDeliveryType,
                                                       charges: ChecklistLineCharge())

            // In Transit + incomplete → do not commit an invalid prepared
            // state (§ physical truth); the local draft still holds the edits.
            if context.serverState.inTransit == true, !capture.isChecklistComplete { continue }

            let fingerprint = Self.answersFingerprint(capture)
            if lastSyncedFingerprint[uid] == fingerprint { continue }

            if (try? ChecklistOperationBuilder.enqueuePrepare(capture, into: engine)) != nil {
                lastSyncedFingerprint[uid] = fingerprint
            }
        }
    }

    /// Stable digest of what a prepare would send for one product.
    private static func answersFingerprint(_ capture: ChecklistCapture) -> String {
        let answers = capture.answers.keys.sorted().map { "\($0)=\(capture.answers[$0] ?? "")" }.joined(separator: "|")
        return answers + "|h:\(capture.startHours)|f:\(capture.fuelInitialReading)|d:\(capture.defInitialReading)|c:\(capture.deliveryCleanId)|e:\(capture.employeeUserId)|s:\(capture.markStaged)"
    }
    
    
    func setTheView(){
        
        
        indicatorHide()
        self.stopLoading()
        
        //SET SUBMIT
        self.viewSubmit.isHidden = false
        self.con_Submit.constant = manageWidth(size: 45.0)
        self.viewSubmit.backgroundColor = LightTheme.teal
        self.lblSubmit.configureLable(textColor: .backgroundView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: str.strNext)
        
        self.viewSave.isHidden = false //!isQueueLine
        self.viewSave.backgroundColor = LightTheme.attention
        self.lblSave.configureLable(textColor: .backgroundView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: "Save")

        self.lblTotalChargeTitle.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 18.0, text: str.strTotalCheckList)
        self.lblTotalCharge.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 20.0, text: "\(Application.currency)\(self.strTotalCharge)")
        
        self.lblTotalChargeTitle.isHidden = false
        self.lblTotalCharge.isHidden = false
        if self.isDeliveryType{
            self.lblTotalChargeTitle.isHidden = true
            self.lblTotalCharge.isHidden = true
        }
        
        
        //COMBINE SWITCH EVENT
        self.objCombineSwitch.removeTarget(self, action: #selector(combineSwitchChanged(_:)), for: .valueChanged)
        self.objCombineSwitch.addTarget(self, action: #selector(combineSwitchChanged(_:)), for: .valueChanged)
        
        
        self.lblCombine.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: self.isDeliveryType ? "Combine Delivery Checklists" : "Combine Return Checklists")
        self.objCombineSwitch.isHidden = false
        self.con_table.constant = 50
        self.isCombineChecklist = true
        self.combinedOtherData = self.arrOtherData.last?.batchCopy() ?? NoteModel()
        self.objCombineSwitch.setOn(true, animated: false)
        if self.objOrderData.arrProduct.count == 1{
            self.lblCombine.text = ""
            self.objCombineSwitch.isHidden = true
            self.con_table.constant = 16
            self.isCombineChecklist = false
            self.objCombineSwitch.setOn(false, animated: false)
        }
    }
    
    @objc func combineSwitchChanged(_ sender: UISwitch) {
        self.isCombineChecklist = sender.isOn
        self.applyEmployeeDefaults()
        self.tblView.reloadData()
        
    }
    
    func stopLoading(){
        indicatorHide()
        self.CalculatTotalCharge()
        self.tblView.reloadData()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1){
            self.machinePlaceholderMarker.remove()
        }
    }
    
    
    func callCheckListAPI(index : Int){
        // Applying a pick changes the rows below — remember the scroll position so the
        // follow-up reloads don't push the screen up.
        self.pickerSavedOffset = self.tblView.contentOffset

        var objProductDetails = self.objOrderData.arrProduct[self.selectProductIndex]
        objProductDetails.objMachine = self.arrMachineList[index]
        
        //        self.powerSourceType = self.arrMachineList[index].powerSourceType
        //        self.hasDEF = self.arrMachineList[index].hasDEF
        
        //UPDATE ARRAY
        self.objOrderData.arrProduct.remove(at: self.selectProductIndex)
        self.objOrderData.arrProduct.insert(objProductDetails, at: self.selectProductIndex)
        
        
        //UPDATE DATA
        let obj = self.arrOtherData[self.selectProductIndex]
        obj.machine_id = self.arrMachineList[index].id ?? 0
        self.arrOtherData.remove(at: self.selectProductIndex)
        self.arrOtherData.insert(obj, at: self.selectProductIndex)
        
        //CALL API
        
        self.setUpTheEqupmentData(objEquipment: self.arrMachineList[index], index: self.selectProductIndex)
        
        //        self.getCheckListPriceAPI(CheckListParameater: CheckListParameater(equipment_unique_id: self.arrMachineList[index].unique_id ?? "", type: self.isDeliveryType ? "delivery" : "return", order_product_unique_id: self.objOrderData.arrProduct[self.selectProductIndex].unique_id ?? ""), index: self.selectProductIndex)
    }
    
}



//MARK: - BUTTON ACTION
extension CheckListViewController{
    
    /// Removes untouched/completed products from both aligned arrays, in either mode.
    func removeBlankProducts(objOrderData: inout OrdersModel?, arrOtherData: inout [NoteModel]) {
        guard let products = objOrderData?.arrProduct, !products.isEmpty else { return }
        let blankIndexes = products.indices.filter {
            !hasChecklistWork(product: products[$0], other: arrOtherData[safe: $0])
        }
        
        // Remove from the highest index down so earlier indexes stay valid
        for index in blankIndexes.sorted(by: >) {
            objOrderData?.arrProduct.remove(at: index)
            if index < arrOtherData.count {
                arrOtherData.remove(at: index)
            }
        }
    }

    /// Defaults loaded from the order (hours, fuel, cleaning) are not employee input.
    /// Saved partial answers and explicit edits count, including edits back to a default.
    func hasChecklistWork(product: ProductModel, other: NoteModel?) -> Bool {
        if let uid = product.unique_id, self.checklistContexts[uid]?.isCompleted == true { return false }
        if lineIsCompleteForThisLeg(product) { return false }
        if let other = other {
            if isDeliveryType ? other.deliveryInputEntered : other.returnInputEntered { return true }
            let note = isDeliveryType ? other.dNote : other.rNote
            if !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        }
        return product.arrQuestions.contains { question in
            switch question.type {
            case "text":
                let value = isDeliveryType ? question.startHours : question.endHours
                let initial = isDeliveryType ? product.start_hours : product.end_hours
                return value != 0 && value != initial
            case "fuel":
                let value = (isDeliveryType ? question.selectFuleDelivery : question.selectFuleReturn) ?? ""
                let initial = FuelChecklistRows.serverReading(row: question, product: product, isDelivery: isDeliveryType)
                return !value.isEmpty && value != initial
            case "cleaning":
                let value = isDeliveryType ? question.startCleaning : question.endCleaning
                let initial = "\((isDeliveryType ? product.startCleaning : product.endCleaning) ?? 0)"
                return !value.isEmpty && value != initial
            default:
                return (isDeliveryType ? question.deliverAnswer : question.returnAnswer) != nil
            }
        }
    }

    /// This line's checklist for the screen's leg is already complete for its current cycle
    /// (Laravel, or a durable completion op of that cycle — ChecklistLegCompletion): it is
    /// never entered work again, whatever its loaded answers show.
    func lineIsCompleteForThisLeg(_ product: ProductModel) -> Bool {
        ChecklistLegCompletion.isComplete(ChecklistLegCompletion.line(for: product, serverStateAsOf: self.orderCopyAsOf),
                                          leg: isDeliveryType ? .delivery : .return,
                                          operations: KabbaSync.engine?.snapshot() ?? [])
    }

    /// The order-wide entry opens this screen for the equipment still OWED on this leg: lines
    /// already complete (here or on another phone) are not shown again, so they can never be
    /// re-enrolled. When nothing is owed the screen keeps what it was given.
    func dropLinesAlreadyComplete() {
        guard let products = self.objOrderData?.arrProduct, !products.isEmpty else { return }
        let keep = products.indices.filter { !lineIsCompleteForThisLeg(products[$0]) }
        guard !keep.isEmpty, keep.count < products.count else { return }
        let aligned = self.arrOtherData.count == products.count
        self.objOrderData.arrProduct = keep.map { products[$0] }
        if aligned { self.arrOtherData = keep.map { self.arrOtherData[$0] } }
        if self.objOrderData.arrProduct.count < 2, self.objCombineSwitch != nil {
            self.objCombineSwitch.isHidden = true
            self.lblCombine.isHidden = true
            self.con_table.constant = 16
        }
    }

    private func markChecklistInput(at index: Int) {
        guard let other = arrOtherData[safe: index] else { return }
        if isDeliveryType { other.deliveryInputEntered = true }
        else { other.returnInputEntered = true }
    }

    func batchOtherData(_ rows: [NoteModel]) -> [NoteModel] {
        let batch = rows.map { $0.batchCopy() }
        guard self.isCombineChecklist else { return batch }
        for other in batch {
            if self.isDeliveryType {
                other.dEmplayess = self.combinedOtherData.dEmplayess
                other.dEmplayessId = self.combinedOtherData.dEmplayessId
            } else {
                other.rEmplayess = self.combinedOtherData.rEmplayess
                other.rEmplayessId = self.combinedOtherData.rEmplayessId
                other.rStore = self.combinedOtherData.rStore
                other.rStoreId = self.combinedOtherData.rStoreId
            }
        }
        return batch
    }
    


    /// The checklist's explicit SAVE — the canonical preparation transition
    /// (checklist-driven Queue Line staging, 2026-09):
    ///
    ///   • Progress always persists (durable local draft + a background
    ///     prepare per touched product) — remembering work never changes
    ///     fulfillment state.
    ///   • A product whose checklist is 100% complete gets a prepare WITH
    ///     staging intent → the server moves it Pending → Staged. Per
    ///     product: on a multi-line order, completing A stages only A.
    ///   • While a product is In Transit, an edit may never leave its
    ///     prepared checklist incomplete — the invalid state is not
    ///     committed and the employee is told exactly what is missing.
    ///
    /// No signature, no upload queue, no completion side effects here.
    @IBAction private func btnSavePendingClicked(_ sender: UIButton) {
        self.view.endEditing(true)
        guard checklistLoaded, let order = self.objOrderData, !order.arrProduct.isEmpty else { return }
        // P4-D4, per product: a line whose checklist needs a connection is left out below (it has no
        // usable context); every other line of the order still saves and stages.
        let blocked = productsNeedingConnection()

        // 1) The durable draft — the FULL screen state, so reopening restores
        //    every product exactly as left (partial or complete).
        guard persistDraftReporting() else { return }

        // 2) Per-product evaluation + durable server operations.
        let errorSections = Set(checkQuestions(objOrderData: order).map { $0.section })
        var stagedCount = 0
        var stagedProducts: [ProductModel] = []
        var enqueueFailed = false
        var progressCount = 0
        var firstIncomplete: IndexPath?
        var inTransitProblems: [String] = []
        var availabilityProblems: [String] = []
        var notOwnChecklistProblems: [String] = []

        if let engine = KabbaSync.engine {
            for (index, product) in order.arrProduct.enumerated() where index < self.arrOtherData.count {
                guard let uid = product.unique_id, !self.contextsNeedingConnection.contains(uid),
                      let context = self.checklistContexts[uid],
                      product.objMachine != nil,
                      hasChecklistWork(product: product, other: self.arrOtherData[index]) else { continue }

                var capture = ChecklistCaptureFactory.make(context: context, product: product, other: self.batchOtherData([self.arrOtherData[index]])[0],
                                                           isDelivery: self.isDeliveryType,
                                                           charges: ChecklistLineCharge())
                // MOBILE-QUALITY-01 (item 03): never queue a line with answers that are not on its
                // own checklist (Laravel refuses them: CHECKLIST_QUESTION_MISMATCH). The draft above
                // keeps the answers; the employee is told which line to reopen.
                let notOwnChecklist: String? = {
                    do { try ChecklistOperationBuilder.assertOwnChecklist(capture); return nil }
                    catch let refusal as ChecklistCaptureError { return refusal.employeeMessage }
                    catch { return error.localizedDescription }
                }()

                let problems = capture.localValidationProblems()
                let complete = problems.isEmpty && !errorSections.contains(index)
                let inTransit = context.serverState.inTransit == true

                // Focused Save (Assembly Review entry, 2026-09-14): a SIBLING of
                // the focused member never receives staging intent from this
                // Save — it cannot become Staged, cannot silently restage after
                // an unstage, and its blockers never refuse the focused member.
                // Unchanged answers are not resent (fingerprint vs. as-loaded /
                // last-synced); changed answers get a progress-only prepare,
                // still under the In Transit physical rule.
                if self.queueLineFocusedStaging, uid != self.focusOrderProductUniqueId {
                    let fingerprint = Self.answersFingerprint(capture)
                    if lastSyncedFingerprint[uid] == fingerprint || loadedFingerprint[uid] == fingerprint { continue }
                    if let refusal = notOwnChecklist {
                        notOwnChecklistProblems.append(refusal)
                        continue
                    }
                    if inTransit, !complete {
                        let productName = product.product_name ?? "This equipment"
                        inTransitProblems.append("\(productName) is IN TRANSIT — its prepared checklist must stay complete. " + problems.joined(separator: ". "))
                        continue
                    }
                    if (try? ChecklistOperationBuilder.enqueuePrepare(capture, into: engine)) != nil {
                        lastSyncedFingerprint[uid] = fingerprint
                    }
                    continue
                }

                if let refusal = notOwnChecklist {
                    notOwnChecklistProblems.append(refusal)
                    continue
                }

                if complete {
                    // Assembly Review gate (2026-09-13): a unit or an ordered
                    // Product Option acknowledged Not Available means this line
                    // cannot be staged as configured. Refuse the staging Save
                    // BEFORE enqueueing it (the server would refuse it too —
                    // QUEUE_AVAILABILITY_BLOCKED — and stays canonical). The
                    // draft keeps the answers; siblings are unaffected.
                    let blockers = self.isDeliveryType ? self.stagingBlockerLabels(for: product, context: context) : []
                    if let refusal = AssemblyPolicy.stagingRefusalMessage(productName: product.product_name ?? "this equipment", blockerLabels: blockers) {
                        availabilityProblems.append(refusal)
                        continue
                    }

                    // The explicit Save on a complete checklist = the staging
                    // transition (delivery leg only; the server enforces too).
                    capture.markStaged = self.isDeliveryType
                    if (try? ChecklistOperationBuilder.enqueuePrepare(capture, into: engine)) != nil {
                        lastSyncedFingerprint[uid] = Self.answersFingerprint(capture)
                        stagedCount += 1
                        stagedProducts.append(product)
                    } else {
                        // Durable persistence failed — never claim success.
                        enqueueFailed = true
                    }
                } else if inTransit {
                    // §16 — never commit an incomplete prepared state for
                    // equipment already traveling to the customer.
                    let productName = product.product_name ?? "This equipment"
                    inTransitProblems.append("\(productName) is IN TRANSIT — its prepared checklist must stay complete. " + problems.joined(separator: ". "))
                    if firstIncomplete == nil {
                        firstIncomplete = checkQuestions(objOrderData: order).first(where: { $0.section == index })
                    }
                } else {
                    // Progress save: persist the partial answers durably,
                    // equipment remains Pending.
                    if (try? ChecklistOperationBuilder.enqueuePrepare(capture, into: engine)) != nil {
                        lastSyncedFingerprint[uid] = Self.answersFingerprint(capture)
                    }
                    progressCount += 1
                    if firstIncomplete == nil {
                        firstIncomplete = checkQuestions(objOrderData: order).first(where: { $0.section == index })
                    }
                }
            }
        }

        // 3) Outcome. A refused line never hides what happened to the others.
        if !notOwnChecklistProblems.isEmpty {
            var parts = notOwnChecklistProblems
            if enqueueFailed { parts.append("Other equipment could not be saved on this phone. Please try again.") }
            if stagedCount > 0 { parts.append("\(stagedCount) other line\(stagedCount == 1 ? " was" : "s were") saved on this phone and staged.") }
            if progressCount > 0 { parts.append("Progress on \(progressCount) other line\(progressCount == 1 ? "" : "s") was saved on this phone.") }
            showAlertMessage(strMessage: parts.joined(separator: "\n\n"))
            return
        }

        if !inTransitProblems.isEmpty {
            showAlertMessage(strMessage: inTransitProblems.joined(separator: "\n\n"))
            if let indexPath = firstIncomplete { scrollToCell(indexPath: indexPath, isError: true) }
            return
        }

        if !availabilityProblems.isEmpty {
            // The answers are saved in the draft; the line stays Pending until
            // the missing item/option is confirmed Available on Assembly Review.
            showAlertMessage(strMessage: availabilityProblems.joined(separator: "\n\n"))
            return
        }

        if enqueueFailed {
            // Durable local persistence failed for a completed product —
            // no success confirmation, no forward navigation (the draft
            // still holds the answers; the employee can retry Save).
            showAlertMessage(strMessage: "Could not save the checklist on this phone. Please try again.")
            return
        }

        if stagedCount > 0 {
            // Durable local success — confirm IMMEDIATELY (non-blocking, no
            // button, ~1.3s; means saved on this phone, never that Laravel
            // already synced), then smart-route: open Delivery Photo/Video
            // Upload ONLY when a delivery VIDEO is still needed for one of
            // the just-staged products; otherwise back to the workflow.
            didNavigateForward = true
            KabbaSync.showConfirmationToast("✓ Checklist successfully completed")

            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                self?.routeAfterSave(staged: stagedProducts)
            }
            return
        }

        if progressCount > 0 {
            let saved = "Progress saved. The equipment remains Pending until every required checklist item is complete and saved."
            showAlertMessage(strMessage: [saved, blocked.map { needsConnectionMessage(for: $0) }].compactMap { $0 }.joined(separator: "\n\n"))
            if let indexPath = firstIncomplete { scrollToCell(indexPath: indexPath, isError: true) }
            return
        }

        if let blocked = blocked {
            showAlertMessage(strMessage: needsConnectionMessage(for: blocked))
            return
        }

        // Nothing answered anywhere yet — nudge to the first requirement.
        if let first = checkQuestions(objOrderData: order).first {
            scrollToCell(indexPath: first, isError: true)
        }
    }

    /// Draft write with the user-facing failure message the old Save showed.
    private func persistDraftReporting() -> Bool {
        let saved = savePendingCheckList(orderUniqueId: self.strOrderUniqueId, isDelivery: self.isDeliveryType,
                                         objOrderData: self.objOrderData, arrOtherData: self.arrOtherData)
        if saved {
            savePendingCheckListConvenience(orderUniqueId: self.strOrderUniqueId, isDelivery: self.isDeliveryType,
                                            combine: self.isCombineChecklist, other: self.combinedOtherData)
        }
        if !saved { showAlertMessage(strMessage: "Could not save the checklist. Please try again.") }
        return saved
    }

    /// After a Save: is a line's media still missing (§13: Delivery needs its video, Return any
    /// pickup media)? A delivery video recorded before the machine was chosen may show it, so the
    /// employee is asked about that one before the app asks for another (2026-12-19).
    func routeAfterSave(staged: [ProductModel]) {
        let contexts = self.isDeliveryType ? staged.compactMap { self.checklistContexts[$0.unique_id ?? ""] } : []
        EarlierVideoQuestion.settle(contexts, on: self, operations: self.operationsSnapshot) { [weak self] _ in
            guard let self = self else { return }
            self.routeAfterSave(mediaUnmet: staged.contains { !self.mediaRequirementMet(for: $0) })
        }
    }

    /// After a Save (Driver Delivery Process Flow 2026-09-27, §10.2): at the customer site —
    /// from On My Way on, and on Return — the router decides: Video while the delivery video
    /// is missing, else Main Order. In the yard, today's rule: back to the Assembly Review
    /// this checklist was entered from (it refreshes checklist, lifecycle, availability and
    /// STOP / GO; Back returns to the origin), or the legacy targets. Navigation only.
    func routeAfterSave(mediaUnmet: Bool) {
        let stage = self.missionStage
        if CustomerSiteNavigation.isCustomerSite(stage: stage, isDeliveryLeg: self.isDeliveryType) {
            switch CustomerSiteRouter.afterStep(.checklistPrepared, stage: stage, isDeliveryLeg: self.isDeliveryType,
                                                videoRequirementMet: !mediaUnmet, checklistComplete: false) {
            case .video: self.openDeliveryMediaUpload()
            case .mainOrder, .checklist, .assemblyReview: CustomerSiteNavigation.goToMainOrder(on: self.navigationController)
            }
            return
        }
        if mediaUnmet {
            self.openDeliveryMediaUpload()
            return
        }
        ChecklistEntry.returnToReview(on: self.navigationController, animated: CustomerSiteNavigation.animated(self.navigationController)) {
            if self.isQueueLine, let board = self.navigationController?.viewControllers.first(where: { $0 is QueueLineViewController }) {
                self.navigationController?.popToViewController(board, animated: true)
            } else {
                self.navigationController?.popViewController(animated: true)
            }
        }
    }

    // MARK: - The mission's stage on this screen (Driver Delivery Process Flow 2026-09-27)

    /// The focus line's stage: the opener's floor under the phone's own durable steps.
    var missionStage: DeliveryWorkflowStage {
        CustomerSiteNavigation.stage(orderProductUniqueId: self.focusOrderProductUniqueId,
                                     isDeliveryLeg: self.isDeliveryType,
                                     floor: self.driverStageFloor,
                                     review: self.cachedAssemblyReview(self.strOrderUniqueId)?.data,
                                     operations: self.operationsSnapshot())
    }

    /// The preparation rules read the phone's effective trip stage BEFORE the cached
    /// context (whose `in_transit` may be stale offline): a departed line refuses a
    /// unit change or a restart with the In Transit explanation. The one exception is a
    /// departed line with no unit at all (§10.2): its "select a unit" path stays so
    /// completion remains possible.
    static func preparationBlock(for context: ChecklistContext, missionStage: DeliveryWorkflowStage) -> PreparationLifecycle.Block? {
        if !context.equipment.hasUnit, PreparationPolicy.block(for: context) == nil { return nil }
        return PreparationPolicy.block(for: context, tripStage: tripStage(for: missionStage))
    }

    static func tripStage(for stage: DeliveryWorkflowStage) -> DriverTripStage {
        CustomerSiteNavigation.tripStage(for: stage)
    }

    static func restartAllowed(_ context: ChecklistContext, hasLocalAnswers: Bool, missionStage: DeliveryWorkflowStage) -> Bool {
        PreparationPolicy.mayRestartChecklist(context, hasLocalAnswers: hasLocalAnswers, tripStage: tripStage(for: missionStage))
    }

    private func preparationBlock(for context: ChecklistContext) -> PreparationLifecycle.Block? {
        Self.preparationBlock(for: context, missionStage: self.missionStage)
    }

    func restartIsAllowed(atProductIndex index: Int) -> Bool {
        guard let uid = self.objOrderData?.arrProduct[safe: index]?.unique_id, let context = self.checklistContexts[uid] else { return false }
        return Self.restartAllowed(context, hasLocalAnswers: hasEnteredAnswers(atProductIndex: index), missionStage: self.missionStage)
    }

    /// Assembly Review gate (2026-09-14), phone-side half: what holds this
    /// line's dependent assembly at STOP — every member unit / frozen Product
    /// Option not yet confirmed Available (or acknowledged Not Available).
    /// This phone's cached review with its own durable confirmations layered
    /// on is the freshest view (the review is re-read every time it appears);
    /// the server's list from the checklist context is the fallback. Labels
    /// are the server's / the frozen option labels, verbatim; nothing here
    /// knows a bucket by name.
    private func stagingBlockerLabels(for product: ProductModel, context: ChecklistContext) -> [String] {
        guard let uid = product.unique_id else { return [] }
        if let cached = KabbaAssemblySync.cached(orderUniqueId: self.strOrderUniqueId),
           let gate = AssemblyPolicy.gate(forMember: uid, in: cached.data,
                                          queue: KabbaQueueLineSync.overlay(), overlay: KabbaAssemblySync.overlay()) {
            return gate.blockers
        }
        return (context.serverState.stageBlockers ?? []).map(\.label)
    }

    /// Post-Save smart routing (2026-09): does a delivery VIDEO already exist
    /// for THIS order product? Effective state, strict identity:
    ///   • server-confirmed media (arrDeliveryMedia, media_type video),
    ///   • a durable local delivery_media.upload operation for this product
    ///     carrying a video asset (Pending Sync / syncing / synced / retained
    ///     Needs Attention — EffectiveFieldState.deliveryVideoSatisfied),
    ///   • a legacy local upload row for this product (videoType "delivery",
    ///     not an image; rows are keyed by the product's unique_id).
    /// A sibling product's video, a Return-leg video, or a photo never counts.
    /// Never waits for Laravel.
    private func deliveryVideoPresent(for product: ProductModel) -> Bool {
        // The ONE delivery-video requirement (D7, §10.3) — the same policy Main Order's
        // tiles and Complete gate use, so the screens can never disagree.
        let uid = product.unique_id ?? ""
        return CustomerSiteNavigation.deliveryVideoRequirementMet(product: product,
                                                                  context: uid.isEmpty ? nil : self.checklistContexts[uid],
                                                                  orderUniqueId: self.strOrderUniqueId,
                                                                  operations: self.operationsSnapshot())
    }

    /// This screen's leg's media rule for a product (Delivery: the video; Return: any pickup media).
    private func mediaRequirementMet(for product: ProductModel) -> Bool {
        let uid = product.unique_id ?? ""
        return CustomerSiteNavigation.mediaRequirementMet(product: product, isDeliveryLeg: self.isDeliveryType,
                                                          context: uid.isEmpty ? nil : self.checklistContexts[uid],
                                                          orderUniqueId: self.strOrderUniqueId,
                                                          operations: self.operationsSnapshot())
    }

    /// Opens the existing Delivery Image/Video Upload for this order. It needs an OrdersListModel;
    /// prefer the local cache, else build one from the loaded order data so we always navigate
    /// (and never crash its force-unwrapped datasource with a nil).
    private func openDeliveryMediaUpload() {
        // Phase 4: every photo/video is anchored to its product's checklist execution.
        var executionIds = self.checklistContexts.mapValues { $0.executionId }
        if !self.queueLineChecklistExecutionId.isEmpty, !self.focusOrderProductUniqueId.isEmpty, executionIds[self.focusOrderProductUniqueId] == nil {
            executionIds[self.focusOrderProductUniqueId] = self.queueLineChecklistExecutionId
        }
        let make = { [weak self] () -> ImageUploadViewController? in
            guard let self = self else { return nil }
            return CustomerSiteNavigation.makeMediaUpload(orderUniqueId: self.strOrderUniqueId, order: self.objOrderData,
                                                          isDelivery: self.isDeliveryType, selectIndex: self.selectIndex,
                                                          focusOrderProductUniqueId: self.focusOrderProductUniqueId,
                                                          executionIds: executionIds, floor: self.driverStageFloor,
                                                          isQueueLine: self.isQueueLine)
        }
        // At the customer site the upload already on the stack is the destination (§10.1).
        if CustomerSiteNavigation.isCustomerSite(stage: self.missionStage, isDeliveryLeg: self.isDeliveryType) {
            CustomerSiteNavigation.goToVideo(on: self.navigationController, make: make)
        } else if let vc = make() {
            self.navigationController?.pushViewController(vc, animated: true)
        }
    }

    @IBAction func btnSubmitClicked(_ sender: UIButton) {
        self.view.endEditing(true)

        // P4-D4, per product: untouched lines are ignored in either mode.
        // A line with entered work needs its context, even without an assigned unit.
        let blockedLines = (self.objOrderData?.arrProduct ?? []).compactMap { product -> BlockedLine? in
            guard let uid = product.unique_id, self.contextsNeedingConnection.contains(uid) else { return nil }
            let index = self.objOrderData.arrProduct.firstIndex { $0.unique_id == uid }
            return BlockedLine(uniqueId: uid, hasMachine: product.objMachine != nil,
                               isBlank: !hasChecklistWork(product: product, other: index.flatMap { self.arrOtherData[safe: $0] }))
        }
        let scope = Self.submitScope(needingConnection: blockedLines, combine: self.isCombineChecklist)
        if !scope.blocking.isEmpty {
            showAlertMessage(strMessage: needsConnectionMessage(for: scope.blocking))
            return
        }
        let scoped = Self.excludingProductsNeedingConnection(self.objOrderData, other: self.arrOtherData,
                                                             needingConnection: scope.leftOut)

        //CEHCK DATA
        var objTempOrderData = scoped.order
        var arrTempOtherData = scoped.other
        if !scoped.excluded.isEmpty, objTempOrderData?.arrProduct.isEmpty ?? true {
            showAlertMessage(strMessage: needsConnectionMessage(for: scoped.excluded)) // nothing else left to submit
            return
        }
        
        self.removeBlankProducts(objOrderData: &objTempOrderData, arrOtherData: &arrTempOtherData)
        guard let batchOrder = objTempOrderData, !batchOrder.arrProduct.isEmpty else {
            showAlertMessage(strMessage: "Complete at least one equipment checklist before Preview.")
            return
        }
        guard arrTempOtherData.count == batchOrder.arrProduct.count else {
            showAlertMessage(strMessage: "The checklist data is out of sync. Please reopen the checklist.")
            return
        }
        // NoteModel is a reference type. Preview must not alter the source drafts on Cancel/Back.
        arrTempOtherData = self.batchOtherData(arrTempOtherData)
        
        
        let errors = checkQuestions(objOrderData: objTempOrderData!)
        if let missing = batchOrder.arrProduct.first(where: { $0.objMachine == nil }) {
            // A partial line without a unit blocks; point at THAT line (batch index ≠ screen section).
            focusChecklistProblem(productUniqueId: missing.unique_id, inFooter: false)
            showAlertMessage(strMessage: "Please select an equipment ID for \(missing.product_name ?? "this equipment").")
            return
        }
        else if let first = errors.first {
            let uid = batchOrder.arrProduct[first.section].unique_id
            let originalSection = self.objOrderData.arrProduct.firstIndex { $0.unique_id == uid } ?? first.section
            scrollToCell(indexPath: IndexPath(row: first.row, section: originalSection), isError: true)
            return
        }
        else if self.checkOtherData(arrOtherData: arrTempOtherData, onFailure: { batchIndex in
            self.focusChecklistProblem(productUniqueId: batchOrder.arrProduct[safe: batchIndex]?.unique_id, inFooter: true)
        }) == false{
            return
        }
        else{

            //MOVE CHECKLIST
            didNavigateForward = true
            persistDraftSnapshot()
            let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
            if let newViewController = storyBoard.instantiateViewController(withIdentifier: "CheckListUpdateViewController") as? CheckListUpdateViewController{
                newViewController.arrPriceList = self.arrPriceList
                newViewController.arrProductSettingList = self.arrProductSettingList
                newViewController.isDeliveryType = self.isDeliveryType
                newViewController.objOrderData = objTempOrderData
                newViewController.arrOtherData = arrTempOtherData
                newViewController.isCombineChecklist = self.isCombineChecklist
                newViewController.selectIndex = self.selectIndex
                newViewController.strOrderID = self.strOrderID
                newViewController.strOrderUniqueId = self.strOrderUniqueId
                newViewController.isOrderDetailsView = self.isOrderDetailsView
                newViewController.checklistContexts = self.checklistContexts
                newViewController.focusOrderProductUniqueId = self.focusOrderProductUniqueId
                newViewController.driverStageFloor = self.driverStageFloor
                self.navigationController?.pushViewController(newViewController, animated: true)
            }
            
        }
    }
    
    //    func checkQustions() -> Bool{
    //        for (section,obj) in self.objOrderData.arrProduct.enumerated(){
    //            for (row,objQuestion) in obj.arrQuestions.enumerated(){
    //                if self.isDeliveryType{
    //                    if objQuestion.deliverAnswer == nil{
    //                        self.scrollToCell(indexPath: IndexPath(row: row, column: section), isError: true)
    //                        return false
    //                    }
    //                }
    //                else{
    //                    if objQuestion.returnAnswer == nil{
    //                        self.scrollToCell(indexPath: IndexPath(row: row, column: section), isError: true)
    //                        return false
    //                    }
    //                }
    //            }
    //        }
    //        
    //        return true
    //    }
    
    func checkQuestions(objOrderData : OrdersModel) -> [IndexPath] {
        var errorIndexPaths: [IndexPath] = []
        
        for (section, obj) in objOrderData.arrProduct.enumerated() {
            for (row, objQuestion) in obj.arrQuestions.enumerated() {
                let indexPath = IndexPath(row: row, section: section)
                
                if isDeliveryType {
                    if objQuestion.type == "text" {
                        if objQuestion.startHours == 0.0 {
                            errorIndexPaths.append(indexPath)
                        }
                    }
                    else if objQuestion.type == "cleaning" {
                        if objQuestion.startCleaning == "" {
                            errorIndexPaths.append(indexPath)
                        }
                    }
                    
                    else if objQuestion.type == "fuel"{
                        if objQuestion.selectFuleDelivery == ""{
                            errorIndexPaths.append(indexPath)
                        }
                    }
                    else{
                        if objQuestion.deliverAnswer == nil{
                            errorIndexPaths.append(indexPath)
                        }
                    }
                    
                } else {
                    if objQuestion.type == "text" {
                        if objQuestion.endHours == 0.0 {
                            errorIndexPaths.append(indexPath)
                        }
                    }
                    else if objQuestion.type == "cleaning" {
                        if objQuestion.endCleaning == "" {
                            errorIndexPaths.append(indexPath)
                        }
                    }
                    else if objQuestion.type == "fuel"{
                        if objQuestion.selectFuleReturn == ""{
                            errorIndexPaths.append(indexPath)
                        }
                    }
                    else{
                        if objQuestion.returnAnswer == nil{
                            errorIndexPaths.append(indexPath)
                        }
                    }
                }
            }
        }
        
        return errorIndexPaths
    }
    
    func checkQuestionsIsBlank(objProduct : ProductModel?) -> Bool {
        // Returns true only when EVERY question is blank; false if any is filled.
        for objQuestion in objProduct?.arrQuestions ?? [] {
            var isBlank = false
            
            if isDeliveryType {
                if objQuestion.type == "text" {
                    isBlank = objQuestion.startHours == 0.0
                }
                else if objQuestion.type == "cleaning" {
                    isBlank = objQuestion.startCleaning == ""
                }
                else if objQuestion.type == "fuel"{
                    isBlank = objQuestion.selectFuleDelivery == ""
                }
                
                else{
                    isBlank = objQuestion.deliverAnswer == nil
                }
            } else {
                if objQuestion.type == "text" {
                    isBlank = objQuestion.endHours == 0.0
                }
                else if objQuestion.type == "cleaning" {
                    isBlank = objQuestion.endCleaning == ""
                }
                else if objQuestion.type == "fuel"{
                    isBlank = objQuestion.selectFuleReturn == ""
                }
                else{
                    isBlank = objQuestion.returnAnswer == nil
                }
            }
            
            // Any filled question → not all blank
            if !isBlank {
                return false
            }
        }
        
        // All questions were blank
        return true
    }
    
    func scrollToCell(indexPath : IndexPath, isError : Bool){
        print(indexPath)
        
        if isError{
            self.tblView.scrollSafely(to: indexPath)
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if let cell = self.tblView.cellForRow(at: indexPath) as? CheckListCell {
                cell.viewDeliveredMain.backgroundColor = .clear
                cell.viewReturnedMain.backgroundColor = .clear
                if self.isDeliveryType{
                    cell.viewDeliveredMain.viewBorderCorneRadius(borderColour: isError ? LightTheme.danger : .clear)
                }
                else{
                    cell.viewReturnedMain.viewBorderCorneRadius(borderColour: isError ? LightTheme.danger : .clear)
                }
            }
        }
    }
    
    func checkMachineData(objOrderData : OrdersModel) -> Bool{
        for objData in objOrderData.arrProduct{
            if objData.objMachine == nil{
                showAlertMessage(strMessage: "Please select an equipment ID.")
                return false
            }
        }
        return true
    }
    
    /// `onFailure` receives the failing row's index in `arrOtherData` (the batch) before the alert.
    func checkOtherData(arrOtherData : [NoteModel], onFailure: ((Int) -> Void)? = nil) -> Bool{
        for (index, obj) in arrOtherData.enumerated(){
            if self.isDeliveryType{
                if obj.dEmplayessId == "" || obj.dEmplayessId == "0"{
                    onFailure?(index)
                    showAlertMessage(strMessage: "Please select who delivered the equipment.")
                    return false
                }
                
                //                if obj.dSignature == UIImage() && obj.dSignatureUrl == ""{
                //                    showAlertMessage(strMessage: "Customer signature is required")
                //                    return false
                //                }
            }
            else{
                if obj.rEmplayessId == "" ||  obj.rEmplayessId == "0"{
                    onFailure?(index)
                    showAlertMessage(strMessage: "Please select who returned the equipment.")
                    return false
                }
                else if obj.rStoreId == ""{
                    onFailure?(index)
                    showAlertMessage(strMessage: "Please select a location.")
                    return false
                }
                
                //                if obj.rSignature == UIImage() && obj.rSignatureUrl == ""{
                //                    showAlertMessage(strMessage: "Customer signature is required")
                //                    return false
                //                }
            }
        }
        
        return true
    }
}



extension CheckListViewController {
    /// Brings a Preview problem's ORIGINAL line on screen. The batch has had untouched
    /// lines removed, so its indexes are not the screen's sections. The unit picker is the
    /// section header; employee/location sit in the footer, which Combine shows under the
    /// last line only.
    func focusChecklistProblem(productUniqueId uid: String?, inFooter: Bool) {
        guard let target = focusSection(productUniqueId: uid, inFooter: inFooter) else { return }
        DispatchQueue.main.async {
            guard target < self.tblView.numberOfSections else { return }
            let rect = inFooter ? self.tblView.rectForFooter(inSection: target) : self.tblView.rectForHeader(inSection: target)
            self.tblView.scrollRectToVisible(rect, animated: true)
        }
    }

    /// The screen section that shows a line's problem: its own section, except the shared
    /// employee/location footer, which Combine shows under the last line.
    func focusSection(productUniqueId uid: String?, inFooter: Bool) -> Int? {
        guard let products = self.objOrderData?.arrProduct,
              let section = products.firstIndex(where: { $0.unique_id == uid }) else { return nil }
        return inFooter && self.isCombineChecklist ? products.count - 1 : section
    }
}

extension CheckListViewController:  UITextViewDelegate{
    
    
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        
        let newText = (textView.text as NSString).replacingCharacters(in: range, with: text)
        
        self.markChecklistInput(at: textView.tag)
        let obj = self.arrOtherData[textView.tag]
        if self.isDeliveryType{
            obj.dNote = newText
        }
        else{
            obj.rNote = newText
        }
        
        //UPDATE
        self.arrOtherData.remove(at: textView.tag)
        self.arrOtherData.insert(obj, at: textView.tag)
        
        return true
        
    }
    
    
    func textViewShouldReturn(_ textView: UITextView) -> Bool {
        textView.resignFirstResponder() // Dismiss the keyboard
        return true
    }
}

//MARK: -- UITEXTFIELD DELEGATE
extension CheckListViewController : UITextFieldDelegate{
    func textFieldShouldReturn(_ textField: UITextField) -> Bool{
        
        //RELOAD TABLE
        self.CalculatTotalCharge()
        self.tblView.reloadData()
        
        return true
    }
    
    
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        if textField.tag == 100 || textField.tag == 101{
            let inverseSet = NSCharacterSet(charactersIn:"0123456789.").inverted
            let components = string.components(separatedBy: inverseSet)
            let filtered = components.joined(separator: "")
            
            if filtered == string {
                guard let text = textField.text else { return false }
                var newString = (text as NSString).replacingCharacters(in: range, with: string)
                newString = newString.replacingOccurrences(of: "\(Application.currency)", with: "")
                
                
                let countdots = newString.components(separatedBy: ".").count - 1
                if countdots <= 1
                {
                    let section : Int = Int(textField.accessibilityValue ?? "") ?? 0
                    let index : Int = Int(textField.accessibilityLanguage ?? "") ?? 0
                    self.markChecklistInput(at: section)
                    
                    var objProduct = self.objOrderData.arrProduct[section]
                    var objdata = objProduct.arrQuestions[index]
                    
                    let obj = self.arrOtherData[section]
                    if textField.tag == 100{
                        obj.startHours = Float(newString) ?? 0.0
                        objdata.startHours = Float(newString) ?? 0.0
                    }
                    else{
                        obj.endHours = Float(newString) ?? 0.0
                        objdata.endHours = Float(newString) ?? 0.0
                    }
                    
                    self.arrOtherData.remove(at: section)
                    self.arrOtherData.insert(obj, at: section)
                    
                    //UPDATE
                    objProduct.arrQuestions.remove(at: index)
                    objProduct.arrQuestions.insert(objdata, at: index)
                    
                    //UPDATE ARRAY
                    self.objOrderData.arrProduct.remove(at: section)
                    self.objOrderData.arrProduct.insert(objProduct, at: section)
                    
                    //UPDATE DATA
                    
                    //RELOAD TABLE
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2){
                        self.CalculatTotalCharge()
                    }
                }
                else{
                    return false
                }
                
                
                return true
                
            } else {
                return false
            }
        }
        else{
            return true
        }
    }
    
    func CalculatTotalCharge(){
        self.strTotalCharge = 0.0
        if self.objOrderData == nil { return }
        
        for i in 0..<self.objOrderData.arrProduct.count{
            var objProduct = self.objOrderData.arrProduct[i]
            
            for (index,obj) in objProduct.arrQuestions.enumerated(){
                var objQuestion = obj
                if objQuestion.type == "text"{
                    // Total math (ChecklistHoursMath): a meter reading that
                    // parsed to ±inf/NaN must yield zero overage, never a trap.
                    var totalHours = ChecklistHoursMath.overageHours(start: Float(objQuestion.startHours),
                                                                     end: Float(objQuestion.endHours))
                    if objProduct.is_delivered == true && objQuestion.startHours == 0.0{
                        totalHours = 0
                    }
                    objQuestion.total = 0
                    if totalHours > 0{
                        //SET TOTAL HOURS
                        objQuestion.total = Float(totalHours)
                    }


                    //SET ADDITION HOURS
                    var additionslHours = Float(ChecklistHoursMath.additionalHours(total: totalHours,
                                                                                   allocated: objProduct.allocated_hours ?? 0))
                    objQuestion.additinal = 0
                    if additionslHours > 0{
                        //SET TOTAL HOURS
                        objQuestion.additinal = Int(additionslHours)
                    }
                    else{
                        additionslHours = 0
                    }
                    
                    //SET TOTAL CHARGE
                    self.strTotalCharge =  self.strTotalCharge + (Float(additionslHours) * Float(objQuestion.hour_rate))
                    objQuestion.total_cost = self.strTotalCharge
                    
                    print(strTotalCharge)
                    //UPDATE
                    objProduct.arrQuestions.remove(at: index)
                    objProduct.arrQuestions.insert(objQuestion, at: index)
                    
                    //UPDATE ARRAY
                    self.objOrderData.arrProduct.remove(at: i)
                    self.objOrderData.arrProduct.insert(objProduct, at: i)
                    
                }
                else if objQuestion.type == "cleaning"{
                    //JIGAR
                    if objProduct.is_product_clean == true && objProduct.rental_prepaid_cleaning != 0 && Int(objQuestion.selectCleaningReturn ?? "") ?? 0 != 0{
                        
                        var price = self.getCleanigPrice(selectID: Int(objQuestion.selectCleaningReturn ?? "") ?? 0)
                        
                        let selectedOptions = objProduct.objProductData?.arrProductSelectdOptions ?? []
                        if selectedOptions.contains("rental_prepaid_cleaning") {
                            if Int(objQuestion.selectCleaningReturn ?? "") != 5{
                                price = 0
                            }
                        }
                        
                        let strCleaningCharge = (objProduct.rental_prepaid_cleaning ?? 0) * price
                        
                        self.strTotalCharge = self.strTotalCharge + strCleaningCharge
                        
                    }
                }
                else if objQuestion.type == "fuel"{
                    // Each fuel row prices ITS fluid (primary fuel or DEF) — FuelChargeCalculator.
                    if let line = FuelChecklistRows.line(for: objQuestion, product: objProduct, prices: self.fuelPrices) {
                        self.strTotalCharge = self.strTotalCharge + Float(FuelChargeCalculator.double(line.amount))
                    }
                }
                
                else if objQuestion.deliverAnswer != nil && objQuestion.returnAnswer != nil{
                    
                    let strPrice = Float(objQuestion.returnAnswer.return_amt) - Float(objQuestion.deliverAnswer.delivery_amt)
                    if strPrice > 0{
                        self.strTotalCharge = self.strTotalCharge + strPrice
                    }
                }
            }
            
            
            //SET TOTAL CHARGE
            //                self.strTotalCharge = self.strTotalCharge + (objQuestion?.objQuestion?.customerOwes ?? 0.0)
            
        }
        
        //RELOAD TABLE
        self.lblTotalCharge.text = "\(Application.currency)\(String(format: "%.2f", self.strTotalCharge))"
    }
    
    
    /// System Configuration fuel prices from the cached "Price Settings" list.
    var fuelPrices: FuelPrices {
        FuelChecklistRows.prices(from: self.arrPriceList.map { ($0.setting_name, $0.setting_value) })
    }
    
    
    func getCleanigPrice(selectID : Int) -> Float{
        let MenuID = self.arrProductSettingList.map{$0.setting_name}
        
        if selectID == 5{
            if let index = MenuID.firstIndex(of: "extreme_clean_req"){
                if let price = Float(self.arrProductSettingList[index].setting_value ?? "0") {
                    return price
                }
            }
        }
        else if selectID == 4{
            if let index = MenuID.firstIndex(of: "moderate_clean_req"){
                if let price = Float(self.arrProductSettingList[index].setting_value ?? "0") {
                    return price
                }
            }
        }
        else if selectID == 3{
            if let index = MenuID.firstIndex(of: "std_clean_req"){
                if let price = Float(self.arrProductSettingList[index].setting_value ?? "0") {
                    return price
                }
            }
        }
        
        return 0
    }
    
    
    //    func calculateHours(index : Int){
    //        var objdata = self.objOrderData.arrMachineHours[index]
    //
    //        //SET TOTLA HOURS
    //        let hours = Float(objdata.end ?? 0) - Float(objdata.start ?? 0)
    //        let totalHours = Int(hours.rounded(.up))
    //        objdata.total = 0
    //        if totalHours > 0{
    //            //SET TOTAL HOURS
    //            objdata.total = Float(totalHours)
    //        }
    //        
    //        
    //        //SET ADDITION HOURS
    //        var additionslHours = totalHours - (objdata.allocated ?? 0)
    //        objdata.additinal = 0
    //        if additionslHours > 0{
    //            //SET TOTAL HOURS
    //            objdata.additinal = Int(Float(additionslHours))
    //        }
    //        else{
    //            additionslHours = 0
    //        }
    //        
    //        
    //        //SET TOTAL CHARGE
    //        let totalCharge = Float(additionslHours) * Float(objdata.price ?? 0)
    //        objdata.total_cost = totalCharge
    //
    //        
    //        //UPDATE ARRAY
    //        self.objOrderData.arrMachineHours.remove(at: index)
    //        self.objOrderData.arrMachineHours.insert(objdata, at: index)
    //            
    //        
    //        //RELAOD ABLE
    ////        self.tblView.reloadData()
    //    }
}


//MARK: -- UITABEL CELL --
class ProductCheckListCell : UITableViewCell{
    
    @IBOutlet weak var con_imgHeight: NSLayoutConstraint!
    @IBOutlet weak var imgProduct: UIImageView!
    
    @IBOutlet weak var lblProduct: UILabel!
    @IBOutlet weak var lblDateDelivery: UILabel!
    @IBOutlet weak var lblDateReturn: UILabel!
    
    @IBOutlet weak var lblDelivered: UILabel!
    @IBOutlet weak var lblReturned: UILabel!
    
    
    @IBOutlet weak var viewCategoryMain: UIView!
    @IBOutlet weak var lblTitleCategoryId: UILabel!
    @IBOutlet weak var lblCategoryId: UILabel!
    @IBOutlet weak var viewCategoryId: UIView!
    @IBOutlet weak var btnCategoryId: UIButton!
    @IBOutlet weak var imgCategoryId: UIImageView!
    
    
    @IBOutlet weak var viewMachineMain: UIView!
    @IBOutlet weak var lblTitleMachineId: UILabel!
    @IBOutlet weak var lblMachineId: UILabel!
    @IBOutlet weak var btnMachineUpdate: UIButton!
    @IBOutlet weak var viewMachineId: UIView!
    @IBOutlet weak var btnMachineId: UIButton!
    @IBOutlet weak var imgMachineId: UIImageView!
    
    @IBOutlet weak var lblMachineChange: UILabel!
    @IBOutlet weak var btnMachineChange: UIButton!

    func getAnimableSubviews() -> [UIView] {
        return [UIView](getAllSubviews())
    }
    
    private func getAllSubviews() -> [UIView] {
        return [
            imgProduct,
            lblProduct,
            lblDateDelivery,
            lblDateReturn
            
        ]
    }
}

class FooterCheckListCell : UITableViewCell{
    
    @IBOutlet weak var lblNote: UILabel!
    @IBOutlet weak var lblNoteDetails: UILabel!
    @IBOutlet weak var viewNote: UIView!
    @IBOutlet weak var txtNote: UITextView!
    @IBOutlet weak var con_Note : NSLayoutConstraint!
    @IBOutlet weak var con_NoteTop : NSLayoutConstraint!
    
    @IBOutlet weak var lblEmployee: UILabel!
    @IBOutlet weak var viewEmployee: UIView!
    @IBOutlet weak var txtSelctEmployee: UITextField!
    @IBOutlet weak var btnSelctEmployee: UIButton!
    //    @IBOutlet weak var btnComplate: UIButton!
    
    @IBOutlet weak var viewReturnEmployee: UIView!
    @IBOutlet weak var lblReturnEmployee: UILabel!
    @IBOutlet weak var txtSelctReturnEmployee: UITextField!
    
    @IBOutlet weak var lblLocation: UILabel!
    @IBOutlet weak var viewLocation: UIView!
    @IBOutlet weak var txtSelctLocation: UITextField!
    @IBOutlet weak var btnSelctLocation: UIButton!
    
    
    @IBOutlet weak var con_Bottom : NSLayoutConstraint!
    @IBOutlet weak var viewSignature: UIView!
    @IBOutlet weak var lblSignature: UILabel!
    @IBOutlet weak var imgSignature: UIImageView!
    @IBOutlet weak var con_imgSignature : NSLayoutConstraint!
    @IBOutlet weak var btnSignature: UIButton!
    
    
}

class CheckListCell : UITableViewCell{
    
    
    
    @IBOutlet weak var lblTitle: UILabel!
    @IBOutlet weak var lblTitleReturn: UILabel!
    @IBOutlet weak var viewTitleReturn: UIView!
    
    @IBOutlet weak var viewPrepaid: UIView!
    @IBOutlet weak var lblPrepaid: UILabel!
    @IBOutlet weak var viewPrepaidReturn: UIView!
    @IBOutlet weak var lblPrepaidReturn: UILabel!
    
    @IBOutlet weak var txtDelivered: UITextField!
    //    
    @IBOutlet weak var txtReturned: UITextField!
    @IBOutlet weak var viewDeliveredMain: UIView!
    @IBOutlet weak var viewReturnedMain: UIView!
    
    //    @IBOutlet weak var lblDelivered: UILabel!
    @IBOutlet weak var viewDeliverySelect: UIView!
    @IBOutlet weak var lblDeliverySelect: UILabel!
    @IBOutlet weak var imgDeliverySelect: UIImageView!
    @IBOutlet weak var btnDeliverySelect: UIButton!
    
    //    @IBOutlet weak var lblReturned: UILabel!
    @IBOutlet weak var viewReturnSelect: UIView!
    @IBOutlet weak var lblReturnSelect: UILabel!
    @IBOutlet weak var imgReturnSelect: UIImageView!
    @IBOutlet weak var btnReturnSelect: UIButton!
    
    
    
    
    
    @IBOutlet weak var viewLine: UIView!
    
    
    func getAnimableSubviews() -> [UIView] {
        return [UIView](getAllSubviews())
    }
    
    private func getAllSubviews() -> [UIView] {
        return [
            lblTitle,
            lblTitleReturn,
            //            lblDelivered,
            viewDeliveredMain,
            //            lblReturned,
            viewReturnedMain,
            //            lblBalance,
            //            txtBalance,
            //            lblValue,
            //            txtValue,
            //            lblCustomerOwes,
            //            txtCustomerOwes
            
        ]
    }
}


//MARK: -- UITABEL DELEGATE --

extension CheckListViewController : UITableViewDelegate, UITableViewDataSource{
    
    //HEADER SECTION
    func numberOfSections(in tableView: UITableView) -> Int {
        if self.isLoading{
            return 1
        }
        else{
            if self.objOrderData != nil{
                return self.objOrderData.arrProduct.count
            }
            else{
                return 0
            }
            
        }
    }
    
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        //SET HEADER HEIGHT
        if let cell = tableView.dequeueReusableCell(withIdentifier: "ProductCheckListCell") as? ProductCheckListCell{
            cell.backgroundColor = UIColor.background
            
            if self.objOrderData.arrProduct.count == 0{
                return nil
            }
            
            let  objProductDetails = self.objOrderData.arrProduct[section]
            
            //SET PRODUCT IMAGE
            cell.con_imgHeight.constant = manageWidth(size: 70)
            cell.imgProduct.viewCorneRadius(radius: 5, isRound: false)
            cell.imgProduct.backgroundColor = .white
            if let strImg = objProductDetails.objProductData?.product_image_url{
                cell.imgProduct.setImage(strImg: strImg)
            }
            
            
            //SET FONT
            cell.lblProduct.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "\(objProductDetails.product_name ?? "") * \(objProductDetails.qty )")
            
            //SET DATE
            cell.lblDateDelivery.isHidden = false
            cell.lblDateReturn.isHidden = false
            if self.isDeliveryType{
                cell.lblDateReturn.isHidden = true
            }
            
            cell.lblDateDelivery.text = ""
            cell.lblDateReturn.text = ""
            
            //SET DELIVER
            let strDateDeliverd = setFontAttributes(str: "Delivered Date :", fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14.0)
            let strTimeDeliverd : String = self.arrOtherData[section].inTime
            if strTimeDeliverd != ""{
                strDateDeliverd.append(setFontAttributes(str: " \(strTimeDeliverd)", fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0))
            }
            else{
                strDateDeliverd.append(setFontAttributes(str: " \(convertDateToString(date: Date(), withFormat: Application.passServertDAte))", fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0))
            }
            
            cell.lblDateDelivery.attributedText = strDateDeliverd
            
            //SET RETURN
            let strDateReturn = setFontAttributes(str: "Returned Date :", fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14.0)
            let strTimeReturn : String = self.arrOtherData[section].outTime
            if strTimeReturn != ""{
                strDateReturn.append(setFontAttributes(str: " \(strTimeReturn)", fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0))
            }
            else{
                strDateReturn.append(setFontAttributes(str: " \(convertDateToString(date: Date(), withFormat: Application.passServertDAte))", fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0))
            }
            
            cell.lblDateReturn.attributedText = strDateReturn
            
            cell.lblTitleCategoryId.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 18.0, text: "Category ID")
            cell.lblMachineChange.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 12.0, text: "Change")
            cell.lblTitleMachineId.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 18.0, text: self.isDeliveryType ? "Equipment ID *" : "Equipment ID")
            cell.btnMachineUpdate.configureLable(bgColour: .clear, textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "")
            
            
            cell.lblDelivered.configureLable(textAlignment: .center, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 20.0, text: str.strDelivered)
            cell.lblReturned.configureLable(textAlignment: .center, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 20.0, text: str.strReturned)
            
            cell.lblCategoryId.configureLable(textAlignment: .center, textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: "Select")
            cell.lblMachineId.configureLable(textAlignment: .center, textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: "Select")
            imgColor(imgColor: cell.imgCategoryId, colorHex: .primary)
            imgColor(imgColor: cell.imgMachineId, colorHex: .primary)
            
            if objProductDetails.objCategory != nil{
                cell.lblCategoryId.text = objProductDetails.objCategory?.name ?? ""
            }
            
            
            
            cell.viewCategoryId.backgroundColor = .clear
            cell.viewCategoryId.viewBorderCorneRadius(borderColour: .secondaryText)
            
            cell.viewMachineId.backgroundColor = .clear
            cell.viewMachineId.viewBorderCorneRadius(borderColour: .secondaryText)
            
            
            cell.lblDelivered.isEnabled = !self.isDeliveryType
            cell.lblReturned.isEnabled = !self.isDeliveryType
            
            cell.viewCategoryId.isHidden = false
            self.isUpdateMachineId = false
            cell.lblTitleCategoryId.isHidden = false
            cell.lblTitleMachineId.isHidden = false
            cell.imgMachineId.isHidden = false
            cell.btnMachineUpdate.isHidden = true
            cell.viewMachineMain.isHidden = false
            cell.viewCategoryMain.isHidden = false
            cell.lblMachineChange.isHidden = true
            cell.btnMachineChange.isHidden = true

            if objProductDetails.objMachine != nil && self.isMachineUpdate == false{
                if objProductDetails.objMachine?.unique_id != ""{
                    self.isUpdateMachineId = true
                    cell.viewCategoryMain.isHidden = true
                    cell.lblMachineId.text = "\(objProductDetails.objMachine?.equipment_name ?? "")    ||    \(objProductDetails.objMachine?.equipment_id ?? "")"
                    
                    cell.lblMachineChange.isHidden = false
                    cell.btnMachineChange.isHidden = false
                    cell.btnMachineUpdate.isHidden = false
                    cell.lblTitleCategoryId.isHidden = true
                    cell.viewCategoryId.isHidden = true
                    cell.imgMachineId.isHidden = true
                }
            }
            
            
            //SET MACHINE NAME
            if objProductDetails.objMachine != nil{
                if objProductDetails.objMachine?.unique_id != ""{
                    cell.lblMachineId.text = "\(objProductDetails.objMachine?.equipment_name ?? "")    ||    \(objProductDetails.objMachine?.equipment_id ?? "")"
                }
            }
            
            
            if self.isDeliveryType == false{
                cell.btnMachineUpdate.isHidden = true
            }
            
            // BUTTON ACTION
            cell.btnMachineChange.tag = section
            cell.btnMachineChange.addTarget(self, action: #selector(self.btnMachineUpdateClicked(_:)), for: .touchUpInside)

            cell.btnMachineUpdate.tag = section
            cell.btnMachineUpdate.addTarget(self, action: #selector(self.btnMachineUpdateClicked(_:)), for: .touchUpInside)
            
            cell.btnCategoryId.tag = section
            cell.btnCategoryId.addTarget(self, action: #selector(self.btnCategoryIdClicked(_:)), for: .touchUpInside)
            
            cell.btnMachineId.tag = section
            cell.btnMachineId.addTarget(self, action: #selector(self.btnMachineIdClicked(_:)), for: .touchUpInside)
            
            return cell
        }
        
        return UIView()
    }
    
    
    
    func getMachineName(id : Int) -> String{
        let MenuID = self.arrMachineList.map{$0.id}
        if let index = MenuID.firstIndex(of: id){
            return self.arrMachineList[index].equipment_id ?? ""
        }
        return "Select"
    }
    
    
    @objc func btnMachineUpdateClicked(_ sender: UIButton) {
        self.view.endEditing(true)
        self.isMachineUpdate = true
        
        //UPDATE
        if let obj = self.objOrderData.arrProduct[sender.tag].objCategory{
            self.updateEqupmentData(selectValue: "", categoryId: obj.id ?? 0)
        }
        
        //RELOAD TABLE
        self.tblView.reloadData()
    }
    
    @objc func btnCategoryIdClicked(_ sender: UIButton) {
        self.view.endEditing(true)
        self.isUpdateMachineIdFirstTime = false
        if self.arrCategoryList.count == 0 {
            return
        }

        guard sender.tag < self.objOrderData.arrProduct.count else { return }

        // Preselect THIS row's own category (each product tracks its own), not a shared value.
        let currentCategory = self.objOrderData.arrProduct[sender.tag].objCategory?.name ?? self.strSelectCategoty

        actionPicker(sender, strTitle: "Select Category ID", arrData: self.arrCategoryList.compactMap { $0.name}, selectValue: currentCategory) { index, selectValue in

            self.strSelectCategoty = selectValue
            var objProductDetails = self.objOrderData.arrProduct[sender.tag]
            objProductDetails.objCategory = self.arrCategoryList[index]
            objProductDetails.objMachine = nil
            objProductDetails.arrQuestions = []
            
            //UPDATE ARRAY
            self.objOrderData.arrProduct.remove(at: sender.tag)
            self.objOrderData.arrProduct.insert(objProductDetails, at: sender.tag)
            
            //UPDATE
            self.updateEqupmentData(selectValue: selectValue, categoryId: self.arrCategoryList[index].id ?? 0)
          
        }
    }
    
    /// Returns the equipment scoped to a category. `nil` category id (or "All") → the full list.
    func machineList(forCategoryId categoryId: Int?, selectValue: String = "") -> [MachineModel] {
        guard let categoryId = categoryId, selectValue != "All" else {
            return self.arrAllMachineList
        }
        return self.arrAllMachineList.filter { $0.category_id == categoryId }
    }

    func updateEqupmentData(selectValue: String, categoryId : Int){
        indicatorShow()

        self.arrMachineList = self.machineList(forCategoryId: categoryId, selectValue: selectValue)

        //RELAD
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: {
            indicatorHide()
            self.tblView.reloadData()
        })

    }
    
    @objc func btnMachineIdClicked(_ sender: UIButton) {
        self.view.endEditing(true)
        if self.isDeliveryType == false{
            return
        }

        self.isUpdateMachineIdFirstTime = false

        guard sender.tag < self.objOrderData.arrProduct.count else { return }

        // Equipment list still loading — nothing to show yet.
        if self.arrAllMachineList.isEmpty {
            return
        }

        // Scope the equipment to THIS row's selected category so the picker shows the right units.
        // Passing the category name lets "All" fall through to the full list.
        let product = self.objOrderData.arrProduct[sender.tag]
        let objCategory = product.objCategory
        self.arrMachineList = self.machineList(forCategoryId: objCategory?.id, selectValue: objCategory?.name ?? "")
        self.selectProductIndex = sender.tag

        if self.arrMachineList.isEmpty {
            showAlertMessage(strMessage: "No equipment found for the selected category.")
            return
        }

        // Pre-departure preparation lifecycle (2026-09): the office-assigned
        // unit is the PRESELECTED DEFAULT, not a lock — substituting a machine
        // in the yard is routine, and this screen is the preparation workbench.
        // The only refusals are physical: the unit already left, or it was
        // delivered. (Laravel enforces the same two cutoffs.)
        if let context = self.focusedChecklistContext, let block = self.preparationBlock(for: context) {
            showAlertMessage(strMessage: block.message)
            return
        }

        // The ONE equipment selector (shared with Assembly Review): the fleet list scoped
        // to the category, Laravel's reason rule mirrored per unit, the current unit preselected.
        let candidates = self.arrMachineList.map { EquipmentCandidate(machine: $0, orderedProductId: product.product_id) }
        self.equipmentFlow.onDismiss = nil
        self.equipmentFlow.pick(from: candidates, preselectUniqueId: product.objMachine?.unique_id) { [weak self] candidate in
            guard let self = self,
                  let index = self.arrMachineList.firstIndex(where: { $0.unique_id == candidate.uniqueId })
                    ?? self.arrMachineList.firstIndex(where: { $0.equipment_id == candidate.displayId }) else { return }
            self.requestEquipmentChange(index: index, candidate: candidate)
        }
    }
    
    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        if self.isLoading{
            return 0
        }
        else{
            
            let  objProductDetails = self.objOrderData.arrProduct[section]
            if objProductDetails.objMachine == nil || self.isMachineUpdate == true{
                return manageWidth(size: 320)
            }
            else{
                return manageWidth(size: 250)
            }
        }
    }
    
    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        //SET HEADER HEIGHT
        if let cell = tableView.dequeueReusableCell(withIdentifier: "FooterCheckListCell") as? FooterCheckListCell{
            cell.backgroundColor = UIColor.clear
            
            if self.objOrderData == nil{
                return cell
            }
            
            if self.objOrderData.arrProduct.count == 0{
                return cell
            }
            
            let  objDetails = self.arrOtherData[section]
            
            cell.lblNote.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: self.isDeliveryType == true ? str.strDelivredNote : str.strReturnedNote, numberOfLines: 1)
            cell.lblEmployee.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: self.isDeliveryType == true ? str.strDelivredEmployess : str.strReturnedEmployess, numberOfLines: 1)
            cell.lblLocation.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: self.isDeliveryType ? "" : str.strReturnedLocation, numberOfLines: 1)
            
            
            let convenience = self.isCombineChecklist ? self.combinedOtherData : objDetails
            cell.txtSelctEmployee.configureText(bgColour: .clear, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: self.isDeliveryType ? convenience.dEmplayess : convenience.rEmplayess, placeholder: str.strSelectEmployess)
            cell.txtSelctLocation.configureText(bgColour: .clear, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: convenience.rStore, placeholder: str.strSelectLocation)
            
            //            cell.con_Bottom.constant = manageWidth(size: 45.0)
            cell.txtNote.configureText(bgColour: .clear, textColor: .primary , fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: self.isDeliveryType ?  objDetails.dNote :  objDetails.rNote)
            cell.txtNote.tag = section
            cell.txtNote.delegate = self
            
            //SET BUTTON
            let toolbar = UIToolbar()
            toolbar.sizeToFit()
            
            // Create the "Done" button (you can replace it with any action)
            //            let doneButton = UIBarButtonItem(title: "Done", style: .done, target: self, action: #selector(doneButtonTapped))
            
            // Create the "Flexible Space" to push the button to the right side
            let flexibleSpace = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
            
            // Create the "Right Button" (for example, a "Next" button)
            let rightButton = UIBarButtonItem(title: "Done", style: .plain, target: self, action: #selector(rightButtonTapped))
            
            // Add the flexible space and right button to the toolbar
            toolbar.items = [flexibleSpace, rightButton]
            
            cell.txtNote.inputAccessoryView = toolbar
            
            
            cell.viewNote.setTheTextView(bgColor: .secondary )
            cell.viewEmployee.setTheTextView(bgColor: .secondary )
            cell.viewLocation.setTheTextView(bgColor: .secondary )
            cell.con_Note.constant = manageWidth(size: checkDeviceiPad() ? 150 : 100)
            
            cell.btnSelctEmployee.tag = section
            cell.btnSelctEmployee.addTarget(self, action: #selector(self.btnSelectEmployessClicked(_:)), for: .touchUpInside)
            
            cell.btnSelctLocation.tag = section
            cell.btnSelctLocation.addTarget(self, action: #selector(self.btnSelctLocationClicked(_:)), for: .touchUpInside)
            
            cell.viewLocation.isHidden = false
            if self.isDeliveryType{
                cell.viewLocation.isHidden = true
            }
            
            
            cell.viewEmployee.isHidden = false
            if self.isCombineChecklist{
                // When combined, show the employee view only on the last product; hide on the others.
                let lastSection = (self.objOrderData?.arrProduct.count ?? 0) - 1
                cell.viewEmployee.isHidden = (section != lastSection)
            }
            
            // Hide the employee title label when the selector is showing → only the name is shown.
            cell.lblEmployee.isHidden = cell.viewEmployee.isHidden

            // The footer is a cell used as a section footer, which VoiceOver (and UI tests) saw as one
            // opaque "Delivery Note" block: name the controls inside it, Delivered By first.
            let employeeName = self.isDeliveryType ? convenience.dEmplayess : convenience.rEmplayess
            cell.btnSelctEmployee.accessibilityIdentifier = "checklist.deliveredBy"
            cell.btnSelctEmployee.accessibilityLabel = self.isDeliveryType ? str.strDelivredEmployess : str.strReturnedEmployess
            cell.btnSelctEmployee.accessibilityValue = employeeName.isEmpty ? str.strSelectEmployess : employeeName
            cell.txtSelctEmployee.isAccessibilityElement = false        // the button speaks for the field
            cell.accessibilityElements = [cell.viewEmployee.isHidden ? nil : cell.btnSelctEmployee,
                                          cell.viewLocation.isHidden ? nil : cell.btnSelctLocation,
                                          cell.txtNote].compactMap { $0 }
            
            return cell
        }
        
        return UIView()
    }
    
    
    @objc func rightButtonTapped() {
        // Action for the right button (you can customize this)
        self.view.endEditing(true)
        self.tblView.reloadData()
    }
    
    
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        if self.isLoading{
            return 0
        }
        else{
            //            let objDetails = self.arrOtherData[section]
            //            if (self.isDeliveryType ? objDetails.dSignature : objDetails.rSignature) != UIImage() || (self.isDeliveryType ? objDetails.dSignatureUrl : objDetails.rSignatureUrl) != ""{
            //                return manageWidth(size: 630)
            //            }
            //            else{
            //            }
            var size: CGFloat = self.isDeliveryType ? (checkDeviceiPad() ? 360 : 310)
            : (checkDeviceiPad() ? 430 : 380)
            
            // When combined, the employee view is hidden on all but the last product → reduce height by that row.
            if self.isCombineChecklist {
                let lastSection = (self.objOrderData?.arrProduct.count ?? 0) - 1
                if section != lastSection {
                    size -= 70   // employee row height (matches the location-row delta)
                }
            }
            
            return manageWidth(size: size)
        }
    }
    
    
    
    /// Delivered By / Returned By is ALWAYS selectable (2026-11-23, Rent 'n King order #5657): it
    /// used to do nothing when the checklist was opened from Dispatch (and with no employee list
    /// on the phone), so a line without a driver could never be finished. Any active employee
    /// can be picked, whoever is signed in.
    @objc func btnSelectEmployessClicked(_ sender: UIButton) {
        if self.arrEmployesList.isEmpty {
            self.loadEmployeesThenPick(sender)
            return
        }
        self.presentEmployeePicker(sender)
    }

    /// No list on the phone yet: fetch it, then open the picker (or say why it cannot open).
    private func loadEmployeesThenPick(_ sender: UIButton) {
        guard !self.isLoadingEmployeesForPicker else { return }
        self.isLoadingEmployeesForPicker = true
        indicatorShow()
        getEmployeeList { [weak self] arr_data in
            guard let self = self, self.isLoadingEmployeesForPicker else { return }
            self.isLoadingEmployeesForPicker = false
            indicatorHide()
            self.arrEmployesList = arr_data
            guard !arr_data.isEmpty else {
                showAlertMessage(strMessage: CheckListViewController.employeeListUnavailableMessage)
                return
            }
            self.presentEmployeePicker(sender)
        }
    }

    static let employeeListUnavailableMessage = "The employee list could not be loaded. Connect to the internet and try again."

    private func presentEmployeePicker(_ sender: UIButton) {
        let section = sender.tag
        guard let current = self.isCombineChecklist ? self.combinedOtherData : self.arrOtherData[safe: section] else { return }
        // One row per employee, in the list's order, so the picked row is the employee at that index.
        let names = self.arrEmployesList.map { $0.name ?? "" }
        self.presentEmployeeChoices(sender, names, self.isDeliveryType ? current.dEmplayess : current.rEmplayess) { index, selectValue in
            guard let employee = self.arrEmployesList[safe: index], let id = employee.id, id > 0 else { return }
            self.recordEmployeePick(id: id, name: employee.name ?? selectValue, section: section)
        }
    }

    /// A person's pick. It stays on this checklist: no dispatch reassignment, no account change;
    /// completion submits it as the line's users.id. Combined → every line takes it, so it
    /// survives turning Combine off. Separate → that line, and later lines nobody picked for
    /// follow it. Answers and other entries are untouched.
    func recordEmployeePick(id: Int, name: String, section: Int) {
        let targets = self.isCombineChecklist ? [self.combinedOtherData] + self.arrOtherData
                                              : [self.arrOtherData[safe: section]].compactMap { $0 }
        for other in targets { self.setEmployee(on: other, id: id, name: name, chosen: true) }
        self.applyEmployeeDefaults()
        self.tblView.reloadData()
    }

    // MARK: - Delivered By / Returned By defaults (ChecklistEmployeeDefault)

    private func employeeLine(for other: NoteModel, driver: Int) -> ChecklistEmployeeLine {
        ChecklistEmployeeLine(employeeId: ChecklistEmployeeLine.id(self.isDeliveryType ? other.dEmplayessId : other.rEmplayessId),
                              chosen: self.isDeliveryType ? other.dEmplayessChosen : other.rEmplayessChosen,
                              assignedDriverId: driver > 0 ? driver : nil)
    }

    /// Names someone on every line and on the combined checklist whenever a pick, a driver or
    /// the signed-in employee allows it, and refreshes names from the employee list. A pick is
    /// never replaced; a line nobody can be suggested for is left as it is (still selectable).
    func applyEmployeeDefaults() {
        guard let order = self.objOrderData, !self.arrOtherData.isEmpty,
              self.arrOtherData.count == order.arrProduct.count else { return }
        let lines = zip(order.arrProduct, self.arrOtherData).map { product, other in
            self.employeeLine(for: other, driver: self.isDeliveryType ? product.delivery_emp : product.returned_emp)
        }
        let signedIn = ChecklistEmployeeLine.id(UserDefaults.standard.user?.id ?? "")
        let active: Set<Int>? = self.arrEmployesList.isEmpty ? nil : Set(self.arrEmployesList.compactMap { $0.id })
        for (index, other) in self.arrOtherData.enumerated() {
            self.apply(ChecklistEmployeeDefault.line(index, of: lines, signedInUserId: signedIn, activeEmployeeIds: active), to: other)
        }
        self.apply(ChecklistEmployeeDefault.combined(self.employeeLine(for: self.combinedOtherData, driver: 0), lines: lines,
                                                     signedInUserId: signedIn, activeEmployeeIds: active),
                   to: self.combinedOtherData)
    }

    private func apply(_ pick: ChecklistEmployeeDefault.Pick, to other: NoteModel) {
        guard let id = pick.employeeId else { return }
        self.setEmployee(on: other, id: id, name: self.employeeDisplayName(id: id, current: other), chosen: pick.source == .chosen)
    }

    private func setEmployee(on other: NoteModel, id: Int, name: String, chosen: Bool) {
        if self.isDeliveryType { other.dEmplayessId = "\(id)"; other.dEmplayess = name; other.dEmplayessChosen = chosen }
        else { other.rEmplayessId = "\(id)"; other.rEmplayess = name; other.rEmplayessChosen = chosen }
    }

    private func employeeDisplayName(id: Int, current: NoteModel) -> String {
        if let name = self.arrEmployesList.first(where: { $0.id == id })?.name, !name.isEmpty { return name }
        let currentName = self.isDeliveryType ? current.dEmplayess : current.rEmplayess
        if ChecklistEmployeeLine.id(self.isDeliveryType ? current.dEmplayessId : current.rEmplayessId) == id, !currentName.isEmpty { return currentName }
        if let user = UserDefaults.standard.user, ChecklistEmployeeLine.id(user.id ?? "") == id,
           let name = user.full_name, !name.isEmpty { return name }
        return "Employee #\(id)"                      // offline with no list: still names who will be submitted
    }
    
    
    @objc func btnSelctLocationClicked(_ sender: UIButton) {
        if self.isDeliveryType{
            return
        }
        
        self.view.endEditing(true)
        
        if self.arrStoreList.count == 0{
            return
        }
        
        let current = self.isCombineChecklist ? self.combinedOtherData : self.arrOtherData[sender.tag]
        actionPicker(sender, strTitle: "Select Store", arrData: self.arrStoreList.compactMap { $0.name}, selectValue: current.rStore) { index, selectValue in
            
            //UPDATE DATA — when combined, apply the same employee to every product
            let targets = self.isCombineChecklist ? [self.combinedOtherData] : [self.arrOtherData[sender.tag]]
            for obj in targets {
                obj.rStore = selectValue
                obj.rStoreId = "\(self.arrStoreList[index].id ?? 0)"
            }
            
            //RELAD
            self.tblView.reloadData()
            
            
            //            //UPDATE DATA
            //            let obj = self.arrOtherData[sender.tag]
            //
            //            self.arrOtherData.remove(at: sender.tag)
            //            self.arrOtherData.insert(obj, at: sender.tag)
            //            
            //            //RELAD
            //            self.tblView.reloadData()
        }
        
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if isLoading{
            return 10
        }
        else{
            if self.objOrderData.arrProduct.count != 0{
                return self.objOrderData.arrProduct[section].arrQuestions.count
            }
            else{
                return 0
            }
        }
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        
        return UITableView.automaticDimension
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if let cell = tableView.dequeueReusableCell(withIdentifier: "CheckListCell") as? CheckListCell{
            cell.backgroundColor = UIColor.clear
            cell.viewLine.isHidden = true
            cell.viewDeliveredMain.backgroundColor = .clear
            cell.viewReturnedMain.backgroundColor = .clear
            cell.viewDeliveredMain.viewBorderCorneRadius(borderColour: .clear)
            cell.viewReturnedMain.viewBorderCorneRadius(borderColour: .clear)
            cell.viewPrepaid.isHidden = true
            cell.viewPrepaidReturn.isHidden = true
            cell.lblPrepaid.configureLable(textAlignment: .right, textColor: LightTheme.confirm, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 14.0, text: "Prepaid")
            cell.lblPrepaid.configureLable(textAlignment: .right, textColor: LightTheme.confirm, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 14.0, text: "Prepaid")
            
            if isLoading {
                cell.viewLine.isHidden = true
                self.machinePlaceholderMarker.register(cell.getAnimableSubviews())
                self.machinePlaceholderMarker.startAnimation()
                return cell
            }
            
            if self.objOrderData.arrProduct.count == 0 {
                return cell
            }
            
            if self.objOrderData.arrProduct[indexPath.section].arrQuestions.count == 0 || self.objOrderData.arrProduct[indexPath.section].arrQuestions.count <= indexPath.row  {
                return cell
            }
            
            let  objDetails = self.objOrderData.arrProduct[indexPath.section].arrQuestions[indexPath.row]
            
            cell.imgDeliverySelect.isHidden = !self.isDeliveryType
            cell.lblTitle.configureLable(textColor: self.isDeliveryType ? .primary : .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 20.0, text: objDetails.question_delivery_text ?? "")
            cell.lblTitleReturn.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 20.0, text: objDetails.question_return_text ?? "")
            cell.lblTitleReturn.isHidden = true
            cell.viewTitleReturn.isHidden = true
            if objDetails.type == "text" && self.isDeliveryType == false{
                cell.lblTitleReturn.isHidden = false
                cell.viewTitleReturn.isHidden = false
            }
            else if objDetails.question_delivery_text ?? "" != objDetails.question_return_text ?? "" && self.isDeliveryType == false{
                cell.lblTitleReturn.isHidden = false
                cell.viewTitleReturn.isHidden = true
            }
            
            cell.lblDeliverySelect.configureLable(textAlignment: .center, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: "Select")
            cell.lblReturnSelect.configureLable(textAlignment: .center, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: "Select")
            
            var strDeliveredHours : String = objDetails.startHours == 0.0 ? "" : "\(objDetails.startHours)"
            var strDeliveredCleaning : String = getCleaning(strId: objDetails.selectCleaningDelivery ?? "", isReturn: false)
            if self.objOrderData.arrProduct[indexPath.section].is_delivered == true{
                strDeliveredHours = objDetails.startHours == 0.0 ? "Admin Override" : "\(objDetails.startHours)"
                strDeliveredCleaning = strDeliveredCleaning == "Select" ? "Admin Override" : strDeliveredCleaning
                cell.lblDeliverySelect.text = "Admin Override"
            }
            
            if self.objOrderData.arrProduct[indexPath.section].is_returned == true{
                cell.lblReturnSelect.text = "Admin Override"
            }
            
            
            //SET BUTTON
            let toolbar = UIToolbar()
            toolbar.sizeToFit()
            let flexibleSpace = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
            let rightButton = UIBarButtonItem(title: "Done", style: .plain, target: self, action: #selector(rightButtonTapped))
            toolbar.items = [flexibleSpace, rightButton]
            
            cell.txtReturned.inputAccessoryView = toolbar
            cell.txtDelivered.inputAccessoryView = toolbar
            
            
            cell.txtDelivered.configureText(textAlignment: .center, keyboardTye: .decimalPad, bgColour: .clear, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 18.0, text: strDeliveredHours , placeholder: "0.0")
            cell.txtDelivered.accessibilityValue = "\(indexPath.section)"
            cell.txtDelivered.tag = 100
            cell.txtDelivered.accessibilityLanguage = "\(indexPath.row)"
            cell.txtDelivered.delegate = self
            cell.txtDelivered.isUserInteractionEnabled = self.isDeliveryType
            //            cell.viewDeliveredMain.isHidden = !self.isDeliveryType
            
            cell.txtReturned.configureText(textAlignment: .center, keyboardTye: .decimalPad, bgColour: .clear, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 18.0, text: objDetails.endHours == 0.0 ? "" : "\(objDetails.endHours)", placeholder: "0.0")
            cell.txtReturned.accessibilityValue = "\(indexPath.section)"
            cell.txtReturned.tag = 101
            cell.txtReturned.accessibilityLanguage = "\(indexPath.row)"
            cell.txtReturned.delegate = self
            cell.txtReturned.isUserInteractionEnabled = !self.isDeliveryType
            cell.viewReturnedMain.isHidden = self.isDeliveryType
            
            if objDetails.type == "fuel"{
                cell.lblDeliverySelect.text = FuelChecklistRows.deliveredText(for: objDetails, product: self.objOrderData.arrProduct[indexPath.section])
                cell.lblReturnSelect.text = FuelChecklistRows.returnedText(for: objDetails)
                
                let selectedOptions = self.objOrderData
                    .arrProduct[indexPath.section]
                    .objProductData?
                    .arrProductSelectdOptions ?? []
                
                cell.viewPrepaid.isHidden = true
                cell.viewPrepaidReturn.isHidden = true
                if selectedOptions.contains("rental_prepaid_fuel") {
                    // Option exists
                    if self.isDeliveryType{
                        cell.viewPrepaid.isHidden = false
                        cell.viewPrepaidReturn.isHidden = true
                    }
                    else{
                        cell.viewPrepaid.isHidden = false
                        cell.viewPrepaidReturn.isHidden = false
                    }
                }
            }
            else if objDetails.type == "cleaning"{
                cell.lblDeliverySelect.text = strDeliveredCleaning
                cell.lblReturnSelect.text = getCleaning(strId: objDetails.selectCleaningReturn ?? "", isReturn: true)
                
                let selectedOptions = self.objOrderData
                    .arrProduct[indexPath.section]
                    .objProductData?
                    .arrProductSelectdOptions ?? []
                
                cell.viewPrepaid.isHidden = true
                cell.viewPrepaidReturn.isHidden = true
                if selectedOptions.contains("rental_prepaid_cleaning") {
                    // Option exists
                    if self.isDeliveryType{
                        cell.viewPrepaid.isHidden = false
                        cell.viewPrepaidReturn.isHidden = true
                    }
                    else{
                        cell.viewPrepaid.isHidden = false
                        cell.viewPrepaidReturn.isHidden = false
                    }
                }
            }
            else{
                if objDetails.deliverAnswer != nil{
                    cell.lblDeliverySelect.text = objDetails.deliverAnswer.answer_delivery_text ?? ""
                }
                
                if objDetails.returnAnswer != nil{
                    cell.lblReturnSelect.text = objDetails.returnAnswer.answer_return_text ?? ""
                }
            }
            
            
            //SET TYPE
            imgColor(imgColor: cell.imgDeliverySelect, colorHex: .primary)
            imgColor(imgColor: cell.imgReturnSelect, colorHex: .primary)
            cell.viewDeliverySelect.isHidden = true
            cell.viewReturnSelect.isHidden = true
            cell.txtDelivered.isHidden = false
            cell.txtReturned.isHidden = false
            
            if objDetails.type != "text" {
                cell.viewDeliverySelect.isHidden = false
                cell.viewReturnSelect.isHidden = false
                cell.txtDelivered.isHidden = true
                cell.txtReturned.isHidden = true
            }
            
            
            //BUTTON ACTION
            cell.btnDeliverySelect.tag = indexPath.row
            cell.btnDeliverySelect.accessibilityValue = "\(indexPath.section)"
            cell.btnDeliverySelect.addTarget(self, action: #selector(self.btnDeliverySelectClicked(_:)), for: .touchUpInside)
            
            cell.btnReturnSelect.tag = indexPath.row
            cell.btnReturnSelect.accessibilityValue = "\(indexPath.section)"
            cell.btnReturnSelect.addTarget(self, action: #selector(self.btnReturnSelectClicked(_:)), for: .touchUpInside)
            
            
            //
            //            cell.viewTotalCharge.viewBorderCorneRadius(borderColour: .clear)
            //            cell.viewTotalChargeLine.isHidden = false
            //            cell.txtTotalCharge.textColor = .primary
            //            if objDetails.total_cost ?? 0 > 0{
            //                cell.viewTotalChargeLine.isHidden = true
            //                cell.viewTotalCharge.viewBorderCorneRadius(borderColour: .redText)
            //                cell.txtTotalCharge.textColor = .redText
            //            }
            //            else{
            //                cell.viewTotalChargeLine.isHidden = false
            //                cell.viewTotalCharge.viewBorderCorneRadius(borderColour: .clear)
            //                cell.txtTotalCharge.text = "\(Application.currency)0"
            //                cell.txtTotalCharge.textColor = .primary
            //            }
            return cell
        }
        
        return UITableViewCell()
        
    }
    
    
    @objc func btnDeliverySelectClicked(_ sender: UIButton) {
        if !self.isDeliveryType{
            return
        }
        
        let section : Int = Int(sender.accessibilityValue ?? "") ?? 0
        
        if self.objOrderData.arrProduct.count == 0 {
            return
        }
        
        if self.objOrderData.arrProduct[section].arrQuestions.count == 0 {
            return
        }
        
        let  objDetails = self.objOrderData.arrProduct[section].arrQuestions[sender.tag]
        
        if objDetails.type == "fuel"{
            // Identical levels for every fluid (FuelLevel.options).
            actionPicker(sender, strTitle: "", arrData: FuelLevel.options.map { $0.name }, selectValue: "") { index, selectValue in
                
                
                //SET IN OTHER DATA — the primary fuel or the DEF reading, never both
                let objDate = self.arrOtherData[section]
                FuelChecklistRows.setReading("\(FuelLevel.options[index].id)", isDelivery: true, row: objDetails, other: objDate)
                self.markChecklistInput(at: section)
                
                //UPDATE DATA
                self.arrOtherData.remove(at: section)
                self.arrOtherData.insert(objDate, at: section)
                
                
                var objProduct = self.objOrderData.arrProduct[section]
                var objdata = objProduct.arrQuestions[sender.tag]
                objdata.selectFuleDelivery = "\(FuelLevel.options[index].id)"
                
                
                
                //UPDATE
                objProduct.arrQuestions.remove(at: sender.tag)
                objProduct.arrQuestions.insert(objdata, at: sender.tag)
                
                //UPDATE ARRAY
                self.objOrderData.arrProduct.remove(at: section)
                self.objOrderData.arrProduct.insert(objProduct, at: section)
                
                //RELOAD TABLE
                self.tblView.reloadData()
                
            }
        }
        else if objDetails.type == "cleaning"{
            actionPicker(sender, strTitle: "", arrData: arrCleaningDelivery.compactMap { $0.name}, selectValue: "") { index, selectValue in
                
                
                //SET IN OTHER DATA
                let objDate = self.arrOtherData[section]
                objDate.selectCleaningDelivery = "\(arrCleaningDelivery[index].id)"
                self.markChecklistInput(at: section)
                
                //UPDATE DATA
                self.arrOtherData.remove(at: section)
                self.arrOtherData.insert(objDate, at: section)
                
                
                var objProduct = self.objOrderData.arrProduct[section]
                var objdata = objProduct.arrQuestions[sender.tag]
                objdata.startCleaning = "\(arrCleaningDelivery[index].name)"
                objdata.selectCleaningDelivery = "\(arrCleaningDelivery[index].id)"
                
                //UPDATE
                objProduct.arrQuestions.remove(at: sender.tag)
                objProduct.arrQuestions.insert(objdata, at: sender.tag)
                
                //UPDATE ARRAY
                self.objOrderData.arrProduct.remove(at: section)
                self.objOrderData.arrProduct.insert(objProduct, at: section)
                
                //RELOAD TABLE
                self.tblView.reloadData()
                
            }
        }
        else{
            if  objDetails.arrAnswer.count != 0{
                actionPicker(sender, strTitle: "", arrData: objDetails.arrAnswer.compactMap { $0.answer_delivery_text}, selectValue: "") { index, selectValue in
                    
                    
                    var objProduct = self.objOrderData.arrProduct[section]
                    var objdata = objProduct.arrQuestions[sender.tag]
                    objdata.deliverAnswer = objdata.arrAnswer[index]
                    self.markChecklistInput(at: section)
                    
                    
                    //UPDATE
                    objProduct.arrQuestions.remove(at: sender.tag)
                    objProduct.arrQuestions.insert(objdata, at: sender.tag)
                    
                    //UPDATE ARRAY
                    self.objOrderData.arrProduct.remove(at: section)
                    self.objOrderData.arrProduct.insert(objProduct, at: section)
                    
                    //RELOAD TABLE
                    self.tblView.reloadData()
                    
                    
                }
            }
        }
    }
    
    
    
    
    @objc func btnReturnSelectClicked(_ sender: UIButton) {
        if self.isDeliveryType{
            return
        }
        
        let section : Int = Int(sender.accessibilityValue ?? "") ?? 0
        
        if self.objOrderData.arrProduct.count == 0 {
            return
        }
        
        if self.objOrderData.arrProduct[section].arrQuestions.count == 0 {
            return
        }
        
        let  objDetails = self.objOrderData.arrProduct[section].arrQuestions[sender.tag]
        
        if objDetails.type == "fuel"{
            let arrFuleReturn = FuelLevel.returnOptions
            actionPicker(sender, strTitle: "", arrData: arrFuleReturn.map { $0.name }, selectValue: "") { index, selectValue in
                
                //SET IN OTHER DATA — the primary fuel or the DEF reading, never both
                let objDate = self.arrOtherData[section]
                FuelChecklistRows.setReading("\(arrFuleReturn[index].id)", isDelivery: false, row: objDetails, other: objDate)
                self.markChecklistInput(at: section)
                
                //UPDATE DATA
                self.arrOtherData.remove(at: section)
                self.arrOtherData.insert(objDate, at: section)
                
                
                var objProduct = self.objOrderData.arrProduct[section]
                var objdata = objProduct.arrQuestions[sender.tag]
                objdata.selectFuleReturn = "\(arrFuleReturn[index].id)"
                
                
                
                //UPDATE
                objProduct.arrQuestions.remove(at: sender.tag)
                objProduct.arrQuestions.insert(objdata, at: sender.tag)
                
                //UPDATE ARRAY
                self.objOrderData.arrProduct.remove(at: section)
                self.objOrderData.arrProduct.insert(objProduct, at: section)
                
                //RELOAD TABLE
                self.tblView.reloadData()
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2){
                    self.CalculatTotalCharge()
                }
            }
        }
        if objDetails.type == "cleaning"{
            actionPicker(sender, strTitle: "", arrData: arrCleaningReturn.compactMap { $0.name}, selectValue: "") { index, selectValue in
                
                //SET IN OTHER DATA
                let objDate = self.arrOtherData[section]
                objDate.selectCleaningReturn = "\(arrCleaningReturn[index].id)"
                self.markChecklistInput(at: section)
                
                //UPDATE DATA
                self.arrOtherData.remove(at: section)
                self.arrOtherData.insert(objDate, at: section)
                
                
                var objProduct = self.objOrderData.arrProduct[section]
                var objdata = objProduct.arrQuestions[sender.tag]
                objdata.endCleaning = "\(arrCleaningReturn[index].name)"
                objdata.selectCleaningReturn = "\(arrCleaningReturn[index].id)"
                
                
                
                //UPDATE
                objProduct.arrQuestions.remove(at: sender.tag)
                objProduct.arrQuestions.insert(objdata, at: sender.tag)
                
                //UPDATE ARRAY
                self.objOrderData.arrProduct.remove(at: section)
                self.objOrderData.arrProduct.insert(objProduct, at: section)
                
                //RELOAD TABLE
                self.tblView.reloadData()
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2){
                    self.CalculatTotalCharge()
                }
            }
        }
        else{
            
            if  objDetails.arrAnswer.count != 0{
                actionPicker(sender, strTitle: "Select", arrData: objDetails.arrAnswer.compactMap { $0.answer_return_text}, selectValue: "") { index, selectValue in
                    
                    
                    var objProduct = self.objOrderData.arrProduct[section]
                    var objdata = objProduct.arrQuestions[sender.tag]
                    objdata.returnAnswer = objdata.arrAnswer[index]
                    self.markChecklistInput(at: section)
                    
                    
                    
                    //UPDATE
                    objProduct.arrQuestions.remove(at: sender.tag)
                    objProduct.arrQuestions.insert(objdata, at: sender.tag)
                    
                    //UPDATE ARRAY
                    self.objOrderData.arrProduct.remove(at: section)
                    self.objOrderData.arrProduct.insert(objProduct, at: section)
                    
                    //RELOAD TABLE
                    self.tblView.reloadData()
                    
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2){
                        self.CalculatTotalCharge()
                    }
                }
            }
        }
        
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        
    }
}





//MARK: - KEYBORD DELEGATE
extension CheckListViewController {
    
    @objc func keyboardWillShow(notification: NSNotification) {
        let keyboardHeight = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue.height ?? 0
        print(keyboardHeight)
        //        self.con_SubmitBottom.constant = (keyboardHeight - GetBottomSafeAreaHeight()) + 16
        self.con_SubmitBottom.constant = 16.0
        
    }
    
    @objc func keyboardWillHide(notification: NSNotification) {
        let keyboardHeight = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue.height ?? 0
        print(keyboardHeight)
        self.con_SubmitBottom.constant = 16.0

        //RELOAD TABLE
        self.CalculatTotalCharge()
        self.tblView.reloadData()

        // If this hide is from applying an equipment pick, keep the table where it was.
        if let off = self.pickerSavedOffset {
            self.tblView.layoutIfNeeded()
            self.tblView.setContentOffset(off, animated: false)
        }
    }
}



extension UITableView {
    func scrollSafely(to indexPath: IndexPath,
                      position: UITableView.ScrollPosition = .middle,
                      animated: Bool = true) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // Validate section/row
            guard indexPath.section >= 0,
                  indexPath.section < self.numberOfSections,
                  indexPath.row >= 0,
                  indexPath.row < self.numberOfRows(inSection: indexPath.section) else { return }
            
            // Make sure layout/contentSize are ready
            self.layoutIfNeeded()
            self.scrollToRow(at: indexPath, at: position, animated: animated)
        }
    }
}




//MARK: - LOCAL DATABASE MANAGE
extension CheckListViewController{
    
    
    func setupStaticData() {
        
        let arrData = self.objOrderData.arrProduct
        self.objOrderData.arrProduct = []
        
        //GET PRODUCT DATA
        for obj in arrData{
            if obj.objProduct?.checklist_id != 0{
                self.objOrderData.arrProduct.append(obj)
            }
        }
        
        //SET SIGNATURE ARRAT
        self.self.arrOtherData = []
        for i in 0..<self.objOrderData.arrProduct.count{
            let  obj = self.objOrderData.arrProduct[i]
            
            self.arrOtherData.append(NoteModel(startHours: 0.0, endHours: 0.0, dNote: obj.delivery_note, rNote: obj.returned_note, rStoreId: "", rStore: "", dEmplayess: self.getEmployeesName(emp_id: obj.delivery_emp), dEmplayessId: "\(obj.delivery_emp)", rEmplayess: self.getEmployeesName(emp_id: obj.returned_emp), rEmplayessId: "\(obj.returned_emp)", dSignature: UIImage(), rSignature: UIImage(), productID: obj.id ?? 0, machine_id: obj.machine_id ?? 0, dSignatureUrl: obj.delivery_sign, rSignatureUrl: obj.return_sign, inTime: obj.inTime, outTime: obj.outTime, selectFuleDelivery:  obj.fuel_initial_reading , selectFuleReturn:  obj.fuel_final_reading , selectCleaningDelivery: "\(obj.startCleaning ?? 0)", selectCleaningReturn: "\(obj.endCleaning ?? 0)"))
            self.arrOtherData.last?.selectDefDelivery = obj.def_initial_reading ?? ""
            self.arrOtherData.last?.selectDefReturn = obj.def_final_reading ?? ""
            
            
            if obj.objMachine != nil{
                self.setUpTheEqupmentData(objEquipment: obj.objMachine, index: i)

                
//                var objEquipment : MachineModel?
//                
//                //GET EQUPMENT DATA
//                if self.arrMachineList.count != 0{
//                    let MenuID = self.arrMachineList.compactMap { $0.unique_id }
//                    if let index = MenuID.firstIndex(of: obj.objMachine?.unique_id ?? ""){
//                        objEquipment = self.arrMachineList[index]
//                        
//                        //SET DATA
//                        if objEquipment != nil{
//                            self.setUpTheEqupmentData(objEquipment: objEquipment, index: i)
//                        }
//                    }
//                }
            }
        }
    }
    
    
    func setUpTheEqupmentData(objEquipment : MachineModel?, index : Int){
        var objProduct = self.objOrderData.arrProduct[index]
//        objProduct.arrQuestions = objEquipment?.arrAnswerCheckList ?? []

        // The hours/cleaning/fuel rows describe the MACHINE being prepared. A
        // (re)pick rebuilds them for the new unit — REPLACE the previous
        // unit's rows instead of stacking another pair (every substitution
        // used to prepend a fresh Start Hours + Fuel pair, and the checklist
        // could then never reach 100% for staging).
        objProduct.arrQuestions.removeAll { SynthesizedRowPolicy.isMachineRow(type: $0.type) }
        
        // Build the optional rows independently, then prepend them in a FIXED priority order:
        // text → cleaning → fuel (whichever of them are available), followed by the base questions.
        
        //TEXT (Start/End Hours) — only when hour tracking is on
        var textItem: CustomerCheckListModel?
        if objEquipment?.hour_tracking == "Yes"{
            let map = Map(mappingType: .fromJSON, JSON: [:])
            var objCheckList = CustomerCheckListModel(map: map)
            objCheckList?.type = "text"
            objCheckList?.question_delivery_text = "Start Hours"
            objCheckList?.question_return_text = "End Hours"
            objCheckList?.startHours = objProduct.start_hours
            objCheckList?.endHours = objProduct.end_hours
            objCheckList?.hour_rate = Float(objEquipment?.overage_rate ?? "") ?? 0
            textItem = objCheckList
        }
        
        //CLEANING
        var cleaningItem: CustomerCheckListModel?
        if objProduct.is_product_clean == true && objProduct.rental_prepaid_cleaning != 0{
            let map = Map(mappingType: .fromJSON, JSON: [:])
            var objCheckList = CustomerCheckListModel(map: map)
            objCheckList?.type = "cleaning"
            objCheckList?.question_delivery_text = "Cleaning"
            objCheckList?.question_return_text = "Cleaning"
            objCheckList?.selectCleaningDelivery = "\(objProduct.startCleaning ?? 0)"
            objCheckList?.selectCleaningReturn = "\(objProduct.endCleaning ?? 0)"
            objCheckList?.startCleaning = "\(objProduct.startCleaning ?? 0)"
            objCheckList?.endCleaning = "\(objProduct.endCleaning ?? 0)"
            objCheckList?.cleaningCharge = 0
            cleaningItem = objCheckList
        }
        
        //FUEL — only when the equipment has a power source: the primary fuel row, plus an
        //independent DEF row for a machine with a DEF tank (FuelChecklistRows).
        let defSupported = FuelChecklistRows.carriesDEFReadings(product: objProduct, context: self.checklistContexts[objProduct.unique_id ?? ""])
        let fuelItems = FuelChecklistRows.rows(machine: objEquipment, product: objProduct, defSupported: defSupported)
        if index < self.arrOtherData.count, fuelItems.contains(where: { $0.isDEFRow }) {
            let other = self.arrOtherData[index]
            if other.selectDefDelivery.isEmpty { other.selectDefDelivery = objProduct.def_initial_reading ?? "" }
            if other.selectDefReturn.isEmpty { other.selectDefReturn = objProduct.def_final_reading ?? "" }
        }

        // Final order: text, cleaning, fuel row(s), then the base questions.
        objProduct.arrQuestions.insert(contentsOf: [textItem, cleaningItem].compactMap { $0 } + fuelItems, at: 0)
        
        self.objOrderData.arrProduct.remove(at: index)
        self.objOrderData.arrProduct.insert(objProduct, at: index)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: {
            self.tblView.reloadData()
            // Restore the scroll position captured when the pick was applied, then clear it.
            if let off = self.pickerSavedOffset {
                self.tblView.layoutIfNeeded()
                self.tblView.setContentOffset(off, animated: false)
                self.pickerSavedOffset = nil
            }
        })
    }

}




// MARK: - Phase 3: canonical checklist context
extension CheckListViewController {

    // MARK: - Pre-departure preparation lifecycle (2026-09)
    //
    // The Delivery Checklist is the preparation workbench, so the two yard
    // corrections belong HERE rather than behind a trip to another screen:
    //
    //   • substitute the physical unit  → the canonical Queue Line reassignment
    //   • Delete Checklist / Start Over → the canonical preparation reset
    //
    // Both discard a preparation CYCLE. Laravel supersedes the execution and
    // mints the next one; this screen records the decision durably (so it
    // survives offline), clears ONLY that product's local work, and reloads the
    // context so the operator immediately sees a blank checklist for the unit
    // that is actually going out.

    /// The canonical context for the product the picker / actions target.
    private var focusedChecklistContext: ChecklistContext? {
        guard let uid = self.objOrderData?.arrProduct[safe: self.selectProductIndex]?.unique_id else { return nil }
        return self.checklistContexts[uid]
    }

    /// Has the operator entered anything for this product on this screen?
    private func hasEnteredAnswers(atProductIndex index: Int) -> Bool {
        guard let product = self.objOrderData?.arrProduct[safe: index] else { return false }
        return !checkQuestionsIsBlank(objProduct: product)
    }

    /// Applying an equipment pick. With a canonical assignment already in place
    /// this is a REASSIGNMENT, never a local model edit: the shared flow confirms
    /// what would be discarded, collects Laravel's reason when the unit is not a
    /// direct match, and records the canonical switch; this screen then starts a
    /// fresh cycle locally.
    private func requestEquipmentChange(index: Int, candidate: EquipmentCandidate) {
        guard let replacement = self.arrMachineList[safe: index],
              let replacementUid = replacement.unique_id, !replacementUid.isEmpty else { return }

        guard let context = self.focusedChecklistContext, context.equipment.hasUnit else {
            // No canonical assignment yet — the first selection is still a
            // plain local choice that the checklist Save will carry, so it is
            // this product's own input. (A reassignment below restarts the
            // product instead: its input flag stays cleared.)
            self.markChecklistInput(at: self.selectProductIndex)
            self.callCheckListAPI(index: index)
            return
        }

        // Choosing the unit that is already assigned changes nothing.
        if PreparationPolicy.isSameUnit(context, replacementUniqueId: replacementUid) { return }

        let productIndex = self.selectProductIndex
        // Attribution: the employee this checklist already names for the product (the same
        // person its Save / Complete payloads carry); the signed-in account only when nobody
        // is selected yet. Never a separate "Performed By" picker.
        let target = self.assignmentTarget(for: context, productIndex: productIndex)

        self.equipmentFlow.apply(target, replacement: candidate) { [weak self] _, _, _ in
            guard let self = self else { return }
            // Local-first: the old preparation is gone NOW, and the replacement is
            // the unit being prepared. Only this product is touched.
            self.discardLocalPreparation(atProductIndex: productIndex)
            self.callCheckListAPI(index: index)
            self.reloadChecklistContext(forProductAt: productIndex, equipmentUniqueId: replacementUid)
        }
    }

    /// The employee this checklist names for the product (its Employee row) as a user
    /// unique id — nil while nobody is selected yet.
    private func selectedEmployeeUniqueId(atProductIndex index: Int) -> String? {
        guard let other = self.arrOtherData[safe: index] else { return nil }
        let idText = self.isDeliveryType ? other.dEmplayessId : other.rEmplayessId
        guard let id = Int(idText), id > 0,
              let uid = self.arrEmployesList.first(where: { $0.id == id })?.unique_id, !uid.isEmpty else { return nil }
        return uid
    }

    /// What the shared flow needs to know about the focused line's change: the physical
    /// block from the phone's effective trip stage (locked after departure), what a switch
    /// would discard, and who performs it.
    func assignmentTarget(for context: ChecklistContext, productIndex: Int) -> EquipmentAssignmentFlow.Target {
        let performedBy = PreparationPolicy.performedBy(selectedEmployeeUniqueId: selectedEmployeeUniqueId(atProductIndex: productIndex),
                                                        contextEmployeeUniqueId: context.employee?.uniqueId)
        return EquipmentAssignmentFlow.Target(
            orderUniqueId: context.identity.orderUniqueId,
            orderProductUniqueId: context.identity.orderProductUniqueId,
            supersededExecutionId: context.executionId,
            currentEquipmentUniqueId: context.equipment.equipmentUniqueId,
            currentEquipmentCode: context.equipment.equipmentCode,
            block: self.preparationBlock(for: context),
            confirmation: PreparationPolicy.confirmation(for: context, hasLocalAnswers: hasEnteredAnswers(atProductIndex: productIndex)),
            performedByUniqueId: performedBy,
            isDeliveryLeg: context.leg.isDelivery)
    }

    /// "Delete Checklist / Start Over" — same supersession, same unit.
    @objc private func restartChecklistTapped() {
        self.view.endEditing(true)
        let productIndex = self.selectProductIndex
        guard let uid = self.objOrderData?.arrProduct[safe: productIndex]?.unique_id,
              let context = self.checklistContexts[uid] else { return }

        if let block = self.preparationBlock(for: context) {
            showAlertMessage(strMessage: block.message)
            return
        }

        let alert = UIAlertController(title: PreparationPolicy.restartTitle(),
                                      message: PreparationPolicy.restartMessage(currentCode: context.equipment.equipmentCode ?? ""),
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete & Start Over", style: .destructive) { [weak self] _ in
            self?.applyChecklistRestart(context: context, productIndex: productIndex)
        })
        present(alert, animated: true)
    }

    private func applyChecklistRestart(context: ChecklistContext, productIndex: Int) {
        guard let engine = KabbaSync.engine else { return }

        let capture = ChecklistRestartCapture(
            orderUniqueId: context.identity.orderUniqueId,
            orderProductUniqueId: context.identity.orderProductUniqueId,
            executionId: context.executionId,
            leg: context.leg,
            equipmentUniqueId: context.equipment.equipmentUniqueId,
            employeeUserId: context.employee?.userId ?? 0)

        do {
            _ = try PreparationOperationBuilder.enqueueRestart(capture, into: engine)
        } catch {
            showAlertMessage(strMessage: "That reset could not be saved on this phone. Try again.")
            return
        }

        // The assignment stays; only the preparation is discarded.
        discardLocalPreparation(atProductIndex: productIndex)
        reloadChecklistContext(forProductAt: productIndex, equipmentUniqueId: context.equipment.equipmentUniqueId)
    }

    /// Clears the preparation state for ONE order product — answers, the
    /// machine-specific operational rows, and the partial-sync fingerprint that
    /// would otherwise suppress the replacement unit's first progress save.
    /// Sibling products, the order, the customer and unrelated notes are never
    /// touched (multi-line isolation).
    private func discardLocalPreparation(atProductIndex index: Int) {
        guard var order = self.objOrderData, index < order.arrProduct.count else { return }

        var product = order.arrProduct[index]
        var questions = product.arrQuestions
        for q in questions.indices {
            if self.isDeliveryType {
                questions[q].deliverAnswer = nil
                questions[q].startHours = 0.0
                questions[q].startCleaning = ""
                questions[q].selectFuleDelivery = ""
            } else {
                questions[q].returnAnswer = nil
                questions[q].endHours = 0.0
                questions[q].endCleaning = ""
                questions[q].selectFuleReturn = ""
            }
        }
        product.arrQuestions = questions
        order.arrProduct[index] = product
        self.objOrderData = order

        if index < self.arrOtherData.count {
            if self.isDeliveryType {
                self.arrOtherData[index].startHours = 0.0
                self.arrOtherData[index].selectFuleDelivery = ""
                self.arrOtherData[index].selectDefDelivery = ""
                self.arrOtherData[index].dNote = ""
                self.arrOtherData[index].deliveryInputEntered = false
            } else {
                self.arrOtherData[index].endHours = 0.0
                self.arrOtherData[index].selectFuleReturn = ""
                self.arrOtherData[index].selectDefReturn = ""
                self.arrOtherData[index].rNote = ""
                self.arrOtherData[index].returnInputEntered = false
            }
        }

        if let uid = product.unique_id {
            self.lastSyncedFingerprint[uid] = nil
        }

        // The durable draft must not restore what was just discarded.
        persistDraftSnapshot()
        self.CalculatTotalCharge()
        self.tblView.reloadData()
        refreshPreparationActions()
    }

    /// Re-requests the canonical context for ONE product. Laravel mints the next
    /// cycle for the current assignment, so the screen picks up a NEW execution
    /// id, empty prepared answers and a media requirement that is unsatisfied
    /// again — never a stale cached snapshot.
    private func reloadChecklistContext(forProductAt index: Int, equipmentUniqueId: String?) {
        guard let client = KabbaSync.checklistContexts,
              let uid = self.objOrderData?.arrProduct[safe: index]?.unique_id, !uid.isEmpty else { return }

        // The superseded cycle must never be handed back to this screen.
        self.checklistContexts[uid] = nil
        self.queueLineChecklistExecutionId = ""

        let leg: ChecklistLeg = self.isDeliveryType ? .delivery : .return
        // Strict: the unit comes from the substitution / restart just recorded on this phone.
        client.load(orderProductUniqueId: uid, leg: leg, equipmentUniqueId: equipmentUniqueId, strictUnit: true) { [weak self] result, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let context):
                    self.contextsNeedingConnection.remove(uid)
                    self.checklistContexts[uid] = context
                    self.applyChecklistContext(context, toProductWith: uid)
                    self.refreshPreparationActions()
                case .failure(.unavailableOffline):
                    self.markNeedsConnection(uid)
                case .failure:
                    break
                }
            }
        }
    }

    /// Shows the compact destructive restart action only while restarting is
    /// actually valid (something to discard, still in the yard, not delivered).
    private func refreshPreparationActions() {
        guard isViewLoaded else { return }
        let index = self.selectProductIndex
        let uid = self.objOrderData?.arrProduct[safe: index]?.unique_id ?? ""
        let context = uid.isEmpty ? nil : self.checklistContexts[uid]

        let allowed = context.map {
            Self.restartAllowed($0, hasLocalAnswers: hasEnteredAnswers(atProductIndex: index), missionStage: self.missionStage)
        } ?? false

        guard allowed else {
            self.restartFooter = nil
            self.tblView.tableFooterView = nil
            return
        }

        if self.restartFooter == nil {
            let container = UIView(frame: CGRect(x: 0, y: 0, width: self.tblView.bounds.width, height: 64))
            container.backgroundColor = .clear

            let button = UIButton(type: .system)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.setTitle("Delete Checklist / Start Over", for: .normal)
            button.titleLabel?.font = UIFont(name: GlobalMainConstants.APP_FONT_Roboto_Bold, size: 14) ?? .boldSystemFont(ofSize: 14)
            button.setTitleColor(LightTheme.danger, for: .normal)
            button.layer.borderColor = LightTheme.danger.cgColor
            button.layer.borderWidth = 1
            button.layer.cornerRadius = 8
            button.contentEdgeInsets = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
            button.addTarget(self, action: #selector(restartChecklistTapped), for: .touchUpInside)

            container.addSubview(button)
            NSLayoutConstraint.activate([
                button.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
                button.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                button.heightAnchor.constraint(equalToConstant: 38),
            ])
            self.restartFooter = container
        }

        if self.tblView.tableFooterView !== self.restartFooter {
            self.tblView.tableFooterView = self.restartFooter
        }
    }

    /// Loads the canonical context for every product (server-first, cache when offline) and
    /// re-points the product's questions at the ONE stable id space. Products that cannot get a
    /// context (never loaded while connected) keep the legacy questions from orders/details.
    func loadChecklistContexts() {
        guard let client = KabbaSync.checklistContexts, let order = self.objOrderData else { return }
        let leg: ChecklistLeg = self.isDeliveryType ? .delivery : .return

        for product in order.arrProduct {
            guard let uid = product.unique_id, !uid.isEmpty else { continue }
            // The unit the Queue Line staged travels with the hand-off; the server still decides
            // (a different current assignment answers EQUIPMENT_ASSIGNMENT_CONFLICT, never a swap).
            let queueUnit = (uid == self.focusOrderProductUniqueId && !self.queueLineEquipmentUniqueId.isEmpty) ? self.queueLineEquipmentUniqueId : nil
            let chosenUnit = product.objMachine?.unique_id ?? queueUnit
            client.load(orderProductUniqueId: uid, leg: leg, equipmentUniqueId: chosenUnit) { [weak self] result, fromCache in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    switch result {
                    case .success(let context):
                        self.contextsNeedingConnection.remove(uid)
                        self.checklistContexts[uid] = context
                        self.applyChecklistContext(context, toProductWith: uid)
                        if fromCache { debugPrint("Checklist context for \(uid) served from the offline cache") }
                    case .failure(.unavailableOffline):
                        self.markNeedsConnection(uid)
                    case .failure:
                        break // never loaded while connected: the legacy questions stay (P4-D11)
                    }
                }
            }
        }
    }

    /// P4-D4: tells the employee once, and blocks Save / Submit for that product.
    private func markNeedsConnection(_ uid: String) {
        let isNew = self.contextsNeedingConnection.insert(uid).inserted
        self.checklistContexts[uid] = nil
        if isNew { showAlertMessage(strMessage: self.needsConnectionMessage(for: [uid])) }
    }

    private func needsConnectionMessage(for uids: [String]) -> String {
        let names = uids.compactMap { uid in self.objOrderData?.arrProduct.first { $0.unique_id == uid }?.product_name }
        let what = names.isEmpty ? "This unit" : names.joined(separator: ", ")
        return "\(what): this unit's checklist needs a connection. What you did is saved on this phone — connect to the internet to load the checklist for the current unit."
    }

    /// A line on screen whose checklist needs a connection, as Submit sees it.
    struct BlockedLine: Equatable {
        let uniqueId: String
        let hasMachine: Bool
        /// Every question / hours / fuel / cleaning row is still blank (`checkQuestionsIsBlank`).
        let isBlank: Bool
    }

    /// Untouched lines are left out in both modes. Entered work blocks until connected.
    static func submitScope(needingConnection lines: [BlockedLine], combine: Bool) -> (blocking: [String], leftOut: Set<String>) {
        var blocking: [String] = []
        var leftOut: Set<String> = []
        for line in lines {
            if line.isBlank { leftOut.insert(line.uniqueId) } else { blocking.append(line.uniqueId) }
        }
        return (blocking, leftOut)
    }

    /// The order without the lines whose checklist needs a connection (their `other` rows too, kept
    /// aligned) — what Submit hands on. `excluded` lists the lines left out, in screen order.
    static func excludingProductsNeedingConnection(_ order: OrdersModel?, other: [NoteModel], needingConnection: Set<String>)
        -> (order: OrdersModel?, other: [NoteModel], excluded: [String]) {
        guard var scoped = order, !needingConnection.isEmpty else { return (order, other, []) }
        var rows = other
        var excluded: [String] = []
        for index in scoped.arrProduct.indices.reversed() {
            guard let uid = scoped.arrProduct[index].unique_id, needingConnection.contains(uid) else { continue }
            scoped.arrProduct.remove(at: index)
            if index < rows.count { rows.remove(at: index) }
            excluded.insert(uid, at: 0)
        }
        return (scoped, rows, excluded)
    }

    /// Products on screen whose checklist needs a connection (nil when none).
    private func productsNeedingConnection() -> [String]? {
        let blocked = (self.objOrderData?.arrProduct ?? []).compactMap(\.unique_id).filter { self.contextsNeedingConnection.contains($0) }
        return blocked.isEmpty ? nil : blocked
    }

    /// Replaces the product's template questions with the context's (same visual model, canonical
    /// ids), keeps the synthesized hours/fuel/cleaning rows, and locks the office-assigned unit.
    ///
    /// A context only ever lands on ITS OWN line (MOBILE-QUALITY-01, item 03). When the line is
    /// no longer on screen (the order was rebuilt from another copy in the meantime) the context
    /// is not applied at all — it used to fall back to whatever line now sat at the old position,
    /// handing that line another machine's questions and unit.
    func applyChecklistContext(_ context: ChecklistContext, toProductWith uid: String) {
        guard let order = self.objOrderData else { return }
        guard let index = order.arrProduct.firstIndex(where: { $0.unique_id == uid }) else { return }
        var product = order.arrProduct[index]

        // Assigned unit → shown and locked. No unit → the picker stays available; the context is
        // re-requested for the chosen unit when the employee picks one (callCheckListAPI).
        if context.equipment.hasUnit, let unitId = context.equipment.equipmentUniqueId {
            if product.objMachine?.unique_id != unitId {
                // Out-of-band reassignment reconciliation (2026-09): this screen
                // (or its restored draft) held a DIFFERENT unit than the
                // canonical assignment the context resolved. Any locally entered
                // answers/hours/fuel were captured against a machine that is no
                // longer being prepared — they must not pre-fill the new unit's
                // blank cycle. (The in-app substitution path sets objMachine to
                // the replacement BEFORE reloading, so it never lands here.)
                if product.objMachine != nil {
                    var questions = product.arrQuestions
                    for q in questions.indices {
                        if self.isDeliveryType {
                            questions[q].deliverAnswer = nil
                            questions[q].startHours = 0.0
                            questions[q].startCleaning = ""
                            questions[q].selectFuleDelivery = ""
                        } else {
                            questions[q].returnAnswer = nil
                            questions[q].endHours = 0.0
                            questions[q].endCleaning = ""
                            questions[q].selectFuleReturn = ""
                        }
                    }
                    product.arrQuestions = questions
                    if index < self.arrOtherData.count {
                        if self.isDeliveryType {
                            self.arrOtherData[index].startHours = 0.0
                            self.arrOtherData[index].selectFuleDelivery = ""
                            self.arrOtherData[index].selectDefDelivery = ""
                            self.arrOtherData[index].deliveryInputEntered = false
                        } else {
                            self.arrOtherData[index].endHours = 0.0
                            self.arrOtherData[index].selectFuleReturn = ""
                            self.arrOtherData[index].selectDefReturn = ""
                            self.arrOtherData[index].returnInputEntered = false
                        }
                    }
                    if let uid = product.unique_id { self.lastSyncedFingerprint[uid] = nil }
                    // The durable draft must stop re-injecting the stale answers.
                    self.objOrderData.arrProduct[index] = product
                    persistDraftSnapshot()
                }
                if let known = self.arrAllMachineList.first(where: { $0.unique_id == unitId }) {
                    product.objMachine = known
                } else {
                    product.objMachine = ChecklistCaptureFactory.machine(from: context)
                }
                if index < self.arrOtherData.count { self.arrOtherData[index].machine_id = product.objMachine?.id ?? 0 }
            }
        }

        // Keep synthesized operational rows; replace the checklist questions with the canonical ones.
        let synthesized = product.arrQuestions.filter { $0.type == "text" || $0.type == "fuel" || $0.type == "cleaning" }
        let existingSelections = Dictionary(uniqueKeysWithValues: product.arrQuestions
            .filter { $0.type != "text" && $0.type != "fuel" && $0.type != "cleaning" }
            .compactMap { q -> (String, CustomerCheckListModel)? in q.unique_id.map { ($0, q) } })
        let canonical = ChecklistCaptureFactory.questionModels(from: context, isDelivery: self.isDeliveryType, preserving: existingSelections)

        product.arrQuestions = synthesized + canonical
        if synthesized.isEmpty, product.objMachine != nil {
            // First time this product got a unit: add the hours/fuel/cleaning rows the same way the
            // legacy path does, then re-append the canonical questions behind them.
            self.objOrderData.arrProduct[index] = product
            self.setUpTheEqupmentData(objEquipment: product.objMachine, index: index)
            var refreshed = self.objOrderData.arrProduct[index]
            let rows = refreshed.arrQuestions.filter { $0.type == "text" || $0.type == "fuel" || $0.type == "cleaning" }
            refreshed.arrQuestions = rows + canonical
            self.objOrderData.arrProduct[index] = refreshed
        } else {
            self.objOrderData.arrProduct[index] = product
        }

        // The context carries Equipment Management's CURRENT tank facts for the unit (the order
        // line's machine snapshot can be older) and says whether Laravel stores DEF readings.
        self.reconcileFuelRows()
        self.CalculatTotalCharge()

        self.tblView.reloadData()
        self.refreshPreparationActions()
        recordLoadedFingerprint(for: uid)
    }

    /// The fingerprint of what a prepare would send for the product RIGHT NOW —
    /// taken when its canonical context lands, i.e. before the employee touches
    /// it. Focused Save compares against it so unchanged siblings stay silent.
    private func recordLoadedFingerprint(for uid: String) {
        guard let order = self.objOrderData, let context = self.checklistContexts[uid],
              let index = order.arrProduct.firstIndex(where: { $0.unique_id == uid }), index < self.arrOtherData.count else { return }
        let product = order.arrProduct[index]
        let capture = ChecklistCaptureFactory.make(context: context, product: product, other: self.arrOtherData[index],
                                                   isDelivery: self.isDeliveryType,
                                                   charges: ChecklistLineCharge())
        loadedFingerprint[uid] = Self.answersFingerprint(capture)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
