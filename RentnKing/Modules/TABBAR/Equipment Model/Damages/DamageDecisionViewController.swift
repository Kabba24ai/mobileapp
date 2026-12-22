//
//  DamageDecisionViewController.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  What a manager decides about a machine or one damage: the action plan, assess, resolve,
//  close as no damage, open again, who gets a missing photo, departure to and return from a
//  dealer, release for rental.
//
//  Online only. A form opens only when Kabba listed the action for this person and record, and
//  Kabba checks again when it is saved. Nothing here sends anything to a supplier, a customer
//  or a service technician.
//

import UIKit

enum DamageChoice {
    case plan(DamagePlan?, findingId: Int?)
    case assess(DamageFinding), resolve(DamageFinding), invalidate(DamageFinding), reopen(DamageFinding), evidence(DamageFinding)
    case departure(DamagePlan), comeBack(DamageOffSite), release
}

final class DamageDecisionViewController: LightPageViewController {

    private let unit: DamageUnit
    private let options: DamageOptions
    private let decision: DamageChoice
    /// Called when Kabba saved it, and also when the record turned out to be newer.
    private let onDone: (String?) -> Void

    // The fields a form may have
    private var body: [String: JSONValue] = [:]
    private var fields: [String: LightField] = [:]
    private var texts: [String: () -> String] = [:]
    private var selects: [String: LightSelect] = [:]
    private var required: [(key: String, problem: String)] = []
    private var ticketField: LightField?
    private var supplierField: LightField?
    private var saveButton: LightButton!
    private var isSaved = false
    /// One id for this decision: pressing Save again after a dropped connection cannot do it twice.
    private var operationId = UUID().uuidString.lowercased()
    private var lastBody: [String: JSONValue] = [:]
    /// Words the form starts with (1.0.35: an AI plan draft the person chose to accept). Only
    /// text fields; the person still chooses who, when and the route, and saves it.
    private let prefill: [String: String]
    /// 1.0.35: the ordered plan, where Kabba takes it. Starts from the plan, or from an AI draft
    /// the person accepted. Open action opens the existing flow; it is not part of saving.
    private let startActions: DamagePlanActionList?
    private let canOpenAction: (DamagePlanAction) -> Bool
    private let openAction: (DamagePlanAction) -> Void
    private var actionsBox: DamagePlanActionsBox?

    init(_ unit: DamageUnit, options: DamageOptions, decision: DamageChoice, prefill: [String: String] = [:], actions: DamagePlanActionList? = nil,
         canOpenAction: @escaping (DamagePlanAction) -> Bool = { _ in false }, openAction: @escaping (DamagePlanAction) -> Void = { _ in },
         onDone: @escaping (String?) -> Void) {
        self.unit = unit
        self.options = options
        self.decision = decision
        self.prefill = prefill
        self.startActions = actions
        self.canOpenAction = canOpenAction
        self.openAction = openAction
        self.onDone = onDone
        super.init(title: Self.title(decision))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func title(_ decision: DamageChoice) -> String {
        switch decision {
        case .plan: return "Action plan"
        case .assess: return "Assess damage"
        case .resolve: return "Resolve damage"
        case .invalidate: return "Not damage"
        case .reopen: return "Open again"
        case .evidence: return "Missing photo or video"
        case .departure: return "Dealer departure"
        case .comeBack: return "Return to yard"
        case .release: return "Release for rental"
        }
    }

    private var chosen: [String: JSONValue] { texts.reduce(into: body) { $0[$1.key] = $1.value().isEmpty ? nil : .string($1.value()) } }
    private var atStart: [String: JSONValue]?
    override var hasUnsavedWork: Bool { !isSaved && atStart != nil && chosen != atStart }

    // MARK: The forms

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 14
        stack.addArrangedSubview(UILabel.light("\(unit.equipmentId) · \(unit.name)", size: 12, color: LightTheme.secondaryText))
        switch decision {
        case .plan(let plan, let findingId):
            planForm(plan, findingId)
        case .assess(let finding):
            about(finding)
            choice("eligibility", "May it be rented with this damage?", options.eligibilities, selected: nil, problem: "Choose one.")
            text("reason", "Reason", "What did you check?", lines: true, problem: "Give the reason.")
            submit("Save assessment")
        case .resolve(let finding):
            about(finding)
            text("note", "What was repaired or checked", "And how it was verified", lines: true, problem: "Say what was repaired or checked, and how it was verified.")
            stack.addArrangedSubview(LightNote("This closes the damage. It does not make the machine Available: Rental Ready or Release does.", tone: .info))
            submit("Resolve damage")
        case .invalidate(let finding):
            about(finding)
            text("reason", "Why is it not damage?", "", lines: true, problem: "Give the reason.")
            submit("Close as not damage")
        case .reopen(let finding):
            about(finding)
            text("reason", "Why is it open again?", "", lines: true, problem: "Give the reason.")
            submit("Open again")
        case .evidence(let finding):
            about(finding)
            text("evidence_exception_reason", "Why is it missing?", "Unsafe, inaccessible, camera unavailable…", lines: false, problem: "Say why the photo or video is missing.")
            employee("evidence_owner_id", "Who gets it", finding.evidence?.ownerId, problem: "Choose who gets the missing photo or video.")
            date("evidence_due_on", "Due", finding.evidence?.dueOn, problem: "Choose when it is due.")
            submit("Save")
        case .departure(let plan):
            stack.addArrangedSubview(LightCard("Confirmed destination", [UILabel.light(plan.supplier?.name ?? "", size: 14, weight: .medium)]))
            stack.addArrangedSubview(LightNote("Confirm only when the machine has really left. From then on Kabba shows it as Off-Site.", tone: .warning))
            text("note", "Note", "Optional", lines: true, problem: nil)
            body["plan_id"] = .number(Double(plan.id))
            body["version"] = .number(Double(plan.version))
            submit("Confirm departure")
        case .comeBack(let offSite):
            if let name = offSite.name { stack.addArrangedSubview(LightCard("Back from", [UILabel.light(name, size: 14, weight: .medium)])) }
            choice("store_id", "Actual receiving store", options.returnStores, selected: nil, problem: "Choose the store where it is now.", number: true)
            stack.addArrangedSubview(LightNote("Returning does not make the machine Available. The repair is checked first.", tone: .warning))
            text("next_action", "Next action", "Optional", lines: false, problem: nil)
            date("due_on", "Due", nil, problem: nil)
            text("note", "Note", "Optional", lines: true, problem: nil)
            body["external_location_id"] = .number(Double(offSite.externalLocationId))
            submit("Confirm return")
        case .release:
            stack.addArrangedSubview(LightNote("Release makes this machine Available for rental.", tone: .warning))
            text("note", "Note", "Optional", lines: true, problem: nil)
            submit("Release for rental")
        }
        atStart = chosen
    }

    private func planForm(_ plan: DamagePlan?, _ findingId: Int?) {
        if let findingId { body["finding_id"] = .number(Double(findingId)) }
        employee("owner_id", "Accountable employee", plan?.ownerId, problem: "Choose who takes care of it.")
        if !usesActions {
            text("next_action", "Next action", "What happens next?", lines: false, problem: "Say what happens next.", value: prefill["next_action"] ?? plan?.nextAction)
        }
        date("due_on", "Follow-up due", plan?.dueOn, problem: "Choose when it is due.")
        choice("route", "Route", options.routes, selected: plan?.route.value, problem: "Choose a route.") { [weak self] _ in self?.showRoute() }
        ticketField = pick("service_ticket_id", "Service ticket", plan?.serviceTicket.map { $0.number ?? "Ticket \($0.id)" }, identifier: "damage.plan.ticket") { [weak self] in self?.chooseTicket() }
        if let ticket = plan?.serviceTicket { body["service_ticket_id"] = .number(Double(ticket.id)) }
        supplierField = pick("supplier_unique_id", "Supplier / dealer", plan?.supplier?.name, identifier: "damage.plan.supplier") { [weak self] in self?.chooseSupplier() }
        if let supplier = plan?.supplier { body["supplier_unique_id"] = .string(supplier.uniqueId) }
        if usesActions, let catalog = options.planActions {
            let list = startActions ?? DamagePlanActionList(plan: plan, max: catalog.max)
            body["actions"] = list.body
            let box = DamagePlanActionsBox(list, catalog: catalog, host: self, canOpen: { [weak self] in self?.canOpenAction($0) ?? false },
                                           open: { [weak self] in self?.openAction($0) }, changed: { [weak self] in self?.body["actions"] = $0.body })
            actionsBox = box
            stack.addArrangedSubview(box)
        }
        if !prefill.isEmpty || startActions != nil { stack.addArrangedSubview(LightNote("Filled in from the AI draft. Check every word, then choose who, when and the route.", tone: .warning)) }
        text("note", "Update note / reason", "What changed or why? Saved in History", lines: true, problem: nil, value: prefill["note"])
        stack.addArrangedSubview(UILabel.light("Every save adds a dated entry to the equipment history. Routing never moves equipment or changes custody.", size: 12, color: LightTheme.secondaryText))
        submit("Save action plan")
        showRoute()
    }

    /// 1.0.35: Kabba takes the ordered list. An older Kabba keeps the one Next action line.
    private var usesActions: Bool { options.supports("ordered_actions") && options.planActions != nil }

    private func showRoute() {
        ticketField?.isHidden = body["route"]?.stringValue != "service"
        supplierField?.isHidden = body["route"]?.stringValue != "dealer"
    }

    // MARK: Fields

    private func about(_ finding: DamageFinding) {
        stack.addArrangedSubview(LightCard(nil, [
            UILabel.light([finding.reference, finding.section].compactMap { $0 }.joined(separator: " · "), size: 12, color: LightTheme.secondaryText),
            UILabel.light(finding.headline, size: 15, weight: .bold),
        ]))
        body["version"] = .number(Double(finding.version))
    }

    private func add(_ key: String, _ label: String, _ control: UIView, problem: String?) {
        let field = LightField(label, control)
        fields[key] = field
        if let problem { required.append((key, problem)) }
        stack.addArrangedSubview(field)
    }

    private func text(_ key: String, _ label: String, _ hint: String, lines: Bool, problem: String?, value: String? = nil) {
        if lines {
            let view = LightTextView(placeholder: hint, text: value ?? "", identifier: "damage.decision.\(key)")
            texts[key] = { [weak view] in view?.value ?? "" }
            add(key, label, view, problem: problem)
        } else {
            let view = LightTextField(placeholder: hint, text: value, identifier: "damage.decision.\(key)")
            texts[key] = { [weak view] in view?.value ?? "" }
            add(key, label, view, problem: problem)
        }
    }

    @discardableResult
    private func pick(_ key: String, _ label: String, _ value: String?, identifier: String, action: @escaping () -> Void) -> LightField {
        let select = LightSelect(value ?? "Select", name: label, identifier: identifier, action: action)
        select.set(value ?? "Select", placeholder: value == nil)
        selects[key] = select
        add(key, label, select, problem: nil)
        return fields[key]!
    }

    private func choice(_ key: String, _ label: String, _ choices: [DamageOption], selected: String?, problem: String?, number: Bool = false, changed: ((String) -> Void)? = nil) {
        let take: (DamageOption) -> Void = { [weak self] option in
            self?.body[key] = number ? Double(option.value).map(JSONValue.number) : .string(option.value)
            self?.selects[key]?.set(option.label)
        }
        pick(key, label, nil, identifier: "damage.decision.\(key)") { [weak self] in
            guard let self else { return }
            self.view.endEditing(true)
            let now = choices.firstIndex { $0.label == self.selects[key]?.text }
            LightPicker.present(from: self, title: label, items: choices.map { LightPickerItem(title: $0.label) }, selected: now) { [weak self] in
                take(choices[$0])
                self?.fields[key]?.show(problem: nil)
                changed?(choices[$0].value)
            }
        }
        if let problem { required.append((key, problem)) }
        if let option = choices.first(where: { $0.value == selected }) { take(option) }
    }

    private func employee(_ key: String, _ label: String, _ selected: Int?, problem: String) {
        choice(key, label, options.employees.map { DamageOption(value: String($0.id), label: $0.name) }, selected: selected.map(String.init), problem: problem, number: true)
    }

    private func date(_ key: String, _ label: String, _ selected: String?, problem: String?) {
        pick(key, label, DamageDates.day(selected), identifier: "damage.decision.\(key)") { [weak self] in
            guard let self else { return }
            self.view.endEditing(true)
            LightDatePicker.present(from: self, title: label, date: DamageDates.date(ymd: self.body[key]?.stringValue), minimum: nil) { [weak self] date in
                let day = DamageDates.ymd(date)
                self?.body[key] = .string(day)
                self?.selects[key]?.set(DamageDates.day(day) ?? day)
                self?.fields[key]?.show(problem: nil)
            }
        }
        if let selected { body[key] = .string(String(selected.prefix(10))) }
        if let problem { required.append((key, problem)) }
    }

    private func submit(_ title: String) {
        saveButton = LightButton(title, style: .primary, identifier: "damage.decision.save") { [weak self] in self?.save() }
        stack.addArrangedSubview(saveButton)
        stack.addArrangedSubview(LightButton("Cancel", identifier: "damage.decision.cancel") { [weak self] in self?.goBack() })
    }

    // MARK: Service ticket and supplier

    private func chooseTicket() {
        view.endEditing(true)
        LightSpinner.show(on: view, "Loading service tickets…", covering: true)
        DamageAPI.shared.tickets(unit.uniqueId, search: "") { [weak self] result in
            guard let self else { return }
            LightSpinner.hide(on: self.view)
            switch result {
            case .failure(let error): LightAlert.show(on: self, message: DamageWords.failure(error))
            case .success(let list):
                guard !list.tickets.isEmpty else {
                    return LightAlert.show(on: self, message: "This machine has no open service ticket. Create one first, then choose it here.")
                }
                LightPicker.present(from: self, title: "Service ticket", items: list.tickets.map { ticket in
                    let words = [ticket.status?.label, ticket.issues.joined(separator: ", "), ticket.canChoose ? nil : ticket.reason].compactMap { $0 }.filter { !$0.isEmpty }
                    return LightPickerItem(title: ticket.number ?? "Ticket \(ticket.id)", detail: words.joined(separator: " · "), isEnabled: ticket.canChoose)
                }, selected: list.tickets.firstIndex { $0.id == self.body["service_ticket_id"]?.intValue }) { [weak self] in
                    self?.body["service_ticket_id"] = .number(Double(list.tickets[$0].id))
                    self?.selects["service_ticket_id"]?.set(list.tickets[$0].number ?? "Ticket \(list.tickets[$0].id)")
                    self?.fields["service_ticket_id"]?.show(problem: nil)
                }
            }
        }
    }

    private func chooseSupplier() {
        view.endEditing(true)
        LightSpinner.show(on: view, "Loading suppliers…", covering: true)
        loadSuppliers(page: 1, so: []) { [weak self] result in
            guard let self else { return }
            LightSpinner.hide(on: self.view)
            switch result {
            case .failure(let failure): LightAlert.show(on: self, message: failure.message)
            case .success(let suppliers):
                guard !suppliers.isEmpty else { return LightAlert.show(on: self, message: "Kabba has no suppliers yet. Add one under Suppliers on Home first.") }
                LightPicker.present(from: self, title: "Supplier / dealer", items: suppliers.map {
                    LightPickerItem(title: $0.name, detail: [$0.city, $0.state].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                }, selected: suppliers.firstIndex { $0.uniqueId == self.body["supplier_unique_id"]?.stringValue }) { [weak self] in
                    self?.body["supplier_unique_id"] = .string(suppliers[$0].uniqueId)
                    self?.selects["supplier_unique_id"]?.set(suppliers[$0].name)
                    self?.fields["supplier_unique_id"]?.show(problem: nil)
                }
            }
        }
    }

    /// Every active supplier, so the list can be searched. Ten pages at most.
    private func loadSuppliers(page: Int, so far: [SupplierSummary], _ done: @escaping (Result<[SupplierSummary], SupplierDirectoryFailure>) -> Void) {
        SupplierDirectoryAPI.shared.search("", scope: .supplier, status: .active, page: page) { [weak self] result in
            switch result {
            case .failure(let failure): done(far.isEmpty ? .failure(failure) : .success(far))
            case .success(let answer):
                let all = far + answer.suppliers
                if answer.pagination.hasMore, page < 10 { self?.loadSuppliers(page: page + 1, so: all, done) } else { done(.success(all)) }
            }
        }
    }

    // MARK: Saving

    private func save(acknowledgeTicket: Bool = false) {
        view.endEditing(true)
        fields.values.forEach { $0.show(problem: nil) }
        body = chosen
        for (key, problem) in required where body[key] == nil {
            guard let field = fields[key] else { continue }
            return showProblem(problem, at: field)
        }
        var body = self.body
        if case .plan(let plan, _) = decision {
            if let plan { body["version"] = .number(Double(plan.version)) }
            if let box = actionsBox {
                box.show(problem: nil)
                if let problem = box.list.problem {
                    box.show(problem: problem.words)
                    scroll.scrollRectToVisible(box.convert(box.bounds, to: scroll), animated: true)
                    return
                }
                body["actions"] = box.list.body
                body["next_action"] = nil
            }
            switch body["route"]?.stringValue {
            case "service":
                body["supplier_unique_id"] = nil
                guard body["service_ticket_id"] != nil else { return showProblem("Choose the service ticket.", at: ticketField!) }
            case "dealer":
                body["service_ticket_id"] = nil
                guard body["supplier_unique_id"] != nil else { return showProblem("Choose the supplier.", at: supplierField!) }
            default:
                body["service_ticket_id"] = nil
                body["supplier_unique_id"] = nil
            }
        }
        if acknowledgeTicket { body["acknowledge_open_ticket"] = .bool(true) }
        // Something else was entered since the last try: that is another decision.
        if body != lastBody { operationId = UUID().uuidString.lowercased() }
        lastBody = body

        LightSpinner.show(on: view, "Saving…", covering: true)
        DamageAPI.shared.post(path, body, operationId: operationId) { [weak self] result in
            guard let self else { return }
            LightSpinner.hide(on: self.view)
            switch result {
            case .success:
                self.isSaved = true
                self.onDone(nil)
                self.leave()
            case .failure(let error) where error.code == "TICKET_STILL_OPEN":
                LightAlert.show(on: self, title: "A service ticket is still open", message: error.message, actions: [
                    .init(title: "Cancel", style: .cancel), .init(title: "Resolve anyway") { [weak self] in self?.save(acknowledgeTicket: true) },
                ])
            case .failure(let error) where error.code == "STALE_RECORD":
                // The machine's page loads the newer version; the form would overwrite it.
                self.isSaved = true
                self.onDone(DamageWords.failure(error))
                self.leave()
            case .failure(let error):
                LightAlert.show(on: self, title: "Not saved", message: DamageWords.failure(error))
            }
        }
    }

    private var path: String {
        let id = unit.uniqueId
        switch decision {
        case .plan: return DamagePaths.command(id, "plan")
        case .assess(let finding): return DamagePaths.finding(id, finding.id, .assess)
        case .resolve(let finding): return DamagePaths.finding(id, finding.id, .resolve)
        case .invalidate(let finding): return DamagePaths.finding(id, finding.id, .invalidate)
        case .reopen(let finding): return DamagePaths.finding(id, finding.id, .reopen)
        case .evidence(let finding): return DamagePaths.finding(id, finding.id, .evidence)
        case .departure: return DamagePaths.command(id, "departure")
        case .comeBack: return DamagePaths.command(id, "return")
        case .release: return DamagePaths.command(id, "release")
        }
    }
}
