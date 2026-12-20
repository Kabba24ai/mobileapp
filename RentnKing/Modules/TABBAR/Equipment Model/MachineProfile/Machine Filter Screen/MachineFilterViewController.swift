//
//  FilterViewController.swift
//  RentnKing
//
//  Created by Jigar Khatri on 11/04/24.
//

import UIKit

protocol MachineFilterProtocol : AnyObject {
    func SelectFilter(categoryID : Int, strStatus : String, strService : String, strStoreID : String, strStoreName : String)
}


class MachineFilterViewController: UIViewController, UIGestureRecognizerDelegate {
    weak var delegate : MachineFilterProtocol? = nil

    //SET VIEW VALUES
    @IBOutlet weak var viewFilter: UIView!
    @IBOutlet weak var conTopView: NSLayoutConstraint!
    @IBOutlet weak var conHeightView: NSLayoutConstraint!
    @IBOutlet weak var conViewHeader: NSLayoutConstraint!
  

    @IBOutlet var tblView: UITableView!
    @IBOutlet weak var btnDone: UIButton!
    @IBOutlet weak var btnCancel: UIButton!
    @IBOutlet weak var lblTitle: UILabel!

    //SET OTHER VALUE   Multiple Pick up and for other stores
    @IBOutlet weak var viewItemMenu: UIView!
    
    @IBOutlet weak var viewStore: UIView!
    @IBOutlet weak var lblStore: UILabel!

    @IBOutlet weak var viewCaregory: UIView!
    @IBOutlet weak var lblCaregory: UILabel!

    @IBOutlet weak var viewStatus: UIView!
    @IBOutlet weak var lblStatus: UILabel!

    @IBOutlet weak var viewService: UIView!
    @IBOutlet weak var lblService: UILabel!

    
    var initialConViewBgTop: CGFloat = 0.0
    var safeAreaTopPadding: CGFloat = 0.0
    var topSpacing: CGFloat = 20.0
    var bgAlpha: CGFloat = 0.5
    var selectFilterIndex : Int = 1
    var screenFromCustomer = false
    var EquipmentType : String = "Checklist"
    
    
    var arrSelectedTag = [String]()
    var selectCategoryID : Int = 0
    var selectStatus :  String = "All"
    var selectService :  String = "All"
    var selectStoreID : String = ""
    var selectStoreName : String = ""
    var isScheduleScreen : Bool = false

    var arrCategorys : [CategoryModel] = []
    var arrStatues : [FilterTypes] = []
    var arrServices : [FilterTypes] = []
    var arrStores : [StoreModel] = []
    var arrCustomerTag : [CustomerTagModel] = []


    override func viewDidLoad() {
        super.viewDidLoad()
        selectFilterIndex = 1
        conViewHeader.constant = 200
        
        
        //ADD PANGESTURE
        let pan = UIPanGestureRecognizer(target: self, action: #selector(self.handlePan(_:)))
        pan.delegate = self
        viewFilter.addGestureRecognizer(pan)
        view.layoutIfNeeded()
        
    }
    
    
    override func viewWillAppear(_ animated: Bool) {
        self.view.backgroundColor = LightTheme.text
        
        //SET TO VIEW CONSTANT
        conTopView.constant = self.view.bounds.size.height;
        
        //SET VIEW RADIUS
        let maskLayer = CAShapeLayer()
        maskLayer.frame = viewFilter.bounds
        maskLayer.path = UIBezierPath(roundedRect: viewFilter.bounds, byRoundingCorners: [.topRight, .topLeft], cornerRadii: CGSize(width: 10, height: 10)).cgPath
        viewFilter.layer.mask = maskLayer
        viewFilter.layer.masksToBounds = true
        
        
        //RELOAD
        self.setView()
        
        self.tblView.reloadData()

    }
    
    override func viewDidAppear(_ animated: Bool) {
        //SET BG COLOR
        UIView.animate(withDuration: 0.5, delay: 0.0, usingSpringWithDamping: 1.0, initialSpringVelocity: 0.2, options: .curveEaseInOut, animations: {
            self.conTopView.constant = self.topSpacing + self.safeAreaTopPadding
            self.view.backgroundColor = UIColor.black.withAlphaComponent(self.bgAlpha)
            self.view.layoutIfNeeded()
        }) { finished in
            
        }
    }
    
    override func viewWillLayoutSubviews() {
        
        
        //VIEW RADIUS
        viewItemMenu.layer.masksToBounds = true
        viewItemMenu.layer.cornerRadius = 20.0
        self.viewItemMenu.backgroundColor = LightTheme.card

        //SET VIEW CONSTANT
        conHeightView.constant = view.bounds.size.height - 50 - (topSpacing + safeAreaTopPadding)
        
    }
    
    func setView(){
        
        //SET FONT
        self.lblTitle.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 20.0, text: "Select Filter")
        self.lblTitle.textAlignment = .center
        
        self.btnCancel.configureLable(bgColour: .clear, textColor: LightTheme.teal, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 18.0, text: "Cancel")
        self.btnDone.configureLable(bgColour: .clear, textColor: LightTheme.teal, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 18.0, text: "Apply")
        
        //SET VIEW
        self.setSelectFilterViews(select: self.selectFilterIndex)
    }
    
    func setSelectFilterViews(select : Int){
        self.viewStore.backgroundColor = .clear
        self.viewCaregory.backgroundColor = .clear
        self.viewStatus.backgroundColor = .clear
        self.viewService.backgroundColor = .clear

        if self.screenFromCustomer {
            self.viewStore.isHidden = true
            self.viewStatus.isHidden = true
            self.viewService.isHidden = true

            self.lblCaregory.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "Tags")
            self.lblCaregory.textAlignment = .center
        }
        else {
            self.viewService.isHidden = true
            self.lblStore.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "Store")
            self.lblStore.textAlignment = .center

            self.lblCaregory.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "Category")
            self.lblCaregory.textAlignment = .center

            self.lblStatus.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "Status")
            self.lblStatus.textAlignment = .center

            self.lblService.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, fontSize: 14.0, text: "Service")
            self.lblService.textAlignment = .center
        }

        if select == 1 {
            self.viewStore.backgroundColor = LightTheme.teal
            self.lblStore.textColor = LightTheme.card
        }
        else if select == 2 {
            self.viewCaregory.backgroundColor = LightTheme.teal
            self.lblCaregory.textColor = LightTheme.card
        }
        else if select == 3 {
            self.viewStatus.backgroundColor = LightTheme.teal
            self.lblStatus.textColor = LightTheme.card
        }
        else if select == 4 {
            self.viewService.backgroundColor = LightTheme.teal
            self.lblService.textColor = LightTheme.card
        }
    }
   
    
    @objc func doneWithNumberPad() {
        //Done with number pad
        self.dismissKeyboard()
    }
    
    @objc func dismissKeyboard()
    {
        view.endEditing(true)
    }
    
    
    //..................... OTHER FUNCTION .................//
    
    @IBAction func btnCancelClicked(_ sender: Any) {
        //DISMISS VIEW
        UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 1.0, initialSpringVelocity: 0.2, options: .curveEaseInOut, animations: {
            self.conTopView.constant = self.conHeightView.constant + (self.topSpacing + self.safeAreaTopPadding)
            self.view.backgroundColor = UIColor.black.withAlphaComponent(0.0)
            self.view.layoutSubviews()
        }) { finished in
            
            self.dismiss(animated: false)
        }
    }
    
    @IBAction func btnDoneClicked(_ sender: Any) {
        //DISMISS VIEW
        UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 1.0, initialSpringVelocity: 0.2, options: .curveEaseInOut, animations: {
            self.conTopView.constant = self.conHeightView.constant + (self.topSpacing + self.safeAreaTopPadding)
            self.view.backgroundColor = UIColor.black.withAlphaComponent(0.0)
            self.view.layoutSubviews()
        }) { finished in
            
            //GET DATA
            if self.screenFromCustomer {
                self.selectStatus = self.arrSelectedTag.joined(separator: ",")
            }
            self.delegate?.SelectFilter(categoryID: self.selectCategoryID, strStatus: self.selectStatus, strService: self.selectService, strStoreID: self.selectStoreID, strStoreName: self.selectStoreName)
            
            DispatchQueue.main.async {
                self.dismiss(animated: false)
            }
        }
    }
    
    @IBAction func btnSelectFilterClicked(_ sender: UIButton) {
        self.selectFilterIndex = sender.tag
        
        //SET VIEW AND REPLAOD
        self.setSelectFilterViews(select: self.selectFilterIndex)
        self.tblView.reloadData()
    }
}

//.............................. UIPanGestureRecognizer .....................//
//MARK: - UIPanGestureRecognizer -

extension MachineFilterViewController {
    @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
        
        if recognizer.state == .began {
            initialConViewBgTop = conTopView.constant
        }
        else if recognizer.state == .ended || recognizer.state == .failed || recognizer.state
                    == .cancelled {
            
            if (conTopView.constant < conHeightView.constant/3.5){
                //SET VIEW ON TOP
                UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 1.0, initialSpringVelocity: 0.2, options: .curveEaseInOut, animations: {
                    self.conTopView.constant = self.topSpacing + self.safeAreaTopPadding
                    self.view.backgroundColor = UIColor.black.withAlphaComponent((self.bgAlpha * self.topSpacing) / self.conTopView.constant)
                    self.view.layoutSubviews()
                }) { finished in
                }
            }
            else{
                //DISMISS VIEW
                UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 1.0, initialSpringVelocity: 0.2, options: .curveEaseInOut, animations: {
                    self.conTopView.constant = self.conHeightView.constant + (self.topSpacing + self.safeAreaTopPadding)
                    self.view.backgroundColor = UIColor.black.withAlphaComponent(0.0)
                    self.view.layoutSubviews()
                }) { finished in
                    
                    self.dismiss(animated: false)
                }
            }
        }
        else{
            
            //SET TOP CONSTANT
            let translatedPoint: CGPoint = recognizer.translation(in: recognizer.view!.superview)
            conTopView.constant = max(initialConViewBgTop + translatedPoint.y, topSpacing)
            
            //SET BG ALPHA
            let alphaComponent: CGFloat = (bgAlpha * topSpacing) / conTopView.constant
            view.backgroundColor = UIColor.black.withAlphaComponent(alphaComponent)
            
        }
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        return true
    }
}




//MARK: -- TABLE CELL --
//class FilterCell : UITableViewCell{
//    @IBOutlet weak var lblName: UILabel!
//    @IBOutlet weak var imgTag: UIImageView!
//}

//MARK: -- UITABEL DELEGATE --
extension MachineFilterViewController : UITableViewDelegate, UITableViewDataSource{
  
        
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if self.selectFilterIndex == 1 {
            return self.arrStores.count
        }
        else if self.selectFilterIndex == 2 {
            return self.screenFromCustomer ? self.arrCustomerTag.count : self.arrCategorys.count
        }
        else if self.selectFilterIndex == 3 {
            return self.arrStatues.count
        }
        else if self.selectFilterIndex == 4 {
            return self.arrServices.count
        }
        return 0
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return UITableView.automaticDimension
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if let cell = tableView.dequeueReusableCell(withIdentifier: "FilterCell") as? FilterCell{
            cell.imgTag.image = UIImage(named: "icon_RadioUnSelect")

            if self.selectFilterIndex == 1 {
                cell.lblName.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: self.arrStores[indexPath.row].name ?? "")
                
                if self.selectStoreID == "" {
                    if "\(self.arrStores[indexPath.row].id ?? 0)" == "0" {
                        cell.imgTag.image = UIImage(named: "icon_RadioSelect")
                    }
                }
                else {
                    if self.selectStoreID == "\(self.arrStores[indexPath.row].id ?? 0)" {
                        cell.imgTag.image = UIImage(named: "icon_RadioSelect")
                    }
                }
            }
            else if self.selectFilterIndex == 2 {
                if self.screenFromCustomer {
                    cell.lblName.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: self.arrCustomerTag[indexPath.row].name?.capitalized ?? "")
                    let strID = "\(self.arrCustomerTag[indexPath.row].id ?? 0)"
                    if self.arrSelectedTag.contains(strID) {
                        cell.imgTag.image = UIImage(named: "icon_Check")
                    } else {
                        cell.imgTag.image = UIImage(named: "icon_unCheck")
                    }
                }
                else {
                    cell.lblName.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: self.arrCategorys[indexPath.row].name?.capitalized ?? "")
                    if self.selectCategoryID == self.arrCategorys[indexPath.row].id ?? 0 {
                        cell.imgTag.image = UIImage(named: "icon_RadioSelect")
                    }
                }
            }
            else if self.selectFilterIndex == 3 {
                cell.lblName.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: self.arrStatues[indexPath.row].text?.capitalized ?? "")
                if self.selectStatus.lowercased() == self.arrStatues[indexPath.row].text?.lowercased() {
                    cell.imgTag.image = UIImage(named: "icon_RadioSelect")
                }
            }
            else if self.selectFilterIndex == 4 {
                cell.lblName.configureLable(textColor: LightTheme.text, fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, fontSize: 16.0, text: self.arrServices[indexPath.row].text?.capitalized ?? "")
                if self.selectService.lowercased() == self.arrServices[indexPath.row].value?.lowercased() {
                    cell.imgTag.image = UIImage(named: "icon_RadioSelect")
                }
            }

            imgColor(imgColor: cell.imgTag, colorHex: LightTheme.teal)
            return cell
        }
        return UITableViewCell()
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if self.selectFilterIndex == 1 {
            let store = self.arrStores[indexPath.row]
            let storeID = store.id ?? 0
            self.selectStoreID = "\(storeID)"// storeID == 0 ? "" : "\(storeID)"
            self.selectStoreName = store.name ?? "" //storeID == 0 ? "" : (store.name ?? "")
        }
        else if self.selectFilterIndex == 2 {
            if self.screenFromCustomer {
                if indexPath.row == 0 {
                    self.arrSelectedTag.removeAll()
                } else {
                    self.arrSelectedTag.removeAll { $0 == "0" }
                }
                let strID = "\(self.arrCustomerTag[indexPath.row].id ?? 0)"
                if self.arrSelectedTag.contains(strID) {
                    self.arrSelectedTag.removeAll { $0 == strID }
                } else {
                    self.arrSelectedTag.append(strID)
                }
            }
            else {
                self.selectCategoryID = self.arrCategorys[indexPath.row].id ?? 0
            }
        }
        else if self.selectFilterIndex == 3 {
            self.selectStatus = self.arrStatues[indexPath.row].text ?? ""
        }
        else if self.selectFilterIndex == 4 {
            self.selectService = self.arrServices[indexPath.row].value?.lowercased() ?? ""
        }
        self.tblView.reloadData()
    }
}
