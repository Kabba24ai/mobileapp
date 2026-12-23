//
//  ManualDispatchFormViewController.swift
//  RentnKing — Dispatch (1.0.35)
//
//  The one Manual Dispatch form of the phone, opened from two places only: Dispatch
//  (+ Manual Dispatch) and a machine's damage page (Dispatch). It has the web form's fields
//  and sends them to the same Kabba service; Kabba checks everything again when it saves.
//
//  An Inventory Transfer shows the route Kabba gave for the selected unit: From is where the
//  unit is (locked), To is one of the other active stores. A route Kabba refuses is loaded
//  again and the destination is chosen again by the person. Online only: nothing is queued.
//

import SafariServices
import UIKit

final class ManualDispatchFormViewController: LightPageViewController {

    private let start: ManualDispatchStart
    private let api: ManualDispatchCreateAPI
    private let onCreated: (ManualDispatchCreated) -> Void

    private var form: ManualDispatchForm?
    private var draft: ManualDispatchDraft
    /// What the form was when it was ready: leaving it unchanged loses nothing.
    private var startDraft: ManualDispatchDraft?
    private var problem: String?
    private var isLoading = false
    private var isSending = false
    private var isSaved = false
    /// Looking up the machine the form was opened for.
    private var lookingUp: String?
    private var prefillNote: String?
    private var routeQuestion = 0
    private var routeLoading = false
    private var routeProblem: String?
    /// TRANSFER_ACTIVE: Kabba's sentence, and the other transfer.
    private var refusal: (words: String, facts: ManualDispatchTransferFacts?)?
    /// One id per form content: pressing Create again after a dropped connection cannot create it twice.
    private var operationId = UUID().uuidString.lowercased()
    private var lastBody: [String: JSONValue]?
    private var fields: [ManualDispatchDraft.Field: LightField] = [:]
    private var saveButton: LightButton?

    init(start: ManualDispatchStart = ManualDispatchStart(), api: ManualDispatchCreateAPI = .shared,
         onCreated: @escaping (ManualDispatchCreated) -> Void = { _ in }) {
        self.start = start
        self.api = api
        self.onCreated = onCreated
        draft = ManualDispatchDraft(today: ManualDispatchDates.today(), start: start)
        super.init(title: "Manual Dispatch")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var hasUnsavedWork: Bool { !isSaved && startDraft != nil && draft != startDraft }
    override var unsavedQuestion: String { "This Manual Dispatch is not created yet." }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 12
        scroll.accessibilityIdentifier = "manualDispatch.form"
        loadForm()
    }

    // MARK: - Loading

    private func loadForm() {
        isLoading = true
        problem = nil
        render()
        api.form { [weak self] result in
            guard let self else { return }
            self.isLoading = false
            switch result {
            case .success(let form):
                self.form = form
                guard form.can.create else {
                    self.problem = "Your account may not create a Manual Dispatch."
                    return self.render()
                }
                self.draft = ManualDispatchDraft(today: ManualDispatchDates.today(), start: self.start, form: form)
                self.startDraft = self.draft
                self.render()
                self.findStartUnit()
            case .failure(let error):
                self.problem = ManualDispatchFailure(error: error).words
                self.render()
            }
        }
    }

    /// The machine the form was opened for, found by its exact ID. Never a guess.
    private func findStartUnit() {
        guard let code = start.equipmentCode?.trimmingCharacters(in: .whitespaces), !code.isEmpty else { return }
        lookingUp = "Finding \(code)…"
        render()
        api.equipment(search: code, categoryId: nil) { [weak self] result in
            guard let self else { return }
            self.lookingUp = nil
            switch result {
            case .success(let list):
                let exact = list.equipment.filter { $0.equipmentId?.caseInsensitiveCompare(code) == .orderedSame }
                if exact.count == 1 {
                    if let category = exact[0].category?.id { self.draft.choose(categoryId: category) }
                    self.draft.choose(exact[0])
                } else {
                    self.prefillNote = "\(code) was not found for Manual Dispatch. Choose the machine."
                }
            case .failure(let failure):
                self.prefillNote = failure.words
            }
            // What the form was opened with is not the person's work.
            self.startDraft = self.draft
            self.render()
            self.loadRoute()
        }
    }

    /// The route of the selected unit, when a transfer needs it. An answer about an earlier selection is dropped.
    private func loadRoute() {
        guard draft.needsRoute, let unit = draft.unit else { return }
        routeQuestion += 1
        let mine = routeQuestion
        routeLoading = true
        routeProblem = nil
        render()
        api.transferPreview(equipmentId: unit.id) { [weak self] result in
            guard let self, mine == self.routeQuestion else { return }
            self.routeLoading = false
            switch result {
            case .success(let preview): self.draft.take(preview, forUnit: unit.id)
            case .failure(let failure): self.routeProblem = failure.words
            }
            self.render()
        }
    }

    /// A choice that can make another one stale: the form is drawn again from the draft.
    private func change(_ edit: (inout ManualDispatchDraft) -> Void) {
        let before = draft
        edit(&draft)
        if draft.unit != before.unit || draft.relatesTo != before.relatesTo {
            routeQuestion += 1          // an answer for the earlier unit is not this unit's route
            routeLoading = false
            routeProblem = nil
            refusal = nil
        }
        render()
        loadRoute()
    }

    // MARK: - The page

    private func render() {
        let place = scroll.contentOffset
        stack.removeAllArranged()
        fields = [:]
        saveButton = nil
        if isLoading {
            stack.addArrangedSubview(wheel("Loading the form…"))
            return
        }
        if let problem {
            let note = LightNote(problem, tone: .warning)
            note.accessibilityIdentifier = "manualDispatch.problem"
            stack.addArrangedSubview(note)
            if form == nil { stack.addArrangedSubview(LightButton("Try again", identifier: "manualDispatch.retry") { [weak self] in self?.loadForm() }) }
            return
        }
        guard let form else { return }
        stack.addArrangedSubview(relatesCard(form))
        stack.addArrangedSubview(taskCard(form))
        if !draft.isTransfer { stack.addArrangedSubview(destinationCard(form)) }
        stack.addArrangedSubview(scheduleCard(form))
        stack.addArrangedSubview(itemsCard(form))
        let save = LightButton(draft.isTransfer ? "Create Inventory Transfer" : "Create Manual Dispatch", style: .primary, size: 16, identifier: "manualDispatch.save") { [weak self] in self?.save() }
        save.isEnabled = !isSending
        saveButton = save
        stack.addArrangedSubview(save)
        stack.addArrangedSubview(LightButton("Cancel", identifier: "manualDispatch.cancel") { [weak self] in self?.goBack() })
        view.layoutIfNeeded()
        let deepest = max(0, scroll.contentSize.height - scroll.bounds.height)
        scroll.contentOffset = CGPoint(x: 0, y: min(max(place.y, -scroll.adjustedContentInset.top), deepest))
    }

    // MARK: Task Relates To, Category | Equipment ID, and the route

    private func relatesCard(_ form: ManualDispatchForm) -> UIView {
        let card = LightCard()
        card.add(caption("Task Relates To"))
        let kinds = ManualDispatchRelatesTo.allCases
        let labels = kinds.map { kind in form.taskContexts?.first { $0.value == kind.rawValue }?.label ?? kind.label }
        let radios = LightRadioRow(labels, selected: kinds.firstIndex(of: draft.relatesTo), identifier: "manualDispatch.relatesTo")
        if !(form.can.transfer ?? true), let index = kinds.firstIndex(of: .inventoryTransfer) { radios.setEnabled(false, at: index) }
        if draft.machineContext { kinds.indices.filter { !kinds[$0].needsUnit }.forEach { radios.setEnabled(false, at: $0) } }
        radios.onSelect = { [weak self] index in self?.change { $0.choose(kinds[index], form: form) } }
        card.add(radios)
        guard draft.relatesTo.needsUnit else { return card }

        card.add(divider())
        let categoryName = form.categories?.first { $0.id == draft.categoryId }?.title
        let category = LightSelect(categoryName ?? "All Categories", name: "Category", identifier: "manualDispatch.category") { [weak self] in self?.chooseCategory(form) }
        let unitText = draft.unit.map { $0.equipmentId ?? $0.label }
        let equipment = LightSelect(unitText ?? "Search ID or name", name: "Equipment ID", identifier: "manualDispatch.equipment") { [weak self] in self?.chooseUnit(form) }
        equipment.set(unitText ?? "Search ID or name", placeholder: unitText == nil)
        let equipmentField = LightField("Equipment ID", equipment)
        fields[.equipment] = equipmentField
        card.add(LightButtonRow([LightField("Category", category), equipmentField], spacing: 10))
        if let lookingUp { card.add(UILabel.light(lookingUp, size: 12, color: LightTheme.secondaryText)) }
        if let prefillNote { card.add(LightNote(prefillNote, tone: .warning)) }
        if let unit = draft.unit { card.add(machineBox(unit)) }
        if draft.isTransfer { routeSection(card) }
        return card
    }

    private func machineBox(_ unit: ManualDispatchUnit) -> UIView {
        let box = UIView()
        box.backgroundColor = LightTheme.activeBackground
        box.layer.cornerRadius = 7
        let title = [unit.equipmentId, unit.name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let words = UIStackView.light([UILabel.light(title.isEmpty ? unit.label : title, size: 15, weight: .bold)], spacing: 4)
        let place = [unit.category?.name, unit.location?.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        if !place.isEmpty { words.addArrangedSubview(UILabel.light(place, size: 13, color: LightTheme.secondaryText)) }
        if let status = unit.status?.label, !status.isEmpty { words.addArrangedSubview(LightBadgeFlow([LightBadge(status, tone: .status(status))])) }
        words.pin(to: box, insets: UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12))
        box.isAccessibilityElement = true
        box.accessibilityLabel = ["Selected", title, place, unit.status?.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        box.accessibilityIdentifier = "manualDispatch.selectedUnit"
        return box
    }

    private func routeSection(_ card: LightCard) {
        guard let unit = draft.unit else { return }
        // From: where the unit is now. Never chosen here.
        let from = UILabel.light(size: 15, weight: .bold)
        let locked = UILabel.light("Locked", size: 12, color: LightTheme.secondaryText)
        locked.setContentHuggingPriority(.required, for: .horizontal)
        locked.setContentCompressionResistancePriority(.required, for: .horizontal)
        let fromBox = UIView()
        fromBox.layer.cornerRadius = 7
        fromBox.layer.borderWidth = 1
        fromBox.layer.borderColor = LightTheme.inputBorder.cgColor
        fromBox.backgroundColor = LightTheme.card
        LightSplitLine(from, locked, sideBySide: .center).pin(to: fromBox, insets: UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10))
        fromBox.heightAnchor.constraint(greaterThanOrEqualToConstant: LightTheme.touch).isActive = true
        fromBox.isAccessibilityElement = true
        fromBox.accessibilityIdentifier = "manualDispatch.from"
        let fromField = LightField("From", fromBox)
        fields[.route] = fromField
        card.add(fromField)

        if routeLoading {
            from.text = "Checking where \(unit.equipmentId ?? "it") is…"
            fromBox.accessibilityLabel = "From: " + (from.text ?? "")
            return
        }
        if let routeProblem {
            from.text = "Not known"
            fromBox.accessibilityLabel = "From: not known"
            card.add(LightNote(routeProblem, tone: .warning))
            card.add(LightButton("Try again", size: 13, identifier: "manualDispatch.route.retry") { [weak self] in self?.loadRoute() })
            return
        }
        guard let preview = draft.preview else { return }
        from.text = preview.origin?.name ?? unit.location?.label ?? "Not at a store"
        fromBox.accessibilityLabel = "From: \(from.text ?? ""), locked"
        if let notice = draft.routeNotice {
            let note = LightNote(notice, tone: .warning, title: "Review the route again")
            note.accessibilityIdentifier = "manualDispatch.routeChanged"
            card.add(note)
        }
        if let refusal { card.add(transferFacts(refusal.words, refusal.facts, identifier: "manualDispatch.refusal")) }
        guard preview.movable else {
            if refusal == nil { card.add(transferFacts(preview.reason ?? "This unit cannot be transferred right now.", preview.activeTransfer, identifier: "manualDispatch.held")) }
            return
        }
        let destination = draft.destination
        let to = LightSelect(destination?.name ?? "Select the destination store", name: "To", identifier: "manualDispatch.to") { [weak self] in self?.chooseDestination(preview) }
        to.set(destination?.name ?? "Select the destination store", placeholder: destination == nil)
        to.isEnabled = !preview.destinations.isEmpty
        let toField = LightField("To", to)
        fields[.destination] = toField
        card.add(toField)
        if preview.destinations.isEmpty { card.add(LightNote("There is no other active store to move it to.", tone: .warning)) }
        if let address = destination?.address, !address.isEmpty { card.add(UILabel.light("Deliver to: \(address)", size: 13)) }
        card.add(UILabel.light("Destination address from active store record.", size: 12, color: LightTheme.secondaryText))
    }

    /// Another transfer holds the unit: Kabba's sentence, the facts, and a way to open it.
    private func transferFacts(_ words: String, _ facts: ManualDispatchTransferFacts?, identifier: String) -> UIView {
        let box = UIStackView.light([LightNote(words, tone: .danger)], spacing: 6)
        box.accessibilityIdentifier = identifier
        guard let facts else { return box }
        box.addArrangedSubview(UILabel.light(facts.line, size: 12, weight: .medium))
        if let link = facts.link {
            box.addArrangedSubview(LightButton("Open \(facts.uniqueId) in Kabba", style: .outline, size: 13, identifier: "\(identifier).open") { [weak self] in self?.openWeb(link) })
        }
        return box
    }

    // MARK: Type and description

    private func taskCard(_ form: ManualDispatchForm) -> UIView {
        let card = LightCard()
        if !draft.isTransfer {
            let types = form.pickableTypes
            let chosen = types.first { $0.id == draft.typeId }
            let type = LightSelect(chosen?.name ?? "Select", name: "Type", identifier: "manualDispatch.type") { [weak self] in
                guard let self else { return }
                self.view.endEditing(true)
                LightPicker.present(from: self, title: "Type", items: types.map { LightPickerItem(title: $0.name) }, selected: types.firstIndex { $0.id == self.draft.typeId }) { [weak self] in
                    let id = types[$0].id
                    self?.change { $0.typeId = id }
                }
            }
            type.set(chosen?.name ?? "Select", placeholder: chosen == nil)
            let typeField = LightField("Type", type)
            fields[.type] = typeField
            card.add(typeField)
            if chosen?.isOther ?? false {
                let custom = textField("Custom Title", value: draft.customTypeTitle, identifier: "manualDispatch.customType", limit: 255) { $0.customTypeTitle = $1 }
                fields[.customType] = custom
                card.add(custom, toggle("Save this type for next time", on: draft.saveType, identifier: "manualDispatch.saveType") { $0.saveType = $1 })
            }
        }
        let descriptions = form.descriptions ?? []
        if !descriptions.isEmpty {
            let chosen = descriptions.first { $0.id == draft.descriptionId }
            let library = LightSelect(chosen?.name ?? "None", name: "Description / Task", identifier: "manualDispatch.description") { [weak self] in
                guard let self else { return }
                self.view.endEditing(true)
                let items = [LightPickerItem(title: "None")] + descriptions.map { LightPickerItem(title: $0.name) }
                let now = descriptions.firstIndex { $0.id == self.draft.descriptionId }.map { $0 + 1 } ?? 0
                LightPicker.present(from: self, title: "Description / Task", items: items, selected: now) { [weak self] index in
                    let id = index == 0 ? nil : descriptions[index - 1].id
                    self?.change { $0.chooseDescription(id, form: form) }
                }
            }
            library.set(chosen?.name ?? "None", placeholder: chosen == nil)
            card.add(LightField(draft.isTransfer ? "Description" : "Description / Task", library))
        }
        card.add(textView(descriptions.isEmpty ? "Description" : "Or type a description", value: draft.customDescription, hint: "What is the task?", identifier: "manualDispatch.customDescription", limit: 1000) { $0.customDescription = $1 })
        card.add(toggle("Save this description for next time", on: draft.saveDescription, identifier: "manualDispatch.saveDescription") { $0.saveDescription = $1 })
        if draft.isTransfer {
            card.add(LightNote("Equipment location updates when the driver marks Arrived.", tone: .info))
        }
        card.add(textView("Additional Instructions", value: draft.instructions, hint: "Optional", identifier: "manualDispatch.instructions", limit: 2000) { $0.instructions = $1 })
        return card
    }

    // MARK: Destination (not for a transfer: its destination is the store)

    private func destinationCard(_ form: ManualDispatchForm) -> UIView {
        let card = LightCard("Destination")
        let sources = (form.locationSources ?? []).filter { $0.value != "store" }
        if !sources.isEmpty {
            card.add(caption("Location Source"))
            let radios = LightRadioRow(sources.map(\.label), selected: sources.firstIndex { $0.value == draft.locationSource }, identifier: "manualDispatch.source")
            radios.onSelect = { [weak self] index in self?.change { $0.locationSource = sources[index].value } }
            card.add(radios)
        }
        switch draft.locationSource {
        case "supplier":
            let suppliers = form.suppliers ?? []
            let chosen = suppliers.first { $0.id == draft.supplierId }
            let select = LightSelect(chosen?.name ?? "Select", name: "Drivable Supplier", identifier: "manualDispatch.supplier") { [weak self] in
                guard let self else { return }
                guard !suppliers.isEmpty else { return LightAlert.show(on: self, message: "Kabba has no active drivable supplier.") }
                LightPicker.present(from: self, title: "Drivable Supplier", items: suppliers.map {
                    LightPickerItem(title: $0.name, detail: [$0.address, $0.city].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                }, selected: suppliers.firstIndex { $0.id == self.draft.supplierId }) { [weak self] index in
                    self?.change { $0.fillFrom(suppliers[index]) }
                }
            }
            select.set(chosen?.name ?? "Select", placeholder: chosen == nil)
            let field = LightField("Drivable Supplier", select)
            fields[.supplier] = field
            card.add(field)
        case "customer":
            let select = LightSelect(draft.customerLabel ?? "Search by name or phone", name: "Customer Lookup", identifier: "manualDispatch.customer") { [weak self] in self?.chooseCustomer() }
            select.set(draft.customerLabel ?? "Search by name or phone", placeholder: draft.customerLabel == nil)
            let field = LightField("Customer Lookup", select)
            fields[.customer] = field
            card.add(field)
        default:
            break
        }
        card.add(textField("Location / Business Name", value: draft.locationName, identifier: "manualDispatch.locationName", limit: 255) { $0.locationName = $1 },
                 textField("Address", value: draft.address, identifier: "manualDispatch.address", limit: 255) { $0.address = $1 },
                 textField("City", value: draft.city, identifier: "manualDispatch.city", limit: 255) { $0.city = $1 })
        let states = form.states ?? []
        let state = states.first { $0.id == draft.stateId }
        let stateSelect = LightSelect(state?.name ?? "Select", name: "State", identifier: "manualDispatch.state") { [weak self] in
            guard let self, !states.isEmpty else { return }
            let items = [LightPickerItem(title: "None")] + states.map { LightPickerItem(title: $0.name) }
            LightPicker.present(from: self, title: "State", items: items, selected: states.firstIndex { $0.id == self.draft.stateId }.map { $0 + 1 } ?? 0) { [weak self] index in
                self?.change { $0.stateId = index == 0 ? nil : states[index - 1].id }
            }
        }
        stateSelect.set(state?.name ?? "Select", placeholder: state == nil)
        card.add(LightButtonRow([LightField("State", stateSelect),
                                 textField("Zip", value: draft.zipCode, keyboard: .numbersAndPunctuation, identifier: "manualDispatch.zip", limit: 20) { $0.zipCode = $1 }], spacing: 10))
        card.add(textField("Contact Name", value: draft.contactName, identifier: "manualDispatch.contact", limit: 255) { $0.contactName = $1 },
                 textField("Phone", value: draft.phone, keyboard: .phonePad, identifier: "manualDispatch.phone", limit: 30) { $0.phone = $1 })
        return card
    }

    // MARK: Store, date, time, driver, return

    private func scheduleCard(_ form: ManualDispatchForm) -> UIView {
        let card = LightCard("Schedule")
        if !draft.isTransfer, let stores = form.stores, !stores.isEmpty {
            let chosen = stores.first { $0.id == draft.storeId }
            let select = LightSelect(chosen?.name ?? "Select", name: "Store / Location", identifier: "manualDispatch.store") { [weak self] in
                guard let self else { return }
                LightPicker.present(from: self, title: "Store / Location", items: stores.map { LightPickerItem(title: $0.name, detail: $0.address) },
                                    selected: stores.firstIndex { $0.id == self.draft.storeId }) { [weak self] index in
                    self?.change { $0.storeId = stores[index].id }
                }
            }
            select.set(chosen?.name ?? "Select", placeholder: chosen == nil)
            card.add(LightField("Store / Location", select))
        }
        let date = dateField("Dispatch Date", value: draft.dispatchDate, identifier: "manualDispatch.date", clearable: false) { $0.dispatchDate = $1 ?? $0.dispatchDate }
        fields[.dispatchDate] = date
        card.add(LightButtonRow([date, timeField("Requested Time", value: draft.dispatchTime, identifier: "manualDispatch.time") { $0.dispatchTime = $1 }], spacing: 10))

        let drivers = form.drivers ?? []
        let driver = drivers.first { $0.id == draft.driverId }
        let driverSelect = LightSelect(driver?.name ?? "Unassigned", name: "Assigned Driver", identifier: "manualDispatch.driver") { [weak self] in
            guard let self else { return }
            let items = [LightPickerItem(title: "Unassigned")] + drivers.map { LightPickerItem(title: $0.name) }
            LightPicker.present(from: self, title: "Assigned Driver", items: items, selected: drivers.firstIndex { $0.id == self.draft.driverId }.map { $0 + 1 } ?? 0) { [weak self] index in
                self?.change { $0.driverId = index == 0 ? nil : drivers[index - 1].id }
            }
        }
        driverSelect.set(driver?.name ?? "Unassigned", placeholder: driver == nil)
        let driverField = LightField("Assigned Driver", driverSelect)
        fields[.driver] = driverField
        card.add(driverField)

        // A transfer is one way: the trip back is another transfer.
        if !draft.isTransfer, let modes = form.returnModes, !modes.isEmpty {
            card.add(caption("Return"))
            let radios = LightRadioRow(modes.map(\.label), selected: modes.firstIndex { $0.value == draft.returnMode }, identifier: "manualDispatch.return")
            radios.onSelect = { [weak self] index in self?.change { $0.returnMode = modes[index].value } }
            card.add(radios)
            if draft.returnMode == "date" {
                let back = dateField("Return Date", value: draft.returnDate, identifier: "manualDispatch.returnDate", clearable: true) { $0.returnDate = $1 }
                fields[.returnDate] = back
                card.add(LightButtonRow([back, timeField("Return Time", value: draft.returnTime, identifier: "manualDispatch.returnTime") { $0.returnTime = $1 }], spacing: 10))
            }
        }
        return card
    }

    // MARK: Additional equipment / items

    private func itemsCard(_ form: ManualDispatchForm) -> UIView {
        let card = LightCard("Additional Equipment / Items")
        card.add(UILabel.light("Moving several machines or attachments together? Add each one here instead of creating a separate dispatch per item.", size: 12, color: LightTheme.secondaryText))
        let itemsField = LightField("", UIView())
        itemsField.arrangedSubviews.first?.isHidden = true
        fields[.items] = itemsField
        for (index, item) in draft.items.enumerated() {
            let box = LightCard()
            if let unit = item.unit {
                box.add(UILabel.light([unit.equipmentId, unit.name].compactMap { $0 }.joined(separator: " · "), size: 14, weight: .bold))
                if let place = unit.location?.label { box.add(UILabel.light(place, size: 12, color: LightTheme.secondaryText)) }
            } else {
                box.add(textField("Item", value: item.label, identifier: "manualDispatch.item.\(index).label", limit: 255) { draft, text in
                    if draft.items.indices.contains(index) { draft.items[index].label = text }
                })
            }
            box.add(textField("Instructions", value: item.instructions, identifier: "manualDispatch.item.\(index).instructions", limit: 1000) { draft, text in
                if draft.items.indices.contains(index) { draft.items[index].instructions = text }
            })
            box.add(LightButton("Remove", style: .quiet, size: 13, identifier: "manualDispatch.item.\(index).remove") { [weak self] in
                self?.change { if $0.items.indices.contains(index) { $0.items.remove(at: index) } }
            })
            card.add(box)
        }
        card.add(itemsField)
        if draft.items.count < form.itemLimit {
            card.add(LightButton("＋ Add Item", size: 13, identifier: "manualDispatch.item.add") { [weak self] in self?.addItem(form) })
        }
        return card
    }

    private func addItem(_ form: ManualDispatchForm) {
        view.endEditing(true)
        LightPicker.present(from: self, title: "Add Item", items: [LightPickerItem(title: "Equipment in Kabba", detail: "Search by ID or name"),
                                                                    LightPickerItem(title: "Typed item", detail: "An attachment or anything else")], selected: nil) { [weak self] index in
            guard let self else { return }
            if index == 1 { return self.change { $0.items.append(ManualDispatchItem()) } }
            self.navigationController?.pushViewController(ManualDispatchEquipmentPickerViewController(categoryId: nil, categoryName: nil, api: self.api) { [weak self] unit in
                self?.change { $0.items.append(ManualDispatchItem(unit: unit)) }
            }, animated: true)
        }
    }

    // MARK: - Choosing

    private func chooseCategory(_ form: ManualDispatchForm) {
        view.endEditing(true)
        let categories = form.categories ?? []
        let items = [LightPickerItem(title: "All Categories")] + categories.map {
            LightPickerItem(title: String(repeating: "   ", count: max(0, $0.depth ?? 0)) + $0.title)
        }
        let now = categories.firstIndex { $0.id == draft.categoryId }.map { $0 + 1 } ?? 0
        LightPicker.present(from: self, title: "Category", items: items, selected: now) { [weak self] index in
            let id = index == 0 ? nil : categories[index - 1].id
            self?.change { $0.choose(categoryId: id) }
        }
    }

    private func chooseUnit(_ form: ManualDispatchForm) {
        view.endEditing(true)
        let name = form.categories?.first { $0.id == draft.categoryId }?.title
        navigationController?.pushViewController(ManualDispatchEquipmentPickerViewController(categoryId: draft.categoryId, categoryName: name, api: api) { [weak self] unit in
            self?.change { $0.choose(unit) }
        }, animated: true)
    }

    private func chooseDestination(_ preview: ManualDispatchTransferPreview) {
        view.endEditing(true)
        LightPicker.present(from: self, title: "To", items: preview.destinations.map { LightPickerItem(title: $0.name, detail: $0.address) },
                            selected: preview.destinations.firstIndex { $0.id == draft.destinationStoreId }) { [weak self] index in
            let id = preview.destinations[index].id
            self?.change { $0.chooseDestination(id) }
        }
    }

    private func chooseCustomer() {
        view.endEditing(true)
        navigationController?.pushViewController(ManualDispatchCustomerPickerViewController(api: api) { [weak self] customer in
            self?.takeCustomer(customer)
        }, animated: true)
    }

    private func takeCustomer(_ customer: ManualDispatchCustomerList.Customer) {
        LightSpinner.show(on: view, "Loading the customer’s addresses…", covering: true)
        api.customerAddresses(customer.id) { [weak self] result in
            guard let self else { return }
            LightSpinner.hide(on: self.view)
            switch result {
            case .failure(let failure):
                LightAlert.show(on: self, message: failure.words)
            case .success(let answer):
                let fill: (ManualDispatchCustomerAddresses.Address?) -> Void = { [weak self] address in
                    self?.change {
                        $0.fillFrom(answer.customer, address: address)
                        $0.customerLabel = customer.label
                    }
                }
                guard answer.addresses.count > 1 else { return fill(answer.addresses.first) }
                let items = answer.addresses.map { LightPickerItem(title: $0.label) } + [LightPickerItem(title: "No saved address")]
                LightPicker.present(from: self, title: "Saved Job-Site Address", items: items,
                                    selected: answer.addresses.firstIndex { $0.id == answer.defaultAddressId }) { index in
                    fill(index < answer.addresses.count ? answer.addresses[index] : nil)
                }
            }
        }
    }

    // MARK: - Creating it

    private func save() {
        guard !isSending, let form else { return }
        view.endEditing(true)
        fields.values.forEach { $0.show(problem: nil) }
        if let (field, words) = draft.problems(form).first {
            if let at = fields[field], !at.isHidden { return showProblem(words, at: at) }
            return LightAlert.show(on: self, title: "Not created yet", message: words)
        }
        let body = draft.payload(form)
        // Something else was entered since the last try: that is another dispatch.
        if body != lastBody { operationId = UUID().uuidString.lowercased() }
        lastBody = body
        isSending = true
        saveButton?.isEnabled = false
        LightSpinner.show(on: view, draft.isTransfer ? "Creating the Inventory Transfer…" : "Creating the Manual Dispatch…", covering: true)
        api.create(body, operationId: operationId) { [weak self] result in
            guard let self else { return }
            self.isSending = false
            LightSpinner.hide(on: self.view)
            self.saveButton?.isEnabled = true
            switch result {
            case .success(let created):
                self.isSaved = true
                self.onCreated(created)
                UIAccessibility.post(notification: .announcement, argument: created.confirmation)
                LightAlert.show(on: self, title: created.confirmation, message: self.after(created), actions: [.init(title: "OK") { [weak self] in self?.leave() }])
            case .failure(let failure):
                self.refused(failure)
            }
        }
    }

    private func after(_ created: ManualDispatchCreated) -> String {
        guard created.task.isTransfer else { return "It is on the Dispatch board now." }
        return "It is on the Dispatch board now. The equipment’s location changes when the driver marks Arrived."
    }

    private func refused(_ failure: ManualDispatchFailure) {
        switch failure.code {
        case "TRANSFER_ACTIVE":
            refusal = (failure.words, failure.existingTransfer)
            draft.routeChanged(nil)
            render()
            loadRoute()
            if let field = fields[.route] { showProblem(failure.words, at: field) }
        case "TRANSFER_ROUTE_CHANGED":
            refusal = nil
            draft.routeChanged(failure.words)
            render()
            loadRoute()
            if let field = fields[.route] { showProblem("Nothing was saved. Review the route and choose the destination again.", at: field) }
        case "VALIDATION_FAILED":
            let keys: [(String, ManualDispatchDraft.Field)] = [
                ("equipment_id", .equipment), ("destination_store_id", .destination), ("expected_origin_store_id", .route),
                ("manual_dispatch_type_id", .type), ("custom_type_title", draft.typeId == nil ? .type : .customType),
                ("supplier_id", .supplier), ("customer_id", .customer), ("return_date", .returnDate),
                ("dispatch_date", .dispatchDate), ("driver_id", .driver),
            ]
            for (key, field) in keys {
                if let words = failure.error.validationErrors[key]?.first, let at = fields[field] { return showProblem(words, at: at) }
            }
            LightAlert.show(on: self, title: "Not created", message: failure.words)
        default:
            if failure.error.isTransportFailure, [.timeout, .connectionLost].contains(failure.error.transport ?? .other) {
                return LightAlert.show(on: self, title: "No answer from Kabba",
                                       message: "The connection dropped before Kabba answered, so it may have been created. Press Create again: Kabba will not create it twice.")
            }
            LightAlert.show(on: self, title: "Not created", message: failure.words)
        }
    }

    private func openWeb(_ url: URL) {
        let page = SFSafariViewController(url: url)
        page.preferredControlTintColor = LightTheme.teal
        page.overrideUserInterfaceStyle = .light
        present(page, animated: true)
    }

    // MARK: - Small parts

    private func caption(_ text: String) -> UILabel {
        let label = UILabel.light(text, size: 13, weight: .bold, color: LightTheme.secondaryText)
        label.accessibilityTraits = .header
        return label
    }

    private func divider() -> UIView {
        let line = UIView()
        line.backgroundColor = LightTheme.divider
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return line
    }

    private func wheel(_ text: String) -> UIView {
        let wheel = UIActivityIndicatorView(style: .medium)
        wheel.color = LightTheme.teal
        wheel.startAnimating()
        let label = UILabel.light(text, size: 14, color: LightTheme.secondaryText)
        label.textAlignment = .center
        let stack = UIStackView.light([wheel, label], spacing: 8, alignment: .center)
        stack.accessibilityIdentifier = "manualDispatch.loading"
        return stack
    }

    private func textField(_ label: String, value: String, keyboard: UIKeyboardType = .default, identifier: String, limit: Int,
                           _ write: @escaping (inout ManualDispatchDraft, String) -> Void) -> LightField {
        let field = LightTextField(placeholder: "", text: value, keyboard: keyboard, identifier: identifier)
        field.addAction(UIAction { [weak self, weak field] _ in
            guard let self, let field else { return }
            if (field.text ?? "").count > limit { field.text = String((field.text ?? "").prefix(limit)) }
            write(&self.draft, field.text ?? "")
        }, for: .editingChanged)
        return LightField(label, field)
    }

    private func textView(_ label: String, value: String, hint: String, identifier: String, limit: Int,
                          _ write: @escaping (inout ManualDispatchDraft, String) -> Void) -> LightField {
        let view = LightTextView(placeholder: hint, text: value, identifier: identifier)
        view.onChange = { [weak self, weak view] in
            guard let self, let view else { return }
            if view.text.count > limit { view.text = String(view.text.prefix(limit)) }
            write(&self.draft, view.text)
        }
        return LightField(label, view)
    }

    private func toggle(_ label: String, on: Bool, identifier: String, _ write: @escaping (inout ManualDispatchDraft, Bool) -> Void) -> UIView {
        let control = UISwitch()
        control.isOn = on
        control.onTintColor = LightTheme.teal
        control.accessibilityIdentifier = identifier
        control.accessibilityLabel = label
        control.addAction(UIAction { [weak self, weak control] _ in
            guard let self, let control else { return }
            write(&self.draft, control.isOn)
        }, for: .valueChanged)
        let words = UILabel.light(label, size: 13, color: LightTheme.secondaryText)
        words.isAccessibilityElement = false
        return UIStackView.light([control, words], axis: .horizontal, spacing: 10, alignment: .center)
    }

    private func dateField(_ label: String, value: String?, identifier: String, clearable: Bool,
                           _ write: @escaping (inout ManualDispatchDraft, String?) -> Void) -> LightField {
        let shown = ManualDispatchDates.show(value)
        let select = LightSelect(shown ?? "Select", name: label, identifier: identifier) { [weak self] in
            guard let self else { return }
            self.view.endEditing(true)
            LightDatePicker.present(from: self, title: label, date: ManualDispatchDates.date(value), minimum: nil) { [weak self] date in
                let day = ManualDispatchDates.ymd(date)
                self?.change { write(&$0, day) }
            }
        }
        select.set(shown ?? "Select", placeholder: shown == nil)
        return LightField(label, select)
    }

    private func timeField(_ label: String, value: String, identifier: String, _ write: @escaping (inout ManualDispatchDraft, String) -> Void) -> LightField {
        let shown = ManualDispatchDates.showTime(value)
        let select = LightSelect(shown ?? "Any time", name: label, identifier: identifier) { [weak self] in
            guard let self else { return }
            self.view.endEditing(true)
            LightTimePicker.present(from: self, title: label, time: ManualDispatchDates.time(value)) { [weak self] date in
                let text = date.map(ManualDispatchDates.hhmm) ?? ""
                self?.change { write(&$0, text) }
            }
        }
        select.set(shown ?? "Any time", placeholder: shown == nil)
        return LightField(label, select)
    }
}

// MARK: - Choose a time (every 5 minutes, as on the web), or none

final class LightTimePicker: LightPanelViewController {

    private let picker = UIDatePicker()
    private let onPick: (Date?) -> Void

    static func present(from controller: UIViewController, title: String, time: Date?, onPick: @escaping (Date?) -> Void) {
        let sheet = LightTimePicker(title: title, onPick: onPick)
        sheet.picker.datePickerMode = .time
        sheet.picker.preferredDatePickerStyle = .wheels
        sheet.picker.minuteInterval = 5
        sheet.picker.locale = Locale(identifier: "en_US")
        sheet.picker.date = time ?? Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
        controller.present(sheet, animated: true)
    }

    private init(title: String, onPick: @escaping (Date?) -> Void) {
        self.onPick = onPick
        super.init(title: title, done: "Done")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        content.addArrangedSubview(picker)
        content.addArrangedSubview(LightButton("No time", style: .quiet, identifier: "equipment.panel.clearTime") { [weak self] in
            self?.dismiss(animated: true) { [onPick = self?.onPick] in onPick?(nil) }
        })
    }

    override func done() {
        let date = picker.date
        dismiss(animated: true) { [onPick] in onPick(date) }
    }
}

// MARK: - Find a machine

/// Searches Kabba by equipment ID or name, in one category or all of them.
final class ManualDispatchEquipmentPickerViewController: LightPageViewController, UITextFieldDelegate {

    private let categoryId: Int?
    private let categoryName: String?
    private let api: ManualDispatchCreateAPI
    private let onPick: (ManualDispatchUnit) -> Void
    private let search = LightSearchField()
    private let results = UIStackView.light(spacing: 8)
    private var question = 0
    private var timer: Timer?

    init(categoryId: Int?, categoryName: String?, api: ManualDispatchCreateAPI, onPick: @escaping (ManualDispatchUnit) -> Void) {
        self.categoryId = categoryId
        self.categoryName = categoryName
        self.api = api
        self.onPick = onPick
        super.init(title: "Equipment ID")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        search.accessibilityIdentifier = "manualDispatch.picker.search"
        search.delegate = self
        search.addTarget(self, action: #selector(typed), for: .editingChanged)
        stack.addArrangedSubview(search)
        stack.addArrangedSubview(UILabel.light(categoryName.map { "In \($0)" } ?? "All categories", size: 12, color: LightTheme.secondaryText))
        stack.addArrangedSubview(results)
        ask()
        search.becomeFirstResponder()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        timer?.invalidate()
        ask()
        return textField.resignFirstResponder()
    }

    @objc private func typed() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in self?.ask() }
    }

    private func ask() {
        question += 1
        let mine = question
        show([LightSpinnerRow("Searching…")])
        api.equipment(search: (search.text ?? "").trimmingCharacters(in: .whitespaces), categoryId: categoryId) { [weak self] result in
            guard let self, mine == self.question else { return }
            switch result {
            case .failure(let failure):
                self.show([LightNote(failure.words, tone: .warning), LightButton("Try again", identifier: "manualDispatch.picker.retry") { [weak self] in self?.ask() }])
            case .success(let list):
                guard !list.equipment.isEmpty else { return self.show([UILabel.light("No equipment matches.", size: 14, color: LightTheme.secondaryText)]) }
                var rows: [UIView] = list.equipment.map { unit in
                    ManualDispatchUnitRow(unit) { [weak self] in
                        self?.onPick(unit)
                        self?.leave()
                    }
                }
                if let limit = list.limit, list.equipment.count >= limit {
                    rows.append(UILabel.light("Showing the first \(limit). Type more of the ID or name.", size: 12, color: LightTheme.secondaryText))
                }
                self.show(rows)
            }
        }
    }

    private func show(_ views: [UIView]) {
        results.removeAllArranged()
        views.forEach(results.addArrangedSubview)
    }
}

/// One machine in the search: ID and name, category and place, status.
private final class ManualDispatchUnitRow: UIControl {

    private let action: () -> Void

    init(_ unit: ManualDispatchUnit, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        backgroundColor = LightTheme.card
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = LightTheme.divider.cgColor
        let title = [unit.equipmentId, unit.name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let place = [unit.category?.name, unit.location?.label, unit.status?.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let words = UIStackView.light([UILabel.light(title.isEmpty ? unit.label : title, size: 15, weight: .bold),
                                       UILabel.light(place, size: 12, color: LightTheme.secondaryText)], spacing: 3)
        words.isUserInteractionEnabled = false
        words.pin(to: self, insets: UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12))
        heightAnchor.constraint(greaterThanOrEqualToConstant: LightTheme.touch).isActive = true
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = [title, place].filter { !$0.isEmpty }.joined(separator: ", ")
        accessibilityIdentifier = "manualDispatch.picker.unit.\(unit.id)"
        addTarget(self, action: #selector(pressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isHighlighted: Bool { didSet { backgroundColor = isHighlighted ? LightTheme.activeBackground : LightTheme.card } }

    @objc private func pressed() { action() }
}

/// A small wait sign inside a list.
private final class LightSpinnerRow: UIStackView {
    convenience init(_ text: String) {
        let wheel = UIActivityIndicatorView(style: .medium)
        wheel.color = LightTheme.teal
        wheel.startAnimating()
        self.init(arrangedSubviews: [wheel, UILabel.light(text, size: 13, color: LightTheme.secondaryText)])
        axis = .horizontal
        spacing = 8
        alignment = .center
    }
}

// MARK: - Find a customer (Location Source = Customer)

final class ManualDispatchCustomerPickerViewController: LightPageViewController, UITextFieldDelegate {

    private let api: ManualDispatchCreateAPI
    private let onPick: (ManualDispatchCustomerList.Customer) -> Void
    private let search = LightSearchField()
    private let results = UIStackView.light(spacing: 8)
    private var question = 0
    private var timer: Timer?

    init(api: ManualDispatchCreateAPI, onPick: @escaping (ManualDispatchCustomerList.Customer) -> Void) {
        self.api = api
        self.onPick = onPick
        super.init(title: "Customer Lookup")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        search.attributedPlaceholder = NSAttributedString(string: "Name, company or phone", attributes: [.foregroundColor: LightTheme.secondaryText])
        search.accessibilityLabel = "Search customers by name, company or phone"
        search.accessibilityIdentifier = "manualDispatch.customer.search"
        search.delegate = self
        search.addTarget(self, action: #selector(typed), for: .editingChanged)
        stack.addArrangedSubview(search)
        stack.addArrangedSubview(results)
        show([UILabel.light("Type at least 2 letters or digits.", size: 13, color: LightTheme.secondaryText)])
        search.becomeFirstResponder()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        timer?.invalidate()
        ask()
        return textField.resignFirstResponder()
    }

    @objc private func typed() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in self?.ask() }
    }

    private func ask() {
        let text = (search.text ?? "").trimmingCharacters(in: .whitespaces)
        question += 1
        let mine = question
        guard text.count >= 2 else { return show([UILabel.light("Type at least 2 letters or digits.", size: 13, color: LightTheme.secondaryText)]) }
        show([LightSpinnerRow("Searching…")])
        api.customers(search: text) { [weak self] result in
            guard let self, mine == self.question else { return }
            switch result {
            case .failure(let failure):
                self.show([LightNote(failure.words, tone: .warning)])
            case .success(let list):
                guard !list.customers.isEmpty else { return self.show([UILabel.light("No customer matches.", size: 14, color: LightTheme.secondaryText)]) }
                self.show(list.customers.map { customer in
                    LightButton(customer.label, size: 14, leading: true, identifier: "manualDispatch.customer.\(customer.id)") { [weak self] in
                        self?.onPick(customer)
                        self?.leave()
                    }
                })
            }
        }
    }

    private func show(_ views: [UIView]) {
        results.removeAllArranged()
        views.forEach(results.addArrangedSubview)
    }
}
