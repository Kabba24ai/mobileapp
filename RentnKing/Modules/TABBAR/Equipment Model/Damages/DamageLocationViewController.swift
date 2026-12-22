//
//  DamageLocationViewController.swift
//  RentnKing — Equipment, Damages (1.0.35)
//
//  Manage Location: records where a unit already is — another store, an outside supplier, back
//  on-site. It never schedules a move and creates no dispatch. Kabba's own location rules decide
//  (the same ones as Manage Equipment Location on the web), on the locked unit, when it is saved.
//
//  Online only. Refused while the unit is on an active transfer, out on a rental or Lost /
//  Stolen, with the reason and a link to it.
//

import SafariServices
import UIKit

final class DamageLocationViewController: LightPageViewController {

    private let unit: DamageUnit
    private let api: DamageAPI
    /// Called when Kabba recorded it, with its words.
    private let onDone: (String?) -> Void

    private var feed: DamageLocationFeed?
    private var choice = DamageLocationChoice()
    private var atStart = DamageLocationChoice()
    private var isSaved = false
    private var operationId = UUID().uuidString.lowercased()
    private var lastBody: [String: JSONValue] = [:]

    private var operationField: LightField?
    private var storeField: LightField?
    private var supplierField: LightField?
    private var reasonField: LightField?
    private var noteField: LightField?
    private var operationSelect: LightSelect?
    private var storeSelect: LightSelect?
    private var supplierSelect: LightSelect?
    private var reasonSelect: LightSelect?
    private let note = LightTextView(placeholder: "Optional. Required when the reason is Other.", identifier: "damage.location.note")
    private let explains = UIStackView.light(spacing: 0)

    init(_ unit: DamageUnit, api: DamageAPI = .shared, onDone: @escaping (String?) -> Void) {
        self.unit = unit
        self.api = api
        self.onDone = onDone
        super.init(title: "Manage Location")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var hasUnsavedWork: Bool {
        guard !isSaved, feed != nil else { return false }
        var now = choice
        now.note = note.value
        return now != atStart
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 12
        scroll.accessibilityIdentifier = "damage.location.page"
        load()
    }

    // MARK: Loading

    private func load(saying words: String? = nil) {
        stack.removeAllArranged()
        stack.addArrangedSubview(UILabel.light("\(unit.equipmentId) · \(unit.name)", size: 12, color: LightTheme.secondaryText))
        LightSpinner.show(on: view, "Loading the location…", covering: true)
        api.location(unit.uniqueId) { [weak self] result in
            guard let self else { return }
            LightSpinner.hide(on: self.view)
            switch result {
            case .success(let feed):
                self.feed = feed
                self.choice = DamageLocationChoice(feed: feed)
                self.atStart = self.choice
                self.render(feed, saying: words)
            case .failure(let error):
                let problem = LightNote(DamageWords.failure(error), tone: .warning)
                problem.accessibilityIdentifier = "damage.location.problem"
                self.stack.addArrangedSubview(problem)
                self.stack.addArrangedSubview(LightButton("Try again", identifier: "damage.location.retry") { [weak self] in self?.load() })
            }
        }
    }

    private func render(_ feed: DamageLocationFeed, saying words: String?) {
        stack.removeAllArranged()
        stack.addArrangedSubview(UILabel.light("\(unit.equipmentId) · \(unit.name)", size: 12, color: LightTheme.secondaryText))
        if let words {
            let said = LightNote(words, tone: .warning)
            said.accessibilityIdentifier = "damage.location.said"
            stack.addArrangedSubview(said)
        }
        let intro = UILabel.light("Record where the machine is physically present now.", size: 14, color: LightTheme.secondaryText)
        stack.addArrangedSubview(intro)

        let current = UILabel.light([feed.placeName, feed.location.stateLabel].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "), size: 15, weight: .medium)
        current.accessibilityIdentifier = "damage.location.current"
        stack.addArrangedSubview(LightField("Current location", current))

        if let conflict = feed.conflict {
            let note = LightNote(conflict.message, tone: .warning, title: "The location can't be recorded now")
            note.accessibilityIdentifier = "damage.location.conflict"
            stack.addArrangedSubview(note)
            if let link = conflict.link.flatMap(URL.init(string:)), ["http", "https"].contains(link.scheme ?? "") {
                stack.addArrangedSubview(LightButton(conflict.code == "transfer" ? "Open the transfer in Kabba" : "Open in Kabba", style: .outline, identifier: "damage.location.conflict.open") { [weak self] in
                    self?.present(SFSafariViewController(url: link), animated: true)
                })
            }
            stack.addArrangedSubview(LightButton("Close", identifier: "damage.location.close") { [weak self] in self?.leave() })
            return
        }
        guard !feed.operations.isEmpty else {
            stack.addArrangedSubview(LightNote("Nothing can be recorded for this unit from the phone.", tone: .info))
            stack.addArrangedSubview(LightButton("Close", identifier: "damage.location.close") { [weak self] in self?.leave() })
            return
        }

        let operation = LightSelect("Select", name: "Operation", identifier: "damage.location.operation") { [weak self] in self?.chooseOperation() }
        operationSelect = operation
        operationField = LightField("Operation", operation)
        stack.addArrangedSubview(operationField!)

        let store = LightSelect("Select store", name: "Actual location", identifier: "damage.location.store") { [weak self] in self?.chooseStore() }
        storeSelect = store
        storeField = LightField("Actual location", store)
        stack.addArrangedSubview(storeField!)

        let supplier = LightSelect("Select supplier", name: "Actual location", identifier: "damage.location.supplier") { [weak self] in self?.chooseSupplier() }
        supplierSelect = supplier
        supplierField = LightField("Actual location", supplier)
        stack.addArrangedSubview(supplierField!)

        let reason = LightSelect("Select reason", name: "Reason", identifier: "damage.location.reason") { [weak self] in self?.chooseReason() }
        reasonSelect = reason
        reasonField = LightField("Reason", reason)
        stack.addArrangedSubview(reasonField!)

        note.text = ""
        note.textViewDidChange(note)
        noteField = LightField("Note", note)
        stack.addArrangedSubview(noteField!)

        explains.accessibilityIdentifier = "damage.location.explains"
        stack.addArrangedSubview(explains)

        let cancel = LightButton("Cancel", identifier: "damage.location.cancel") { [weak self] in self?.goBack() }
        let confirm = LightButton("Confirm location", style: .primary, identifier: "damage.location.save") { [weak self] in self?.confirm() }
        stack.addArrangedSubview(LightSplitButtonRow(cancel, confirm, share: 0.5))
        show()
    }

    /// Draws the choice: which place field, and what the operation means.
    private func show() {
        guard let feed else { return }
        operationSelect?.set(feed.operation(choice.operation)?.label ?? "Select", placeholder: choice.operation == nil)
        storeField?.isHidden = !choice.needsStore
        supplierField?.isHidden = !choice.needsSupplier
        storeSelect?.set(feed.stores.first { $0.id == choice.storeId }?.name ?? "Select store", placeholder: choice.storeId == nil)
        supplierSelect?.set(feed.suppliers.first { $0.id == choice.supplierId }?.name ?? "Select supplier", placeholder: choice.supplierId == nil)
        reasonSelect?.set(feed.reasons.first { $0.code == choice.reason }?.label ?? "Select reason", placeholder: choice.reason == nil)
        explains.removeAllArranged()
        if let words = feed.operation(choice.operation)?.explains {
            explains.addArrangedSubview(LightNote(words, tone: .info))
        }
        explains.isHidden = explains.arrangedSubviews.isEmpty
    }

    // MARK: Choices

    private func chooseOperation() {
        guard let feed else { return }
        view.endEditing(true)
        LightPicker.present(from: self, title: "Operation", items: feed.operations.map { LightPickerItem(title: $0.label) },
                            selected: feed.operations.firstIndex { $0.code == choice.operation }) { [weak self] index in
            self?.choice.choose(feed.operations[index].code)
            self?.operationField?.show(problem: nil)
            self?.show()
        }
    }

    private func chooseStore() {
        guard let feed else { return }
        view.endEditing(true)
        let here = feed.location.state == "at_store" ? feed.location.store?.id : nil
        LightPicker.present(from: self, title: "Actual location", items: feed.stores.map {
            LightPickerItem(title: $0.name, detail: $0.id == here ? "Recorded here now" : nil)
        }, selected: feed.stores.firstIndex { $0.id == choice.storeId }) { [weak self] index in
            self?.choice.storeId = feed.stores[index].id
            self?.storeField?.show(problem: nil)
            self?.show()
        }
    }

    private func chooseSupplier() {
        guard let feed else { return }
        view.endEditing(true)
        guard !feed.suppliers.isEmpty else {
            return LightAlert.show(on: self, message: "Kabba has no active suppliers. Add one under Suppliers on Home first.")
        }
        LightPicker.present(from: self, title: "Supplier", items: feed.suppliers.map { LightPickerItem(title: $0.name, detail: $0.city) },
                            selected: feed.suppliers.firstIndex { $0.id == choice.supplierId }) { [weak self] index in
            self?.choice.supplierId = feed.suppliers[index].id
            self?.supplierField?.show(problem: nil)
            self?.show()
        }
    }

    private func chooseReason() {
        guard let feed else { return }
        view.endEditing(true)
        LightPicker.present(from: self, title: "Reason", items: feed.reasons.map { LightPickerItem(title: $0.label) },
                            selected: feed.reasons.firstIndex { $0.code == choice.reason }) { [weak self] index in
            self?.choice.reason = feed.reasons[index].code
            self?.reasonField?.show(problem: nil)
            self?.show()
        }
    }

    // MARK: Saving

    private func field(_ field: DamageLocationChoice.Field) -> LightField? {
        switch field {
        case .operation: return operationField
        case .store: return storeField
        case .supplier: return supplierField
        case .reason: return reasonField
        case .note: return noteField
        }
    }

    /// The implications are said first; nothing is recorded until Confirm location.
    private func confirm() {
        guard let feed else { return }
        view.endEditing(true)
        choice.note = note.value
        [operationField, storeField, supplierField, reasonField, noteField].forEach { $0?.show(problem: nil) }
        if let first = choice.problems(feed).first, let at = field(first.field) {
            return showProblem(first.words, at: at)
        }
        LightAlert.show(on: self, title: "Confirm location", message: choice.confirmation(feed, unit: unit.equipmentId), actions: [
            .init(title: "Cancel", style: .cancel),
            .init(title: "Confirm location") { [weak self] in self?.save(feed) },
        ])
    }

    private func save(_ feed: DamageLocationFeed) {
        let body = choice.body(feed)
        // Something else was chosen since the last try: that is another record.
        if body != lastBody { operationId = UUID().uuidString.lowercased() }
        lastBody = body
        LightSpinner.show(on: view, "Recording the location…", covering: true)
        api.recordLocation(unit.uniqueId, body, operationId: operationId) { [weak self] result in
            guard let self else { return }
            LightSpinner.hide(on: self.view)
            switch result {
            case .success(let recorded):
                self.isSaved = true
                self.onDone(recorded.changed ? (recorded.result ?? "Location recorded.") : "Nothing changed: \(feed.placeName) is already the recorded location.")
                self.leave()
            case .failure(let error) where error.statusCode == 409:
                // Kabba knows something newer (moved meanwhile, a transfer, a rental): its own
                // sentence, and where the unit is now.
                self.load(saying: error.message.isEmpty ? DamageWords.failure(error) : error.message)
            case .failure(let error):
                LightAlert.show(on: self, title: "Not recorded", message: DamageWords.failure(error))
            }
        }
    }
}
