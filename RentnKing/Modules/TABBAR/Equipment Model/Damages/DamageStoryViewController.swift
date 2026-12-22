//
//  DamageStoryViewController.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  The damage story of one machine: what is wrong, photos and videos, the plan, parts and
//  history, and what this phone still has to send.
//
//  What a person may do comes from Kabba (`can`, `actions`) and is checked again when it is
//  saved. Without a connection the last story is shown with its time, and damage can still be
//  reported.
//

import SafariServices
import UIKit

final class DamageStoryViewController: UIViewController {

    private let unitId: String
    private let known: DamageUnit?
    private let api: DamageAPI
    /// The machine's name when it was opened from Rental Ready and Kabba does not answer.
    private let fallback: DamageMachine?
    var onOpenFindings: ((Int) -> Void)?

    private var story: DamageStory?
    private var events: [DamageEvent] = []
    private var pages: DamagePagination?
    private var problem: String?
    /// The story on screen is the kept one, not Kabba's answer of now.
    private var isKept = false
    private var isLoading = false
    private var question = 0
    private var items: [DamageSyncItem] = []
    /// What Kabba had already when this page was opened: not shown again.
    private var receivedBefore: Set<String> = []
    /// Analyze Damage (1.0.35): asked, and not answered yet. The rest of the page keeps working.
    private var isAnalyzing = false
    /// 1.0.35: the history shows three events until the person opens the rest.
    private var historyExpanded = false
    /// Words from a page that is closing: shown once this page is on screen again.
    private var waitingWords: String?
    private var analysisProblem: String?
    /// Steps of an AI plan draft a person changed on this phone, by draft id. Never sent by themselves.
    private var editedSteps: [String: [String]] = [:]

    private let scroll = UIScrollView()
    private let stack = UIStackView.light(spacing: 0)
    private let header = MachineHeaderView()
    private let content = UIStackView.light(spacing: 11)

    init(unitId: String, known: DamageUnit?, machine: DamageMachine? = nil, api: DamageAPI = .shared) {
        self.unitId = unitId
        self.known = known
        self.fallback = machine
        self.api = api
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var unit: DamageUnit? { story?.unit ?? known }
    private var machine: DamageMachine { unit.map(DamageMachine.init) ?? fallback ?? DamageMachine(uniqueId: unitId, code: "", name: "") }
    private var options: DamageOptions? { DamageFeature.current.options }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = LightTheme.page
        scroll.accessibilityIdentifier = "damage.story"
        scroll.alwaysBounceVertical = true
        scroll.pin(to: view)
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        let box = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(content)
        let width = content.widthAnchor.constraint(equalTo: box.widthAnchor, constant: -2 * LightTheme.margin)
        width.priority = .init(999)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            content.topAnchor.constraint(equalTo: box.topAnchor, constant: LightTheme.margin), content.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -30),
            content.centerXAnchor.constraint(equalTo: box.centerXAnchor), content.widthAnchor.constraint(lessThanOrEqualToConstant: 700), width,
        ])
        stack.addArrangedSubview(header)
        stack.addArrangedSubview(box)
        let refresh = UIRefreshControl()
        refresh.tintColor = LightTheme.teal
        refresh.addTarget(self, action: #selector(load), for: .valueChanged)
        scroll.refreshControl = refresh

        NotificationCenter.default.addObserver(self, selector: #selector(phoneRecordsChanged(_:)), name: KabbaDamageSync.didChange, object: nil)
        // Dispatch beside Report Damage (1.0.35): only where Kabba has Manual Dispatch on the phone.
        NotificationCenter.default.addObserver(self, selector: #selector(manualDispatchChanged), name: ManualDispatchFeature.didChange, object: nil)
        ManualDispatchFeature.refresh()
        if let kept = api.keptStory(unitId) { take(kept, kept: true) }
        items = KabbaDamageSync.items(forEquipmentUniqueId: unitId)
        receivedBefore = Set(items.filter(\.isReceived).map(\.operationId))
        render()
        load()
    }

    // MARK: - Loading

    @objc func load() {
        question += 1
        let mine = question
        isLoading = true
        if story == nil { render() }
        api.story(unitId) { [weak self] result in
            guard let self, mine == self.question else { return }
            self.isLoading = false
            self.scroll.refreshControl?.endRefreshing()
            switch result {
            case .success(let story):
                self.problem = nil
                self.take(story, kept: false)
            case .failure(let error):
                self.problem = DamageWords.failure(error)
                if error.statusCode == 404 || error.statusCode == 403 {
                    // Switched off, gone, or no access any more: the kept copy is not shown either.
                    self.story = nil
                    self.events = []
                    DamageFeature.refresh()
                }
            }
            self.render()
        }
    }

    private func take(_ story: DamageStory, kept: Bool) {
        self.story = story
        isKept = kept
        events = story.timeline.events
        pages = story.timeline.pagination
        onOpenFindings?(story.unit.openFindings)
    }

    /// After something was decided here.
    private func reload(saying words: String? = nil) {
        load()
        NotificationCenter.default.post(name: .equipmentDamageChanged, object: nil)
        guard let words else { return }
        // The page that sent them is still on top: a message now would keep it from closing.
        if view.window != nil, presentedViewController == nil {
            LightAlert.show(on: self, message: words)
        } else {
            waitingWords = words
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let words = waitingWords {
            waitingWords = nil
            LightAlert.show(on: self, message: words)
        }
    }

    @objc private func phoneRecordsChanged(_ note: Notification) {
        if let unit = note.userInfo?["equipmentUniqueId"] as? String, unit != unitId { return }
        let before = items
        items = KabbaDamageSync.items(forEquipmentUniqueId: unitId)
        guard items != before else { return }
        render()
        // Something arrived: Kabba's story has it now.
        let received = items.filter(\.isReceived).count
        if received > before.filter(\.isReceived).count {
            load()
            NotificationCenter.default.post(name: .equipmentDamageChanged, object: nil)
        }
    }

    private func loadOlder() {
        guard let pages, pages.hasMore else { return }
        api.events(unitId, page: events.count / 50 + 1) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let timeline):
                let have = Set(self.events.map(\.id))
                self.events += timeline.events.filter { !have.contains($0.id) }
                self.pages = timeline.pagination
                self.render()
            case .failure(let error):
                LightAlert.show(on: self, message: DamageWords.failure(error))
            }
        }
    }

    // MARK: - The page

    private func render() {
        showHeader()
        let place = scroll.contentOffset
        content.removeAllArranged()
        if let problem {
            let since = isKept ? DamageDates.moment(story?.asOf).map { "\nShown as of \($0)." } ?? "" : ""
            let note = LightNote(problem + since, tone: .warning)
            note.accessibilityIdentifier = "damage.story.problem"
            content.addArrangedSubview(note)
            if story == nil { content.addArrangedSubview(LightButton("Try again", identifier: "equipment.retry") { [weak self] in self?.load() }) }
        }
        // 1.0.35: one Next Step panel takes the place of the reconcile note. An older Kabba sends
        // no next step, and its page stays as it was.
        let panel = story.flatMap { DamageNextStepPanel($0.details.nextStep, analysis: $0.details.analysis?.latest) }
        if panel == nil, let unit, let reason = unit.reconcileReason, !reason.isEmpty { content.addArrangedSubview(LightNote(reason, tone: .warning, title: unit.bucket?.label)) }
        for attention in unit?.attention ?? [] where story != nil && attention.code != "evidence" && attention.code != "overdue" {
            // The panel says it already: the same sentence is not shown twice.
            if panel != nil, attention.code == "reconcile" || attention.label == unit?.reconcileReason { continue }
            content.addArrangedSubview(LightNote(attention.label, tone: .warning))
        }
        if let panel, let story {
            content.addArrangedSubview(DamageNextStepCard(panel, canEdit: canEditNextStep(story)) { [weak self] in self?.editNextStep(panel) })
        }
        if let row = actionRow() { content.addArrangedSubview(row) }
        if let story {
            content.addArrangedSubview(mediaCard(story))
        } else if isLoading {
            let wheel = UIActivityIndicatorView(style: .medium)
            wheel.color = LightTheme.teal
            wheel.startAnimating()
            wheel.accessibilityLabel = "Loading"
            content.addArrangedSubview(wheel)
        }
        if unit?.isWithCustomer ?? false {
            content.addArrangedSubview(LightNote("With customer: flag for attention on return. Urgent safety issues require immediate escalation.", tone: .warning))
        }
        let records = DamagePhoneRecords(items, receivedBefore: receivedBefore)
        if !records.groups.isEmpty {
            content.addArrangedSubview(DamagePhoneCard(records, actions: .init(decide: { [weak self] in self?.decide($0) }, addMedia: { [weak self] in self?.addMedia(to: $0) }, viewMedia: { [weak self] in
                self?.open($0.map { .phone($0, context: "From this phone") }, "From this phone", add: nil)
            })))
        }
        if let received = records.receivedLine {
            let line = UILabel.light(received, size: 13, weight: .medium, color: LightTone.green.foreground)
            line.accessibilityIdentifier = "damage.phone.received"
            content.addArrangedSubview(line)
        }
        if let story {
            story.details.findings.forEach { content.addArrangedSubview(findingCard($0, story)) }
            content.addArrangedSubview(planCard(story))
            content.addArrangedSubview(partsCard(story))
            content.addArrangedSubview(historyCard())        // 1.0.35: history last, after every section that acts
        }
        // Redrawn after an answer or an upload: the person stays where they were reading.
        view.layoutIfNeeded()
        let deepest = max(0, scroll.contentSize.height - scroll.bounds.height)
        scroll.contentOffset = CGPoint(x: 0, y: place.y < 0 ? place.y : min(place.y, deepest))
    }

    private func showHeader() {
        guard let unit else { return header.show(code: machine.code, name: machine.name, place: "", badges: []) }
        var badges: [UIView] = []
        if let bucket = unit.bucket { badges.append(LightBadge(bucket.label, tone: .bucket(bucket.value))) }
        if let status = unit.status { badges.append(LightBadge(status.label, tone: .status(status.label))) }
        // 1.0.35: Manage Location beside where the unit is, for whoever Kabba lets record it.
        let manages = story?.may(.manageLocation) ?? false
        var placeRow: UIView?
        if manages {
            let place = UILabel.light(unit.location.label, size: 14, weight: .bold)
            place.accessibilityIdentifier = "damage.location.label"
            let button = LightButton("✎ Manage Location", style: .tinted, size: 13, identifier: "damage.location") { [weak self] in self?.manageLocation() }
            button.accessibilityHint = "Records where the machine already is. It does not schedule a move."
            placeRow = LightSplitLine(place, button, sideBySide: .center)
        }
        header.show(code: unit.equipmentId, name: unit.name,
                    place: [unit.category?.name, manages ? nil : unit.location.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                    badges: badges, below: billingBox(unit), placeRow: placeRow)
    }

    /// Who has not been billed or has not paid. Customer and amount only when Kabba sent them.
    private func billingBox(_ unit: DamageUnit) -> UIView? {
        guard let billing = unit.billing, billing.needed || billing.paymentOutstanding, options?.can.billing ?? false else { return nil }
        let box = UIView(), edge = UIView()
        box.backgroundColor = LightTheme.billing
        box.layer.cornerRadius = 4
        box.clipsToBounds = true
        edge.backgroundColor = LightTheme.color(0xB76B0E)
        edge.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(edge)
        NSLayoutConstraint.activate([edge.leadingAnchor.constraint(equalTo: box.leadingAnchor), edge.topAnchor.constraint(equalTo: box.topAnchor),
                                     edge.bottomAnchor.constraint(equalTo: box.bottomAnchor), edge.widthAnchor.constraint(equalToConstant: 4)])
        let words = UIStackView.light([UILabel.light(billing.needed ? "Customer Billing Needed" : "Payment outstanding", size: 14, weight: .bold, color: LightTheme.billingText)], spacing: 3)
        for item in billing.items ?? [] {
            let facts = [item.label, item.customerName, item.amount.map { "$\($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            words.addArrangedSubview(UILabel.light(facts, size: 12, color: LightTheme.billingText))
            let who = [item.ownerName, DamageDates.day(item.dueOn).map { "due \($0)" }].compactMap { $0 }.joined(separator: " · ")
            if !who.isEmpty { words.addArrangedSubview(UILabel.light(who, size: 12, color: LightTheme.billingText)) }
        }
        if let url = billing.webUrl.flatMap(URL.init(string:)), ["http", "https"].contains(url.scheme ?? "") {
            words.setCustomSpacing(8, after: words.arrangedSubviews.last!)
            words.addArrangedSubview(LightButton("Open billing on the web", style: .billing, size: 13, identifier: "damage.billing.web") { [weak self] in
                let page = SFSafariViewController(url: url)
                page.preferredControlTintColor = LightTheme.teal
                page.overrideUserInterfaceStyle = .light
                self?.present(page, animated: true)
            })
        } else {
            words.addArrangedSubview(UILabel.light("Billing is done in Kabba on the web.", size: 12, color: LightTheme.billingText))
        }
        words.pin(to: box, insets: UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 10))
        return box
    }

    private func mediaCard(_ story: DamageStory) -> UIView {
        let all = story.allMedia, card = LightCard("Media & evidence")
        card.add(UILabel.light(DamageWords.mediaSummary(photos: all.filter { !$0.media.isVideo }.count, videos: all.filter(\.media.isVideo).count), size: 14, weight: .medium),
                 UILabel.light("Damage, repair and part photos and videos of this machine.", size: 12, color: LightTheme.secondaryText))
        var buttons = [LightButton("View media", size: 13, identifier: "damage.media.view") { [weak self] in
            self?.open(all.map { .kabba($0.media, context: $0.context) }, story.unit.name, add: story.may(.addMedia) ? { self?.addMedia(finding: nil) } : nil)
        }]
        if story.may(.addMedia) { buttons.insert(LightButton("Add media", style: .primary, size: 13, identifier: "damage.media.add") { [weak self] in self?.addMedia(finding: nil) }, at: 0) }
        card.add(LightButtonRow(buttons))
        if let analysis = story.details.analysis, analysis.available, story.may(.analyze) {
            addAnalysis(analysis, story, noMedia: all.isEmpty, to: card)
        }
        return card
    }

    // MARK: - Analyze Damage (1.0.35)

    /// The button after the media buttons, and what the last draft was based on.
    private func addAnalysis(_ analysis: DamageAnalysisBlock, _ story: DamageStory, noMedia: Bool, to card: LightCard) {
        let latest = analysis.latest
        let nothing = noMedia && story.openFindings.isEmpty
        let title = isAnalyzing ? "Analyzing…" : (latest == nil ? "✦ Analyze Damage" : "✦ Analyze Again")
        let button = LightButton(title, style: .tinted, identifier: "damage.analyze") { [weak self] in self?.askToAnalyze(analysis) }
        button.isEnabled = !isAnalyzing && !nothing && !isKept
        card.add(button)
        if isAnalyzing {
            card.add(small("Analyzing the stored photos and the record. This can take a minute; you can keep working.", identifier: "damage.analysis.progress"))
        } else if nothing {
            card.add(small("Describe the damage or add photos first.", identifier: "damage.analysis.nothing"))
        } else if isKept {
            card.add(small(DamageWords.needsConnection, identifier: "damage.analysis.offline"))
        }
        if let analysisProblem {
            let note = LightNote(analysisProblem, tone: .warning, title: "No draft")
            note.accessibilityIdentifier = "damage.analysis.problem"
            card.add(note, LightButton("Try again", size: 13, identifier: "damage.analysis.retry") { [weak self] in self?.analyze() })
        }
        guard let latest else { return }
        if latest.isStale {
            let note = LightNote("This AI draft is out of date: the record changed after it was made. Analyze again for a new draft.", tone: .warning)
            note.accessibilityIdentifier = "damage.analysis.stale"
            card.add(note)
        }
        card.add(small(DamageWords.coverage(latest.coverage), identifier: "damage.analysis.coverage"))
        // Observed, then the hypotheses, then what is missing: each item on its own line, never cut short.
        let summary = UIStackView.light(spacing: 6)
        for (title, items) in [("Observed", latest.draft.observed), ("Possible causes (not confirmed)", latest.draft.possibleCauses),
                               ("Missing information", latest.draft.missingInformation)] where !items.isEmpty {
            summary.addArrangedSubview(UILabel.light(title, size: 13, weight: .bold))
            items.forEach { summary.addArrangedSubview(UILabel.light("• " + $0, size: 13)) }
        }
        if latest.draft.insufficientEvidence { summary.addArrangedSubview(UILabel.light("The photos and the record are not enough to judge this damage.", size: 13)) }
        if let first = summary.arrangedSubviews.first {
            first.accessibilityIdentifier = "damage.analysis.summary"
            card.add(summary)
        }
        DamageWords.coverageDetails(latest.coverage).forEach { card.add(small($0, identifier: nil)) }
        let who = ["AI draft", latest.requestedByName, DamageDates.moment(latest.requestedAt), (latest.simulated ?? false) ? "simulated" : nil]
            .compactMap { $0 }.joined(separator: " · ")
        card.add(small(who + "\n" + latest.disclaimer, identifier: "damage.analysis.disclaimer"))
    }

    private func small(_ text: String, identifier: String?) -> UILabel {
        let label = UILabel.light(text, size: 12, color: LightTheme.secondaryText)
        label.accessibilityIdentifier = identifier
        return label
    }

    /// Before anything is sent: what is sent, and to whom.
    private func askToAnalyze(_ analysis: DamageAnalysisBlock) {
        guard !isAnalyzing else { return }
        guard !isKept else { return LightAlert.show(on: self, message: DamageWords.needsConnection) }
        let notice = analysis.notice ?? "Analyze Damage sends this machine’s stored damage photos and record to Kabba’s AI provider to draft suggestions. The draft changes nothing until you save it."
        LightAlert.show(on: self, title: "Analyze Damage?", message: notice, actions: [
            .init(title: "Cancel", style: .cancel), .init(title: "Analyze") { [weak self] in self?.analyze() },
        ])
    }

    private func analyze() {
        guard !isAnalyzing else { return }
        isAnalyzing = true
        analysisProblem = nil
        render()
        api.analyze(unitId, operationId: UUID().uuidString.lowercased()) { [weak self] result in
            guard let self else { return }
            self.isAnalyzing = false
            switch result {
            case .success:
                UIAccessibility.post(notification: .announcement, argument: "The AI draft is ready. Review it before saving any of it.")
                self.load()      // the page shows the draft from Kabba's story
            case .failure(let error) where error.transport == .timeout:
                self.analysisProblem = "Kabba took too long to answer. Try again: a draft that was finished meanwhile opens at once."
            case .failure(let error):
                self.analysisProblem = DamageWords.failure(error)
            }
            self.render()
        }
    }

    /// The steps of the current AI plan draft, as this phone shows them.
    private func draftSteps(_ story: DamageStory) -> (analysis: DamageAnalysis, steps: [String])? {
        guard let latest = story.details.analysis?.latest else { return nil }
        let steps = editedSteps[latest.id] ?? latest.draft.actionPlan
        return steps.isEmpty ? nil : (latest, steps)
    }

    private func draftBox(_ story: DamageStory) -> UIView? {
        guard let found = draftSteps(story) else { return nil }
        let latest = found.analysis, steps = found.steps
        let box = UIStackView.light(spacing: 6)
        box.accessibilityIdentifier = "damage.analysis.plan"
        let badge = latest.isStale ? "AI draft · out of date" : (editedSteps[latest.id] != nil ? "AI draft · edited" : "AI draft")
        let title = UILabel.light("Suggested plan", size: 14, weight: .bold)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        box.addArrangedSubview(LightSplitLine(title, LightBadge(badge, tone: .amber), sideBySide: .center))
        for (index, step) in steps.enumerated() { box.addArrangedSubview(UILabel.light("\(index + 1). \(step)", size: 14)) }
        if !latest.draft.partsToInvestigate.isEmpty {
            box.addArrangedSubview(small("Parts to investigate: " + latest.draft.partsToInvestigate.joined(separator: ", "), identifier: nil))
        }
        var buttons = [LightButton("Edit Plan", size: 13, identifier: "damage.analysis.plan.edit") { [weak self] in
            self?.push(DamageDraftPlanEditorViewController(steps: steps) { [weak self] edited in
                self?.editedSteps[latest.id] = edited
                self?.render()
            })
        }]
        if story.may(.plan), !isKept, !latest.isStale {
            buttons.append(LightButton("Accept Plan", style: .primary, size: 13, identifier: "damage.analysis.plan.accept") { [weak self] in
                self?.accept(latest, steps: steps, story)
            })
        }
        box.addArrangedSubview(LightButtonRow(buttons, spacing: 8))
        return box
    }

    /// Opens the action plan form with the draft's words. The person chooses who, when and the
    /// route, and saves it; until then nothing is planned.
    private func accept(_ latest: DamageAnalysis, steps: [String], _ story: DamageStory) {
        var note = "From the AI draft:\n" + steps.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        if !latest.draft.partsToInvestigate.isEmpty { note += "\nParts to investigate: " + latest.draft.partsToInvestigate.joined(separator: ", ") }
        // 1.0.35: each step is an "Other" action, after what is planned already. Nothing is
        // replaced and nothing is saved until the person saves the plan.
        if options?.supports("ordered_actions") ?? false, let catalog = options?.planActions {
            var list = DamagePlanActionList(plan: story.unitPlan, max: catalog.max)
            list.append(DamagePlanActionList.fromDraft(steps, max: list.max).rows)
            return decide(.plan(story.unitPlan, findingId: nil), prefill: ["note": String(note.prefix(1000))], actions: list)
        }
        decide(.plan(story.unitPlan, findingId: nil), prefill: ["next_action": String(steps[0].prefix(500)), "note": String(note.prefix(1000))])
    }

    // MARK: - Next Step and Dispatch (1.0.35)

    private func canEditNextStep(_ story: DamageStory) -> Bool {
        story.may(.nextStep) && (story.details.nextStep?.canEdit ?? false)
    }

    private func editNextStep(_ panel: DamageNextStepPanel) {
        guard let unit, let step = story?.details.nextStep else { return }
        guard !isKept else { return LightAlert.show(on: self, message: DamageWords.needsConnection) }
        push(DamageNextStepEditorViewController(unit, step: step, panel: panel) { [weak self] words in self?.reload(saying: words) })
    }

    /// Dispatch at the left (about 40%) and Report Damage at the right (about 60%). Report Damage
    /// does what it always did. Dispatch shows only where Kabba has Manual Dispatch on the phone,
    /// and works only for a person who may create one.
    private func actionRow() -> UIView? {
        let mayReport = story?.may(.report) ?? (options?.can.report ?? false)
        let report = mayReport ? LightButton("＋ Report Damage", style: .primary, identifier: "damage.report") { [weak self] in self?.report(.newDamage) } : nil
        guard ManualDispatchFeature.isOffered, !(unit?.equipmentId ?? machine.code).isEmpty else { return report }
        let allowed = ManualDispatchFeature.canCreate
        let dispatch = LightButton("Dispatch", style: .tinted, identifier: "damage.dispatch") { [weak self] in self?.dispatch() }
        dispatch.isEnabled = allowed
        dispatch.accessibilityHint = allowed ? "Opens a Manual Dispatch for this machine. Nothing is created until you save it."
                                             : "Your account may not create a Manual Dispatch."
        guard let report else { return allowed ? dispatch : nil }
        return LightSplitButtonRow(dispatch, report, share: 0.4)
    }

    private func dispatch(_ relatesTo: ManualDispatchRelatesTo = .equipment, locationSource: String? = nil) {
        guard ManualDispatchFeature.canCreate else { return }
        let start = ManualDispatchStart(relatesTo: relatesTo, categoryId: unit?.category?.id,
                                        equipmentCode: unit?.equipmentId ?? machine.code, storeId: unit?.location.storeId, machineContext: true,
                                        locationSource: locationSource)
        push(ManualDispatchFormViewController(start: start))
    }

    // MARK: - Manage Location and the plan's actions (1.0.35)

    private func manageLocation() {
        guard let unit else { return }
        push(DamageLocationViewController(unit) { [weak self] words in self?.reload(saying: words) })
    }

    private var billingURL: URL? {
        guard options?.can.billing ?? false, let url = unit?.billing?.webUrl.flatMap(URL.init(string:)), ["http", "https"].contains(url.scheme ?? "") else { return nil }
        return url
    }

    /// An action opens the existing flow for it, where this person may use that flow. Contact
    /// Customer and Other are reminders on the plan: they open nothing.
    private func canOpen(_ action: DamagePlanAction) -> Bool {
        guard let story, !action.isCompleted else { return false }
        switch DamagePlanActionKind(rawValue: action.kind) {
        case .serviceTicket: return story.may(.report)
        case .serviceCenter, .moveLocations: return ManualDispatchFeature.isOffered && ManualDispatchFeature.canCreate
        case .billCustomer: return billingURL != nil
        case .orderParts: return story.may(.documentPart)
        case .contactCustomer, .other, .none: return false
        }
    }

    private func open(_ action: DamagePlanAction) {
        switch DamagePlanActionKind(rawValue: action.kind) {
        case .serviceTicket: reportForTicket()
        case .serviceCenter: dispatch(.equipment, locationSource: "supplier")
        case .moveLocations: dispatch(.inventoryTransfer)
        case .billCustomer:
            guard let url = billingURL else { return }
            let page = SFSafariViewController(url: url)
            page.preferredControlTintColor = LightTheme.teal
            (navigationController?.topViewController ?? self).present(page, animated: true)
        case .orderParts: documentPart()
        case .contactCustomer, .other, .none: break
        }
    }

    /// Create Service Ticket: Report Damage for the damage it is about, with the service ticket
    /// asked for. The ticket form follows once the report is saved.
    private func reportForTicket() {
        let open = (story?.openFindings ?? []).filter { $0.may(.addObservation) }
        if open.isEmpty { return report(.newDamage, assessment: .serviceTicket) }
        if open.count == 1 { return report(.observation(open[0]), assessment: .serviceTicket) }
        let items = open.map { LightPickerItem(title: $0.headline, detail: $0.reference) } + [LightPickerItem(title: "New damage")]
        LightPicker.present(from: navigationController?.topViewController ?? self, title: "Which damage needs the ticket?", items: items, selected: nil) { [weak self] index in
            self?.report(index < open.count ? .observation(open[index]) : .newDamage, assessment: .serviceTicket)
        }
    }

    @objc private func manualDispatchChanged() { render() }

    private func findingCard(_ finding: DamageFinding, _ story: DamageStory) -> UIView {
        let card = LightCard()
        card.accessibilityIdentifier = "damage.finding.\(finding.id)"
        let place = UILabel.light([finding.section, finding.question].compactMap { $0 }.joined(separator: " · "), size: 12, color: LightTheme.secondaryText)
        if (place.text ?? "").isEmpty { place.text = "Other / unknown" }
        place.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let top = LightSplitLine(place, LightBadge(finding.status.label, tone: finding.isOpen ? .amber : .green), sideBySide: .top)
        let title = UILabel.light(finding.headline, size: 15, weight: .bold)
        title.accessibilityTraits = .header
        card.add(top, title)
        if let impact = finding.observedImpact { card.add(UILabel.light(impact.label, size: 14, weight: impact.value == "stop_use" ? .bold : .regular, color: impact.value == "stop_use" ? LightTone.red.foreground : LightTheme.text)) }
        if finding.isOpen, let eligibility = finding.eligibility { card.add(UILabel.light(eligibility.label, size: 12, color: LightTheme.secondaryText)) }

        // What was seen, first to last. The first line is the title already.
        for (index, observation) in finding.observations.enumerated() {
            var note = observation.note
            if index == 0, note.hasPrefix(finding.headline) { note = String(note.dropFirst(finding.headline.count)).trimmingCharacters(in: .whitespacesAndNewlines) }
            let facts = [DamageDates.moment(observation.occurredAt), observation.capturedByName ?? observation.actorName, observation.hourReading.map { "\($0) hours" }, observation.locationNote]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            if !note.isEmpty { card.add(UILabel.light(note, size: 14)) }
            if index > 0 || finding.observations.count > 1 { card.add(UILabel.light(facts, size: 12, color: LightTheme.secondaryText)) }
        }
        let source = [finding.origin?.label, finding.reportedByName, DamageDates.moment(finding.detectedAt)].compactMap { $0 }.joined(separator: " · ")
        card.add(UILabel.light(source + " · " + DamageWords.mediaSummary(photos: finding.photoCount, videos: finding.videoCount), size: 12, color: LightTheme.secondaryText))
        for (title, decision) in [("Assessed", finding.assessment), ("Closed", finding.resolution)] {
            guard let decision else { continue }
            let who = [title, decision.byName.map { "by \($0)" }, DamageDates.moment(decision.at)].compactMap { $0 }.joined(separator: " ")
            let why = [decision.reason, decision.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
            card.add(UILabel.light(why.isEmpty ? who : "\(who): \(why)", size: 12, color: LightTheme.secondaryText))
        }
        for link in finding.links {
            let facts = [link.kindLabel, link.ticket?.number ?? link.label, link.ticket?.status?.label, link.ticket?.assignedTo?.joined(separator: ", ")].compactMap { $0 }.filter { !$0.isEmpty }
            card.add(UILabel.light(facts.joined(separator: " · "), size: 12, color: LightTheme.secondaryText))
            if let parts = link.ticket?.partsOutstanding, parts > 0 {
                card.add(UILabel.light("Waiting for \(DamageWords.count(parts, "part"))" + (DamageDates.day(link.ticket?.partsExpectedOn).map { ", expected \($0)" } ?? ""), size: 12, color: LightTheme.secondaryText))
            }
        }
        if let plan = story.details.plans.first(where: { $0.findingId == finding.id }) { card.add(UILabel.light("Plan: " + planFacts(plan), size: 12, color: LightTheme.secondaryText)) }
        let waiting = items.filter { !$0.isReceived && ($0.findingId == finding.id || $0.receivedFindingId == finding.id) }.count
        if waiting > 0 { card.add(UILabel.light("\(DamageWords.count(waiting, "record")) from this phone not sent yet", size: 12, weight: .medium, color: LightTheme.activeText)) }

        // The warning stands directly above the three buttons.
        if let warning = DamageWords.missingMedia(finding) {
            let note = LightNote(warning, tone: .warning)
            note.accessibilityIdentifier = "damage.finding.missing.\(finding.id)"
            card.add(note)
        }
        var buttons: [LightButton] = []
        if finding.may(.addMedia) { buttons.append(LightButton("Add media", style: .primary, size: 12, identifier: "damage.finding.add.\(finding.id)") { [weak self] in self?.addMedia(finding: finding) }) }
        buttons.append(LightButton("View media", size: 12, identifier: "damage.finding.view.\(finding.id)") { [weak self] in
            self?.open(finding.media.map { .kabba($0, context: finding.headline) }, finding.headline, add: finding.may(.addMedia) ? { self?.addMedia(finding: finding) } : nil)
        })
        if finding.may(.addObservation) { buttons.append(LightButton("Add observation", size: 12, identifier: "damage.finding.observe.\(finding.id)") { [weak self] in self?.report(.observation(finding)) }) }
        card.add(LightButtonRow(buttons))
        let choices = decisions(finding)
        if choices.count == 1 {
            // An employee who was asked for a photo may only say why there is none: no list, and no manager.
            card.add(LightButton(choices[0].0, size: 13, identifier: "damage.finding.only.\(finding.id)") { [weak self] in self?.decide(choices[0].1) })
        } else if !choices.isEmpty {
            card.add(LightButton("Manager actions", size: 13, identifier: "damage.finding.manage.\(finding.id)") { [weak self] in self?.manage(finding) })
        }
        return card
    }

    private func planFacts(_ plan: DamagePlan) -> String {
        [plan.nextAction, plan.ownerName, DamageDates.day(plan.dueOn).map { plan.isOverdue ? "overdue since \($0)" : "due \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }

    private func planCard(_ story: DamageStory) -> UIView {
        let card = LightCard("Action plan")
        if let plan = story.unitPlan {
            if let actions = plan.actions, !actions.isEmpty {
                // 1.0.35: the ordered plan, each action with its status and the flow it opens.
                for (index, action) in actions.enumerated() {
                    card.add(DamagePlanActionLook.line(action, number: index + 1, catalog: options?.planActions, identifier: "damage.plan.item.\(index)",
                                                       open: canOpen(action) ? { [weak self] in self?.open(action) } : nil))
                }
            } else {
                card.add(UILabel.light(plan.nextAction ?? "No next action", size: 14, weight: .bold))
            }
            card.add(UILabel.light([plan.ownerName ?? "Unassigned", DamageDates.day(plan.dueOn).map { "due \($0)" } ?? "no due date"].joined(separator: " · "), size: 12, color: LightTheme.secondaryText))
            if plan.isOverdue { card.add(LightBadgeFlow([LightBadge("Overdue", tone: .red)])) }
            card.add(UILabel.light(plan.route.label, size: 12, color: LightTheme.secondaryText))
            if let ticket = plan.serviceTicket { card.add(UILabel.light("Service ticket \(ticket.number ?? String(ticket.id))", size: 12, color: LightTheme.secondaryText)) }
            if let supplier = plan.supplier { card.add(UILabel.light("Dealer: \(supplier.name)", size: 12, color: LightTheme.secondaryText)) }
        } else if draftSteps(story) == nil {
            card.add(UILabel.light("No plan yet.", size: 14, color: LightTheme.secondaryText))
        }
        let draft = draftBox(story)
        if let draft { card.add(draft) }
        if let away = story.details.offSite {
            card.add(UILabel.light(["Off-Site", away.name, DamageDates.moment(away.departedAt).map { "since \($0)" }].compactMap { $0 }.joined(separator: " · "), size: 12, color: LightTheme.secondaryText))
        }
        if let booking = story.unit.nextBooking, let day = DamageDates.day(booking.date) {
            let words = "Booked for \(day)" + (booking.orderNumber.map { " · Order \($0)" } ?? "")
            card.add((booking.atRisk ?? false) ? LightNote("\(words). The machine is not ready.", tone: .warning) : UILabel.light(words, size: 12, color: LightTheme.secondaryText))
        }
        if story.unit.billing.map({ $0.needed || $0.paymentOutstanding }) ?? false, !(options?.can.billing ?? false) {
            card.add(UILabel.light("Customer charge linked · amounts permission-controlled", size: 12, color: LightTheme.secondaryText))
        }
        // With an AI draft and no plan yet, Accept Plan opens this same form.
        if story.may(.plan), !(story.unitPlan == nil && draft != nil && !isKept && !(story.details.analysis?.latest?.isStale ?? true)) {
            card.add(LightButton(story.unitPlan == nil ? "Make an action plan" : (story.unitPlan?.actions != nil ? "Edit action plan" : "Update action plan"), size: 13, identifier: "damage.plan") { [weak self] in
                self?.decide(.plan(story.unitPlan, findingId: nil))
            })
        }
        if story.may(.confirmDeparture), let plan = story.unitPlan {
            card.add(LightButton("Confirm dealer departure", size: 13, identifier: "damage.departure") { [weak self] in self?.decide(.departure(plan)) })
        }
        if story.may(.confirmReturn), let away = story.details.offSite {
            card.add(LightButton("Confirm return on-site", size: 13, identifier: "damage.return") { [weak self] in self?.decide(.comeBack(away)) })
        }
        if story.may(.release) {
            if story.details.release?.allowed ?? false {
                card.add(LightButton("Release for rental", size: 13, identifier: "damage.release") { [weak self] in self?.decide(.release) })
            } else if let reason = story.details.release?.reason {
                card.add(UILabel.light("Release for rental: \(reason)", size: 12, color: LightTheme.secondaryText))
            }
        }
        return card
    }

    private func historyCard() -> UIView {
        let card = LightCard("Equipment history")
        if events.isEmpty { card.add(UILabel.light("Nothing recorded yet.", size: 12, color: LightTheme.secondaryText)) }
        let shown = DamageHistoryShown(events: events.count, expanded: historyExpanded, hasMore: pages?.hasMore ?? false)
        events.prefix(shown.count).forEach { card.add(DamageEventView($0)) }
        if shown.showMore {
            let more = LightButton("Show more ⌄", size: 13, identifier: "damage.history.more") { [weak self] in self?.historyExpanded = true; self?.render() }
            more.accessibilityLabel = "Show more history"
            card.add(more)
        }
        if shown.showOlder { card.add(LightButton("Show older", size: 13, identifier: "damage.history.older") { [weak self] in self?.loadOlder() }) }
        if shown.showLess {
            let less = LightButton("Show less ⌃", size: 13, identifier: "damage.history.less") { [weak self] in self?.historyExpanded = false; self?.render() }
            less.accessibilityLabel = "Show less history"
            card.add(less)
        }
        return card
    }

    private func partsCard(_ story: DamageStory) -> UIView {
        let card = LightCard("Part identification")
        card.add(UILabel.light("Photograph the installed location, removed part, identification label and dimensions.", size: 12, color: LightTheme.secondaryText))
        if story.may(.documentPart) { card.add(LightButton("Document part needed", size: 13, identifier: "damage.part.new") { [weak self] in self?.documentPart() }) }
        for part in story.details.parts {
            let facts = [part.partNumber.map { "Part number \($0)" } ?? "Part number not known yet", part.partNumber == nil ? nil : part.partNumberConfidence?.label,
                         part.quantityText.map { "Quantity \($0)" }].compactMap { $0 }.joined(separator: " · ")
            let box = LightCard(nil, [UILabel.light(part.workingName, size: 14, weight: .bold), UILabel.light(facts, size: 12, color: LightTheme.secondaryText)])
            for line in [part.locationOnMachine, part.dimensions, part.fitmentNotes] where !(line ?? "").isEmpty { box.add(UILabel.light(line, size: 12)) }
            if let line = part.serviceTicketPart {
                box.add(UILabel.light(["On service ticket \(line.ticketNumber ?? "")", line.orderStatus, DamageDates.day(line.expectedOn).map { "expected \($0)" }].compactMap { $0 }.joined(separator: " · "), size: 12, color: LightTheme.secondaryText))
            }
            if let confirmed = part.confirmed {
                box.add(UILabel.light(["Confirmed", confirmed.supplierName.map { "by \($0)" }, confirmed.partNumber].compactMap { $0 }.joined(separator: " "), size: 12, weight: .medium, color: LightTone.green.foreground))
            }
            box.add(UILabel.light(DamageWords.mediaSummary(photos: part.media.filter { !$0.isVideo }.count, videos: part.media.filter(\.isVideo).count), size: 12, color: LightTheme.secondaryText))
            var buttons = [LightButton("View media", size: 12, identifier: "damage.part.view.\(part.id)") { [weak self] in
                self?.open(part.media.map { .kabba($0, context: part.workingName) }, part.workingName, add: nil)
            }, LightButton("Supplier preview", size: 12, identifier: "damage.part.preview.\(part.id)") { [weak self] in
                self?.push(DamageSupplierPreviewViewController(story.unit, part))
            }]
            if part.actions.contains("add_media") {
                buttons.insert(LightButton("Add part media", style: .primary, size: 12, identifier: "damage.part.add.\(part.id)") { [weak self] in
                    guard let self else { return }
                    self.push(DamageAddMediaViewController(self.machine, options: self.options, targets: [.init(title: part.workingName, parent: .existingPart(id: part.id), isPart: true)], selected: 0) {})
                }, at: 0)
            }
            box.add(LightButtonRow(buttons))
            card.add(box)
        }
        return card
    }

    // MARK: - What a person does

    private func push(_ page: UIViewController) { navigationController?.pushViewController(page, animated: true) }

    private func open(_ shots: [DamageShot], _ subtitle: String, add: (() -> Void)?) { push(DamageGalleryViewController(subtitle: subtitle, shots: shots, onAdd: add)) }

    private func report(_ purpose: DamageReportViewController.Purpose, assessment: DamageRepairAssessment? = nil) {
        push(DamageReportViewController(machine, options: options, purpose: purpose, assessment: assessment) {})
    }

    /// Media needs something to belong to. A machine without open damage asks for the damage first.
    private func addMedia(finding: DamageFinding?) {
        let findings = (story?.details.findings ?? []).filter { $0.may(.addMedia) }
        var targets = findings.map { DamageAddMediaViewController.Target(title: $0.headline, parent: .finding(id: $0.id, observationId: nil)) }
        guard !targets.isEmpty else { return report(.newDamage) }
        targets.append(.init(title: "The whole machine", parent: .equipment))
        push(DamageAddMediaViewController(machine, options: options, targets: targets, selected: findings.firstIndex { $0.id == finding?.id } ?? 0) {})
    }

    private func addMedia(to report: DamageSyncItem) {
        push(DamageAddMediaViewController(machine, options: options, targets: [.init(title: DamagePhoneRecords.words(report), parent: .report(clientReportId: report.id))], selected: 0) {})
    }

    private func documentPart() {
        var targets = (story?.openFindings ?? []).map { DamagePartViewController.Target(title: $0.headline, findingId: $0.id) }
        targets += items.filter { $0.kind == .report && !$0.isReceived }.map { .init(title: DamagePhoneRecords.words($0), clientReportId: $0.id) }
        targets.append(.init(title: "The machine only"))
        push(DamagePartViewController(machine, options: options, targets: targets, selected: 0) {})
    }

    private func decisions(_ finding: DamageFinding) -> [(String, DamageChoice)] {
        guard !isKept else { return [] }
        var all: [(String, DamageChoice)] = []
        if finding.may(.assess) { all.append(("Assess: may it be rented?", .assess(finding))) }
        if finding.may(.resolve) { all.append(("Resolve: repaired or checked", .resolve(finding))) }
        if finding.may(.evidence) { all.append(("Say why the photo or video is missing", .evidence(finding))) }
        if finding.may(.invalidate) { all.append(("Close: it is not damage", .invalidate(finding))) }
        if finding.may(.reopen) { all.append(("Open again", .reopen(finding))) }
        return all
    }

    private func manage(_ finding: DamageFinding) {
        let all = decisions(finding)
        LightPicker.present(from: self, title: "Manager actions", items: all.map { LightPickerItem(title: $0.0) }, selected: nil) { [weak self] in self?.decide(all[$0].1) }
    }

    private func decide(_ choice: DamageChoice, prefill: [String: String] = [:], actions: DamagePlanActionList? = nil) {
        guard let unit, let options else { return }
        guard !isKept else { return LightAlert.show(on: self, message: DamageWords.needsConnection) }
        push(DamageDecisionViewController(unit, options: options, decision: choice, prefill: prefill, actions: actions,
                                          canOpenAction: { [weak self] in self?.canOpen($0) ?? false },
                                          openAction: { [weak self] in self?.open($0) }) { [weak self] words in self?.reload(saying: words) })
    }

    /// Kabba refused a record from this phone.
    private func decide(_ item: DamageSyncItem) {
        var actions: [(title: String, run: () -> Void)] = []
        actions.append(("Try again", { KabbaDamageSync.tryAgain(operationId: item.operationId) }))
        if item.needsAnotherReport { actions.append(("Add to another report", { [weak self] in self?.attach(item) })) }
        if item.kind == .report || item.kind == .observation {
            actions.append(("Report it again", { [weak self] in
                self?.report(.replacement(clientReportId: item.id, summary: item.title.components(separatedBy: " · ").dropFirst().joined(separator: " · ")))
            }))
        }
        actions.append(("Remove it from this phone", { [weak self] in self?.remove(item) }))
        LightPicker.present(from: self, title: "What to do", items: actions.map { LightPickerItem(title: $0.title) }, selected: nil) { actions[$0].run() }
    }

    private func attach(_ item: DamageSyncItem) {
        var targets: [(String, DamageMediaParent)] = items.filter { $0.kind == .report || $0.kind == .observation }.filter { report in
            if case .needsAttention = report.status { return false }
            return report.id != item.clientReportId
        }.map { (DamagePhoneRecords.words($0), .report(clientReportId: $0.id)) }
        targets += (story?.openFindings ?? []).map { ($0.headline, .finding(id: $0.id, observationId: nil)) }
        targets.append(("The whole machine", .equipment))
        LightPicker.present(from: self, title: "Add to", items: targets.map { LightPickerItem(title: $0.0) }, selected: nil) { [weak self] in
            do { try KabbaDamageSync.attach(operationId: item.operationId, to: targets[$0].1) } catch {
                if let self { LightAlert.show(on: self, message: DamageSaving.words(error)) }
            }
        }
    }

    private func remove(_ item: DamageSyncItem) {
        let words = item.kind == .report || item.kind == .observation
            ? "The report will be deleted from this phone. Its photos, videos and parts stay here: add them to another report, or remove them one by one."
            : "It will be deleted from this phone. Kabba does not have it."
        LightAlert.show(on: self, title: "Remove it?", message: words, actions: [.init(title: "Cancel", style: .cancel), .init(title: "Remove", style: .destructive) { [weak self] in
            do { try KabbaDamageSync.remove(operationId: item.operationId) } catch {
                if let self { LightAlert.show(on: self, message: DamageSaving.words(error)) }
            }
        }])
    }
}

/// One entry of the history: a dot on a line, when, what and who.
private final class DamageEventView: UIView {

    init(_ event: DamageEvent) {
        super.init(frame: .zero)
        let line = UIView(), dot = UIView()
        line.backgroundColor = LightTheme.timeline
        dot.backgroundColor = LightTheme.timelineDot
        dot.layer.cornerRadius = 4
        let facts = [DamageDates.moment(event.occurredAt), event.actorName].compactMap { $0 }.joined(separator: " · ")
        let words = UIStackView.light([UILabel.light(facts, size: 12, color: LightTheme.secondaryText), UILabel.light(event.type.label, size: 14, weight: .bold)], spacing: 2)
        // A report's note starts with the words that became its summary: said once.
        var note = event.note ?? ""
        if let summary = event.summary, !summary.isEmpty, note.hasPrefix(summary) { note = String(note.dropFirst(summary.count)) }
        for text in [event.summary ?? "", note.trimmingCharacters(in: .whitespacesAndNewlines)] where !text.isEmpty {
            words.addArrangedSubview(UILabel.light(text, size: 12))
        }
        for change in event.changes {
            let text = [change.from, change.to].contains { $0 != nil } ? "\(change.label): \(change.from ?? "nothing") → \(change.to ?? "nothing")" : change.label
            words.addArrangedSubview(UILabel.light(text, size: 12, color: LightTheme.secondaryText))
        }
        for part in [line, dot, words] as [UIView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            addSubview(part)
        }
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3), line.widthAnchor.constraint(equalToConstant: 2),
            line.topAnchor.constraint(equalTo: topAnchor), line.bottomAnchor.constraint(equalTo: bottomAnchor, constant: 7),
            dot.centerXAnchor.constraint(equalTo: line.centerXAnchor), dot.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            dot.widthAnchor.constraint(equalToConstant: 8), dot.heightAnchor.constraint(equalToConstant: 8),
            words.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20), words.trailingAnchor.constraint(equalTo: trailingAnchor),
            words.topAnchor.constraint(equalTo: topAnchor), words.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
        ])
        isAccessibilityElement = true
        accessibilityLabel = words.arrangedSubviews.compactMap { ($0 as? UILabel)?.text }.joined(separator: ". ")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
