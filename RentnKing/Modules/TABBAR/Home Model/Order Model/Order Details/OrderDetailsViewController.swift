//
//  OrderDetailsViewController.swift
//  RentnKing
//
//  Created by Jigar Khatri on 15/02/24.
//

import UIKit
import MessageUI
import CoreLocation
import MapKit
import Alamofire
protocol OrderDetailsDelegate : NSObject {
    /// Order Details is leaving the stack (Back, a swipe, or a flow that pops past it) with its
    /// copy of the order. The receiver finds the order by its stable id — never by a row
    /// position, which a refreshed or filtered list no longer matches (mobile issue #9).
    func orderDetailsDidClose(with order: OrdersListModel, asOf: Date?)
}

class OrderDetailsViewController: UIViewController, UIGestureRecognizerDelegate {
    weak var delegate: OrderDetailsDelegate?

    //DECLARE VARIABLE
    @IBOutlet weak var tblView: UITableView!
    @IBOutlet weak var con_Upload: NSLayoutConstraint!

    @IBOutlet weak var viewBilling: UIView!
    @IBOutlet weak var lblBillingInfo: UILabel!
    @IBOutlet weak var lblName: UILabel!
    @IBOutlet weak var lblNumber: UILabel!
    @IBOutlet weak var imgCall: UIImageView!
    @IBOutlet weak var lblEmail: UILabel!
    @IBOutlet weak var lblAddress: UILabel!
    @IBOutlet weak var imgEditAddress: UIImageView!
    @IBOutlet weak var imgMapAddress: UIImageView!

    @IBOutlet weak var lblNoteTitle: UILabel!
    @IBOutlet weak var viewAddNoteBtn: UIView!
    @IBOutlet weak var imgAddNoteBtn: UIImageView!
    @IBOutlet weak var lblAddNote: UILabel!
    @IBOutlet weak var objNoteView: UIStackView!

    @IBOutlet weak var viewDelivery: UIView!
    @IBOutlet weak var lblDeliveryInfo: UILabel!
    @IBOutlet weak var lblDeliveryName: UILabel!
    @IBOutlet weak var lblDeliveryNumber: UILabel!
    @IBOutlet weak var imgDeliveryCall: UIImageView!
    @IBOutlet weak var lblDeliveryEmail: UILabel!
    @IBOutlet weak var lblDeliveryAddress: UILabel!
    @IBOutlet weak var imgDeliveryEditAddress: UIImageView!
    @IBOutlet weak var imgDeliveryMapAddress: UIImageView!
    

    @IBOutlet weak var lblProductTitle: UILabel!

    @IBOutlet weak var lblSubAmount: UILabel!
    @IBOutlet weak var lblSubAmountPrice: UILabel!

    @IBOutlet weak var lblTax: UILabel!
    @IBOutlet weak var lblTaxPrice: UILabel!

    @IBOutlet weak var lblTotalAmount: UILabel!
    @IBOutlet weak var lblTotlaPrice: UILabel!

    @IBOutlet weak var lblPayment: UILabel!
    @IBOutlet weak var lblPaymentType: UILabel!
    @IBOutlet weak var viewPaymentType: UIView!


    @IBOutlet weak var objButtons: UIStackView!
    @IBOutlet weak var objButtons1: UIStackView!
    @IBOutlet weak var objButtons2: UIStackView!
    @IBOutlet weak var objButtons3: UIStackView!

    @IBOutlet weak var viewLicense: UIView!
    @IBOutlet weak var imgLicense: UIImageView!
    @IBOutlet weak var lblLicense: UILabel!

    @IBOutlet weak var viewTermsAndCondition: UIView!
    @IBOutlet weak var lblTermsAndCondition: UILabel!
    
    @IBOutlet weak var viewCheckListDeliv: UIView!
    @IBOutlet weak var imgCheckListDeliv: UIImageView!
    @IBOutlet weak var lblCheckListDeliv: UILabel!
    
    @IBOutlet weak var viewCheckListRet: UIView!
    @IBOutlet weak var imgCheckListRet: UIImageView!
    @IBOutlet weak var lblCheckListRet: UILabel!

    
    @IBOutlet weak var viewPhotVideoDeli: UIView!
    @IBOutlet weak var imgPhotVideoDeli: UIImageView!
    @IBOutlet weak var lblPhotVideoDeli: UILabel!
    @IBOutlet weak var btnPhotVideoDeli: UIButton!
    
    @IBOutlet weak var viewPhotVideoRet: UIView!
    @IBOutlet weak var imgPhotVideoRet: UIImageView!
    @IBOutlet weak var lblPhotVideoRet: UILabel!
    @IBOutlet weak var btnPhotVideoRet: UIButton!

    @IBOutlet weak var viewDeliveryStatus: UIView!
    @IBOutlet weak var imgDeliveryStatus: UIImageView!
    @IBOutlet weak var lblDeliveryStatus: UILabel!

    @IBOutlet weak var viewPickupStatus: UIView!
    @IBOutlet weak var imgPickupStatus: UIImageView!
    @IBOutlet weak var lblPickupStatus: UILabel!

    @IBOutlet weak var viewComplateDeliver: UIView!
    @IBOutlet weak var lblComplateDeliver: UILabel!

    @IBOutlet weak var objComplateDeliver: UIStackView!

    
    
    //LOADING
    let orderDetailsPlaceholderMarker = Placeholder()
    var arrUserList : [UserListModel] = []
    
    //OTHER
    var fromCheckListScreen: Bool = false
    var isOrderScreen : Bool = false
    var isLoading : Bool = true
    /// Shown while the order has no copy on this phone and could not be fetched (P4-D7).
    private(set) var notDownloadedView: EmptyDataView?
    var strOrderID : String = ""
    var OrderID : String = ""
    var strOrderUniqueId : String = ""
    var isPresent : Bool = false
    /// The order id whose notifications this screen marked read (once per screen, never "").
    private(set) var acknowledgedOrderId: String?
    private var reportedClose = false
    
    var buttonColour : UIColor = .secondaryText

    var selectIndex : Int = -1
    var objOrderData : OrdersListModel!
    var strProductID : String = ""
    var deliveryType : String = "Delivery"
    var isBillingView : Bool = false
    var strComplateDelivery : String = ""
    /// The leg the Dispatch row is completing (set by DriverChecklistViewController).
    /// nil → derived from the feed, for screens that never carry a dispatch row.
    var completionLeg: ChecklistLeg?
    /// Driver Delivery Process Flow (2026-09-27): the Dispatch row's server copy of the
    /// trip (set with the row); nil when this screen was not reached through a mission.
    var missionServerTrip: DriverStageServerState?
    var missionServerObservedAt: Date?

    /// When Laravel was asked for `objOrderData` (a live answer's request time, or the cached
    /// copy's — nil when unknown). A durable completion Laravel acknowledged before this copy was
    /// asked is already in its per-line flags (ChecklistLegCompletion).
    var orderCopyAsOf: Date?

    /// Seams (hosted tests inject; production reads the engine and the caches).
    var operationsSnapshot: () -> [SyncOperation] = { KabbaSync.engine?.snapshot() ?? [] }
    /// One order refresh per burst of license sides reaching Kabba (MOBILE-QUALITY-01, item 06).
    private var licenseRefresh: DispatchWorkItem?
    var cachedAssemblyReview: (String) -> AssemblyReviewEnvelope? = { KabbaAssemblySync.cached(orderUniqueId: $0) }
    var cachedChecklistContext: (String) -> ChecklistContext? = { KabbaSync.checklistContexts?.cached(orderProductUniqueId: $0, leg: .delivery) }
    /// Next Stop test seam: the post-completion success animation.
    /// nil (production) runs the real full-screen overlay.
    var presentSuccessOverlay: ((@escaping () -> Void) -> Void)?

    /// The mission bar (spec §10 / §11): the trip status, the locked unit and Review
    /// Assembly — shown only when this screen is the customer-site hub of a Delivery mission.
    let missionBar = UIStackView()
    let missionStatusLabel = UILabel()
    let reviewAssemblyButton = UIButton(type: .system)
    private var missionBarInstalled = false

    override func viewDidLoad() {
        super.viewDidLoad()
        syncOrderNoteWithAPI()

        NotificationCenter.default.addObserver(self, selector: #selector(startUploadData), name: .startUploadData, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stopUploadData), name: .stopUploadData, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(UpdateCheckListsProduct), name: .updateCheckList, object: nil)
        // Local-first: the chips reflect the Sync Engine (pending → synced →
        // needs attention) the moment it changes, so what the driver sees and
        // what the completion gate judges are never two different snapshots.
        NotificationCenter.default.addObserver(self, selector: #selector(syncQueueDidChange), name: .kabbaSyncQueueChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(syncOperationDidChange(_:)), name: .kabbaSyncOperationChanged, object: nil)

        //UPDATE NOTIFICTION (once the order's id is known — from the opener, else when it loads)
        self.acknowledgeNotifications()

    }

    /// Leaving the stack by any path: hand the Orders list the order by its stable id.
    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        guard parent == nil, !self.reportedClose, self.objOrderData != nil else { return }
        self.reportedClose = true
        self.delegate?.orderDetailsDidClose(with: self.objOrderData, asOf: self.orderCopyAsOf)
    }

    /// Marks this order's notifications read — one order, once. An empty order_id would mark
    /// EVERY notification read on Kabba (that is the Orders list's Clear All), so nothing is sent
    /// until the id is known.
    func acknowledgeNotifications() {
        guard self.acknowledgedOrderId == nil,
              let orderId = OrderNotificationAcknowledgement.orderId(known: self.OrderID, loaded: self.objOrderData?.id) else { return }
        self.acknowledgedOrderId = orderId
        GlobalMainConstants.appDelegate?.updateNotificationApi(NotificationParameater: NotificationParameater(order_id: orderId))
    }

    /// The same order was tapped again while on screen: show it fresh, push nothing.
    func reloadForNotification(_ request: OrderOpenRequest) {
        if self.OrderID.isEmpty, let id = request.orderId { self.OrderID = id }
        // The new notification is read too: acknowledge this order again.
        self.acknowledgedOrderId = nil
        self.acknowledgeNotifications()
        guard self.isViewLoaded else { return }
        self.isLoading = false
        self.CallAPIforGetOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppUtility.PortraitMode()
        self.objComplateDeliver.isHidden = !fromCheckListScreen
        
        //CHECK DATA
        self.stopUploadData()

        //SET VIEW
        self.view.backgroundColor = .background
        setNeedsStatusBarAppearanceUpdate()
        
        //SET NAVIGAITON AND TABBAR
        self.navigationController?.setNavigationBarHidden(false, animated: animated)
        self.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        self.navigationController?.interactivePopGestureRecognizer?.delegate = self
        self.tabBarController?.tabBar.isHidden = true
        
        self.updateNavigationbar()
        
        //CALL API
        self.getUserDataFromLocally()
        self.getOrderDetailFromLocally()

    }
    
    func updateNavigationbar(){
        //SET NAVIGATION BAR
        setNavigationBarFor(controller: self, title: "\(strOrderID)", isTransperent: true, hideShadowImage: true, leftIcon: "icon_back", rightIcon: "+View Billing", isDetailsScree: true) {
            
            // The Orders list hears about the order in didMove(toParent:), whichever way this
            // screen leaves (Back here, a swipe, or a flow popping past it).
            
            //BACK SCREE
            if self.isPresent == true{
                self.dismiss(animated: true)
            }
            else{
                if self.isOrderScreen == true{
                    
                    if self.fromCheckListScreen {
                        if let targetViewController = self.navigationController?.viewControllers.first(where: { $0 is DispatchListViewController  }) {
                            self.navigationController?.popToViewController(targetViewController, animated: true)
                        }
                    }
                    else {
                        self.navigationController?.popToRootViewController(animated: true)
                    }
                }
                else{
                    self.navigationController?.popViewController(animated: true)
                }
            }
            
        } rightActionHandler: {
            guard self.objOrderData != nil else { return } // nothing loaded yet (Dispatch offline Phase 4)
            if self.isBillingView{
                self.isBillingView = false
            }
            else{
                self.isBillingView = true
            }
            
            self.updateBillingView()
           
        }
    }
    
    @objc func startUploadData(){
        self.con_Upload.constant = manageFont(font: 0)
        
    }
    
    @objc func stopUploadData(){
        self.con_Upload.constant = 0
    }
    
    func updateBillingView(){
        self.viewBilling.isHidden = !self.isBillingView
        self.lblDeliveryEmail.isHidden = !self.isBillingView
        
        self.lblDeliveryEmail.text = ""
        if self.isBillingView{
            if self.objOrderData.objDeliveryAddress != nil{
                if let objAddress = self.objOrderData.objDeliveryAddress{
                    self.lblDeliveryEmail.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14, text: "\(objAddress.email ?? "")")
                    self.lblDeliveryEmail.alpha = 0.7
                }
            }
        }
        
        
        //SET HEADER
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            //SET TABLE HEADER
            let vw_Table = self.tblView.tableHeaderView
            vw_Table?.frame = CGRect(x: 0, y: 0, width: self.tblView.frame.size.width, height: self.lblProductTitle.frame.origin.y + self.lblProductTitle.frame.size.height)

            self.tblView.tableHeaderView = vw_Table
            
            //RELOAD TABLE
            DispatchQueue.main.asyncAfter(deadline: .now()) {
                self.tblView.reloadData()
            }
        }
    }
    
    func setTheView(){
        self.isLoading = false
        self.stopLoading()
        guard self.objOrderData != nil else {
            // No order to show (never a crash, never an endless skeleton — Dispatch offline Phase 4).
            self.tblView.reloadData()
            return
        }
        self.hideOrderNotDownloaded()
        // The loaded order names itself: its number is the heading (and what the checklist
        // screens show) however this screen was opened, and its id keys the read receipt.
        if let number = self.objOrderData.order_number, !number.isEmpty { self.strOrderID = number }
        if self.OrderID.isEmpty, let id = self.objOrderData.id, id > 0 { self.OrderID = String(id) }
        self.acknowledgeNotifications()
        self.setFooter()
        self.updateNavigationbar()
        self.setupMissionBar()
        
        //SET DETAILS
        if self.objOrderData != nil{
            self.lblProductTitle.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: str.strProductList)

            
            //SET BILLING ADDRESS
            self.viewBilling.isHidden = true
            if self.objOrderData.objBillingAddress != nil{
                if let objAddress = self.objOrderData.objBillingAddress{
                    self.viewBilling.isHidden = false

                    self.lblBillingInfo.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: str.BillingInfo)

                    self.lblName.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "\(objAddress.full_name ?? "")")

                    let strPhone: String = "\(objAddress.phone ?? "")".trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                    self.lblNumber.configureLable(textAlignment: .right, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: strPhone)
                    imgColor(imgColor: self.imgCall, colorHex: .secondary)
                    self.lblEmail.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14, text: "\(objAddress.email ?? "")")
                    self.lblEmail.alpha = 0.7
                    
                    imgColor(imgColor: self.imgMapAddress, colorHex: .secondary)
                    imgColor(imgColor: self.imgEditAddress, colorHex: .secondary)
                    self.lblAddress.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16, text: "\(objAddress.address ?? "")\n\(objAddress.city ?? ""), \(objAddress.state ?? ""), \(objAddress.zip_code ?? "")")
                    self.lblAddress.numberOfLines = 0
                }
            }
            
            
            //SET DELIVERY ADDRESS
            if self.objOrderData.objDeliveryAddress != nil{
                if let objAddress = self.objOrderData.objDeliveryAddress{
                    self.lblDeliveryInfo.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: str.DeliveryInfo)

                    self.lblDeliveryName.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: "\(objAddress.full_name ?? "")")
                    
                    
                    let strPhone: String = "\(objAddress.phone ?? "")".trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                    self.lblDeliveryNumber.configureLable(textAlignment: .right, textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: strPhone)
                    imgColor(imgColor: self.imgDeliveryCall, colorHex: .secondary)
                    self.lblDeliveryEmail.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14, text: "\(objAddress.email ?? "")")
                    self.lblDeliveryEmail.alpha = 0.7
                    
                    
                    imgColor(imgColor: self.imgDeliveryMapAddress, colorHex: .secondary)
                    imgColor(imgColor: self.imgDeliveryEditAddress, colorHex: .secondary)
                    self.lblDeliveryAddress.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16, text: "\(objAddress.address ?? "")\n\(objAddress.city ?? ""), \(objAddress.state ?? ""), \(objAddress.zip_code ?? "")")
                    self.lblDeliveryAddress.numberOfLines = 0
                }
                

            }
            
    
//            //CHECK ADDRESS SAME
//            self.viewDelivery.isHidden = false
//            self.viewDeliverySame.isHidden = true
//            if self.objOrderData.is_same_as_billing ?? false{
//                self.viewDelivery.isHidden = true
//                self.viewDeliverySame.isHidden = true
//            }
        }
        
        self.lblNoteTitle.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: str.strDeliveryNote)
        self.lblAddNote.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14.0, text: str.strAddNoteBtn)

        imgColor(imgColor: self.imgAddNoteBtn, colorHex: .secondary)
        self.viewAddNoteBtn.backgroundColor = .clear
        self.viewAddNoteBtn.viewCorneRadius(radius: 5.0, isRound: false)
        
//        let headerStack = UIStackView()
        self.objNoteView.axis = .vertical
        self.objNoteView.spacing = 0
        self.objNoteView.translatesAutoresizingMaskIntoConstraints = false
        self.objNoteView.removeAllArrangedSubviews()
        for (idx, note) in self.objOrderData.arrOrderNote.enumerated() {
            let row = NoteRowView()
            row.configure(with: note)
            row.onEdit = { [weak self] in self?.edit(at: idx) }
            row.onDelete = { [weak self] in self?.delete(at: idx) }
            self.objNoteView.addArrangedSubview(row)
        }
        
        //CEHCK PRODUCT TYPE
        self.objButtons1.isHidden = false
        self.objButtons2.isHidden = false
        self.objButtons3.isHidden = false
        if self.checkProductType(arrData: self.objOrderData.arrProduct){
            self.objButtons1.isHidden = true
            self.objButtons2.isHidden = true
            self.objButtons3.isHidden = true
        }

        //SET HEADER
        self.updateBillingView()

    }
    
    
    
    func checkProductType(arrData : [ProductModel]) -> Bool{
        for obj in arrData{
            if obj.objProductData?.product_type?.lowercased() == "rental"{
                return false
            }
        }
        return true
    }
    
    private func edit(at index: Int) {
        print(index)
        if self.objOrderData == nil {
            return
        }
        
        let objDate = objOrderData.arrOrderNote[index]

        //ADD NOTE POPUP
        let window = UIApplication.shared.windows.filter {$0.isKeyWindow}.first
        window?.endEditing(true)
        let aleartView = AddNoteView(frame: CGRect(x: 0, y: 0 ,width : window?.frame.width ?? 0.0, height: window?.frame.height ?? 0.0))
        aleartView.delegate = self
        aleartView.objNoteData = objDate
        aleartView.loadPopUpView(strOrderID: self.objOrderData.unique_id ?? "", strNote: str.strAddNote , arr: self.arrUserList)
        window?.addSubview(aleartView)
        
    }
    
    private func delete(at index: Int) {
        if self.objOrderData == nil {
            return
        }

        let objDate = objOrderData.arrOrderNote[index]

        //CALL API
        let alert = UIAlertController(title: Application.appName, message: "Are you sure you want to delete this note?", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: str.yes, style: .default,handler: { (Action) in
            
//            if NetworkReachabilityManager()?.isReachable == true {
//                //CALL API
//                RentnKing.deleteNote(struniqueID: objDate.unique_id ?? "", note_id: 0) { is_success in
//                    
//                    indicatorHide()
//                    
//                    //UPDATE DATA
//                    self.CallAPIforGetOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId, product_id: self.strProductID))
//                }
//            }
//            else {
                self.deleteNoteDataNoInternetCase(note_dic: objDate)
//            }
       
        }))
        alert.addAction(UIAlertAction(title: str.no, style: .cancel, handler: nil))
        self.present(alert, animated: true)
    }

    
    //CHECKLIST
    @objc func UpdateCheckListsProduct(notification : NSNotification){
        if self.objOrderData == nil{
            return
        }
        
        if let userInfo = notification.userInfo,
           let arrUpdateCheckList = userInfo["checklist_data"] as? [NoteModel], let selectIndex = userInfo["index"] as? Int , let strType = userInfo["type"] as? Bool {
            
            //              var objData = self.arrOrderList[selectIndex]
            for obj in arrUpdateCheckList{
                let MenuID = self.objOrderData.arrProduct.map{$0.id}
                if let index = MenuID.firstIndex(of: obj.productID){
                    var objProduct = self.objOrderData.arrProduct[index]
                    if strType{
                        objProduct.is_delivered = true
                    }
                    else{
                        objProduct.is_returned = true
                    }
                    
                    
                    self.objOrderData.arrProduct.remove(at: index)
                    self.objOrderData.arrProduct.insert(objProduct, at: index)
                }
            }
            
            //SET FOOTER
            self.setFooter()
        }
    }
    
    func setFooter(){
        //SET DETAILS
        if self.objOrderData != nil{
            self.lblSubAmount.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: str.SubAmount)
            self.lblSubAmountPrice.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: self.objOrderData.subtotal ?? "")
            self.lblSubAmountPrice.textAlignment = .right
            
            self.lblTax.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: str.strTax)
            self.lblTaxPrice.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: self.objOrderData.tax_amount ?? "")
            self.lblTaxPrice.textAlignment = .right

            self.lblTotalAmount.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: str.TotalAmount)
            self.lblTotlaPrice.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: self.objOrderData.amount ?? "")
            self.lblTotlaPrice.textAlignment = .right
            
            self.lblPayment.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: str.paymentStatus)
            self.lblPaymentType.configureLable(textColor: .background, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: self.objOrderData.payment_status ?? "")
            
            //SET PAYMENT TYPE
            self.viewPaymentType.backgroundColor = .secondary
            self.viewPaymentType.viewCorneRadius(radius: 5.0, isRound: false)
            if self.objOrderData.payment_status?.lowercased() == "pending"{
                self.viewPaymentType.backgroundColor = .secondaryText
            }
            else if self.objOrderData.payment_status?.lowercased() == "failed"{
                self.lblPaymentType.textColor = .primary
                self.viewPaymentType.backgroundColor = .redText
            }
            
            //SET OTHER BUTTONS
            self.lblLicense.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strLinces)
            self.lblTermsAndCondition.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strTerms)
            self.lblCheckListDeliv.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strCheckListDeliv)
            self.lblCheckListRet.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strCheckListRet)
            self.viewCheckListDeliv.firstButton?.accessibilityIdentifier = "orderDetails.checklist.delivery"
            self.viewCheckListRet.firstButton?.accessibilityIdentifier = "orderDetails.checklist.return"
            self.lblDeliveryStatus.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strDeliveyStatus)
            self.lblPickupStatus.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strPickupStatus)

            self.lblPhotVideoDeli.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strPhotoAndVideoDeli)
            self.lblPhotVideoRet.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: str.strPhotoAndVideoRec)
            self.lblComplateDeliver.configureLable(textColor: .primary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16, text: self.strComplateDelivery)

            //CHECK AND SET VIEW
            self.viewLicense.backgroundColor = .clear
            self.viewLicense.viewBorderCorneRadius(radius: 10, borderColour: .secondary)
            imgColor(imgColor: self.imgLicense, colorHex: .secondary)
            
            // ONE leg-aware evaluator lights the chips AND judges "Complete – Next
            // Mission" (LegCompletionEvaluator): server-confirmed ∨ durable Sync
            // Engine evidence, per leg, per line. Never two definitions of "complete".
            let deliveryDecision = self.legCompletionDecision(for: .delivery)
            let returnDecision = self.legCompletionDecision(for: .return)
            if deliveryDecision.status(.driverLicense)?.isSatisfied == true {
                self.lblLicense.textColor = .background
                imgColor(imgColor: self.imgLicense, colorHex: .background)
                self.viewLicense.backgroundColor = .secondary
            }
            
            
            //T&C
            self.viewTermsAndCondition.backgroundColor = .clear
            self.viewTermsAndCondition.viewBorderCorneRadius(radius: 10, borderColour: .secondary)
            self.lblTermsAndCondition.textColor = .secondary
            if self.objOrderData.terms_status == "Exempt"{
                self.viewTermsAndCondition.backgroundColor = .clear
                self.viewTermsAndCondition.viewBorderCorneRadius(radius: 10, borderColour: .lightGray)
                self.lblTermsAndCondition.textColor =  .lightGray
            }
            else if deliveryDecision.status(.termsAndConditions)?.isSatisfied == true {
                self.lblTermsAndCondition.textColor = .background
                self.viewTermsAndCondition.backgroundColor = .secondary
            }
            
            
            //PHOT/VIDEO DELIVERY
            self.viewPhotVideoDeli.backgroundColor = .clear
            self.viewPhotVideoDeli.viewBorderCorneRadius(radius: 10, borderColour: .secondary)
            imgColor(imgColor: self.imgPhotVideoDeli, colorHex: .secondary)
            
            if deliveryDecision.status(.deliveryMedia)?.isSatisfied == true {
                self.lblPhotVideoDeli.textColor = .background
                imgColor(imgColor: self.imgPhotVideoDeli, colorHex: .background)
                self.viewPhotVideoDeli.backgroundColor = .secondary
            }
                      
            //PHOT/VIDEO RETURN
            self.viewPhotVideoRet.backgroundColor = .clear
            self.viewPhotVideoRet.viewBorderCorneRadius(radius: 10, borderColour: .secondary)
            imgColor(imgColor: self.imgPhotVideoRet, colorHex: .secondary)

            if returnDecision.status(.returnMedia)?.isSatisfied == true {
                self.lblPhotVideoRet.textColor = .background
                imgColor(imgColor: self.imgPhotVideoRet, colorHex: .background)
                self.viewPhotVideoRet.backgroundColor = .secondary
            }
            
            //CHECKLIST
            self.viewCheckListDeliv.backgroundColor = .clear
            self.viewCheckListDeliv.viewBorderCorneRadius(radius: 10, borderColour: .secondary)
            self.viewCheckListDeliv.viewBorderCorneRadius(borderColour: .secondary , size: 1)

            self.viewCheckListRet.backgroundColor = .clear
            self.viewCheckListRet.viewBorderCorneRadius(radius: 10, borderColour: .secondary)
            self.viewCheckListRet.viewBorderCorneRadius(borderColour: .secondary, size: 1)

            
            imgColor(imgColor: self.imgCheckListDeliv, colorHex: .secondary )
            imgColor(imgColor: self.imgCheckListRet, colorHex: .secondary)
            
            
            //CHECK DELIVERY CHECKLIST
            if deliveryDecision.status(.deliveryChecklist)?.isSatisfied == true {
                self.lblCheckListDeliv.textColor = .background
                imgColor(imgColor: self.imgCheckListDeliv, colorHex: .background)
                self.viewCheckListDeliv.backgroundColor = .secondary
            }
            else if (getPendingCheckList(orderUniqueId: self.objOrderData.unique_id ?? "", isDelivery: true) != nil) {
                self.lblCheckListDeliv.textColor = .background
                imgColor(imgColor: self.imgCheckListDeliv, colorHex: .background)
                self.viewCheckListDeliv.backgroundColor = .secondatyBtn
            }
      
            //CHECK RETURN CHECKLIST
            if returnDecision.status(.returnChecklist)?.isSatisfied == true {
                self.lblCheckListRet.textColor = .background
                imgColor(imgColor: self.imgCheckListRet, colorHex: .background)
                self.viewCheckListRet.backgroundColor = .secondary
            }
            else if (getPendingCheckList(orderUniqueId: self.objOrderData.unique_id ?? "", isDelivery: false) != nil) {
                self.lblCheckListRet.textColor = .background
                imgColor(imgColor: self.imgCheckListRet, colorHex: .background)
                self.viewCheckListRet.backgroundColor = .secondatyBtn
            }
      
            
            if deliveryDecision.status(.deliveryChecklist)?.isSatisfied != true {
                self.lblCheckListRet.textColor = .lightGray
                imgColor(imgColor: self.imgCheckListRet, colorHex: .lightGray)
                self.viewCheckListRet.backgroundColor = .clear
                self.viewCheckListRet.viewBorderCorneRadius(borderColour: .lightGray, size: 1)
            }
            
            
            //CHECKLIST — delivery → green, return → amber (same as dispatch buttons)
            let isReturn = self.objOrderData?.arrProduct.contains(where: { $0.is_delivered ?? false }) ?? false
//            self.viewComplateDeliver.backgroundColor = isReturn ? .secondaryText : UIColor(red: 0.404, green: 0.792, blue: 0.404, alpha: 1.0)
            self.viewComplateDeliver.backgroundColor = hexStringToUIColor(hex: "128A4C")
            self.viewComplateDeliver.viewCorneRadius(radius: 10, isRound: false)
        
            //SET HEADER
            DispatchQueue.main.asyncAfter(deadline: .now()) {

                let height = self.objOrderData.payment_status?.lowercased() == "failed" ? 0 : self.objButtons.frame.size.height + 20
                self.objButtons.isHidden = false
                if self.objOrderData.payment_status?.lowercased() == "failed"{
                    self.objButtons.isHidden = true
                }
                
                //SET TABLE HEADER
                let vw_Table = self.tblView.tableFooterView
                vw_Table?.frame = CGRect(x: 0, y: 0, width: self.tblView.frame.size.width, height: self.fromCheckListScreen ? (self.objComplateDeliver.frame.origin.y + height) : (self.objButtons.frame.origin.y + height))

                self.tblView.tableFooterView = vw_Table
            }
        }
    }

    // MARK: - Not downloaded (Dispatch offline Phase 4, P4-D7)

    /// No copy of this order on this phone and the server could not be reached: say so, instead of
    /// an endless skeleton. The back button stays; a later successful load removes it.
    func showOrderNotDownloaded() {
        self.isLoading = false
        self.stopLoading()
        self.tblView.reloadData()
        guard self.notDownloadedView == nil else { return }
        let emptyView = EmptyDataView(frame: self.view.bounds)
        emptyView.orderNotDownloaded()
        emptyView.backgroundColor = .background
        emptyView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(emptyView)
        self.notDownloadedView = emptyView
    }

    func hideOrderNotDownloaded() {
        self.notDownloadedView?.removeFromSuperview()
        self.notDownloadedView = nil
    }

    /// Kabba answered that this order does not exist for the signed-in company (deleted, or a
    /// tap meant for another company): say so, instead of "not downloaded yet".
    func showOrderUnavailable() {
        self.showOrderNotDownloaded()
        self.notDownloadedView?.orderUnavailable()
        self.notDownloadedView?.accessibilityIdentifier = "orderDetails.unavailable"
    }

    func stopLoading(){
        indicatorHide()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1){
            self.orderDetailsPlaceholderMarker.remove()
        }
    }
    
    
    /// The order-wide checklist entry's ONE decision (ChecklistLegCompletion): the completed
    /// report only when EVERY eligible line of the leg is complete for its current cycle
    /// (Laravel's leg flag ∨ a durable completion op of that cycle); with any equipment still
    /// unfinished the entry opens the checklist flow where that equipment is. A local draft,
    /// an order-level marker, "any line done" or the first line's flag never decide it.
    func legOpensCompletedReport(isDelivery: Bool) -> Bool {
        guard let order = self.objOrderData else { return false }
        return ChecklistLegCompletion.opensCompletedReport(orderUniqueId: order.unique_id ?? self.strOrderUniqueId,
                                                           products: order.arrProduct, isDelivery: isDelivery,
                                                           serverStateAsOf: self.orderCopyAsOf, operations: self.operationsSnapshot())
    }

    /// Return opens once some eligible equipment is out with the customer (delivered on the
    /// server or by a durable completion op) — never because of the first line's flag.
    func returnChecklistAvailable() -> Bool {
        guard let order = self.objOrderData else { return false }
        return ChecklistLegCompletion.returnAvailable(orderUniqueId: order.unique_id ?? self.strOrderUniqueId,
                                                      products: order.arrProduct, serverStateAsOf: self.orderCopyAsOf,
                                                      operations: self.operationsSnapshot())
    }
}


//MARK: - LEG COMPLETION (ONE evaluator for the gate AND the chips)
extension OrderDetailsViewController {

    /// The leg being completed: the dispatch row's leg when known (explicit),
    /// else the pre-existing feed-derived rule (any product delivered → Return).
    func effectiveCompletionLeg() -> ChecklistLeg {
        if let leg = self.completionLeg { return leg }
        let anyDelivered = self.objOrderData?.arrProduct.contains(where: { $0.is_delivered ?? false }) ?? false
        return anyDelivered ? .return : .delivery
    }

    /// Everything the screen knows OUTSIDE the Sync Engine — the server feed and
    /// the legacy local stores. Delivery facts keep their order-level semantics;
    /// Return facts are read for the FOCUS product only (the dispatch row's line),
    /// so a sibling line's media or returned flag never satisfies this one.
    func legCompletionInputs(for leg: ChecklistLeg) -> LegCompletionInputs {
        let order = self.objOrderData
        let orderUid = self.strOrderUniqueId
        let products = order?.arrProduct ?? []
        let focus = self.strProductID
        let focusProduct = products.first(where: { ($0.unique_id ?? "") == focus && !focus.isEmpty })
        let deliveredLines = products.filter { $0.is_delivered ?? false }

        // Legacy local queues (pre-Sync-Engine) — still evidence, exactly as before.
        let legacyLicense = CoreDBManager.sharedDatabase.getUploadListData(strOrderID: orderUid, strType: uploadType.image.rawValue)
        let legacyDeliveryMedia = CoreDBManager.sharedDatabase.getUploadListData(strOrderID: orderUid, strType: uploadType.video_image.rawValue, strVideoType: "delivery")
        let legacyReturnMedia = CoreDBManager.sharedDatabase.getUploadListData(strOrderID: orderUid, strType: uploadType.video_image.rawValue, strVideoType: "pickup")

        let returnMediaConfirmed: Bool
        let returnChecklistConfirmed: Bool
        if let focusProduct = focusProduct {
            returnMediaConfirmed = focusProduct.arrPickupMedia.count != 0
                || legacyReturnMedia.contains { ($0.productID ?? "") == focus }
            // With the Sync Engine unavailable, this phone's local completed report is the only
            // other evidence — and only for THIS product, never the order as a whole.
            returnChecklistConfirmed = (focusProduct.is_returned ?? false)
                || ChecklistLegCompletion.legacySubmittedProducts(orderUniqueId: orderUid).return.contains(focus)
        } else {
            // No focus product (never reached from Dispatch): the order-wide media rule; the
            // checklist counts only when EVERY eligible line is returned (ChecklistLegCompletion).
            returnMediaConfirmed = deliveredLines.contains { $0.arrPickupMedia.count != 0 } || legacyReturnMedia.count != 0
            returnChecklistConfirmed = self.legOpensCompletedReport(isDelivery: false)
        }

        let activeReturnExecution = focus.isEmpty
            ? ""
            : (KabbaSync.checklistContexts?.cached(orderProductUniqueId: focus, leg: .return)?.executionId ?? "")

        // Driver Delivery Process Flow (2026-09-27, §10.3 / §10.4): the delivery checklist
        // and the delivery video are judged for THE MISSION LINE — a sibling line's
        // completion or video never speaks for it — and the video for its ACTIVE cycle.
        let deliveryContext = focus.isEmpty ? nil : self.cachedChecklistContext(focus)
        let deliveryChecklistConfirmed: Bool
        if let focusProduct = focusProduct {
            deliveryChecklistConfirmed = (focusProduct.is_delivered ?? false)
                || ChecklistLegCompletion.legacySubmittedProducts(orderUniqueId: orderUid).delivery.contains(focus)
        } else {
            deliveryChecklistConfirmed = self.legOpensCompletedReport(isDelivery: true)
        }

        let lineIds = (leg.isDelivery ? products : deliveredLines).compactMap { $0.unique_id }.filter { !$0.isEmpty }

        return LegCompletionInputs(orderUniqueId: orderUid,
                                   orderProductUniqueId: focus,
                                   orderProductUniqueIds: lineIds,
                                   licenseConfirmed: (order?.arrLicense.count ?? 0) != 0 || legacyLicense.count != 0,
                                   termsConfirmed: order?.terms_status == "Accepted" || order?.terms_status == "Exempt",
                                   // D7: only a VIDEO counts — a photo-only order is not delivery-media complete;
                                   // with a focus line, only THAT line's video (the checklist's rule).
                                   orderHasDeliveryVideo: (focusProduct.map { [$0] } ?? products).contains { $0.arrDeliveryMedia.contains { ($0.media_type ?? "").lowercased().hasPrefix("video") } }
                                       || legacyDeliveryMedia.contains { !$0.isImage && (focus.isEmpty || ($0.productID ?? "") == focus) },
                                   deliveryChecklistConfirmed: deliveryChecklistConfirmed,
                                   returnMediaConfirmed: returnMediaConfirmed,
                                   returnChecklistConfirmed: returnChecklistConfirmed,
                                   activeReturnExecutionId: activeReturnExecution,
                                   // Phase 5: a phone signature counts only for the verified agreement held here.
                                   termsIdentity: KabbaSync.termsAgreements?.verifiedIdentity(orderUniqueId: orderUid) ?? "",
                                   deliveryVideoConfirmed: deliveryContext?.serverState.deliveryVideoPresent == true,
                                   activeDeliveryExecutionId: deliveryContext?.executionId ?? "",
                                   activeDeliveryEquipmentUniqueId: deliveryContext?.equipment.equipmentUniqueId ?? "")
    }

    /// The ONE decision for a leg: applicable requirements × effective satisfaction.
    func legCompletionDecision(for leg: ChecklistLeg) -> LegCompletionDecision {
        LegCompletionEvaluator.evaluate(leg: leg,
                                        inputs: self.legCompletionInputs(for: leg),
                                        operations: self.operationsSnapshot())
    }

    // MARK: - The mission (Driver Delivery Process Flow 2026-09-27)

    /// Where the mission is (spec §3.3), for the line this screen was opened for through the
    /// driver road; nil for yard entries (Orders, Schedule, a notification) — those keep the
    /// review sequencing.
    var missionStage: DeliveryWorkflowStage? {
        guard self.fromCheckListScreen, let leg = self.completionLeg, !self.strProductID.isEmpty else { return nil }
        let focusProduct = self.objOrderData?.arrProduct.first { $0.unique_id == self.strProductID }
        let serverCompleted = (leg.isDelivery ? focusProduct?.is_delivered : focusProduct?.is_returned) ?? false
        return DriverMissionStage.stage(
            DriverMissionStage.Inputs(orderProductUniqueId: self.strProductID,
                                      isDeliveryLeg: leg.isDelivery,
                                      serverTrip: self.missionServerTrip,
                                      serverObservedAt: self.missionServerObservedAt,
                                      serverLegCompleted: serverCompleted,
                                      onDriverChecklist: true),   // the driver came through Screen 2 to be here
            review: self.cachedAssemblyReview(self.strOrderUniqueId)?.data,
            operations: self.operationsSnapshot())
    }

    /// The products' active checklist executions, so media lands in the right cycle (D7).
    private func activeExecutionIds() -> [String: String] {
        var ids: [String: String] = [:]
        for product in self.objOrderData?.arrProduct ?? [] {
            guard let uid = product.unique_id, !uid.isEmpty,
                  let context = self.cachedChecklistContext(uid) else { continue }
            ids[uid] = context.executionId
        }
        return ids
    }

    /// The mission bar under the navigation bar: "Delivery Arrived · Skid Steer 7 · #TAG" and
    /// Review Assembly (read-only after departure, §11). Built once; shown for a Delivery
    /// mission only.
    private func setupMissionBar() {
        if !missionBarInstalled {
            missionBarInstalled = true
            missionBar.axis = .horizontal
            missionBar.alignment = .center
            missionBar.spacing = 12
            missionBar.isLayoutMarginsRelativeArrangement = true
            missionBar.layoutMargins = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
            missionBar.backgroundColor = .background
            missionBar.translatesAutoresizingMaskIntoConstraints = false
            missionBar.accessibilityIdentifier = "orderDetails.mission"

            missionStatusLabel.font = UIFont(name: GlobalMainConstants.APP_FONT_Roboto_Medium, size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
            missionStatusLabel.textColor = .primary
            missionStatusLabel.numberOfLines = 2
            missionStatusLabel.adjustsFontSizeToFitWidth = true
            missionStatusLabel.minimumScaleFactor = 0.8
            missionStatusLabel.accessibilityIdentifier = "orderDetails.mission.status"
            missionBar.addArrangedSubview(missionStatusLabel)

            reviewAssemblyButton.setTitle("Review Assembly", for: .normal)
            reviewAssemblyButton.titleLabel?.font = UIFont(name: GlobalMainConstants.APP_FONT_Roboto_Medium, size: 13) ?? .systemFont(ofSize: 13, weight: .medium)
            reviewAssemblyButton.setTitleColor(.secondary, for: .normal)
            reviewAssemblyButton.layer.borderWidth = 1
            reviewAssemblyButton.layer.borderColor = UIColor.secondary.cgColor
            reviewAssemblyButton.layer.cornerRadius = 8
            reviewAssemblyButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
            reviewAssemblyButton.setContentCompressionResistancePriority(.required, for: .horizontal)
            reviewAssemblyButton.accessibilityIdentifier = "orderDetails.mission.reviewAssembly"
            reviewAssemblyButton.addTarget(self, action: #selector(reviewAssemblyTapped), for: .touchUpInside)
            missionBar.addArrangedSubview(reviewAssemblyButton)

            self.view.addSubview(missionBar)
            NSLayoutConstraint.activate([
                missionBar.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
                missionBar.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
                missionBar.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            ])
        }
        self.updateMissionBar()
    }

    func updateMissionBar() {
        guard let stage = self.missionStage, self.completionLeg?.isDelivery == true else {
            missionBar.isHidden = true
            return
        }
        missionBar.isHidden = false
        let status: String
        switch stage {
        case .arrived: status = "Delivery Arrived"
        case .onMyWay: status = "Delivery On My Way"
        case .delivered: status = "Delivery Complete"
        case .assemblyReview, .driverChecklist: status = "Delivery"
        }
        let unit = self.missionUnitLine()
        missionStatusLabel.text = unit.isEmpty ? status : "\(status) · \(unit)"
        reviewAssemblyButton.isHidden = stage == .delivered
    }

    /// "Name · #TAG" of the mission's effective unit — a switch this phone made first.
    private func missionUnitLine() -> String {
        if let pending = QueueLineLocalOverlay.from(self.operationsSnapshot()).pendingEquipment(for: self.strProductID) {
            return EquipmentIdentity.line(name: pending.name, displayId: pending.displayId)
        }
        let machine = self.objOrderData?.arrProduct.first { $0.unique_id == self.strProductID }?.objMachine
        return EquipmentIdentity.line(name: machine?.equipment_name, displayId: machine?.equipment_id)
    }

    /// Review Assembly from Main Order (§11): the same review, driver origin, a revisit —
    /// read-only once the phone is effectively On My Way / Arrived.
    @objc func reviewAssemblyTapped() {
        guard let stage = self.missionStage else { return }
        ChecklistEntry.openAssemblyReview(on: self.navigationController,
                                          orderUniqueId: self.strOrderUniqueId,
                                          orderNumber: self.objOrderData?.order_number ?? self.strOrderID,
                                          focusOrderProductUniqueId: self.strProductID,
                                          origin: ChecklistEntry.Origin(kind: .driver(orderProductUniqueId: self.strProductID,
                                                                                      enteredFrom: stage, isRevisit: true),
                                                                        selectIndex: self.selectIndex,
                                                                        fromCheckListScreen: self.fromCheckListScreen,
                                                                        missionServerTrip: self.missionServerTrip,
                                                                        missionServerObservedAt: self.missionServerObservedAt))
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The mission bar sits over the table's top edge: keep the content beneath it.
        let inset = missionBar.isHidden || !missionBarInstalled ? 0 : missionBar.frame.height
        if self.tblView.contentInset.top != inset {
            self.tblView.contentInset.top = inset
            self.tblView.verticalScrollIndicatorInsets.top = inset
        }
    }

    @objc func syncQueueDidChange() {
        guard self.objOrderData != nil, self.isViewLoaded else { return }
        self.setFooter()
        if missionBarInstalled { self.updateMissionBar() }
    }

    /// A driver's license saved on this phone for THIS order just reached Kabba: refresh the
    /// order once so its license is Kabba's copy — nobody has to re-enter or reopen anything.
    @objc func syncOperationDidChange(_ note: Notification) {
        guard note.userInfo?["state"] as? String == SyncState.synced.rawValue,
              let id = note.userInfo?["operationId"] as? String,
              let op = KabbaSync.engine?.operation(id: id),
              op.type == EffectiveFieldState.licenseMediaType,
              !self.strOrderUniqueId.isEmpty, op.identity.orderUniqueId == self.strOrderUniqueId,
              self.isViewLoaded else { return }
        licenseRefresh?.cancel()
        let refresh = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.isLoading = false
            self.CallAPIforGetOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId))
        }
        licenseRefresh = refresh
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: refresh)
    }
}

//MARK: - BUTTON ACTION
extension OrderDetailsViewController: MFMessageComposeViewControllerDelegate, PayMentDelegate, AddNoteDelegate, LicenseUploadDelegate, TermsDelegate{
    
    @IBAction func btnCallClicked(_ sender : UIButton) {
        if self.objOrderData == nil{
            return
        }
        
        var getNumber = ""
        if sender.tag == 0{
            getNumber = self.objOrderData.objBillingAddress?.phone ?? ""
        }
        else{
            getNumber = self.objOrderData.objDeliveryAddress?.phone ?? ""
        }
        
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
        self.dismiss(animated: true, completion: nil)
        
    }
    
    
    @IBAction func btnMapClicked(_ sender : UIButton) {
        if self.objOrderData == nil{
            return
        }
        
        var strAddress : String = ""
        if sender.tag == 0{
            if let objAddress = self.objOrderData.objBillingAddress{
                strAddress = "\(objAddress.full_address ?? "")"
            }
        }
        else{
            if let objAddress = self.objOrderData.objDeliveryAddress{
                strAddress = "\(objAddress.full_address ?? "")"
            }
        }

        if strAddress != ""{
            openAddressInMap(address: strAddress)
        }
    }
    
    
    
    @IBAction func btnAddressClicked(_ sender : UIButton) {
        if self.objOrderData == nil{
            return
        }
        
       
        //TERMS AND CONDITION
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "AddressViewController") as? AddressViewController{
            if sender.tag == 0{
                newViewController.strAddressTryp = "Billing"
                newViewController.strTitle = str.BillingInfo
                newViewController.objAdress = self.objOrderData.objBillingAddress
            }
            else{
                newViewController.strAddressTryp = "Shipping"
                newViewController.strTitle = str.DeliveryInfo
                newViewController.objAdress = self.objOrderData.objDeliveryAddress
            }
            newViewController.strOrderUniqueId = self.strOrderUniqueId
            newViewController.orderID = "\(self.objOrderData.id ?? 0)"
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
        
    }
    
    @IBAction func btnEditNoteClicked(_ sender : UIButton) {
        if self.objOrderData == nil {
            // Nothing loaded yet: never open the note popup over a nil order (Dispatch offline Phase 4).
            if arrUserList.count == 0 { self.CallAPIforGetUsers(CatrgoryParameater: CatrgoryParameater()) }
            return
        }
        
        
        //ADD NOTE POPUP
        let window = UIApplication.shared.windows.filter {$0.isKeyWindow}.first
        window?.endEditing(true)
        let aleartView = AddNoteView(frame: CGRect(x: 0, y: 0 ,width : window?.frame.width ?? 0.0, height: window?.frame.height ?? 0.0))
        aleartView.delegate = self
//        aleartView.loadPopUpView(strOrderID: self.objOrderData.unique_id ?? "", strNote: self.lblNote.text == str.strAddNote ? "" : self.lblNote.text ?? "", arr: self.arrUserList)
        aleartView.loadPopUpView(strOrderID: self.objOrderData.unique_id ?? "", strNote: str.strAddNote  , arr: self.arrUserList)
        window?.addSubview(aleartView)
    }
    
    func strAddNote(strNote: String) {
        self.CallAPIforGetOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId))
    }
 
    
    @IBAction func btnPaymentClicked(_ sender : UIButton) {
        if self.objOrderData == nil{
            return
        }
        
        if self.objOrderData.payment_status?.lowercased() == "pending"{
            //VERIFICATION POPUP
            let window = UIApplication.shared.windows.filter {$0.isKeyWindow}.first
            window?.endEditing(true)
            let aleartView = PaymentView(frame: CGRect(x: 0, y: 0 ,width : window?.frame.width ?? 0.0, height: window?.frame.height ?? 0.0))
            aleartView.delegate = self
            aleartView.loadPopUpView(strOrderUniqueId: "\(self.objOrderData.unique_id ?? "")")
            window?.addSubview(aleartView)

        }
    }
    
    func PaymnetSuccess() {
        //CALL API
        self.CallAPIforGetOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId))
    }
    

    @IBAction func btnLicenseClicked(_ sender : UIButton) {
        if self.objOrderData == nil{
            return
        }
        
        //TERMS AND CONDITION
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "LicenseUploadViewController") as? LicenseUploadViewController{
            newViewController.delegate = self
            newViewController.arrLicense = self.objOrderData.arrLicense
            newViewController.strOrderID = self.objOrderData.unique_id ?? ""
            newViewController.selectIndex = sender.tag
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
    }
    
    
    func linceUploadSucess(selectIndex: Int, arrImage: [String]) {
        self.isLoading = false
        self.CallAPIforGetOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId))
    }
    

    @IBAction func btnTermsAndConditionClicked(_ sender : UIButton) {
        if self.objOrderData == nil{
            return
        }
        
        
        //GET DATA
        if self.objOrderData.status == "Exempt"{
            return
        }

        
        if self.objOrderData.terms_page != ""{
            let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.HOME_MODEL, bundle: nil)
            if let newViewController = storyBoard.instantiateViewController(withIdentifier: "TermsAndConditionViewController") as? TermsAndConditionViewController{
                newViewController.isOrderFrom = true
                newViewController.delegate = self
                newViewController.selectIndex = sender.tag
                newViewController.signUrl = self.objOrderData.terms_page ?? ""
                // Local-first T&C: ids for the durable terms.accept evidence.
                newViewController.strOrderUniqueId = self.strOrderUniqueId
                newViewController.strProductUniqueId = !self.strProductID.isEmpty
                    ? self.strProductID
                    : (self.objOrderData.arrProduct.first?.unique_id ?? "")
                newViewController.isReturnLeg = self.objOrderData.arrProduct.contains(where: { $0.is_delivered ?? false })
                newViewController.strOrderNumber = "\(self.objOrderData.order_number ?? "")"
                newViewController.strTermsStatus = self.objOrderData.terms_status ?? ""
                self.navigationController?.pushViewController(newViewController, animated: true)
            }
        }
    }
  
    @IBAction func btnDeliveryComplatedClicked(_ sender : UIButton) {
        guard self.fromCheckListScreen, self.objOrderData != nil else { return }

        // ONE leg-aware decision (LegCompletionEvaluator): which requirements
        // apply to THIS leg, and is each effectively satisfied — server-confirmed
        // ∨ durable local Sync Engine evidence. Historical Delivery-leg facts
        // never block a Return; work Pending Sync is never "Not Completed".
        let leg = self.effectiveCompletionLeg()

        // The video is the thing that is missing, and one recorded before the machine was chosen
        // may show it: ask before calling it incomplete (2026-12-19).
        if leg.isDelivery, let context = self.cachedChecklistContext(self.strProductID),
           EarlierVideoQuestion.offered(context, operations: self.operationsSnapshot()) != nil {
            EarlierVideoQuestion.settle([context], on: self, operations: self.operationsSnapshot) { [weak self] _ in
                self?.finishCompletion(of: leg)
            }
            return
        }
        self.finishCompletion(of: leg)
    }

    private func finishCompletion(of leg: ChecklistLeg) {
        let decision = self.legCompletionDecision(for: leg)

        if decision.canProceed {
            if decision.requiresSyncAttention, let operationId = decision.needsAttentionOperationIds.first {
                // The work exists but the server terminally rejected a record:
                // the driver moves on (never repeats the physical job) and sees
                // the canonical sync-attention status, not a success animation.
                self.completeLegWithSyncAttention(operationId: operationId)
            } else {
                self.completeDeliveryWithSuccess()
            }
            return
        }

        // Genuinely incomplete work → the Driver Override screen with ONLY the
        // sections the decision names (for a Return: video and/or checklist).
        let sections = decision.overrideSections
        let warningVC = WarningViewController()
        warningVC.strOrderID = "\(self.objOrderData?.order_number ?? "")"
        warningVC.productUniqueId = self.strProductID
        warningVC.isReturn = !leg.isDelivery
        warningVC.showTerms = sections.terms
        warningVC.showLicense = sections.license
        warningVC.showVideo = sections.video
        warningVC.showChecklist = sections.checklist
        self.navigationController?.pushViewController(warningVC, animated: true)
    }

    /// Needs Attention path: the driver's work is durably on the phone but the
    /// server terminally rejected it — reconciliation is the office's job
    /// (Mobile Sync Issues / Settings › Sync), so the driver proceeds and sees
    /// the existing sync-status treatment instead of "100% completed".
    func completeLegWithSyncAttention(operationId: String) {
        KabbaSync.showStatusToast(for: operationId)
        // The physical work is done, so the workday continues. The parked
        // operation is left exactly as it is — Next Stop never retries,
        // re-states or discards field work.
        self.continueToNextStop()
    }

    /// Runs the success animation, then asks the driver what is next.
    func completeDeliveryWithSuccess() {
        let present = self.presentSuccessOverlay ?? { [weak self] done in self?.showOrderSuccessOverlay(completion: done) }
        present { [weak self] in
            self?.continueToNextStop()
        }
    }

    /// The ONE post-completion destination. The mission is behind the driver,
    /// so the Dispatch screen beneath becomes the anchor and immediately asks
    /// what they are doing next — in one transition, so the board they would
    /// otherwise be stranded on never flashes up.
    ///
    /// Completion evaluation, checklist state and Sync operations are not
    /// touched here: this only replaces where the driver lands.
    func continueToNextStop() {
        guard let nav = self.navigationController else { return }
        guard let dispatch = nav.viewControllers.compactMap({ $0 as? DispatchListViewController }).first else {
            // Opened from somewhere with no Dispatch beneath (Orders list, a
            // deep link): there is no workday to continue, so keep the
            // pre-existing behaviour.
            nav.popViewController(animated: true)
            return
        }
        // Where the driver is standing: this leg (route evidence, 2026-10-20).
        let leg = self.effectiveCompletionLeg()
        dispatch.beginNextStopFlow(completed: self.strProductID.isEmpty ? nil
                                   : .orderLeg(orderProductUniqueId: self.strProductID, isReturn: !leg.isDelivery))
    }

    /// Shows a full-screen success popup (~1.5s) with animation, then runs `completion`.
    private func showOrderSuccessOverlay(completion: @escaping () -> Void) {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow })
        let hostView: UIView = keyWindow ?? self.view.window ?? self.view

        let accent = UIColor.secondaryView ?? UIColor(red: 0.933, green: 0.541, blue: 0.247, alpha: 1)

        let overlay = UIView(frame: hostView.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = .black

        // Animated checkmark container (drawn with Core Animation – no GIF/asset needed)
        let checkSize: CGFloat = 120
        let checkContainer = UIView()
        checkContainer.translatesAutoresizingMaskIntoConstraints = false
        checkContainer.heightAnchor.constraint(equalToConstant: checkSize).isActive = true
        checkContainer.widthAnchor.constraint(equalToConstant: checkSize).isActive = true

        let center = CGPoint(x: checkSize / 2, y: checkSize / 2)

        // Expanding pulse ring
        let pulseLayer = CAShapeLayer()
        pulseLayer.path = UIBezierPath(arcCenter: center, radius: checkSize / 2 - 4,
                                       startAngle: 0, endAngle: .pi * 2, clockwise: true).cgPath
        pulseLayer.fillColor = accent.cgColor
        pulseLayer.opacity = 0
        checkContainer.layer.addSublayer(pulseLayer)

        // Circle ring that draws itself
        let ringLayer = CAShapeLayer()
        ringLayer.path = UIBezierPath(arcCenter: center, radius: checkSize / 2 - 5,
                                      startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true).cgPath
        ringLayer.strokeColor = accent.cgColor
        ringLayer.fillColor = UIColor.clear.cgColor
        ringLayer.lineWidth = 6
        ringLayer.lineCap = .round
        ringLayer.strokeEnd = 0
        checkContainer.layer.addSublayer(ringLayer)

        // Checkmark that strokes in
        let checkPath = UIBezierPath()
        checkPath.move(to: CGPoint(x: checkSize * 0.30, y: checkSize * 0.52))
        checkPath.addLine(to: CGPoint(x: checkSize * 0.45, y: checkSize * 0.67))
        checkPath.addLine(to: CGPoint(x: checkSize * 0.72, y: checkSize * 0.37))
        let checkLayer = CAShapeLayer()
        checkLayer.path = checkPath.cgPath
        checkLayer.strokeColor = UIColor.white.cgColor
        checkLayer.fillColor = UIColor.clear.cgColor
        checkLayer.lineWidth = 7
        checkLayer.lineCap = .round
        checkLayer.lineJoin = .round
        checkLayer.strokeEnd = 0
        checkContainer.layer.addSublayer(checkLayer)

        // Second, softer pulse ring for a polished ripple effect
        let pulseLayer2 = CAShapeLayer()
        pulseLayer2.path = UIBezierPath(arcCenter: center, radius: checkSize / 2 - 5,
                                        startAngle: 0, endAngle: .pi * 2, clockwise: true).cgPath
        pulseLayer2.fillColor = UIColor.clear.cgColor
        pulseLayer2.strokeColor = accent.cgColor
        pulseLayer2.lineWidth = 2
        pulseLayer2.opacity = 0
        checkContainer.layer.insertSublayer(pulseLayer2, at: 0)

        let lblMsg = UILabel()
        lblMsg.text = "Your order is 100% completed successfully"
        lblMsg.textColor = .white
        lblMsg.font = SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, size: 20.0)
        lblMsg.textAlignment = .center
        lblMsg.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [checkContainer, lblMsg])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false

        overlay.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: overlay.leadingAnchor, constant: 30),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: overlay.trailingAnchor, constant: -30)
        ])

        hostView.addSubview(overlay)

        // Fade the black background in, then run the layered success animation
        overlay.alpha = 0
        checkContainer.alpha = 0
        checkContainer.transform = CGAffineTransform(scaleX: 0.4, y: 0.4)
        lblMsg.alpha = 0

        UIView.animate(withDuration: 0.25, animations: {
            overlay.alpha = 1
        }, completion: { _ in
            // Pop the container in with a bounce
            UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.55, initialSpringVelocity: 0.6, options: .curveEaseOut, animations: {
                checkContainer.alpha = 1
                checkContainer.transform = .identity
            })

            // Ring draws
            let ringAnim = CABasicAnimation(keyPath: "strokeEnd")
            ringAnim.fromValue = 0
            ringAnim.toValue = 1
            ringAnim.duration = 0.4
            ringAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            ringLayer.strokeEnd = 1
            ringLayer.add(ringAnim, forKey: "ring")

            // Checkmark strokes in just after the ring
            let checkAnim = CABasicAnimation(keyPath: "strokeEnd")
            checkAnim.fromValue = 0
            checkAnim.toValue = 1
            checkAnim.beginTime = CACurrentMediaTime() + 0.35
            checkAnim.duration = 0.3
            checkAnim.fillMode = .backwards
            checkAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)
            checkLayer.strokeEnd = 1
            checkLayer.add(checkAnim, forKey: "check")

            // Pulse rings expand + fade once the check lands (clean ripple)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                let scale = CABasicAnimation(keyPath: "transform.scale")
                scale.fromValue = 1
                scale.toValue = 1.8
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0.5
                fade.toValue = 0
                let group = CAAnimationGroup()
                group.animations = [scale, fade]
                group.duration = 0.6
                group.timingFunction = CAMediaTimingFunction(name: .easeOut)
                pulseLayer.add(group, forKey: "pulse")

                // Second ripple, slightly larger and delayed
                let scale2 = CABasicAnimation(keyPath: "transform.scale")
                scale2.fromValue = 1
                scale2.toValue = 2.2
                let fade2 = CABasicAnimation(keyPath: "opacity")
                fade2.fromValue = 0.6
                fade2.toValue = 0
                let group2 = CAAnimationGroup()
                group2.animations = [scale2, fade2]
                group2.duration = 0.8
                group2.beginTime = CACurrentMediaTime() + 0.15
                group2.timingFunction = CAMediaTimingFunction(name: .easeOut)
                pulseLayer2.add(group2, forKey: "pulse2")
            }

            // Message fades in
            UIView.animate(withDuration: 0.3, delay: 0.5, options: .curveEaseOut, animations: {
                lblMsg.alpha = 1
            }, completion: { _ in
                // Hold, then fade out and continue
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    UIView.animate(withDuration: 0.3, animations: {
                        overlay.alpha = 0
                    }, completion: { _ in
                        overlay.removeFromSuperview()
                        completion()
                    })
                }
            })
        })
    }


 
    func termsSucess(selectIndex: Int) {
        if self.objOrderData == nil{
            return
        }
        
        //UPDATE DATA
        self.objOrderData.terms_status = "Accepted"
        
        //UODATE TERMS
        self.setFooter()
    }

    /// Dispatch offline Phase 5: signed on this phone. The order keeps its server status — the
    /// engine's terms.sign satisfies T&C while it is healthy and stops the moment the server
    /// refuses it (syncQueueDidChange re-evaluates then too).
    func termsSignedOnThisPhone(selectIndex: Int) {
        self.syncQueueDidChange()
    }
    
    @IBAction func btnDeliveryImageVideoUploadClicked(_ sender : UIButton) {
        guard self.objOrderData != nil else { return } // nothing loaded yet (Dispatch offline Phase 4)
        //IMAGE VIDEO DELIVERY
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "ImageUploadViewController") as? ImageUploadViewController {
            newViewController.strType = "delivery"
            newViewController.selectIndex = selectIndex
            newViewController.objOrderDetail = self.objOrderData
            newViewController.strOrderID = self.strOrderUniqueId
            // D7 (§10.3): media captured from Main Order lands in the mission's ACTIVE cycle.
            newViewController.checklistExecutionIds = self.activeExecutionIds()
            newViewController.focusOrderProductUniqueId = self.strProductID
            newViewController.driverStageFloor = self.missionStage
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
    }
    
    @IBAction func btnReturnImageVideoUploadClicked(_ sender : UIButton) {
        guard self.objOrderData != nil else { return } // nothing loaded yet (Dispatch offline Phase 4)
        //IMAGE VIDEO RETURN
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "ImageUploadViewController") as? ImageUploadViewController {
            newViewController.strType = "pickup"
            newViewController.selectIndex = selectIndex
            newViewController.objOrderDetail = self.objOrderData
            newViewController.strOrderID = self.strOrderUniqueId
            newViewController.focusOrderProductUniqueId = self.strProductID
            newViewController.driverStageFloor = self.missionStage
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
    }
    
    @IBAction func btnCheckListDelivClicked(_ sender : UIButton) {
        guard self.objOrderData != nil else { return } // nothing loaded yet (Dispatch offline Phase 4)
        // Local-first routing: effective leg state (server ∨ durable local completion),
        // never the raw server flag alone. On the driver road the MISSION LINE decides — a
        // sibling delivered earlier never sends this line to the view-mode checklist.
        let missionProduct = self.missionStage == nil ? nil : self.objOrderData.arrProduct.first { $0.unique_id == self.strProductID }
        let legDone = missionProduct.map {
            CustomerSiteNavigation.checklistComplete(product: $0, isDeliveryLeg: true, operations: self.operationsSnapshot())
        } ?? self.legOpensCompletedReport(isDelivery: true)
        if legDone {
            let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
            if let newViewController = storyBoard.instantiateViewController(withIdentifier: "CheckListUpdateViewController") as? CheckListUpdateViewController{
                newViewController.isOrderDetailsView = true
                newViewController.isUpdateData = true
                newViewController.isDeliveryType = true
                newViewController.isDeleteChecklist = true
                newViewController.selectIndex = self.selectIndex
                newViewController.strOrderUniqueId = self.strOrderUniqueId
                newViewController.strOrderID = self.strOrderID
                self.navigationController?.pushViewController(newViewController, animated: true)
            }
        }
        else if let stage = self.missionStage, stage >= .onMyWay {
            // Driver Delivery Process Flow (2026-09-27, §10.2): once the truck has left,
            // CheckList Deliv opens the equipment checklist ITSELF, focused on the
            // mission line with the locked unit — never the Assembly Review (RC6).
            // The review stays available separately, read-only (the mission bar).
            let product = self.objOrderData.arrProduct.first { $0.unique_id == self.strProductID }
            CustomerSiteNavigation.goToChecklist(on: self.navigationController) {
                CustomerSiteNavigation.makeFocusedChecklist(orderUniqueId: self.strOrderUniqueId,
                                                            orderNumber: self.objOrderData.order_number ?? "",
                                                            product: product,
                                                            selectIndex: self.selectIndex,
                                                            floor: stage,
                                                            fromCheckListScreen: self.fromCheckListScreen)
            }
        }
        else{
            // Universal sequencing (2026-09-14): the outbound checklist opens
            // through Assembly Review — every entity of the order, each with its
            // own STOP / GO — and the review opens the focused checklist. Back
            // from the review lands here again (the origin), including when this
            // screen was reached from Schedule, Dispatch or a notification.
            ChecklistEntry.openAssemblyReview(on: self.navigationController,
                                              orderUniqueId: self.strOrderUniqueId,
                                              orderNumber: self.objOrderData.order_number ?? "",
                                              origin: ChecklistEntry.Origin(kind: .orderDetails, selectIndex: self.selectIndex,
                                                                            fromCheckListScreen: self.fromCheckListScreen))
        }
    }
    
    @IBAction func btnCheckListRetClicked(_ sender : UIButton) {
        guard self.objOrderData != nil else { return } // nothing loaded yet (Dispatch offline Phase 4)
        // Local-first routing: a delivery completion still in the Sync Engine
        // unlocks the Return checklist (effective state, not the raw server flag).
        if self.returnChecklistAvailable() == false{
            return
        }

        if self.legOpensCompletedReport(isDelivery: false) {
            let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
            if let newViewController = storyBoard.instantiateViewController(withIdentifier: "CheckListUpdateViewController") as? CheckListUpdateViewController{
                newViewController.isOrderDetailsView = true
                newViewController.isUpdateData = true
                newViewController.isDeliveryType = false
                newViewController.selectIndex = self.selectIndex
                newViewController.strOrderUniqueId = self.strOrderUniqueId
                newViewController.strOrderID = self.strOrderID
                self.navigationController?.pushViewController(newViewController, animated: true)
            }
        }
        else {
            let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
            if let newViewController = storyBoard.instantiateViewController(withIdentifier: "CheckListViewController") as? CheckListViewController{
                newViewController.fromCheckListScreen = self.fromCheckListScreen
                newViewController.isOrderDetailsView = true
                newViewController.isDeliveryType = false
                newViewController.selectIndex = self.selectIndex
                newViewController.strOrderUniqueId = self.strOrderUniqueId
                newViewController.strOrderID = self.objOrderData.order_number ?? ""
                self.navigationController?.pushViewController(newViewController, animated: true)
            }
        }
    }
}


//MARK: -- UITABEL DELEGATE --

extension OrderDetailsViewController : UITableViewDelegate, UITableViewDataSource{
    
    //HEADER SECTION
    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if isLoading{
            return 1
        }
        else{
            return self.objOrderData?.arrProduct.count ?? 0
        }
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
      
        return UITableView.automaticDimension
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if let cell = tableView.dequeueReusableCell(withIdentifier: "CartListCell") as? CartListCell{
            cell.backgroundColor = UIColor.clear
            cell.viewLine.backgroundColor = .clear
            
            if isLoading {
                self.orderDetailsPlaceholderMarker.register(cell.getAnimableSubviews())
                self.orderDetailsPlaceholderMarker.startAnimation()
                return cell
            }
            
            let  objDetails = self.objOrderData.arrProduct[indexPath.row]
            

            //SET IMAG
            cell.viewLine.backgroundColor = .lightGray
            cell.con_imgHeight.constant = manageWidth(size: 70)
            cell.imgProduct.viewCorneRadius(radius: 5, isRound: false)
            cell.imgProduct.backgroundColor = .white
            if let strImg = objDetails.objProductData?.product_image_url{
                cell.imgProduct.setImage(strImg: strImg)
            }

//            let getPrice = getProductTotlaPrice(productID: objDetails.id ?? 0)

            var productVariant : String = ""
            if let variant = objDetails.objProductData?.product_variant{
                productVariant = variant
            }
            
            //SET FONT
            cell.lblProductName.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0, text: "\(objDetails.product_name ?? "")-\(productVariant.capitalized)")
            
            
            //SET SCHEDULE DATE
//            cell.lblScheduleDate.text = ""
//            if objDetails.objProductData?.product_type == "Rental"{
//                let strDate = setFontAttributes(str: str.sttScheduleDate, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14.0)
//                strDate.append(setFontAttributes(str: " \(objDetails.objProductData?.pickup_date ?? "")", fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 16.0))
//                cell.lblScheduleDate.attributedText = strDate
//            }

            //PRODUCT PRICE
            cell.objPrice.isHidden = false
            cell.lblPrice.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 14.0, text: "\(str.strPrice)(*\(objDetails.quantity ?? 0 ))")
            cell.lblPriceTotal.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "$\(objDetails.objProductData?.product_price ?? "")")
            cell.lblPriceTotal.textAlignment = .right
            
            //SET OPTIONS VALUE
            cell.lblDistances.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 14.0, text: str.strDistance)
            cell.lblDistances.attributedText = setUndelineFontAttributes(str: str.strDistance, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 14.0)

            
            //CHECK DISTANCES
            cell.objDistances.isHidden = true
            cell.lblDistancesPrice.text = ""
            var strDistancesValue : String = ""
            if objDetails.objProductData?.distance_type ?? "" != "" && objDetails.objProductData?.distance_range ?? "" != ""{
                cell.objDistances.isHidden = false
                strDistancesValue = "- \(objDetails.objProductData?.distance_type ?? "") (\(objDetails.objProductData?.distance_range ?? ""))"
                cell.lblDistancesValues.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 14.0, text: strDistancesValue)

                
                if let price = objDetails.objProductData?.service_option_price{
                    cell.lblDistancesPrice.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "$\(price)")
                    cell.lblDistancesPrice.textAlignment = .right
                }
            }
            


            
            
            //CHECK OPTION
            cell.objOptions.isHidden = true
            if objDetails.objProductData?.arrProductOptions.count != 0 || objDetails.objProductData?.arrProductMoreOptions.count != 0{
                cell.objOptions.isHidden = false
            }

            //SET OPTIONS VALUE
            cell.lblOptionsValues.text = ""
            cell.lblOptions.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 14.0, text: str.strOptionsTotal)
            cell.lblOptions.attributedText = setUndelineFontAttributes(str: str.strOptionsTotal, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 14.0)


            //SET OPTION VALUE
            var strValues : String = ""
            var optionTotalPrice : Float = 0
            for objOptions in objDetails.objProductData?.arrProductMoreOptions ?? []{
                optionTotalPrice = optionTotalPrice + (objOptions.value ?? 0.0)
                if strValues == ""{
                    strValues = "- \(objOptions.label ?? "")"
                }
                else{
                    strValues = "\(strValues)\n- \(objOptions.label ?? "")"
                }
            }
            
            for objOptions in objDetails.objProductData?.arrProductOptions ?? []{
                optionTotalPrice = optionTotalPrice + (objOptions.price ?? 0.0)
                if strValues == ""{
                    strValues = "- \(objOptions.name ?? "")"
                }
                else{
                    strValues = "\(strValues)\n- \(objOptions.name ?? "")"
                }
            }

    
            if optionTotalPrice != 0{
                cell.lblOptionsPrice.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "$\(optionTotalPrice)")
                cell.lblOptionsPrice.textAlignment = .right
            }

            cell.lblOptionsValues.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 14.0, text: strValues)
       
            //CHECK STORE ADDRESS
            if objDetails.objProductData?.delivery_transport_mode == "Truck"{
                cell.imgDelivery.image = UIImage(named: "icon_delivery_pending")
            }
            else{
                cell.imgDelivery.image = UIImage(named: "icon_store")
            }
            
            if objDetails.objProductData?.pickup_transport_mode == "Truck"{
                cell.imgPickup.image = UIImage(named: "icon_delivery_pending")
            }
            else{
                cell.imgPickup.image = UIImage(named: "icon_store")
            }
           
            imgColor(imgColor: cell.imgDelivery, colorHex: .secondary)
            imgColor(imgColor: cell.imgPickup, colorHex: .secondary)

            
            //SET DELIVERY
            let linkTextDeliveryWithColor : String = "Delivery From :"
            var locationDelivery : String = "Pending"
            if let objDelivery = objDetails.delivery_store, let name = objDelivery.name{
                locationDelivery = name
            }
            
            var deliveryDate : String = ""
            if let strDeliveryDate = objDetails.objProductData?.delivery_date{
                deliveryDate = strDeliveryDate
            }
            let textDelivery = "\(linkTextDeliveryWithColor) \(locationDelivery)  |  \(deliveryDate)"
            
            let rangeDelivery = (textDelivery as NSString).range(of: linkTextDeliveryWithColor)
            let attributedStringDelivery = NSMutableAttributedString(string:textDelivery)
            attributedStringDelivery.addAttribute(NSAttributedString.Key.foregroundColor, value: UIColor.secondary , range: rangeDelivery)
            cell.lblDelivery.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: "")
            cell.lblDelivery.attributedText = attributedStringDelivery

            
            //SET RETURN
            let linkTextPickupWithColor : String = "Return To :"
            var locationPickup : String = "Pending"
            if let objReturn = objDetails.pickup_store, let name = objReturn.name{
                locationPickup = name
            }
            
            var pickupDate : String = ""
            if let strPickupDate = objDetails.objProductData?.pickup_date{
                pickupDate = strPickupDate
            }

            let textPickup = "\(linkTextPickupWithColor) \(locationPickup)  |  \(pickupDate)"

            let rangeReturn = (textPickup as NSString).range(of: linkTextPickupWithColor)
            let attributedStringReturn = NSMutableAttributedString(string:textPickup)
            attributedStringReturn.addAttribute(NSAttributedString.Key.foregroundColor, value: UIColor.secondary , range: rangeReturn)
            cell.lblPickup.configureLable(textColor: .primaryView, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: "")
            cell.lblPickup.attributedText = attributedStringReturn

            
            


            return cell
        }

        return UITableViewCell()
        
    }
    
   
    @objc func btnRemoveClicked(_ sender: UIButton){
        let objDate = Checkout.shared.cart[sender.tag].product

        //CALL API
        let alert = UIAlertController(title: Application.appName, message: "Are you sure you want to remove \(objDate.name ?? "")?", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: str.yes, style: .default,handler: { (Action) in
            
            //REMOVE ITEM
            Checkout.shared.removeProductFromCart(product: objDate)

            //CHECK ITEMS
            if Checkout.shared.cart.count == 0{
                //BACK SCREE
                self.navigationController?.popViewController(animated: true)
            }
            else{
                //RELOAD
                self.tblView.reloadData()
            }

       
        }))
        alert.addAction(UIAlertAction(title: str.no, style: .cancel, handler: nil))
        self.present(alert, animated: true)
    }
    
    @objc func btnUpdateClicked(_ sender: UIButton){
        
        //MOVE TO PRODUCT SCREEN
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.HOME_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "ProductDetailsViewController") as? ProductDetailsViewController{
            newViewController.isUpdateProduct = true
            newViewController.objData = Checkout.shared.cart[sender.tag].product

            let vieweNavigationController = UINavigationController(rootViewController: newViewController)
            self.present(vieweNavigationController, animated: true)
        }
    }
    

    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
      
    }
}



func setUndelineFontAttributes(str : String, fontName: String , fontSize: Double) -> NSMutableAttributedString{
    let yourAttributes: [NSAttributedString.Key: Any] = [
        .foregroundColor: UIColor.primary ,
        .font: SetTheFont(fontName: fontName, size: fontSize),

        .underlineStyle: NSUnderlineStyle.single.rawValue,
    ]

    
    let attributeString = NSMutableAttributedString(
        string: str,
        attributes: yourAttributes
    )

    return attributeString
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


///Opens text address in maps
/// Opens `address` in Apple Maps. `completion(false)` reports that nothing could
/// be opened — no address, or the geocoder failed (no service, unknown address) —
/// so the caller can say so instead of silently doing nothing (Driver Delivery
/// Process Flow §8: the Service Offline notice keeps the map button for a retry).
func openAddressInMap(address: String?, completion: ((Bool) -> Void)? = nil){
    guard let address = address, !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        completion?(false)
        return
    }
    
    let geoCoder = CLGeocoder()
    geoCoder.geocodeAddressString(address) { (placemarks, error) in
        guard let placemarks = placemarks?.first,
              let location = placemarks.location?.coordinate else {
            completion?(false)
            return
        }

        let destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)))
        destination.name = address
        
        MKMapItem.openMaps(
            with: [destination]
        )
        completion?(true)
    }
}


extension UIStackView {
    func removeAllArrangedSubviews() {
        let removedSubviews = arrangedSubviews.reduce([]) { (allSubviews, subview) -> [UIView] in
            self.removeArrangedSubview(subview)
            return allSubviews + [subview]
        }
        removedSubviews.forEach { $0.removeFromSuperview() }
    }
}


//MARK: - LOCAL DATABASE MANAGE
extension OrderDetailsViewController{

    //API CALL
    func getUserDataFromLocally() {
        // Always show existing local data immediately
        let localUserData = self.getUsersData()
        if !localUserData.isEmpty {
            self.arrUserList = localUserData
        }
        
        DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 1.0) {
            //CALL API
            self.CallAPIforGetUsers(CatrgoryParameater: CatrgoryParameater())
        }
    }
    
    func getOrderDetailFromLocally() {
        // Always show existing local data immediately
        let localData = self.getOrderDetailData(order_id: self.strOrderUniqueId)
        if localData != nil {
            self.objOrderData = localData
            self.orderCopyAsOf = DispatchOfflineSync.observedAt(.orderDetails, orderUniqueId: self.strOrderUniqueId)
            self.setTheView()
        }
        
        DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 0.1) {
            //CALL API
            self.CallAPIforGetOrderDetails(OrdersDetailsParameater: OrdersDetailsParameater(unique_id: self.strOrderUniqueId))
        }
    }
        
    // MARK: - Get Local Data
    func getUsersData() -> [UserListModel] {
        if let arr = SDKUserDefault.getMappableArray(UserListModel.self, for: kFileStorageName.kOrderDetailUserData.rawValue) {
            return arr
        }
        return []
    }
    
    func getOrderDetailData(order_id: String) -> OrdersListModel? {
        OrderDetailsCache.load(orderUniqueId: order_id)
    }
    
    
    
    // MARK: - ADD / UPDATE NOTE LOCALLY (OFFLINE CASE)
    func updateDataNoInternetCase(note_dic: OrderNoteModel?, for_delete: Bool) {
        guard let dic_note = note_dic else { return }
        
        let storageKey = "\(kFileStorageName.kOrderNoteData.rawValue)"
        var arrNoteData: [OrderNoteModel] = SDKUserDefault.getMappableArray(OrderNoteModel.self, for: storageKey) ?? []
        
        // Check if note already exists
        if let index = arrNoteData.firstIndex(where: { $0.id == dic_note.id }) {
            // Replace existing note (edit case)
            arrNoteData[index] = dic_note
            print("Updated existing note")
        } else {
            // Append new note
            arrNoteData.append(dic_note)
            print("Added new note")
        }
        
        // Save updated array
        SDKUserDefault.saveMappableArray(arrNoteData, for: storageKey)
        
        if for_delete == false {
            self.saveNoteDataInOrderDetails(arr_data: arrNoteData)
        }
    }

    // MARK: - SAVE NOTE DATA INSIDE ORDER DETAILS LOCALLY
    func saveNoteDataInOrderDetails(arr_data: [OrderNoteModel]) {
        guard var localData = self.getOrderDetailData(order_id: self.strOrderUniqueId) else {
            print("No local order data")
            return
        }
        
        var arrNote = localData.arrOrderNote
        
        for note in arr_data {
            if (note.type ?? "") != "delete" && note.mainOrderUniqueID == self.strOrderUniqueId {
                if let index = arrNote.firstIndex(where: { $0.id == note.id }) {
                    // Replace existing note
                    arrNote[index] = note
                    print("Update note")
                } else {
                    // Append new note
                    arrNote.insert(note, at: 0)
                    print("Added new note")
                }
            }
        }
        
        // Save updated note array back to local data
        localData.arrOrderNote = arrNote
        
        // Save updated order object in MMKV
        SDKUserDefault.saveMappableObject(localData, for: "\(kFileStorageName.kOrderDetailData.rawValue)_\(self.strOrderUniqueId)")
        
        self.objOrderData = localData
        self.orderCopyAsOf = DispatchOfflineSync.observedAt(.orderDetails, orderUniqueId: self.strOrderUniqueId)
        self.setTheView()
    }
    
    
    
    // MARK: - DELETE NOTE LOCALLY (OFFLINE CASE)
    func deleteNoteDataNoInternetCase(note_dic: OrderNoteModel?) {
        guard let dic_note = note_dic else { return }
        
        let storageKey = "\(kFileStorageName.kOrderNoteData.rawValue)"
        
        // Fetch existing notes from local MMKV
        var arrNoteData: [OrderNoteModel] = SDKUserDefault.getMappableArray(OrderNoteModel.self, for: storageKey) ?? []
        
        // Remove note from array if it exists
        if let index = arrNoteData.firstIndex(where: { $0.id == dic_note.id }) {
            arrNoteData.remove(at: index)
            
            // Save updated array back
            SDKUserDefault.saveMappableArray(arrNoteData, for: storageKey)
            
        }
        else {
            print("Note not found locally for delete")

            var dic_OrderNote = OrderNoteModel.init(JSON: [:])
            dic_OrderNote?.id = Int(randomNumber(length: 5))
            dic_OrderNote?.status = kOrderStatusType.kPending.rawValue
            dic_OrderNote?.type = kOrderStatusType.kDelete.rawValue
            dic_OrderNote?.unique_id = note_dic?.unique_id ?? ""
            dic_OrderNote?.mainOrderUniqueID = self.strOrderUniqueId
            self.updateDataNoInternetCase(note_dic: dic_OrderNote, for_delete: true)
        }
        
        // Update order details accordingly
        self.deleteNoteFromOrderDetails(note: dic_note)
    }

    
    // MARK: - DELETE NOTE INSIDE ORDER DETAILS LOCALLY
    func deleteNoteFromOrderDetails(note: OrderNoteModel) {
        guard var localData = self.getOrderDetailData(order_id: self.strOrderUniqueId) else {
            print("⚠️ No local order data found for ID \(self.strOrderUniqueId)")
            return
        }
        
        var arrNote = localData.arrOrderNote
        
        // Remove note from order details if exists
        if let index = arrNote.firstIndex(where: { $0.id == note.id }) {
            arrNote.remove(at: index)
            print("🗑️ Removed note from order details with id: \(note.id ?? 0)")
        } else {
            print("⚠️ Note not found in order details with id: \(note.id ?? 0)")
        }
        
        // Save updated data
        localData.arrOrderNote = arrNote
        SDKUserDefault.saveMappableObject(localData, for: "\(kFileStorageName.kOrderDetailData.rawValue)_\(self.strOrderUniqueId)")
        
        self.objOrderData = localData
        self.orderCopyAsOf = DispatchOfflineSync.observedAt(.orderDetails, orderUniqueId: self.strOrderUniqueId)
        self.setTheView()
    }
}


private extension UIView {
    /// The storyboard's tap target inside a labelled tile (button on top of the icon + label).
    var firstButton: UIButton? {
        if let b = self as? UIButton { return b }
        for v in subviews { if let b = v.firstButton { return b } }
        return nil
    }
}
