//
//  MachineDetailsViewController.swift
//  RentnKing
//
//  Created by Jigar Khatri on 19/03/25.
//
//  One machine (light since 2026-12-18). The pill in the header shows it as Rental Ready
//  (the inspection, unchanged) or as Damages (its damage story); switching stays with the
//  same machine. Without Damages there is no pill.
//
//  Also opened from Queue Line (dark) by its Maint. Hold badge: this screen is light there
//  too, and Queue Line is as it was when a person comes back.
//

import UIKit

class MachineDetailsViewController: UIViewController, UIGestureRecognizerDelegate {

    // Set by whoever opens the machine
    var strTitleName: String = ""
    var strID: String = ""
    var arrRentalReady: [RentalReadyModel] = []
    var objRentalReadyData: MachineModel!
    var isQueueLine: Bool = false
    /// The Damages row this was opened from.
    var damageUnit: DamageUnit?
    var mode: EquipmentMode = .rentalReady
    /// Tells the list, so it is in the same mode when a person goes back.
    var onMode: ((EquipmentMode) -> Void)?

    private var pill: EquipmentModePill?
    private var pages: [EquipmentMode: UIViewController] = [:]
    private var shown: UIViewController?
    private let emptyView = LightEmptyView()

    static func make() -> MachineDetailsViewController? {
        UIStoryboard(name: GlobalMainConstants.EQUIPMENT_MODEL, bundle: nil)
            .instantiateViewController(withIdentifier: "MachineDetailsViewController") as? MachineDetailsViewController
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .light
        view.backgroundColor = LightTheme.page
        navigationItem.title = EquipmentMode.rentalReady.title
        navigationItem.hidesBackButton = true
        navigationItem.leftBarButtonItem = LightChrome.barButton(LightRoundButton.back("Back") { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        })
        LightChrome.dress(navigationItem)

        showPill()
        if pill == nil { mode = .rentalReady }
        if isQueueLine {
            // Opened without the Equipment list, which asks whether Damages is on.
            NotificationCenter.default.addObserver(self, selector: #selector(showPill), name: DamageFeature.didChange, object: nil)
            DamageFeature.refresh()
        }

        emptyView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyView)
        NSLayoutConstraint.activate([emptyView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
                                     emptyView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                                     emptyView.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        show(mode)
    }

    @objc private func showPill() {
        guard pill == nil, DamageFeature.current.showsPill else { return }
        let pill = EquipmentModePill(selected: mode, damagesTitle: DamageWords.damagesTab(open: damageUnit?.openFindings ?? objRentalReadyData?.open_damage_findings))
        pill.onSelect = { [weak self] in self?.select($0) }
        navigationItem.titleView = pill
        navigationItem.rightBarButtonItem = LightChrome.spacer()
        self.pill = pill
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppUtility.PortraitMode()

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

    // MARK: - The two modes

    private func select(_ new: EquipmentMode) {
        guard new != mode else { return }
        view.endEditing(true)
        mode = new
        pill?.select(new)
        onMode?(new)
        show(new)
    }

    private func show(_ mode: EquipmentMode) {
        emptyView.show(nil)
        LightSpinner.hide(on: view)
        if let page = pages[mode] { return embed(page) }
        switch mode {
        case .damages:
            let story = DamageStoryViewController(unitId: strID, known: damageUnit, machine: objRentalReadyData.map {
                DamageMachine(uniqueId: strID, code: $0.equipment_id ?? "", name: $0.equipment_name ?? "")
            })
            story.onOpenFindings = { [weak self] in self?.pill?.setTitle(DamageWords.damagesTab(open: $0), for: .damages) }
            pages[mode] = story
            embed(story)
        case .rentalReady:
            if objRentalReadyData == nil, !isQueueLine { return fetchMachine() }
            let page = rentalReadyPage()
            pages[mode] = page
            embed(page)
        }
    }

    private func rentalReadyPage() -> UIViewController {
        if !isQueueLine, pill != nil, let machine = objRentalReadyData, machine.current_status == "Rented" {
            return RentedMachineViewController(machine)
        }
        let page = UIStoryboard(name: GlobalMainConstants.EQUIPMENT_MODEL, bundle: nil).instantiateViewController(withIdentifier: "RantalReadyVC")
        if let vc = page as? RantalReadyVC {
            vc.isQueueLine = self.isQueueLine
            vc.strID = self.strID
            vc.arrRentalReady = self.arrRentalReady
            vc.objRentalReadyData = self.objRentalReadyData
        }
        return page
    }

    private func embed(_ page: UIViewController) {
        if let shown, shown !== page {
            shown.willMove(toParent: nil)
            shown.view.removeFromSuperview()
            shown.removeFromParent()
        }
        guard shown !== page || page.parent == nil else { return }
        shown = page
        addChild(page)
        page.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(page.view)
        NSLayoutConstraint.activate([
            page.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            page.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            page.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            page.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        page.didMove(toParent: self)
    }

    /// Opened from Damages: the inspection comes from the Rental Ready list, as always.
    private func fetchMachine() {
        if let shown {
            shown.willMove(toParent: nil)
            shown.view.removeFromSuperview()
            shown.removeFromParent()
            self.shown = nil
        }
        LightSpinner.show(on: view, "Loading the inspection…")
        let finished: (MachineModel?, String) -> Void = { [weak self] machine, problem in
            DispatchQueue.main.async {
                guard let self, self.mode == .rentalReady, self.pages[.rentalReady] == nil else { return }
                LightSpinner.hide(on: self.view)
                guard let machine else {
                    return self.emptyView.show(problem) { [weak self] in self?.show(.rentalReady) }
                }
                self.objRentalReadyData = machine
                self.arrRentalReady = machine.arrAnswerRentalCheckList ?? []
                self.show(.rentalReady)
            }
        }
        let id = strID
        getFilterEquipmentList(strType: "RentalReady", str_search: damageUnit?.equipmentId ?? "", int_assigned: 0, str_status: "All", failure: {
            finished(nil, "Kabba did not answer. Check the connection.")
        }) { machines in
            finished(machines.first { $0.unique_id == id }, "Rental Ready does not list this machine.")
        }
    }
}

// MARK: - The machine, at the top of every page

/// ID, name, place and status, as the first card of the page.
final class MachineHeaderView: UIView {

    private let stack = UIStackView.light(spacing: 4)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = LightTheme.card
        let line = UIView()
        line.backgroundColor = LightTheme.divider
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        stack.pin(to: self, insets: UIEdgeInsets(top: 15, left: 15, bottom: 12, right: 15))
        NSLayoutConstraint.activate([line.leadingAnchor.constraint(equalTo: leadingAnchor), line.trailingAnchor.constraint(equalTo: trailingAnchor),
                                     line.bottomAnchor.constraint(equalTo: bottomAnchor), line.heightAnchor.constraint(equalToConstant: 1)])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// `placeRow` (1.0.35): the machine's location with what can be done about it, under `place`.
    func show(code: String, name: String, place: String, badges: [UIView], below: UIView? = nil, placeRow: UIView? = nil) {
        stack.removeAllArranged()
        let eyebrow = UILabel.light(code, size: 12, weight: .bold, color: LightTheme.secondaryText)
        eyebrow.accessibilityLabel = "Equipment ID \(code)"
        eyebrow.accessibilityIdentifier = "equipment.machine.code"
        let title = UILabel.light(name, size: 21, weight: .bold)
        title.accessibilityTraits = .header
        stack.addArrangedSubview(eyebrow)
        stack.addArrangedSubview(title)
        if !place.isEmpty { stack.addArrangedSubview(UILabel.light(place, size: 12, color: LightTheme.secondaryText)) }
        if let placeRow {
            stack.setCustomSpacing(8, after: stack.arrangedSubviews.last ?? title)
            stack.addArrangedSubview(placeRow)
        }
        if !badges.isEmpty {
            let flow = LightBadgeFlow(badges)
            stack.setCustomSpacing(8, after: stack.arrangedSubviews.last ?? title)
            stack.addArrangedSubview(flow)
        }
        if let below {
            stack.setCustomSpacing(10, after: stack.arrangedSubviews.last ?? title)
            stack.addArrangedSubview(below)
        }
    }

    func show(_ machine: MachineModel) {
        let status = machine.current_status
        show(code: machine.equipment_id ?? "", name: machine.equipment_name ?? "",
             place: [machine.objProductCategory?.title, machine.equipment_store?.name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
             badges: status.isEmpty ? [] : [LightBadge(status, tone: .status(status))])
    }
}

/// Rental Ready for a machine that is out on rent: its status and the way to its order. No checklist.
final class RentedMachineViewController: UIViewController {

    private let machine: MachineModel

    init(_ machine: MachineModel) {
        self.machine = machine
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = LightTheme.page
        let order = formattedOrderID(machine.current_order_id)
        let header = MachineHeaderView()
        header.show(machine)
        let words = UILabel.light("This machine is out on rent, so it cannot be inspected for Rental Ready now.\n\nIf the rental is over, close it on the order.")
        let card = LightCard(machine.current_order_id > 0 ? "Rented · Order ID: \(order)" : "Rented", [words])
        if !RentedMachine.orderUniqueId(machine).isEmpty {
            card.add(LightButton(str.moveToOrder, style: .primary, identifier: "equipment.moveToOrder") { [weak self] in
                guard let self else { return }
                RentedMachine.openOrder(self.machine, from: self.navigationController)
            })
        }
        card.stack.spacing = 12
        let scroll = UIScrollView()
        scroll.pin(to: view)
        let stack = UIStackView.light([header, UIView.padded(card)], spacing: 0)
        stack.pin(to: scroll)
        stack.widthAnchor.constraint(equalTo: scroll.widthAnchor).isActive = true
    }
}

extension UIView {
    /// A view with the screen's margin around it.
    static func padded(_ view: UIView) -> UIView {
        let box = UIView()
        view.pin(to: box, insets: UIEdgeInsets(top: LightTheme.margin, left: LightTheme.margin, bottom: LightTheme.margin, right: LightTheme.margin))
        return box
    }
}
