//
//  DamagePartViewController.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  A part somebody needs: what it is called here, where it sits, photos of it, and what a
//  supplier would see. Identification only: nothing is ordered and nothing is sent to anybody.
//

import UIKit

final class DamagePartViewController: LightPageViewController {

    /// Which damage the part is for.
    struct Target {
        let title: String
        var findingId: Int? = nil
        var clientReportId: String? = nil
    }

    private let machine: DamageMachine
    private let options: DamageOptions?
    private let targets: [Target]
    private var target: Int
    private let onSaved: () -> Void

    private let name = LightTextField(placeholder: "Name as you understand it", identifier: "damage.part.name")
    private let number = LightTextField(placeholder: "Unknown is OK", identifier: "damage.part.number")
    private let place = LightTextField(placeholder: "Where it sits on the machine", identifier: "damage.part.location")
    private let quantity = LightTextField(placeholder: "1", keyboard: .decimalPad, identifier: "damage.part.quantity")
    private let notes = LightTextView(placeholder: "Hole spacing, markings, left/right, dimensions", identifier: "damage.part.notes")
    private var sure: LightSelect!
    private var sureField: LightField!
    private var sureValue = "unknown"
    private var damage: LightSelect!
    private var purpose: LightSelect!
    private var purposeValue = "part_location"
    private var nameField: LightField!
    private var numberField: LightField!
    private var quantityField: LightField!
    private var box: DamageCaptureBox!
    private var isSaving = false

    init(_ machine: DamageMachine, options: DamageOptions?, targets: [Target], selected: Int, onSaved: @escaping () -> Void) {
        self.machine = machine
        self.options = options
        self.targets = targets
        self.target = selected
        self.onSaved = onSaved
        super.init(title: "Part needed")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var hasUnsavedWork: Bool {
        !isSaving && box != nil && (!box.files.isEmpty || box.isPreparing || ![name.value, number.value, place.value, notes.value].allSatisfy(\.isEmpty))
    }
    override var unsavedQuestion: String { "The part on this page is not saved yet." }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 14
        stack.addArrangedSubview(UILabel.light(machine.title, size: 12, color: LightTheme.secondaryText))
        let heading = UILabel.light("Document the part needed", size: 18, weight: .bold)
        heading.accessibilityTraits = .header
        stack.addArrangedSubview(heading)

        damage = LightSelect("", name: "For which damage", identifier: "damage.part.target") { [weak self] in self?.chooseTarget() }
        sure = LightSelect("", name: "How sure is the number", identifier: "damage.part.sure") { [weak self] in self?.chooseSure() }
        purpose = LightSelect("", name: "What the photos show", identifier: "damage.part.purpose") { [weak self] in self?.choosePurpose() }
        nameField = LightField("Part description / working name", name)
        numberField = LightField("Manufacturer part number", number)
        quantityField = LightField("Quantity", quantity)
        sureField = LightField("How sure is the number", sure)
        box = DamageCaptureBox(host: self)
        box.say("Photos and video of the part", "Photograph the installed location, removed part, identification label and dimensions.")

        stack.addArrangedSubview(nameField)
        if targets.count > 1 { stack.addArrangedSubview(LightField("For which damage", damage)) }
        stack.addArrangedSubview(numberField)
        stack.addArrangedSubview(sureField)
        stack.addArrangedSubview(LightField("Exact location", place))
        stack.addArrangedSubview(LightField("Dimensions / fitment notes", notes))
        stack.addArrangedSubview(quantityField)
        stack.addArrangedSubview(box)
        stack.addArrangedSubview(LightField("What the photos show", purpose))
        stack.addArrangedSubview(UILabel.light("Identification only; this does not order parts or create a purchase record.", size: 12, color: LightTheme.secondaryText))
        stack.addArrangedSubview(LightButton("Save and send", style: .primary, identifier: "damage.part.save") { [weak self] in self?.save() })
        stack.addArrangedSubview(LightButton("Cancel", identifier: "damage.part.cancel") { [weak self] in self?.goBack() })
        show()
    }

    private func show() {
        damage.set(targets[target].title)
        sure.set((options?.partNumberConfidences ?? []).first { $0.value == sureValue }?.label ?? "Not known yet")
        purpose.set((options?.partPurposes ?? []).first { $0.value == purposeValue }?.label ?? "Part: installed location")
    }

    private func chooseTarget() {
        view.endEditing(true)
        LightPicker.present(from: self, title: "For which damage", items: targets.map { LightPickerItem(title: $0.title) }, selected: target) { [weak self] in
            self?.target = $0
            self?.show()
        }
    }

    private func chooseSure() {
        view.endEditing(true)
        let choices = options?.partNumberConfidences ?? []
        guard !choices.isEmpty else { return }
        LightPicker.present(from: self, title: "How sure is the number", items: choices.map { LightPickerItem(title: $0.label) }, selected: choices.firstIndex { $0.value == sureValue }) { [weak self] in
            self?.sureValue = choices[$0].value
            self?.show()
        }
    }

    private func choosePurpose() {
        view.endEditing(true)
        let choices = options?.partPurposes ?? []
        guard !choices.isEmpty else { return }
        LightPicker.present(from: self, title: "What the photos show", items: choices.map { LightPickerItem(title: $0.label) }, selected: choices.firstIndex { $0.value == purposeValue }) { [weak self] in
            self?.purposeValue = choices[$0].value
            self?.show()
        }
    }

    private func save() {
        view.endEditing(true)
        [nameField, numberField, quantityField].forEach { $0?.show(problem: nil) }
        guard !name.value.isEmpty else { return showProblem("Give the part a name. A guess is OK.", at: nameField) }
        guard sureValue != "verified" || !number.value.isEmpty else { return showProblem("A verified number needs the number.", at: numberField) }
        var amount: Double?
        if !quantity.value.isEmpty {
            amount = Double(quantity.value.replacingOccurrences(of: ",", with: "."))
            guard let amount, amount > 0 else { return showProblem("Enter how many as a number.", at: quantityField) }
        }
        guard !box.isPreparing else { return LightAlert.show(on: self, message: "A photo or video is still being prepared. Try again in a moment.") }
        guard !box.files.isEmpty else { return LightAlert.show(on: self, message: "Add at least one photo or video of the part.") }
        let goal = targets[target]
        let draft = DamagePartDraft(equipmentUniqueId: machine.uniqueId, equipmentId: 0, findingId: goal.findingId, clientReportId: goal.clientReportId,
                                    workingName: name.value, partNumber: number.value.isEmpty ? nil : number.value,
                                    partNumberConfidence: number.value.isEmpty ? "unknown" : (sureValue == "unknown" ? "tentative" : sureValue),
                                    locationOnMachine: place.value.isEmpty ? nil : place.value, quantity: amount,
                                    fitmentNotes: notes.value.isEmpty ? nil : notes.value, capturedAt: Date())
        let id: String
        do { id = try KabbaDamageSync.enqueuePart(draft) } catch { return LightAlert.show(on: self, title: "Not saved", message: DamageSaving.words(error)) }
        let files = DamageSaving.save(box.files, purpose: purposeValue, caption: nil, parent: .part(clientPartId: id), machine: machine)
        isSaving = true
        box.clear()
        onSaved()
        leave()
        if let problem = files.problem, let next = navigationController?.topViewController {
            LightAlert.show(on: next, title: "The part is saved", message: "\(DamageWords.count(files.unsaved.count, "file")) could not be saved. \(problem)")
        }
    }

    override func leave() {
        if !isSaving { box.clear() }
        super.leave()
    }
}

/// What a supplier would need to identify the part. A page to look at: it sends nothing.
final class DamageSupplierPreviewViewController: LightPageViewController {

    private let unit: DamageUnit
    private let part: DamagePart

    init(_ unit: DamageUnit, _ part: DamagePart) {
        self.unit = unit
        self.part = part
        super.init(title: "Supplier preview")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.addArrangedSubview(LightNote("This is a preview. Nothing is sent to a supplier.", tone: .info))
        let machine = LightCard("Machine", facts([
            ("Equipment ID", unit.equipmentId), ("Machine", unit.name), ("Make", unit.brand), ("Model", unit.model),
        ]))
        let sure = part.partNumber == nil ? nil : part.partNumberConfidence?.label
        let wanted = LightCard("Requested part", facts([
            ("Part", part.workingName), ("Part number", part.partNumber ?? "Not known yet"), ("How sure", sure), ("Quantity", part.quantityText),
            ("Location on machine", part.locationOnMachine), ("Dimensions", part.dimensions), ("Fitment notes", part.fitmentNotes),
        ]))
        stack.addArrangedSubview(machine)
        stack.addArrangedSubview(wanted)
        let shots = part.media.map { DamageShot.kabba($0, context: part.workingName) }
        let photos = LightCard("Photos and video")
        photos.add(shots.isEmpty ? UILabel.light("No media attached yet.", size: 12, color: LightTheme.secondaryText) : DamageGalleryGrid(shots) { [weak self] index in
            self?.navigationController?.pushViewController(DamageViewerViewController(shots, at: index), animated: true)
        })
        stack.addArrangedSubview(photos)
        if let confirmed = part.confirmed {
            stack.addArrangedSubview(LightCard("Confirmed", facts([("Supplier", confirmed.supplierName), ("Part number", confirmed.partNumber), ("When", DamageDates.moment(confirmed.at))])))
        } else {
            stack.addArrangedSubview(LightNote("The supplier must confirm the part number, fit and price before anything is ordered.", tone: .warning))
        }
    }

    private func facts(_ rows: [(String, String?)]) -> [UIView] {
        rows.filter { !($0.1 ?? "").isEmpty }.map { row in
            let words = UIStackView.light([UILabel.light(row.0, size: 12, color: LightTheme.secondaryText), UILabel.light(row.1, size: 14, weight: .medium)], spacing: 1)
            words.isAccessibilityElement = true
            words.accessibilityLabel = "\(row.0): \(row.1 ?? "")"
            return words
        }
    }
}
