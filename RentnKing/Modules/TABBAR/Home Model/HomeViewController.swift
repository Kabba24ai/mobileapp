//
//  HomeViewController.swift
//  Kabba Extension
//
//  Created by Jigar Khatri on 07/10/23.
//

import UIKit

class HomeViewController: UIViewController, UIGestureRecognizerDelegate, NavigationDelegate {
    func selectSearch() {
    }
    
    @IBOutlet weak var con_Upload: NSLayoutConstraint!
    @IBOutlet weak var con_viewSize: NSLayoutConstraint!
    @IBOutlet weak var viewEcommerce: UIView!
    @IBOutlet weak var imgEcommerce: UIImageView!
    @IBOutlet weak var lblEcommerce: UILabel!
    
    @IBOutlet weak var viewSchedule: UIView!
    @IBOutlet weak var imgSchedule: UIImageView!
    @IBOutlet weak var lblSchedule: UILabel!
    
    
    @IBOutlet weak var viewCRM: UIView!
    @IBOutlet weak var imgCRM: UIImageView!
    @IBOutlet weak var lblCRM: UILabel!
    
    @IBOutlet weak var viewDispatch: UIView!
    @IBOutlet weak var imgDispatch: UIImageView!
    @IBOutlet weak var lblDispatch: UILabel!

    @IBOutlet weak var viewInStore: UIView!
    @IBOutlet weak var imgInStore: UIImageView!
    @IBOutlet weak var lblInStore: UILabel!

    
    @IBOutlet weak var viewProducts: UIView!
    @IBOutlet weak var imgProducts: UIImageView!
    @IBOutlet weak var lblProducts: UILabel!
    
    @IBOutlet weak var viewChecking: UIView!
    @IBOutlet weak var imgChecking: UIImageView!
    @IBOutlet weak var lblChecking: UILabel!

    @IBOutlet weak var viewInventory: UIView!
    @IBOutlet weak var imgInventory: UIImageView!
    @IBOutlet weak var lblInventory: UILabel!

    @IBOutlet weak var viewNotificationCount: UIView!
    @IBOutlet weak var lblNotificationCount: UILabel!

    //SET NAVIGATION BAR
    @IBOutlet weak var con_NavigationBar : NSLayoutConstraint!
    @IBOutlet private weak var viewNavigation: NavigationBar!{
        didSet{
            viewNavigation.setSearchButton(isHidden: false)
            viewNavigation.delegate = self
        }
    }
    
//    var timer : Timer!

    
    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.accessibilityIdentifier = "home.root"
        self.con_viewSize.constant = manageWidth(size: 150)
        self.installHomeTiles()
        // 1.0.35 (owner's Option C): the logo on a black rounded panel lined up with the tiles. Home only.
        if let grid = homeGridView() { viewNavigation.showBrandPanel(alignedWith: grid, logoHeight: Self.brandLogoHeight) }
        
        NotificationCenter.default.addObserver(self, selector: #selector(self.setcount), name: .notificationCount, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(startUploadData), name: .startUploadData, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stopUploadData), name: .stopUploadData, object: nil)
        
        // Do any additional setup after loading the view.
        
        BackgroundUploader.shared.restoreInFlightTasks { task in
            print("Found task id=\(task), desc=\(task)")
        }

        // Observe progress & results (good for relaunch scenarios)
        NotificationCenter.default.addObserver(self, selector: #selector(onProgress(_:)), name: .bgUploadProgress, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onFinished(_:)), name: .bgUploadFinished, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onFailed(_:)),   name: .bgUploadFailed,   object: nil)
        
        //SET TIMER
//        if timer == nil{
//            timer = Timer.scheduledTimer(timeInterval: 5.0, target: self, selector: #selector(self.getTimeClockSettingAPI), userInfo: nil, repeats: true)
//        }
        
        if UserDefaults.standard.user != nil{
            // Phase 5: the extension reads the shared Keychain item; purge any pre-Phase-5 plaintext copy.
            defaultsToExtension?.removeObject(forKey: "auth_token")
            defaultsToExtension?.synchronize()
        }
    }
    

    
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // A tapped order notification waiting for sign-in (a cold launch, the Login screen) or for
        // the employee to finish other work opens now (mobile issue #9).
        OrderNotificationRouter.shared.resume()
        #if DEBUG
        StagingTestHarness.scheduleOrderNotificationIfRequested(trigger: .home)
        #endif
    }
    
    
   

    @objc private func onProgress(_ n: Notification) {
        let p = (n.userInfo?["progress"] as? Double) ?? 0
        print("Progress: \(Int(p * 100))%")
    }
    @objc private func onFinished(_ n: Notification) {
        let status = (n.userInfo?["status"] as? Int) ?? 0
        print("Finished (notification): status=\(status)")
    }
    @objc private func onFailed(_ n: Notification) {
        let err = (n.userInfo?["error"] as? Error)
        print("Failed (notification): \(String(describing: err))")
    }
    
    
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppUtility.PortraitMode()
        syncOrderNoteWithAPI()
        syncEquipmentWithAPI()
        
        //UPLOAD LOCAL DATA
        self.stopUploadData()
        
        //SET VIEW
        self.view.backgroundColor = .background
        setNeedsStatusBarAppearanceUpdate()
        
        //SET NAVIGAITON AND TABBAR
        self.con_NavigationBar.constant = max(GlobalMainConstants.NavigationHeight, NavigationBar.brandBarHeight(logoHeight: Self.brandLogoHeight))
        self.navigationController?.setNavigationBarHidden(true, animated: animated)
        self.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        self.navigationController?.interactivePopGestureRecognizer?.delegate = self
        self.tabBarController?.tabBar.isHidden = false
        
        //sET THE VIEW
        self.setTheView()
        self.getTimeClockSettingAPI()
        
        
        //GET NOTIFICATION COUNT
        if UserDefaults.standard.user != nil{
            GlobalMainConstants.appDelegate?.getNotificationListApi()
        }
    }
    
    @objc func startUploadData(){
        self.con_Upload.constant = manageFont(font: 0)
    }
    
    @objc func stopUploadData(){
        self.con_Upload.constant = 0
    }
    
    func setTheView(){

        //MATCH OUTLINE (LINE) STYLE — use line-style symbols like the In Store / Dispatch / Schedule icons
        let lineIconConfig = UIImage.SymbolConfiguration(weight: .regular)
        self.imgCRM.image      = UIImage(systemName: "person.2", withConfiguration: lineIconConfig)               // CRM → people
        self.imgEcommerce.image = UIImage(systemName: "cart", withConfiguration: lineIconConfig)                  // Orders → cart
        self.imgProducts.image = UIImage(systemName: "wrench.and.screwdriver", withConfiguration: lineIconConfig) // Equipment → tools
        self.imgInStore.image = UIImage(systemName: "rectangle.stack", withConfiguration: lineIconConfig)        // Queue Line → stacked cards

        //SET IMG
        imgColor(imgColor: self.imgEcommerce, colorHex: .secondary)
        imgColor(imgColor: self.imgSchedule, colorHex: .secondary)
        imgColor(imgColor: self.imgProducts, colorHex: .secondary)
        imgColor(imgColor: self.imgCRM, colorHex: .secondary)
        imgColor(imgColor: self.imgDispatch, colorHex: .secondary)
        imgColor(imgColor: self.imgInStore, colorHex: .secondary)
        imgColor(imgColor: self.imgChecking, colorHex: .secondary)
        imgColor(imgColor: self.imgInventory, colorHex: .secondary)

        //SET FONT
        self.lblEcommerce.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: str.strOrders)
        self.lblSchedule.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: str.strSchedule)
        self.lblProducts.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: str.strEquipment)
        self.lblCRM.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: str.strCRM)
        self.lblDispatch.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: str.strDispatch)
        self.lblInStore.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: str.strInStore)
        self.lblChecking.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: str.strTimeClock)
        self.lblInventory.configureLable(textColor: .secondary, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 16.0, text: str.strInventory)

        //SET VIEW
        self.viewEcommerce.backgroundColor = .clear
        self.viewEcommerce.viewBorderCorneRadius(borderColour: .secondary)
        self.viewEcommerce.viewCorneRadius(radius: 15, isRound: false)
        
        self.viewSchedule.backgroundColor = .clear
        self.viewSchedule.viewBorderCorneRadius(borderColour: .secondary)
        self.viewSchedule.viewCorneRadius(radius: 15, isRound: false)
        
        self.viewProducts.backgroundColor = .clear
        self.viewProducts.viewBorderCorneRadius(borderColour: .secondary)
        self.viewProducts.viewCorneRadius(radius: 15, isRound: false)
        
        self.viewCRM.backgroundColor = .clear
        self.viewCRM.viewBorderCorneRadius(borderColour: .secondary)
        self.viewCRM.viewCorneRadius(radius: 15, isRound: false)
        
        self.viewInStore.backgroundColor = .clear
        self.viewInStore.viewBorderCorneRadius(borderColour: .secondary)
        self.viewInStore.viewCorneRadius(radius: 15, isRound: false)

        self.viewDispatch.backgroundColor = .clear
        self.viewDispatch.viewBorderCorneRadius(borderColour: .secondary)
        self.viewDispatch.viewCorneRadius(radius: 15, isRound: false)

        
        self.viewChecking.backgroundColor = .clear
        self.viewChecking.viewBorderCorneRadius(borderColour: .secondary)
        self.viewChecking.viewCorneRadius(radius: 15, isRound: false)

        self.viewInventory.backgroundColor = .clear
        self.viewInventory.viewBorderCorneRadius(borderColour: .secondary)
        self.viewInventory.viewCorneRadius(radius: 15, isRound: false)

        self.styleEquipmentAuditTile()

        //SET COUNT
        self.setcount()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.fitHomeGridToFourRows()
    }
    
    
    @objc func setcount(){
        //SET SCHEDUKE CIUNT
        self.viewNotificationCount.backgroundColor = .redText
        self.viewNotificationCount.viewCorneRadius(radius: 0.0, isRound: true)
        self.lblNotificationCount.configureLable(textColor: .white, fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, fontSize: 10.0, text: "")
        
        
        self.viewNotificationCount.isHidden = true
        if arrNotifications.count != 0{
            self.viewNotificationCount.isHidden = false
            self.lblNotificationCount.text = "\(arrNotifications.count)"
        }
    }
}




//MARK: - BUTTON ACTION
extension HomeViewController{
    
    @IBAction func btnEcommerceClicked(_ sender: UIButton) {

        //MOVE FORGOT SCREEN
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.ORDER_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "OrderListViewController") as? OrderListViewController{
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
    }
    
    @IBAction func btnScheduleClicked(_ sender: UIButton) {
        if sender.tag == 1{
            //MOVE QUEUE LINE SCREEN (programmatic — not in a storyboard)
            let newViewController = QueueLineViewController()
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
        else{
            //MOVE SCHEDULE SCREEN
            let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.SCHEDULE_MODEL, bundle: nil)
            if let newViewController = storyBoard.instantiateViewController(withIdentifier: "ScheduleListViewController") as? ScheduleListViewController{
                
//                if sender.tag == 1{
//                    newViewController.selectDeliveryType = "Store"
//                    newViewController.inStoreDelviery = true
//                }
                self.navigationController?.pushViewController(newViewController, animated: true)
            }

        }
        
    }
    
    
    @IBAction func btnTimeClockClicked(_ sender: UIButton) {
        
//        if UserDefaults.standard.useMasterCode == UserDefaults.standard.masterCode{
//            let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.TIMECLOCK_MODEL, bundle: nil)
//            if let newViewController = storyBoard.instantiateViewController(withIdentifier: "TimeClockViewController") as? TimeClockViewController{
//                self.navigationController?.pushViewController(newViewController, animated: true)
//            }
//        }
//        else{
//            //MOVE FORGOT SCREEN
//            let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.TIMECLOCK_MODEL, bundle: nil)
//            if let newViewController = storyBoard.instantiateViewController(withIdentifier: "TimeClockLockViewController") as? TimeClockLockViewController{
//                self.navigationController?.pushViewController(newViewController, animated: true)
//            }
//        }

    }
    
    
    @IBAction func btnEquipmentClicked(_ sender: UIButton) {
        
        //MOVE FORGOT SCREEN
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.EQUIPMENT_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "MachineProfileViewController") as? MachineProfileViewController{
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
    }
    
    @IBAction func bCRMClicked(_ sender: UIButton) {
        //MOVE FORGOT SCREEN
        let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.EQUIPMENT_MODEL, bundle: nil)
        if let newViewController = storyBoard.instantiateViewController(withIdentifier: "CRMListViewController") as? CRMListViewController{
            self.navigationController?.pushViewController(newViewController, animated: true)
        }
        
    }
    
    
    @IBAction func btnDispatchClicked(_ sender: UIButton) {
          let storyBoard: UIStoryboard = UIStoryboard(name: GlobalMainConstants.SCHEDULE_MODEL, bundle: nil)
          if let newViewController = storyBoard.instantiateViewController(withIdentifier: "DispatchListViewController") as? DispatchListViewController {
              self.navigationController?.pushViewController(newViewController, animated: true)
          }
      }
}
