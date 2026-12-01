//
//  AssemblyReviewViewController.swift
//  RentnKing
//
//  Entry point → Assembly Review → the existing Delivery Checklist (2026-09-14).
//
//  EVERY road into the outbound equipment checklist passes here first — the
//  Queue Line card, the Orders list, Order Details and everything that reaches
//  it (ChecklistEntry is the one helper that opens this screen and builds the
//  focused checklist it continues to). A single-line order with no options
//  takes the same road: one predictable workflow.
//
//  ONE Queue Line entity on one screen — the base product and the products
//  that physically depend on it (a Rental Bundle child, a related product),
//  every Product Option frozen on each member (shown by its stored label,
//  never renamed, never filtered by name) — and, per requirement, the
//  technician's affirmative confirmation: a red X and a hollow Available until
//  confirmed, a green check and a filled Available after. The assembly's
//  derived STOP / GO decides whether any member's checklist may open: the
//  Continue button stays hollow and inactive at STOP and fills at GO.
//
//  Nothing here stages, nothing here regroups: the ONLY road to Staged stays
//  the checklist's explicit Save, and grouping is the server's, from persisted
//  dependency edges. Local-first like the board: the cached review + this
//  phone's durable confirmations render immediately; the server read replaces
//  the cache; the engine's queue events re-render. A confirmation (or its
//  reversal) is a durable Sync Engine operation (AssemblySyncHandlers) — never
//  a second offline queue.
//

import UIKit

final class AssemblyReviewViewController: UIViewController, UIGestureRecognizerDelegate {

    // MARK: - Inputs
    var orderUniqueId = ""
    var orderNumber = ""
    /// The member the technician tapped Update on — scrolled into view.
    var focusOrderProductUniqueId: String?
    /// The entity the tapped card represents; when set, only that assembly is
    /// shown (the order's other, independent lines have their own cards).
    var focusAssemblyKey: String?
    /// Where the technician came from (ChecklistEntry) — handed on to the
    /// checklist so its downstream behaviour matches that entry point; Back
    /// from this screen always returns there.
    var origin: ChecklistEntry.Origin = .queueLine

    // MARK: - Seams (hosted tests inject; production reads the engine, the network, the warmed fleet and presents)
    var operationsSnapshot: () -> [SyncOperation] = { KabbaSync.engine?.snapshot() ?? [] }
    var presentNoticeOverride: ((UIAlertController) -> Void)?
    /// The canonical candidates read; nil delivered = the request failed (offline).
    var candidatesRequest: ((AssemblyMember, _ search: String?, _ category: String?, _ deliver: @escaping (CandidatePage?) -> Void) -> Void)?
    /// The warmed reference fleet (DispatchOfflineReferenceWarmup keeps it fresh).
    var warmedEquipment: () -> [MachineModel] = { getEquipmentData() }
    /// The picker: (candidates, preselected unit, onPicked).
    var pickerOverride: (([EquipmentCandidate], String?, @escaping (EquipmentCandidate) -> Void) -> Void)?
    /// A confirmation: (title, message, proceed).
    var confirmOverride: ((String, String, @escaping () -> Void) -> Void)?

    // MARK: - Palette (app dark theme, same values as the board)
    private enum Palette {
        static let page   = UIColor.background
        static let card   = UIColor(hex: 0x141C26)
        static let border = UIColor(hex: 0x2A3542)
        static let ink    = UIColor.primary
        static let subtle = UIColor(hex: 0x9AA4B2)
        static let cyan   = UIColor.secondary
        static let amber  = UIColor.secondaryText
        static let green  = UIColor(hex: 0x1FA155)
        static let red    = UIColor.redText
        static let unconfirmed = UIColor(hex: 0x6B7A8C)
    }

    // MARK: - State
    private(set) var review: AssemblyReview?
    private(set) var employeeUniqueId: String?
    private var queueOverlay = QueueLineLocalOverlay()
    private var assemblyOverlay = AssemblyLocalOverlay()
    /// When Laravel was asked for `review` (the live request, or the cached copy's — nil when
    /// unknown). A completion it acknowledged before then is already in the members' stages.
    var reviewAsOf: Date?
    /// The engine snapshot this render derived from (one read per render).
    private var currentOperations: [SyncOperation] = []
    private var lastRefreshFailed = false
    private var isOpeningChecklist = false
    private var syncObserver: NSObjectProtocol?
    private var didScrollToFocus = false
    /// The same equipment picker / confirmation / reason flow the Delivery Checklist uses.
    lazy var equipmentFlow = EquipmentAssignmentFlow(host: self)
    private var isChangingEquipment = false

    // MARK: - Views
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let headerStack = UIStackView()
    private let freshnessLabel = UILabel()
    private let refreshControl = UIRefreshControl()
    private var memberCards: [String: UIView] = [:]

    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.page
        view.accessibilityIdentifier = "assemblyReview"
        setupScaffold()

        syncObserver = NotificationCenter.default.addObserver(forName: .kabbaSyncQueueChanged, object: nil, queue: .main) { [weak self] _ in
            self?.render()
        }
    }

    deinit {
        if let observer = syncObserver { NotificationCenter.default.removeObserver(observer) }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isOpeningChecklist = false
        AppUtility.PortraitMode()
        navigationController?.setNavigationBarHidden(false, animated: animated)
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        navigationController?.interactivePopGestureRecognizer?.delegate = self
        tabBarController?.tabBar.isHidden = true
        setNavigationBarFor(controller: self, title: "Assembly Review", isTransperent: true,
                            hideShadowImage: true, leftIcon: "icon_back", rightIcon: "", isDetailsScree: false,
                            leftActionHandler: { [weak self] in
                                self?.popToPreviousScreen()
                            })

        // Back from the checklist (or first arrival): cache + local decisions NOW …
        if let cached = KabbaAssemblySync.cached(orderUniqueId: orderUniqueId) {
            reviewAsOf = DispatchOfflineSync.observedAt(.assembly, orderUniqueId: orderUniqueId)
            apply(cached)
        } else {
            render()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // … then the server's answer replaces the cache (checklist status,
        // lifecycle, availability, assignment, options, the gate).
        fetch()
    }

    // MARK: - Data

    /// Applies a decoded envelope (cache or server) and re-renders.
    func apply(_ envelope: AssemblyReviewEnvelope) {
        review = envelope.data
        if let employee = envelope.meta?.employee?.uniqueId, !employee.isEmpty {
            employeeUniqueId = employee
        }
        render()
    }

    private func fetch() {
        let askedAt = Date(), tenant = KabbaTenantScope.currentKey   // Dispatch offline Phase 4: freshness + company
        let webHelper = WebServiceHelper()
        webHelper.strMethodName = "queueLineAssembly"
        webHelper.methodType = "get"
        webHelper.strURL = Url.queueLineAssembly(orderUniqueId).absoluteString ?? ""
        webHelper.dictType = [:]
        webHelper.dictHeader = NSDictionary()
        webHelper.showLogForCallingAPI = true
        webHelper.serviceWithAlert = false
        webHelper.indicatorShowOrHide = false

        webHelper.callAPIwithCompletation { [weak self] data, _, _, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.refreshControl.endRefreshing()
                guard error == nil, let data = data, data.getStringForID(key: "success") == "1",
                      let raw = try? JSONSerialization.data(withJSONObject: data, options: []),
                      let envelope = try? AssemblyReviewEnvelope.decode(raw) else {
                    self.lastRefreshFailed = true
                    self.render()
                    return
                }
                self.lastRefreshFailed = false
                KabbaAssemblySync.saveLive(raw, orderUniqueId: self.orderUniqueId, askedAt: askedAt, tenantKey: tenant)
                self.reviewAsOf = askedAt
                self.apply(envelope)
            }
        }
    }

    @objc private func pullToRefresh() { fetch() }

    // MARK: - Render

    /// The groups this screen shows: the focused entity when the card named
    /// one (and the review still holds it), otherwise every entity of the order.
    func visibleGroups() -> [AssemblyGroup] {
        guard let review = review else { return [] }
        let groups = AssemblyPolicy.groups(review, queue: queueOverlay, overlay: assemblyOverlay)
        if let focus = focusAssemblyKey, let match = groups.first(where: { $0.key == focus }) { return [match] }
        if let focus = focusOrderProductUniqueId, let match = groups.first(where: { $0.members.contains { $0.orderProductUniqueId == focus } }) { return [match] }
        return groups
    }

    private func render() {
        currentOperations = operationsSnapshot()
        queueOverlay = QueueLineLocalOverlay.from(currentOperations)
        assemblyOverlay = AssemblyLocalOverlay.from(currentOperations)
        if let mission = driverMission, origin.missionServerTrip != nil {
            // Driver origin: a local departure the opener's server copy shows recalled is not
            // standing — it neither locks this screen nor hollows out the mission's gate.
            queueOverlay = DriverMissionStage.queueOverlay(driverInputs(mission), operations: currentOperations)
        }
        if let review {
            // A line this phone delivered that the office has since REOPENED is owed again.
            let delivered = Dictionary(review.members.map { ($0.orderProductUniqueId, $0.lifecycleStage == .equipmentDelivered) },
                                       uniquingKeysWith: { $0 || $1 })
            queueOverlay = queueOverlay.owingLinesReopenedOnServer(delivered, asOf: reviewAsOf, operations: currentOperations)
        }
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        memberCards.removeAll()
        renderHeader()

        guard let review = review else {
            contentStack.addArrangedSubview(makeNote(lastRefreshFailed
                ? "Offline · no saved Assembly Review for this order yet. Reconnect and pull to refresh."
                : "Loading the assembly…", color: lastRefreshFailed ? Palette.amber : Palette.subtle))
            return
        }

        let groups = visibleGroups()
        if groups.isEmpty {
            contentStack.addArrangedSubview(makeNote(review.order.financiallyActive
                ? "No Queue Line items on this order."
                : "This order is no longer active on the Queue Line.", color: Palette.subtle))
        }
        for group in groups {
            let gate = AssemblyPolicy.gate(for: group, queue: queueOverlay, overlay: assemblyOverlay)
            contentStack.addArrangedSubview(makeGroupHeader(group, gate: gate))
            for member in group.members {
                let card = makeMemberCard(member, in: group, gate: gate)
                memberCards[member.orderProductUniqueId] = card
                contentStack.addArrangedSubview(card)
            }
        }
        for excluded in review.excluded where groups.count != 1 || groups[0].kind == .dependent {
            let reason = excluded.reason == "removed_forever" ? "removed from the Queue Line" : "removed for today"
            contentStack.addArrangedSubview(makeNote("\(excluded.productName ?? "An item") — \(reason); not part of this assembly.", color: Palette.subtle))
        }

        updateFreshnessLine()
        scrollToFocusOnce()
    }

    /// The header is the order identity, then what the office (or the customer) asked for
    /// on THIS order: its Order / Delivery Instructions, before any equipment check — so a
    /// blocked assembly (wrong location, nothing available) still shows them. How-to text
    /// the technician would learn to ignore is not repeated here.
    private func renderHeader() {
        headerStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let number = UILabel()
        number.attributedText = attr(AssemblyPolicy.orderHeading(review?.order.orderNumber ?? orderNumber), Palette.cyan, rFont(GlobalMainConstants.APP_FONT_Roboto_Bold, 18))
        number.accessibilityIdentifier = "assemblyReview.order"
        headerStack.addArrangedSubview(number)
        headerStack.addArrangedSubview(freshnessLabel)
        if let order = review?.order { headerStack.addArrangedSubview(makeDeliveryInstructions(order)) }
    }

    // MARK: - Order / Delivery Instructions (the order's own notes, from Order Details)

    /// Instructions: a prominent card, every line of every note (never clipped, never
    /// collapsed; the page scrolls). None: one compact line. Not in the saved review: said
    /// so, never shown as "none".
    private func makeDeliveryInstructions(_ order: AssemblyReview.OrderHeader) -> UIView {
        DeliveryInstructionsCard.make(AssemblyPolicy.deliveryInstructions(order), idPrefix: "assemblyReview.instructions")
    }

    /// True while the order's instructions are on screen: they are the first thing to
    /// read, so the open does not scroll past them to the focused card.
    private var isShowingDeliveryInstructions: Bool {
        guard let order = review?.order, case .instructions = AssemblyPolicy.deliveryInstructions(order) else { return false }
        return true
    }

    /// Exceptional conditions only: offline, or confirmations still on their way.
    private func updateFreshnessLine() {
        let pending = assemblyOverlay.pendingCount
        var parts: [String] = []
        if lastRefreshFailed { parts.append("Offline · showing the saved assembly") }
        if pending > 0 { parts.append("\(pending) change\(pending == 1 ? "" : "s") pending sync") }
        freshnessLabel.text = parts.joined(separator: " · ")
        freshnessLabel.textColor = lastRefreshFailed ? Palette.amber : Palette.subtle
        freshnessLabel.accessibilityIdentifier = "assemblyReview.freshness"
        freshnessLabel.isHidden = parts.isEmpty
    }

    private func scrollToFocusOnce() {
        guard !didScrollToFocus, let focus = focusOrderProductUniqueId, let card = memberCards[focus] else { return }
        didScrollToFocus = true
        guard !isShowingDeliveryInstructions else { return }   // the instructions stay on top
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.view.layoutIfNeeded()
            let target = card.convert(card.bounds, to: self.scrollView)
            self.scrollView.scrollRectToVisible(target.insetBy(dx: 0, dy: -12), animated: false)
        }
    }

    // MARK: - Group header (identity + derived STOP / GO)

    private func makeGroupHeader(_ group: AssemblyGroup, gate: AssemblyPolicy.LocalGate) -> UIView {
        let bold = GlobalMainConstants.APP_FONT_Roboto_Bold
        let title = UILabel()
        title.attributedText = attr(group.kind == .dependent ? "Assembly · \(group.memberCount) items" : "Item", Palette.ink, rFont(bold, 15))
        title.accessibilityIdentifier = "assemblyReview.group.\(group.key)"

        let chip = stageChip(group.stage)
        chip.accessibilityIdentifier = "assemblyReview.group.\(group.key).stage"

        let progress = UILabel()
        progress.attributedText = attr(AssemblyPolicy.progressLine(stageCounts: group.stageCounts, memberCount: group.memberCount), Palette.subtle, rFont(GlobalMainConstants.APP_FONT_Roboto_Medium, 12))
        progress.accessibilityIdentifier = "assemblyReview.group.\(group.key).progress"

        let top = UIStackView(arrangedSubviews: [title, UIView(), progress, chip])
        top.axis = .horizontal; top.spacing = 10; top.alignment = .center

        // The one derived readiness signal: icon + word + count, never colour alone.
        let readiness = makeGateBadge(gate)
        readiness.accessibilityIdentifier = "assemblyReview.group.\(group.key).gate"
        readiness.accessibilityLabel = "\(gate.title) · \(gate.detail)"
        let bottom = UIStackView(arrangedSubviews: [readiness, UIView()])
        bottom.axis = .horizontal; bottom.alignment = .center

        let column = UIStackView(arrangedSubviews: [top, bottom])
        column.axis = .vertical; column.spacing = 8
        column.isLayoutMarginsRelativeArrangement = true
        column.layoutMargins = UIEdgeInsets(top: 4, left: 2, bottom: 0, right: 2)
        return column
    }

    private func makeGateBadge(_ gate: AssemblyPolicy.LocalGate) -> UIView {
        let tone = gate.ready ? Palette.green : Palette.red
        let icon = UIImageView(image: UIImage(systemName: gate.ready ? "checkmark.circle.fill" : "hand.raised.fill"))
        icon.tintColor = tone
        icon.contentMode = .scaleAspectFit
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 18).isActive = true

        let word = UILabel()
        word.attributedText = attr(gate.title, tone, .systemFont(ofSize: 14, weight: .heavy))
        let detail = UILabel()
        detail.attributedText = attr(gate.detail, Palette.subtle, .systemFont(ofSize: 12, weight: .medium))

        let row = UIStackView(arrangedSubviews: [icon, word, detail])
        row.axis = .horizontal; row.spacing = 6; row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 12)
        row.layer.cornerRadius = 8
        row.layer.borderWidth = 1
        row.layer.borderColor = tone.withAlphaComponent(0.7).cgColor
        row.backgroundColor = tone.withAlphaComponent(0.12)
        row.isAccessibilityElement = true
        return row
    }

    // MARK: - Member card

    private func makeMemberCard(_ member: AssemblyMember, in group: AssemblyGroup, gate: AssemblyPolicy.LocalGate) -> UIView {
        let bold = GlobalMainConstants.APP_FONT_Roboto_Bold
        let medium = GlobalMainConstants.APP_FONT_Roboto_Medium
        let regular = GlobalMainConstants.APP_FONT_Roboto_Regular
        let product = member.orderProductUniqueId
        let stage = AssemblyPolicy.memberStage(serverStage: member.lifecycleStage, product: product, queue: queueOverlay, assembly: assemblyOverlay)
        // Yard origins: editable until the server (or a local step) says the unit
        // left. Driver origin (spec §6.1): read-only once THIS phone is effectively
        // On My Way / Arrived — before the server knows — or the SERVER's member has
        // left the yard; a tap on a locked row explains why. The driver's own local
        // steps are judged by the mission stage (which knows an observed office
        // recall), never by the yard's local In Transit promotion.
        let mission = driverMission
        let left = mission.map { isDriverReadOnly($0, memberStage: member.lifecycleStage) } ?? stage.hasLeftTheYard
        let lockExplanation: (() -> Void)? = (mission != nil && left) ? { [weak self] in self?.explainDriverLock() } : nil

        let card = UIView()
        card.backgroundColor = Palette.card
        card.layer.cornerRadius = 12
        card.layer.borderWidth = 1
        card.layer.borderColor = (product == focusOrderProductUniqueId ? Palette.cyan.withAlphaComponent(0.7) : Palette.border).cgColor
        card.accessibilityIdentifier = "assembly.\(product)"

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor), stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor), stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        ])

        // 1) Product + lifecycle
        let name = UILabel()
        name.numberOfLines = 0
        name.attributedText = attr(member.product.name ?? "", Palette.ink, rFont(bold, 18))
        name.accessibilityIdentifier = "assembly.\(product).product"
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        var titleViews: [UIView] = [name, UIView()]
        if assemblyOverlay.isPendingSync(product) {
            titleViews.append(makeBadge("Pending Sync", bg: .clear, text: Palette.amber, bordered: true))
        } else if assemblyOverlay.attentionReason(product) != nil {
            titleViews.append(makeBadge("Sync Issue", bg: .clear, text: Palette.red, bordered: true))
        }
        let stageBadge = stageChip(stage)
        stageBadge.accessibilityIdentifier = "assembly.\(product).stage"
        titleViews.append(stageBadge)
        let title = UIStackView(arrangedSubviews: titleViews)
        title.axis = .horizontal; title.spacing = 8; title.alignment = .center
        stack.addArrangedSubview(title)

        // Dependent member: which base product it goes with (identity, not instruction).
        if !member.assembly.dependency.isBase, let base = member.assembly.dependency.dependsOnName, !base.isEmpty {
            let with = UILabel()
            with.numberOfLines = 0
            with.attributedText = attr("Goes with \(base)", Palette.subtle, rFont(medium, 12))
            with.accessibilityIdentifier = "assembly.\(product).dependency"
            stack.addArrangedSubview(with)
        }

        // 2) Exceptional warnings only (the unit itself is the first availability row)
        let chips: [UIView] = member.warnings.filter { $0.code != "needs_equipment" }
            .map { makeBadge($0.label, bg: .clear, text: Palette.red, bordered: true) }
        if !chips.isEmpty { stack.addArrangedSubview(wrapChips(chips)) }

        if let reason = assemblyOverlay.attentionReason(product) ?? queueOverlay.attentionReason(product) {
            stack.addArrangedSubview(makeNote(reason, color: Palette.red))
        }

        // 3) Availability — the machine as the yard names it ("Name · #TAG", tappable to
        //    change the assignment; "Assign" when there is none), then EVERY frozen option
        stack.addArrangedSubview(makeDivider())
        let sectionTitle = UILabel()
        sectionTitle.attributedText = attr("AVAILABILITY", Palette.subtle, rFont(medium, 11))
        stack.addArrangedSubview(sectionTitle)

        let unit = AssemblyPolicy.effectiveEquipment(member: member, queue: queueOverlay)
        let unitState = AssemblyPolicy.unitState(member: member, queue: queueOverlay, overlay: assemblyOverlay)
        if let unit = unit {
            stack.addArrangedSubview(makeAvailabilityRow(
                title: unit.identityLine,
                subtitle: confirmedText(unit: member, effective: unit, overlay: assemblyOverlay),
                state: unitState,
                enabled: !left,
                idPrefix: "assembly.\(product).unit",
                identityAction: left ? nil : { [weak self] in self?.changeEquipment(for: member) },
                lockExplanation: lockExplanation,
                onToggle: { [weak self] in self?.toggleUnit(member, unit: unit, current: unitState) }))
        } else {
            stack.addArrangedSubview(makeAssignRow(idPrefix: "assembly.\(product).unit", enabled: !left,
                                                   onAssign: { [weak self] in self?.changeEquipment(for: member) }))
        }

        let optionsTitle = UILabel()
        optionsTitle.attributedText = attr("Product Options", Palette.ink, rFont(medium, 13))
        stack.addArrangedSubview(optionsTitle)
        if member.productOptions.isEmpty {
            let none = UILabel()
            none.attributedText = attr("No Product Options Selected", Palette.subtle, rFont(regular, 13))
            none.accessibilityIdentifier = "assembly.\(product).options.none"
            stack.addArrangedSubview(none)
        }
        for option in member.productOptions {
            let state = AssemblyPolicy.optionState(member: member, option: option, overlay: assemblyOverlay)
            stack.addArrangedSubview(makeAvailabilityRow(
                title: option.name,                       // the stored order label, verbatim
                subtitle: confirmedText(option: option, member: member, overlay: assemblyOverlay),
                state: state,
                enabled: !left,
                idPrefix: "assembly.\(product).option.\(option.uniqueId)",
                lockExplanation: lockExplanation,
                onToggle: { [weak self] in self?.toggleOption(member, option: option, current: state) }))
        }

        // 4) The forward action.
        if let mission {
            // Driver origin (spec §6.1): the mission is ONE member — only its card carries the
            // action; siblings ride along. First start: "Continue to Driver Checklist", live at
            // GO. Revisit from Screen 2: "Back to Driver Checklist", always. After departure the
            // screen is read-only and the nav's Back is the only way out.
            if mission.product == product, !left {
                stack.addArrangedSubview(makeDivider())
                let enabled = mission.isRevisit || gate.ready
                let cont = makeButton(mission.isRevisit ? "Back to Driver Checklist" : "Continue to Driver Checklist",
                                      fill: enabled ? Palette.cyan : .clear,
                                      ink: enabled ? Palette.page : Palette.unconfirmed, bordered: !enabled)
                cont.accessibilityIdentifier = "assembly.\(product).continue"
                cont.accessibilityValue = enabled ? "enabled" : "blocked"
                cont.isEnabled = enabled
                cont.addAction(UIAction { [weak self] _ in self?.driverForward(mission) }, for: .touchUpInside)
                stack.addArrangedSubview(cont)
            }
        } else if stage != .equipmentDelivered {
            // Yard origins — the checklist action, hollow and inactive at STOP, filled at
            // GO. Still offered once the truck has left (In Transit): the driver completes
            // this same Delivery Checklist at the customer — Order Details → here →
            // checklist → signature. Only delivered equipment has nothing left to continue to.
            stack.addArrangedSubview(makeDivider())
            let cont = makeButton("Continue to Checklist", fill: gate.ready ? Palette.cyan : .clear,
                                  ink: gate.ready ? Palette.page : Palette.unconfirmed, bordered: !gate.ready)
            cont.accessibilityIdentifier = "assembly.\(product).continue"
            cont.accessibilityValue = gate.ready ? "enabled" : "blocked"
            cont.isEnabled = gate.ready
            cont.addAction(UIAction { [weak self] _ in self?.continueToChecklist(member) }, for: .touchUpInside)
            stack.addArrangedSubview(cont)
        }

        return card
    }

    // MARK: - Availability row (X + hollow Available → check + filled Available)

    /// One requirement: title, a state line, and the ONE affirmative control.
    /// Unconfirmed = red X + hollow "Available"; confirmed = green check +
    /// filled "Available"; a Not Available reversal keeps the X. Tapping a
    /// confirmed row asks before reversing it.
    private func makeAvailabilityRow(title: String, subtitle: String?, state: AvailabilityState?, enabled: Bool,
                                     idPrefix: String, identityAction: (() -> Void)? = nil,
                                     lockExplanation: (() -> Void)? = nil, onToggle: @escaping () -> Void) -> UIView {
        let medium = GlobalMainConstants.APP_FONT_Roboto_Medium
        let regular = GlobalMainConstants.APP_FONT_Roboto_Regular

        let name = UILabel()
        name.numberOfLines = 0
        name.attributedText = attr(title, identityAction == nil ? Palette.ink : Palette.cyan, rFont(medium, 14))
        name.accessibilityIdentifier = "\(idPrefix).title"

        let stateLine = UILabel()
        stateLine.numberOfLines = 0
        stateLine.attributedText = attr(subtitle ?? "", Palette.subtle, rFont(regular, 12))
        stateLine.accessibilityIdentifier = "\(idPrefix).state"
        stateLine.isHidden = (subtitle ?? "").isEmpty

        var titleViews: [UIView] = [name]
        if identityAction != nil {
            // Tappable identity: the yard changes the assignment right here (the same
            // canonical flow as the checklist) — a chevron says so without a second button.
            let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
            chevron.tintColor = Palette.cyan
            chevron.contentMode = .scaleAspectFit
            chevron.widthAnchor.constraint(equalToConstant: 10).isActive = true
            chevron.heightAnchor.constraint(equalToConstant: 14).isActive = true
            chevron.setContentHuggingPriority(.required, for: .horizontal)
            titleViews.append(chevron)
            titleViews.append(UIView())
        }
        let titleRow = UIStackView(arrangedSubviews: titleViews)
        titleRow.axis = .horizontal; titleRow.spacing = 4; titleRow.alignment = .center

        let text = UIStackView(arrangedSubviews: [titleRow, stateLine])
        text.axis = .vertical; text.spacing = 2
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if let action = identityAction {
            let tap = UIButton(type: .custom)
            tap.translatesAutoresizingMaskIntoConstraints = false
            tap.accessibilityIdentifier = "\(idPrefix).reassign"
            tap.accessibilityLabel = "Change equipment"
            tap.accessibilityValue = title
            tap.addAction(UIAction { _ in action() }, for: .touchUpInside)
            text.addSubview(tap)
            NSLayoutConstraint.activate([
                tap.topAnchor.constraint(equalTo: text.topAnchor), tap.bottomAnchor.constraint(equalTo: text.bottomAnchor),
                tap.leadingAnchor.constraint(equalTo: text.leadingAnchor), tap.trailingAnchor.constraint(equalTo: text.trailingAnchor),
            ])
        }

        let confirmed = state == .available
        let icon = UIImageView(image: UIImage(systemName: confirmed ? "checkmark.circle.fill" : "xmark.circle.fill"))
        icon.tintColor = confirmed ? Palette.green : Palette.red
        icon.contentMode = .scaleAspectFit
        icon.widthAnchor.constraint(equalToConstant: 22).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 22).isActive = true
        icon.isAccessibilityElement = true
        icon.accessibilityIdentifier = "\(idPrefix).icon"
        icon.accessibilityLabel = confirmed ? "Confirmed" : "Not confirmed"
        icon.alpha = enabled ? 1 : 0.45

        let button = confirmButton(confirmed: confirmed, enabled: enabled)
        button.accessibilityIdentifier = "\(idPrefix).available"
        button.addAction(UIAction { _ in onToggle() }, for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [icon, button])
        controls.axis = .horizontal; controls.spacing = 8; controls.alignment = .center
        controls.setContentHuggingPriority(.required, for: .horizontal)
        controls.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [text, controls])
        row.axis = .horizontal; row.spacing = 10; row.alignment = .center
        row.accessibilityIdentifier = "\(idPrefix).row"

        if let explain = lockExplanation {
            // Read-only driver review: the disabled controls take no touches, so the whole
            // row answers a tap with the reason instead of silence.
            let locked = UIButton(type: .custom)
            locked.translatesAutoresizingMaskIntoConstraints = false
            locked.accessibilityIdentifier = "\(idPrefix).locked"
            locked.accessibilityLabel = "Locked"
            locked.addAction(UIAction { _ in explain() }, for: .touchUpInside)
            row.addSubview(locked)
            NSLayoutConstraint.activate([
                locked.topAnchor.constraint(equalTo: row.topAnchor), locked.bottomAnchor.constraint(equalTo: row.bottomAnchor),
                locked.leadingAnchor.constraint(equalTo: row.leadingAnchor), locked.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            ])
        }
        return row
    }

    /// No machine yet: the requirement is unmet (red X) and the ONE action is to
    /// assign one — through the same canonical flow the checklist uses. No
    /// Available control exists for a machine that does not exist.
    private func makeAssignRow(idPrefix: String, enabled: Bool, onAssign: @escaping () -> Void) -> UIView {
        let medium = GlobalMainConstants.APP_FONT_Roboto_Medium
        let regular = GlobalMainConstants.APP_FONT_Roboto_Regular

        let name = UILabel()
        name.numberOfLines = 0
        name.attributedText = attr("No equipment selected", Palette.ink, rFont(medium, 14))
        name.accessibilityIdentifier = "\(idPrefix).title"
        let stateLine = UILabel()
        stateLine.numberOfLines = 0
        stateLine.attributedText = attr("Assign a machine first", Palette.subtle, rFont(regular, 12))
        stateLine.accessibilityIdentifier = "\(idPrefix).state"
        let text = UIStackView(arrangedSubviews: [name, stateLine])
        text.axis = .vertical; text.spacing = 2
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let icon = UIImageView(image: UIImage(systemName: "xmark.circle.fill"))
        icon.tintColor = Palette.red
        icon.contentMode = .scaleAspectFit
        icon.widthAnchor.constraint(equalToConstant: 22).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 22).isActive = true
        icon.isAccessibilityElement = true
        icon.accessibilityIdentifier = "\(idPrefix).icon"
        icon.accessibilityLabel = "Not confirmed"

        let assign = UIButton(type: .custom)
        assign.setTitle("Assign", for: .normal)
        assign.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        assign.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            assign.widthAnchor.constraint(equalToConstant: Self.confirmButtonSize.width),
            assign.heightAnchor.constraint(equalToConstant: Self.confirmButtonSize.height),
        ])
        assign.layer.cornerRadius = 8
        assign.backgroundColor = Palette.cyan
        assign.setTitleColor(Palette.page, for: .normal)
        assign.setTitleColor(Palette.page.withAlphaComponent(0.7), for: .highlighted)
        assign.isEnabled = enabled
        assign.alpha = enabled ? 1 : 0.45
        assign.accessibilityIdentifier = "\(idPrefix).assign"
        assign.addAction(UIAction { _ in onAssign() }, for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [icon, assign])
        controls.axis = .horizontal; controls.spacing = 8; controls.alignment = .center
        controls.setContentHuggingPriority(.required, for: .horizontal)
        controls.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [text, controls])
        row.axis = .horizontal; row.spacing = 10; row.alignment = .center
        row.accessibilityIdentifier = "\(idPrefix).row"
        return row
    }

    /// Every Available control is exactly this size, whatever the row's text
    /// leaves beside it — the control never grows or shrinks between rows.
    static let confirmButtonSize = CGSize(width: 87, height: 29)

    /// A plain (non-system) button: the look is exactly the fill and border
    /// set here — no system selected/highlight tint on top of it. Fixed size.
    private func confirmButton(confirmed: Bool, enabled: Bool) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle("Available", for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        b.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            b.widthAnchor.constraint(equalToConstant: Self.confirmButtonSize.width),
            b.heightAnchor.constraint(equalToConstant: Self.confirmButtonSize.height),
        ])
        b.layer.cornerRadius = 8
        b.layer.borderWidth = 1.5
        b.layer.borderColor = (confirmed ? Palette.green : Palette.unconfirmed).cgColor
        b.backgroundColor = confirmed ? Palette.green : .clear
        let ink: UIColor = confirmed ? .white : Palette.unconfirmed
        b.setTitleColor(ink, for: .normal)
        b.setTitleColor(ink, for: .selected)
        b.setTitleColor(ink.withAlphaComponent(0.7), for: .highlighted)
        b.setTitleColor(ink, for: .disabled)
        b.isEnabled = enabled
        b.alpha = enabled ? 1 : 0.45
        b.isSelected = confirmed
        b.accessibilityValue = confirmed ? "confirmed" : "not confirmed"
        return b
    }

    private func stageChip(_ stage: AssemblyStage) -> UIView {
        switch stage {
        case .pending: return makeBadge("Pending", bg: .clear, text: Palette.amber, bordered: true)
        case .staged: return makeBadge("Staged", bg: Palette.green, text: .white, bordered: false)
        case .inTransit: return backShortcut(makeBadge("In Transit", bg: Palette.cyan, text: .black, bordered: false))
        case .equipmentDelivered: return backShortcut(makeBadge("Equipment Delivered", bg: Palette.subtle, text: .white, bordered: false))
        }
    }

    /// The screen's one way back — the nav bar's arrow, and (after departure) the
    /// In Transit / Equipment Delivered badges as a field shortcut to it. Navigation
    /// only: nothing about the assembly, the trip or the checklist changes.
    func popToPreviousScreen() {
        navigationController?.popViewController(animated: CustomerSiteNavigation.animated(navigationController))
    }

    /// The badge keeps its look and its text; an invisible control over it (with a little
    /// extra hit room around the edges) performs the same pop as the nav bar's arrow.
    private func backShortcut(_ badge: UIView) -> UIView {
        badge.isUserInteractionEnabled = true
        badge.accessibilityTraits.insert(.button)
        badge.accessibilityHint = "Returns to the previous screen"
        (badge as? AssemblyPaddedLabel)?.hitInsets = Self.badgeHitInsets
        let tap = AssemblyHitPaddedButton(type: .custom)
        tap.hitInsets = Self.badgeHitInsets
        tap.isAccessibilityElement = false   // the badge itself is the element; VoiceOver's tap lands here
        tap.translatesAutoresizingMaskIntoConstraints = false
        tap.addAction(UIAction { [weak self] _ in self?.popToPreviousScreen() }, for: .touchUpInside)
        badge.addSubview(tap)
        NSLayoutConstraint.activate([
            tap.topAnchor.constraint(equalTo: badge.topAnchor), tap.bottomAnchor.constraint(equalTo: badge.bottomAnchor),
            tap.leadingAnchor.constraint(equalTo: badge.leadingAnchor), tap.trailingAnchor.constraint(equalTo: badge.trailingAnchor),
        ])
        return badge
    }

    /// Extra hit room around a navigational badge (the drawn badge stays the same size).
    private static let badgeHitInsets = UIEdgeInsets(top: -10, left: -10, bottom: -10, right: -10)

    /// The unit row's state line — always about the EFFECTIVE unit: a decision this
    /// phone made about it, else the server's acknowledgement for its episode, else
    /// "not yet confirmed" (a machine assigned on this phone starts unconfirmed).
    private func confirmedText(unit member: AssemblyMember, effective: AssemblyPolicy.EffectiveEquipment, overlay: AssemblyLocalOverlay) -> String? {
        if let local = overlay.unitDecision(product: member.orderProductUniqueId, equipmentUniqueId: effective.uniqueId) {
            return local.isPendingSync ? "\(local.state.title) · pending sync" : "\(local.state.title) · confirmed on this phone"
        }
        if effective.fromLocalSwitch {
            // An unconfirmed row needs no helper copy (the red X and Available say it); what
            // stays is the fact only this phone knows — the assignment made here.
            return effective.pendingSync ? "Assigned on this phone · pending sync" : "Assigned on this phone"
        }
        guard member.availability.unit.equipmentUniqueId == nil || member.availability.unit.equipmentUniqueId == effective.uniqueId,
              AssemblyPolicy.serverAcknowledgementIsCurrent(member: member, queue: queueOverlay),   // not one from an episode a local switch ended
              let state = member.availability.unit.state else { return nil }
        let who = member.availability.unit.acknowledgedBy.map { " by \($0)" } ?? ""
        return state.title + who
    }

    private func confirmedText(option: AssemblyProductOption, member: AssemblyMember, overlay: AssemblyLocalOverlay) -> String? {
        if let local = overlay.optionDecision(product: member.orderProductUniqueId, frozenOptionKey: option.uniqueId) {
            return local.isPendingSync ? "\(local.state.title) · pending sync" : "\(local.state.title) · confirmed on this phone"
        }
        guard let state = option.availability.state else { return nil }   // unconfirmed: the red X and Available say it
        let who = option.availability.acknowledgedBy.map { " by \($0)" } ?? ""
        let note = option.availability.note.map { " · \($0)" } ?? ""
        return state.title + who + note
    }

    // MARK: - Actions

    private func performedBy() -> String? {
        if let id = employeeUniqueId, !id.isEmpty { return id }
        showAlertMessage(strMessage: "Your employee record has not loaded yet — pull to refresh, then try again.")
        return nil
    }

    /// Unconfirmed / Not Available → confirm Available. Confirmed → ask, then
    /// reverse to Not Available (the canonical reversal underneath).
    private func toggleUnit(_ member: AssemblyMember, unit: AssemblyPolicy.EffectiveEquipment, current: AvailabilityState?) {
        let label = unit.name ?? "the assigned machine"
        toggle(current: current, label: label) { [weak self] state in
            guard let self = self, let performer = self.performedBy() else { return }
            self.recordAvailability(AvailabilityCapture(orderUniqueId: member.orderUniqueId, orderProductUniqueId: member.orderProductUniqueId,
                                                        equipmentUniqueId: unit.uniqueId, subject: .unit, subjectKey: unit.uniqueId, state: state,
                                                        performedByUniqueId: performer))
        }
    }

    // MARK: - Assign / change the machine (the checklist's own canonical flow)

    /// Assign (no unit) and change (tap on the identity) are ONE capability: the
    /// canonical candidates for this line, the shared picker, the shared confirmation
    /// and reason rules, and the canonical `queue_line.switch_equipment` operation —
    /// Laravel's EquipmentReassignmentService for a first assignment and a
    /// reassignment alike. Assignment is never availability: the new machine starts
    /// unconfirmed and the assembly stays STOP until it is confirmed here.
    private func changeEquipment(for member: AssemblyMember) {
        guard !isChangingEquipment else { return }
        let stage = AssemblyPolicy.memberStage(serverStage: member.lifecycleStage, product: member.orderProductUniqueId,
                                               queue: queueOverlay, assembly: assemblyOverlay)
        if let mission = driverMission {
            // The driver's rule, the same the rows use: the mission stage (which knows an
            // observed recall) plus the SERVER's member stage — never the yard's local promotion.
            if isDriverReadOnly(mission, memberStage: member.lifecycleStage) {
                explainDriverLock()
                return
            }
        } else if stage.hasLeftTheYard {
            showAlertMessage(strMessage: (stage == .equipmentDelivered ? PreparationLifecycle.Block.delivered : PreparationLifecycle.Block.inTransit).message)
            return
        }
        isChangingEquipment = true
        indicatorShow()
        // The picker opens in the canonical Product Category of the current unit (else of the
        // ordered product): Laravel resolves it (`category=default`) and lists that category
        // whole, in operational order. The picker's Category pill and search ask the same
        // endpoint again — Laravel still decides what is eligible and how it is classified.
        requestCandidates(for: member, category: "default") { [weak self] page in
            guard let self = self else { return }
            indicatorHide()
            self.isChangingEquipment = false
            guard let page = page else {
                // Offline (spec §6.3): the warmed reference fleet, scoped to the unit's category.
                self.offerWarmedFleet(for: member, stage: stage)
                return
            }
            // Nothing in the whole fleet → nothing to open. An empty CATEGORY still opens the
            // picker: the employee changes the category or searches from there.
            guard !page.candidates.isEmpty || page.category != nil else {
                showAlertMessage(strMessage: "No equipment is available to assign right now.")
                return
            }
            let current = AssemblyPolicy.effectiveEquipment(member: member, queue: self.queueOverlay)
            self.equipmentFlow.onDismiss = nil
            let source = EquipmentAssignmentFlow.CandidateSource(
                fetch: { [weak self] category, term, deliver in
                    guard let self = self else { deliver(nil); return }
                    self.requestCandidates(for: member, search: term, category: category?.uniqueId ?? "all") { deliver($0?.candidates) }
                },
                categories: { [weak self] deliver in
                    guard let self = self else { deliver(nil); return }
                    self.loadCategories(deliver)
                })
            self.equipmentFlow.pick(from: page.candidates, preselectUniqueId: nil, category: page.category, source: source) { [weak self] candidate in
                self?.applyAssignment(member, replacement: candidate, current: current, stage: stage)
            }
        }
    }

    /// One answer of the candidates read: Laravel's list and the category it is scoped to (nil = the whole fleet).
    struct CandidatePage {
        let candidates: [EquipmentCandidate]
        let category: EquipmentCategoryOption?
    }

    /// GET queue-line/{line}/equipment-candidates[?search=][&category=] — Laravel's list, Laravel's
    /// classification, Laravel's category resolution (`meta.category`).
    private func loadCandidates(for member: AssemblyMember, search: String? = nil, category: String? = nil,
                                completion: @escaping (CandidatePage?) -> Void) {
        let webHelper = WebServiceHelper()
        webHelper.strMethodName = "queueLineEquipmentCandidates"
        webHelper.methodType = "get"
        webHelper.strURL = Url.queueLineEquipmentCandidates(member.orderProductUniqueId, search: search, category: category).absoluteString ?? ""
        webHelper.dictType = [:]
        webHelper.dictHeader = NSDictionary()
        webHelper.showLogForCallingAPI = true
        webHelper.serviceWithAlert = false
        webHelper.indicatorShowOrHide = false
        webHelper.callAPIwithCompletation { data, _, _, error in
            DispatchQueue.main.async {
                guard error == nil, let data = data, data.getStringForID(key: "success") == "1",
                      let payload = data["data"] as? [String: Any],
                      let rows = payload["candidates"] as? [[String: Any]] else {
                    completion(nil)
                    return
                }
                let meta = data["meta"] as? [String: Any]
                completion(CandidatePage(candidates: rows.compactMap { EquipmentCandidate(candidateJSON: $0) },
                                         category: EquipmentCategoryOption(metaJSON: meta?["category"] as? [String: Any])))
            }
        }
    }

    /// The canonical Product Category list for the picker's Category pill — the same cached
    /// `product-categories` read the checklist's "Select Category ID" uses (CategoryListFile),
    /// delivered once; nil when neither the cache nor the network has it.
    private func loadCategories(_ deliver: @escaping ([EquipmentCategoryOption]?) -> Void) {
        var delivered = false
        let finish = { (options: [EquipmentCategoryOption]?) in
            guard !delivered else { return }
            delivered = true
            DispatchQueue.main.async { deliver(options) }
        }
        let cached = Self.categoryOptions(getCatData())
        if !cached.isEmpty { finish(cached) }
        // The refresh answers on success AND on a transport failure (the list loaders no longer
        // hand back [] after serving a cache — Dispatch offline Phase 4), so wait on it directly.
        callAPIforCategoryList(CatrgoryParameater: CatrgoryParameater()) { isSaved in
            let fresh = isSaved ? Self.categoryOptions(getCatData()) : []
            finish(fresh.isEmpty ? nil : fresh)     // nil: the network read failed and there is no cache
        }
    }

    static func categoryOptions(_ list: [CategoryModel]) -> [EquipmentCategoryOption] {
        list.compactMap { category -> EquipmentCategoryOption? in
            guard let uid = category.unique_id, !uid.isEmpty else { return nil }
            // The cached list prefixes child categories with "--" for the checklist's wheel.
            let title = (category.name ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "- ")).trimmingCharacters(in: .whitespaces)
            return title.isEmpty ? nil : EquipmentCategoryOption(uniqueId: uid, title: title)
        }
    }

    private func applyAssignment(_ member: AssemblyMember, replacement: EquipmentCandidate,
                                 current: AssemblyPolicy.EffectiveEquipment?, stage: AssemblyStage) {
        guard let performer = performedBy() else { return }
        // A staged line, or one whose checklist is already prepared, loses that
        // preparation when its machine changes — say so first (the checklist's rule).
        let prepared = stage == .staged || member.checklist.delivery.preparedAt != nil
        let target = EquipmentAssignmentFlow.Target(
            orderUniqueId: member.orderUniqueId,
            orderProductUniqueId: member.orderProductUniqueId,
            supersededExecutionId: member.checklist.delivery.checklistExecutionId ?? member.identity.checklistExecutionId ?? "",
            currentEquipmentUniqueId: current?.uniqueId,
            currentEquipmentCode: current?.displayId,
            block: nil,
            confirmation: prepared ? .discardPrepared : .none,
            performedByUniqueId: performer)
        equipmentFlow.apply(target, replacement: replacement) { [weak self] _, _, operationId in
            guard let self = self else { return }
            // The operation is durable (and the driver's fuel / keys answers for the ended episode
            // already retired by the flow): the replacement shows NOW (overlay), unconfirmed,
            // and the gate recomputes — STOP until the yard confirms the new machine.
            self.render()
            KabbaSync.showStatusToast(for: operationId)
        }
    }

    private func toggleOption(_ member: AssemblyMember, option: AssemblyProductOption, current: AvailabilityState?) {
        toggle(current: current, label: option.name) { [weak self] state in
            guard let self = self, let performer = self.performedBy() else { return }
            self.recordAvailability(AvailabilityCapture(orderUniqueId: member.orderUniqueId, orderProductUniqueId: member.orderProductUniqueId,
                                                        equipmentUniqueId: member.equipment?.uniqueId, subject: .option, subjectKey: option.uniqueId,
                                                        state: state, performedByUniqueId: performer))
        }
    }

    private func toggle(current: AvailabilityState?, label: String, record: @escaping (AvailabilityState) -> Void) {
        guard current == .available else {
            record(.available)
            return
        }
        let alert = UIAlertController(title: "Mark \(label) Not Available?",
                                      message: "It stays part of the order. If this item is Staged it returns to Pending until everything is confirmed again.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Not Available", style: .destructive) { _ in record(.notAvailable) })
        present(alert, animated: true)
    }

    private func recordAvailability(_ capture: AvailabilityCapture) {
        guard let operationId = KabbaAssemblySync.acknowledge(capture) else {
            showAlertMessage(strMessage: "Could not save that on this phone. Please try again.")
            return
        }
        render()                                   // the confirmation shows NOW, from the durable record
        KabbaSync.showStatusToast(for: operationId) // Saved · Pending Sync → Synced / Needs Attention
    }

    /// The SAME Delivery Checklist every entry point opened before Assembly
    /// Review existed, with the same identity payload, entered for ONE member:
    /// only that member may receive staging intent from the Save. Built by the
    /// one canonical helper for every origin. One push at a time.
    private func continueToChecklist(_ member: AssemblyMember) {
        guard !isOpeningChecklist, let nav = navigationController else { return }
        isOpeningChecklist = true
        let unit = AssemblyPolicy.effectiveEquipment(member: member, queue: queueOverlay)?.uniqueId
        guard let vc = ChecklistEntry.makeChecklist(for: member, origin: origin, equipmentUniqueId: unit) else {
            isOpeningChecklist = false
            return
        }
        nav.pushViewController(vc, animated: true)
    }

    // MARK: - Driver origin (Driver Delivery Process Flow 2026-09-27, spec §6)

    private typealias DriverMission = (product: String, enteredFrom: DeliveryWorkflowStage, isRevisit: Bool)

    private var driverMission: DriverMission? {
        if case let .driver(product, enteredFrom, isRevisit) = origin.kind { return (product, enteredFrom, isRevisit) }
        return nil
    }

    /// The mission's stage as this screen knows it — the same builder, with the SAME inputs
    /// the opener had: the Dispatch row's server copy of the trip and when it was asked for
    /// (carried in the origin), the engine and the cached gate. A retained local On My Way
    /// that the server was since observed to have recalled therefore does not lock this
    /// screen. Only an opener that carried no server copy falls back to its stage as a floor.
    private func driverInputs(_ mission: DriverMission) -> DriverMissionStage.Inputs {
        DriverMissionStage.Inputs(orderProductUniqueId: mission.product, isDeliveryLeg: true,
                                  serverTrip: origin.missionServerTrip, serverObservedAt: origin.missionServerObservedAt)
    }

    private func driverStage(_ mission: DriverMission) -> DeliveryWorkflowStage {
        let local = DriverMissionStage.stage(driverInputs(mission), review: review, operations: currentOperations)
        return origin.missionServerTrip == nil ? max(mission.enteredFrom, local) : local
    }

    private func isDriverReadOnly(_ mission: DriverMission, memberStage: AssemblyStage) -> Bool {
        AssemblyPolicy.driverReadOnly(stage: driverStage(mission), memberStage: memberStage)
    }

    private func explainDriverLock() {
        presentNotice(title: "Assignment locked", message: AssemblyPolicy.driverLockedExplanation)
    }

    private func presentNotice(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        if let override = presentNoticeOverride { override(alert) } else { present(alert, animated: true) }
    }

    private func confirm(title: String, message: String, action: String, proceed: @escaping () -> Void) {
        if let override = confirmOverride { override(title, message, proceed); return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: action, style: .default) { _ in proceed() })
        present(alert, animated: true)
    }

    /// First start: Screen 2 for the mission line, through the Dispatch list beneath (by
    /// line id, never by a position a refresh may have moved). Revisit: back to Screen 2.
    private func driverForward(_ mission: DriverMission) {
        guard let nav = navigationController else { return }
        let animated = nav.isViewLoaded && nav.view.window != nil   // an off-screen stack (tests, background) pops at once
        if mission.isRevisit {
            if let screen2 = nav.viewControllers.last(where: { $0 is DriverChecklistViewController }) {
                nav.popToViewController(screen2, animated: animated)
            } else {
                nav.popViewController(animated: animated)
            }
            return
        }
        guard !isOpeningChecklist else { return }
        isOpeningChecklist = true
        if let dispatch = nav.viewControllers.last(where: { $0 is DispatchListViewController }) as? DispatchListViewController,
           dispatch.openDriverChecklist(orderProductUniqueId: mission.product) {
            return
        }
        // The list no longer holds the line (a refresh moved it, or there is no Dispatch
        // beneath): say so (a toast survives the pop; an alert from a leaving screen may not),
        // then back to Dispatch.
        isOpeningChecklist = false
        KabbaSync.showConfirmationToast("This delivery is no longer on your Dispatch list — pull to refresh.", duration: 2.5)
        nav.popViewController(animated: animated)
    }

    /// The canonical candidates read, or the injected one.
    private func requestCandidates(for member: AssemblyMember, search: String? = nil, category: String? = nil,
                                   completion: @escaping (CandidatePage?) -> Void) {
        if let override = candidatesRequest {
            override(member, search, category, completion)
        } else {
            loadCandidates(for: member, search: search, category: category, completion: completion)
        }
    }

    /// Offline substitution (spec §6.3, bounded): the warmed reference fleet scoped to the
    /// current unit's category, through the same picker; EVERY replacement asks for a reason
    /// (the review carries no ordered-product id, and the office-assigned unit may itself be
    /// a substitute — over-asking never parks an operation, a missed reason would); the switch
    /// recorded through the same durable operation; a clear warning first when the
    /// replacement's customer-site checklist is not cached on this phone.
    private func offerWarmedFleet(for member: AssemblyMember, stage: AssemblyStage) {
        let fleet = warmedEquipment()
        guard !fleet.isEmpty else {
            showAlertMessage(strMessage: "Could not load the equipment list. Check the connection and try again.")
            return
        }
        let current = AssemblyPolicy.effectiveEquipment(member: member, queue: queueOverlay)
        let currentMachine = fleet.first { $0.unique_id == current?.uniqueId }
        let scoped = currentMachine?.category_id.map { category in fleet.filter { $0.category_id == category } } ?? fleet
        let candidates = scoped.map { EquipmentCandidate(machine: $0, orderedProductId: nil) }   // nil ordered product → reason required
        guard !candidates.isEmpty else {
            showAlertMessage(strMessage: "No equipment is available to assign right now.")
            return
        }
        let onPicked: (EquipmentCandidate) -> Void = { [weak self] candidate in
            guard let self = self else { return }
            self.warnIfReplacementNeedsService(candidate, for: member) {
                self.applyAssignment(member, replacement: candidate, current: current, stage: stage)
            }
        }
        if let override = pickerOverride {
            override(candidates, current?.uniqueId, onPicked)
        } else {
            equipmentFlow.onDismiss = nil
            equipmentFlow.pick(from: candidates, preselectUniqueId: current?.uniqueId, onPicked: onPicked)
        }
    }

    /// §6.3: the driver may switch, depart and arrive offline, but the replacement's equipment
    /// checklist at the customer needs service unless its context is cached — say so first.
    private func warnIfReplacementNeedsService(_ replacement: EquipmentCandidate, for member: AssemblyMember, proceed: @escaping () -> Void) {
        let cached = KabbaSync.checklistContexts?.cached(orderProductUniqueId: member.orderProductUniqueId, leg: .delivery)
        let servable = cached.map {
            ChecklistContextFallbackPolicy.canServeOffline($0, equipmentHint: replacement.uniqueId, strictUnit: true, operations: currentOperations)
        } ?? false
        guard !servable else { proceed(); return }
        confirm(title: "Switch without service?",
                message: "\(replacement.identityLine) has no saved delivery checklist on this phone. You can switch, depart and arrive; the equipment checklist at the customer will need service. Switch anyway?",
                action: "Switch", proceed: proceed)
    }

    // MARK: - Scaffold + small builders

    private func setupScaffold() {
        headerStack.axis = .vertical
        headerStack.spacing = 6
        headerStack.translatesAutoresizingMaskIntoConstraints = false

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        let outer = UIStackView(arrangedSubviews: [headerStack, contentStack])
        outer.axis = .vertical
        outer.spacing = 14
        outer.translatesAutoresizingMaskIntoConstraints = false

        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.refreshControl = refreshControl
        refreshControl.tintColor = Palette.cyan
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        view.addSubview(scrollView)
        scrollView.addSubview(outer)

        freshnessLabel.font = .systemFont(ofSize: 12, weight: .medium)
        freshnessLabel.textColor = Palette.subtle
        freshnessLabel.numberOfLines = 1
        freshnessLabel.isHidden = true

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            outer.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 14),
            outer.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 14),
            outer.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -14),
            outer.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
        ])
    }

    private func rFont(_ name: String, _ size: Double) -> UIFont { SetTheFont(fontName: name, size: size) }

    private func attr(_ text: String, _ color: UIColor, _ font: UIFont) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.foregroundColor: color, .font: font])
    }

    private func labelValue(_ label: String, _ value: String) -> NSAttributedString {
        let f = rFont(GlobalMainConstants.APP_FONT_Roboto_Medium, 13)
        let s = NSMutableAttributedString(string: label, attributes: [.foregroundColor: Palette.cyan, .font: f])
        s.append(NSAttributedString(string: value, attributes: [.foregroundColor: Palette.ink, .font: f]))
        return s
    }

    private func makeDivider() -> UIView {
        let v = UIView()
        v.backgroundColor = Palette.border
        v.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return v
    }

    private func makeNote(_ text: String, color: UIColor) -> UIView {
        let label = UILabel()
        label.numberOfLines = 0
        label.attributedText = attr(text, color, rFont(GlobalMainConstants.APP_FONT_Roboto_Medium, 13))
        return label
    }

    private func wrapChips(_ chips: [UIView]) -> UIView {
        let row = UIStackView(arrangedSubviews: chips + [UIView()])
        row.axis = .horizontal; row.spacing = 6; row.alignment = .center
        return row
    }

    private func makeBadge(_ text: String, bg: UIColor, text textColor: UIColor, bordered: Bool) -> UIView {
        let label = AssemblyPaddedLabel()
        label.text = text
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = textColor
        label.backgroundColor = bg
        label.insets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        label.layer.cornerRadius = 6
        label.clipsToBounds = true
        label.numberOfLines = 1
        if bordered {
            label.layer.borderWidth = 1
            label.layer.borderColor = textColor.withAlphaComponent(0.6).cgColor
        }
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }

    private func makeButton(_ title: String, fill: UIColor, ink: UIColor, bordered: Bool) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 14, weight: .bold)
        b.setTitleColor(ink, for: .normal)
        b.setTitleColor(ink, for: .disabled)
        b.setTitleColor(ink.withAlphaComponent(0.7), for: .highlighted)
        b.backgroundColor = fill
        b.layer.cornerRadius = 8
        b.layer.borderWidth = bordered ? 1.5 : 0
        b.layer.borderColor = ink.cgColor
        b.heightAnchor.constraint(equalToConstant: 42).isActive = true
        return b
    }
}

/// Label with configurable content insets (chips / badges).
final class AssemblyPaddedLabel: UILabel {
    var insets = UIEdgeInsets.zero
    /// Negative insets widen the touch area beyond the drawn badge (navigational badges).
    var hitInsets = UIEdgeInsets.zero
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.inset(by: hitInsets).contains(point)
    }
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right, height: s.height + insets.top + insets.bottom)
    }
}

/// The invisible control over a navigational badge; accepts touches in the same widened area.
final class AssemblyHitPaddedButton: UIButton {
    var hitInsets = UIEdgeInsets.zero
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.inset(by: hitInsets).contains(point)
    }
}

// MARK: - Order / Delivery Instructions card (shared by both legs)

/// The order's Order / Delivery Instructions as one view: the card at the top of Assembly
/// Review on a delivery and, from 1.0.32, under Load Map & Go on the pickup Driver Checklist.
/// One builder, so both legs show the same notes the same way — a prominent card with every
/// line of every note (never clipped, never collapsed; the page scrolls), one compact line when
/// the order has none, and an honest line when the notes are not on this phone yet.
/// `idPrefix` names the screen ("assemblyReview.instructions", "driverChecklist.instructions").
enum DeliveryInstructionsCard {

    private enum Palette {
        static let card   = UIColor(hex: 0x141C26)
        static let border = UIColor(hex: 0x2A3542)
        static let ink    = UIColor.primary
        static let subtle = UIColor(hex: 0x9AA4B2)
        static let amber  = UIColor.secondaryText
    }

    static func make(_ display: AssemblyPolicy.DeliveryInstructionsDisplay, idPrefix: String,
                     notLoadedText: String = AssemblyPolicy.deliveryInstructionsNotLoaded) -> UIView {
        let medium = GlobalMainConstants.APP_FONT_Roboto_Medium
        switch display {
        case .notLoaded:
            return note(notLoadedText, color: Palette.amber, id: "\(idPrefix).notLoaded")
        case .none:
            return note(AssemblyPolicy.noDeliveryInstructions, color: Palette.subtle, id: "\(idPrefix).none")
        case .instructions(let lines):
            let card = UIView()
            card.backgroundColor = Palette.card
            card.layer.cornerRadius = 12
            card.layer.borderWidth = 1.5
            card.layer.borderColor = Palette.amber.cgColor
            card.accessibilityIdentifier = idPrefix

            let stack = UIStackView()
            stack.axis = .vertical
            stack.spacing = 8
            stack.isLayoutMarginsRelativeArrangement = true
            stack.layoutMargins = UIEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
            stack.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: card.topAnchor), stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
                stack.leadingAnchor.constraint(equalTo: card.leadingAnchor), stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            ])

            let heading = UILabel()
            heading.numberOfLines = 0
            heading.attributedText = attr(AssemblyPolicy.deliveryInstructionsHeading, Palette.amber, font(GlobalMainConstants.APP_FONT_Roboto_Bold, 15))
            heading.accessibilityIdentifier = "\(idPrefix).heading"
            heading.accessibilityTraits = .header
            stack.addArrangedSubview(heading)

            for (index, line) in lines.enumerated() {
                if index > 0 { stack.addArrangedSubview(divider()) }
                let text = UILabel()
                text.numberOfLines = 0
                text.lineBreakMode = .byWordWrapping
                text.attributedText = attr(line.text, Palette.ink, font(medium, 16))
                text.accessibilityIdentifier = "\(idPrefix).\(index).text"
                stack.addArrangedSubview(text)
                if !line.byline.isEmpty {
                    let by = UILabel()
                    by.numberOfLines = 0
                    by.attributedText = attr(line.byline, Palette.subtle, font(medium, 12))
                    by.accessibilityIdentifier = "\(idPrefix).\(index).byline"
                    stack.addArrangedSubview(by)
                    stack.setCustomSpacing(4, after: text)
                }
            }
            return card
        }
    }

    /// A one-line state ("No delivery instructions", loading, not loaded) in the screen's note style.
    static func note(_ text: String, color: UIColor, id: String) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.attributedText = attr(text, color, font(GlobalMainConstants.APP_FONT_Roboto_Medium, 13))
        label.accessibilityIdentifier = id
        return label
    }

    static var subtleColor: UIColor { Palette.subtle }
    static var amberColor: UIColor { Palette.amber }

    private static func font(_ name: String, _ size: Double) -> UIFont { SetTheFont(fontName: name, size: size) }

    private static func attr(_ text: String, _ color: UIColor, _ font: UIFont) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.foregroundColor: color, .font: font])
    }

    private static func divider() -> UIView {
        let v = UIView()
        v.backgroundColor = Palette.border
        v.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return v
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                  green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                  blue: CGFloat(hex & 0xFF) / 255.0,
                  alpha: 1)
    }
}
