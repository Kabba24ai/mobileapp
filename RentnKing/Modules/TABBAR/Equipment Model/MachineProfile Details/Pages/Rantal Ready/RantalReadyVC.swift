//
//  RantalReadyVC.swift
//  RentnKing
//
//  Created by Jigar Khatri on 19/03/25.
//
//  The Rental Ready inspection. Light since 2026-12-18: what is asked, what is sent and
//  which button may be pressed are unchanged.
//

import UIKit

class RantalReadyVC: UIViewController {

    // Screen (built in viewDidLoad)
    private let head = UIStackView.light(spacing: 0)
    private(set) lazy var tblView = LightTable(head: head)
    private let machineHeader = MachineHeaderView()
    private let lblUpdate = UILabel.light(size: 12, color: LightTheme.secondaryText)
    private let emptyView = LightEmptyView()
    private(set) var txtMachineHr: UITextField!
    private(set) var employee: LightSelect!
    private(set) var btnDamaged: UIButton!
    private(set) var btnMainHold: UIButton!
    private(set) var btnRentalReady: UIButton!
    private let bar = UIView()

    //OTHER
    var isLoading : Bool = true

    var strID : String = ""
    var selectTequID : String = ""
    var selectTequserName : String = ""
    
    var objRentalReadyData : MachineModel!
    var arrRentalReady : [RentalReadyModel] = []
    var arrEmployesList : [EmployeesModel] = []
    var strMachineHours : String = ""
    var isQueueLine : Bool = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .light
        view.backgroundColor = LightTheme.page
        buildScreen()

        //GET EMPLOYEE LIST DATA
        getEmployeeList { arr_data in
            self.arrEmployesList = arr_data
        }
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppUtility.PortraitMode()
        syncEquipmentWithAPI()
        
        //SET THE VIEW
        self.setTheView()
    }

    func setTheView(){
        self.isLoading = false
        self.indicatorHide()

        // As before: the inspection shows for a machine that has a checklist.
        let hasChecklist = (self.objRentalReadyData?.arrCheckList.count ?? 0) != 0
        self.emptyView.show(hasChecklist ? nil : str.strNoRentalReadyData)
        self.bar.isHidden = !hasChecklist
        for view in head.arrangedSubviews.dropFirst() where view !== emptyView { view.isHidden = !hasChecklist }

        if let machine = self.objRentalReadyData {
            self.machineHeader.show(machine)
            self.lblUpdate.text = [machine.current_status_updated_by.isEmpty ? nil : "Updated by \(machine.current_status_updated_by)", machine.current_status_changed_at]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            self.lblUpdate.isHidden = (self.lblUpdate.text ?? "").isEmpty
            self.txtMachineHr.text = self.strMachineHours
            self.txtMachineHr.attributedPlaceholder = NSAttributedString(string: machine.equipment_hours != "" ? machine.equipment_hours : "0", attributes: [.foregroundColor: LightTheme.secondaryText])
        }
        self.machineHeader.isHidden = self.objRentalReadyData == nil
        self.employee.set(self.selectTequserName.isEmpty ? str.strSelectTechMgt : self.selectTequserName, placeholder: self.selectTequserName.isEmpty)
        self.setTheButton()
        self.tblView.headChanged()
        self.tblView.reloadData()
    }
    
    func setTheButton(){
        let types = self.checkType()
        // Damage first, then maintenance: the machine is only ready when nothing else was found.
        let allowed = ["Damaged", "Maint. Hold", "Rental Ready"].first { types.contains($0) }
        self.btnDamaged.isEnabled = allowed == "Damaged"
        self.btnMainHold.isEnabled = allowed == "Maint. Hold"
        self.btnRentalReady.isEnabled = allowed == "Rental Ready"
    }
    
   
    func checkType() -> [String]{
        var arrTrpe : [String] = []
        for objDetails in self.arrRentalReady{
            let MenuID = objDetails.arrAnswer?.compactMap { $0.unique_id } ?? []
            if let index = MenuID.firstIndex(of: objDetails.selected_answer ?? ""){
                arrTrpe.append(objDetails.arrAnswer?[index].type ?? "")
            }
        }
        
        return arrTrpe
    }
}



//MARK: -- UITEXTFIELD DELEGATE
extension RantalReadyVC : UITextFieldDelegate{
    func textFieldShouldReturn(_ textField: UITextField) -> Bool{
        return true
    }
    
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        
        if textField.tag == 100 {
            let inverseSet = NSCharacterSet(charactersIn:"0123456789.,").inverted   // "1,234.5" is a normal way to write a reading
            let components = string.components(separatedBy: inverseSet)
            let filtered = components.joined(separator: "")
            
            if filtered == string {
                guard let text = textField.text else { return false }
                let newString = (text as NSString).replacingCharacters(in: range, with: string)
                self.strMachineHours = newString
                
            }
            else{
                return false
            }
            
            
            return true
            
        } else {
            return false
        }
    }
}


//MARK: - BUTTON ACTION
extension RantalReadyVC{
    
    @IBAction func btnSelectEmployeClicked(_ sender: UIButton) {
        self.view.endEditing(true)
        
        if self.arrEmployesList.count == 0{
            return
        }
        
        let names = self.arrEmployesList.compactMap { $0.name }
        LightPicker.present(from: self, title: str.strSelectTechMgt, items: names.map { LightPickerItem(title: $0) }, selected: names.firstIndex(of: self.selectTequserName)) { index in
            self.selectTequID = "\(self.arrEmployesList[index].id ?? 0)"
            self.selectTequserName = self.arrEmployesList[index].name ?? ""
            self.employee.set(self.selectTequserName)
        }
    }
    
    
    @IBAction func btnUpdateDataClicked(_ sender: UIButton) {
        self.view.endEditing(true)

        if self.selectTequID == ""{
            showAlert("Please select tech/mgt.")
            return
        }
        else {
//            let strHours = Int(self.txtMachineHr.text ?? "") ?? 0
//            
//            var dic_Equipment = SubmitEqipmentModel.init(JSON: [:])
//            dic_Equipment?.id = Int(randomNumber(length: 5))
//            dic_Equipment?.status = kOrderStatusType.kPending.rawValue
//            dic_Equipment?.equipment_unique_id = self.strID
//            dic_Equipment?.user_id = self.selectTequID
//            dic_Equipment?.user_name = self.selectTequserName
//            dic_Equipment?.equipment_hours = "\(strHours)"
//            dic_Equipment?.checklist = self.getRentalReadyArray()
//            dic_Equipment?.equipment_status = sender.accessibilityValue ?? ""
//            self.updateDataNoInternetCase(equipmet_dic: dic_Equipment)
//            
//            self.navigationController?.popViewController(animated: true)
//
//            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5){
//                showAlertMessage(strMessage: "Updated successfully.")
//                NotificationCenter.default.post(name: .refreshMachineProfileList, object: nil)
//            }
            
            
            // Machine hours (2026-12-18): the reading the employee typed. This used to send "0" always.
            self.strMachineHours = self.txtMachineHr.text ?? ""
            let hours = MachineHoursEntry.read(self.strMachineHours)
            guard let strHours = hours.requestValue else {
                showAlert(MachineHoursEntry.unreadableMessage)
                return
            }
            if let lowered = hours.lowered(onFile: self.objRentalReadyData?.equipment_hours) {
                self.confirmLowerHours(lowered) { [weak self] in self?.saveRentalReady(strHours: strHours) }
                return
            }
            self.saveRentalReady(strHours: strHours)
        }
    }
    
    /// The same question the web asks before it saves a reading lower than the one on file.
    private func confirmLowerHours(_ lowered: MachineHoursEntry.Lowered, confirmed: @escaping () -> Void) {
        let alert = UIAlertController(title: MachineHoursEntry.Lowered.title, message: lowered.message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: MachineHoursEntry.Lowered.goBack, style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: MachineHoursEntry.Lowered.confirm, style: .default) { _ in confirmed() })
        self.present(alert, animated: true)
    }
    
    private func saveRentalReady(strHours: String) {
        self.updateRentalReady(dicRentalReadyList: self.rentalReadySaveBody(strHours: strHours))
    }
    
    func rentalReadySaveBody(strHours: String) -> [String : Any] {
        return [
            "equipment_unique_id": self.strID,
            "user_id": self.selectTequID,
            "equipment_hours" : strHours,
            "checklist": self.getRentalReadyArray()
        ]
    }
    
    
    // MARK: - ADD / UPDATE LOCALLY (OFFLINE CASE)
    func updateDataNoInternetCase(equipmet_dic: SubmitEqipmentModel?) {
        guard let dic_equipmet = equipmet_dic else { return }
        
        let storageKey = "\(kFileStorageName.kEquipmentSubmit.rawValue)"
        var arrEquipmentData: [SubmitEqipmentModel] = SDKUserDefault.getMappableArray(SubmitEqipmentModel.self, for: storageKey) ?? []
        
        // Check if note already exists
        if let index = arrEquipmentData.firstIndex(where: { $0.equipment_unique_id == dic_equipmet.equipment_unique_id }) {
            // Replace existing note (edit case)
            arrEquipmentData[index] = dic_equipmet
            print("Updated existing note")
        } else {
            // Append new note
            arrEquipmentData.append(dic_equipmet)
            print("Added new")
        }
        
        if !getEquipmentData().isEmpty {
            let arr_data = getEquipmentData()
            var updatedArray = arr_data

            if let index = updatedArray.firstIndex(where: { $0.unique_id == equipmet_dic?.equipment_unique_id }) {
                updatedArray[index].current_status = equipmet_dic?.equipment_status ?? ""
                updatedArray[index].current_status_changed_at = getCurrentDate()
                updatedArray[index].current_status_updated_by = equipmet_dic?.user_name ?? ""
            }

            //SAVE ARRAY
            SDKUserDefault.saveMappableArray(updatedArray, for: kFileStorageName.kEquipmentList.rawValue)
        }
        
        // Save updated array
        SDKUserDefault.saveMappableArray(arrEquipmentData, for: storageKey)
    }
    
    
    func getRentalReadyArray() -> [[String : Any]]{
        var arrRentalReady : [[String : Any]] = []
        for objDetails in self.arrRentalReady {
            let MenuID = objDetails.arrAnswer?.compactMap { $0.unique_id } ?? []
            if let index = MenuID.firstIndex(of: objDetails.selected_answer ?? ""){
                let dicData : [String : Any] = ["question_unique_id" : "\(objDetails.unique_id ?? "")" ,
                                                "answer_unique_id" : "\(objDetails.arrAnswer?[index].unique_id ?? "")",
                                                "note" : ""]
                arrRentalReady.append(dicData)
            }
        }
        return arrRentalReady
    }
}




/// One checklist question: its words, the chosen answer, and what that answer means for the machine.
final class RentalReadyQuestionCell: UITableViewCell {

    static let reuse = "RentalReadyQuestionCell"

    private let question = UILabel.light(size: 15, weight: .bold)
    private let meaning = UILabel.light(size: 12)
    private var select: LightSelect!
    var onSelect: () -> Void = {}

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        select = LightSelect("Select", name: "Answer", identifier: "rentalReady.answer") { [weak self] in self?.onSelect() }
        let card = LightCard(nil, [question, select, meaning])
        card.pin(to: contentView, insets: UIEdgeInsets(top: 0, left: LightTheme.margin, bottom: 8, right: LightTheme.margin))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ model: RentalReadyModel, row: Int) {
        let answer = model.arrAnswer?.first { $0.unique_id == model.selected_answer && $0.unique_id != nil }
        question.text = model.question_name
        select.set(answer?.answer_name ?? "Select", placeholder: answer == nil)
        select.accessibilityLabel = model.question_name
        select.accessibilityIdentifier = "rentalReady.answer.\(row)"
        meaning.text = answer?.type
        meaning.isHidden = (answer?.type ?? "").isEmpty
        meaning.textColor = LightTone.status(answer?.type ?? "").foreground
        meaning.font = LightFont.font(12, .bold)
    }
}

// MARK: - Building the screen

extension RantalReadyVC {

    private func buildScreen() {
        txtMachineHr = LightTextField(keyboard: .numbersAndPunctuation, identifier: "rentalReady.hours")
        txtMachineHr.tag = 100
        txtMachineHr.delegate = self
        employee = LightSelect(str.strSelectTechMgt, name: str.strTechMgt, identifier: "rentalReady.employee") { [weak self] in
            self?.btnSelectEmployeClicked(UIButton())
        }
        let facts = LightCard(nil, [lblUpdate, LightField(str.strMachineHours, txtMachineHr), LightField(str.strTechMgt, employee)])
        facts.stack.spacing = 11
        let title = UILabel.light(str.strChecklistItem, size: 17, weight: .bold)
        title.accessibilityTraits = .header
        let heading = UIView()
        title.pin(to: heading, insets: UIEdgeInsets(top: 0, left: LightTheme.margin, bottom: 10, right: LightTheme.margin))
        [machineHeader, emptyView, UIView.padded(facts), heading].forEach(head.addArrangedSubview)

        tblView.dataSource = self
        tblView.delegate = self
        tblView.estimatedRowHeight = 130
        tblView.keyboardDismissMode = .interactive
        tblView.accessibilityIdentifier = "rentalReady.list"
        tblView.register(RentalReadyQuestionCell.self, forCellReuseIdentifier: RentalReadyQuestionCell.reuse)

        // What the inspection says, always in reach. Only the one that fits the answers can be pressed.
        let damaged = LightButton("Damaged", style: .status(.red), identifier: "rentalReady.save.damaged")
        let hold = LightButton("Maint. Hold", style: .status(.amber), identifier: "rentalReady.save.hold")
        let ready = LightButton("Rental Ready", style: .status(.green), identifier: "rentalReady.save.ready")
        damaged.accessibilityValue = "Damaged"
        hold.accessibilityValue = "Maint. Hold"
        ready.accessibilityValue = "Available"
        for button in [damaged, hold, ready] { button.addTarget(self, action: #selector(btnUpdateDataClicked(_:)), for: .touchUpInside) }
        (btnDamaged, btnMainHold, btnRentalReady) = (damaged, hold, ready)

        bar.backgroundColor = LightTheme.card
        let line = UIView(), buttons = LightButtonRow([damaged, hold, ready], spacing: 8)
        line.backgroundColor = LightTheme.divider
        let column = UIStackView.light([tblView, bar], spacing: 0)
        column.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(column)
        for part in [line, buttons] as [UIView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            bar.addSubview(part)
        }
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: view.topAnchor),
            column.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            column.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            line.topAnchor.constraint(equalTo: bar.topAnchor),
            line.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: 1),
            buttons.topAnchor.constraint(equalTo: bar.topAnchor, constant: 10),
            buttons.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: LightTheme.margin),
            buttons.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -LightTheme.margin),
            buttons.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
        ])
    }

    // The app's shared helpers, light on this screen only. A method of the screen comes
    // before the app-wide function of the same name, so the calls below did not change.

    func showAlertMessage(strMessage: String) { LightAlert.show(on: self, message: strMessage) }

    func indicatorHide() { LightSpinner.hide(on: view) }
}


//MARK: -- UITABEL DELEGATE --

extension RantalReadyVC : UITableViewDelegate, UITableViewDataSource{

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        // As before: no questions without a machine, or without its checklist.
        guard !isLoading, self.objRentalReadyData != nil, !bar.isHidden else { return 0 }
        return self.arrRentalReady.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RentalReadyQuestionCell.reuse, for: indexPath)
        if let cell = cell as? RentalReadyQuestionCell, indexPath.row < arrRentalReady.count {
            cell.show(self.arrRentalReady[indexPath.row], row: indexPath.row)
            cell.onSelect = { [weak self] in self?.chooseAnswer(row: indexPath.row) }
        }
        return cell
    }

    private func chooseAnswer(row: Int) {
        guard self.objRentalReadyData != nil, row < self.arrRentalReady.count else { return }
        self.view.endEditing(true)
        let question = self.arrRentalReady[row], answers = question.arrAnswer ?? []
        LightPicker.present(from: self, title: question.question_name ?? "", items: answers.map { LightPickerItem(title: $0.answer_name ?? "", detail: $0.type) },
                            selected: answers.firstIndex { $0.unique_id == question.selected_answer && $0.unique_id != nil }) { index in
            guard row < self.arrRentalReady.count else { return }
            self.arrRentalReady[row].selected_answer = answers[index].unique_id ?? ""
            self.tblView.reloadData()
            self.setTheButton()
        }
    }
}
