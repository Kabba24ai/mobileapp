//
//  EquipmentAuditFormViewController.swift
//  RentnKing
//
//  ONE form sheet for every Equipment Audit step that needs more than a tap
//  (1.0.33): where a unit was actually found, Move to Unresolved (the full
//  investigation documentation), adding to an investigation, reassigning it,
//  resolving it, and closing the audit.
//
//  Nothing here decides whether the form is complete or allowed. Every field
//  is sent as entered; Laravel validates with its own rules and its messages
//  are shown under the fields they belong to. When Kabba asks for a
//  confirmation (a Location Discrepancy), its own words are shown and the
//  employee confirms or cancels.
//

import UIKit

struct EquipmentAuditFormChoice: Equatable {
    let value: String
    let title: String
    var subtitle: String? = nil
}

final class EquipmentAuditFormViewController: UIViewController, UITextFieldDelegate {

    private typealias Palette = EquipmentAuditRowCell.Palette

    enum Request {
        case action(EquipmentAuditCommand)
        case close(EquipmentAuditCommand)
    }

    enum Outcome {
        case action(EquipmentAuditActionResult, String?)
        case closed(EquipmentAuditClosedResult, String?)
    }

    private let api: EquipmentAuditAPI
    private let submitTitle: String
    private let submitColor: UIColor

    /// Builds the request from the fields. `confirmed` is true once the employee
    /// confirmed what Kabba asked them to (see `confirmation`).
    var makeRequest: ((EquipmentAuditFormViewController, _ confirmed: Bool, _ operationId: String) -> Request?)?
    var onDone: ((Outcome) -> Void)?
    /// Closed on a refusal that needs fresh data (stale unit, closed audit): the caller re-reads.
    var onClosedWithoutSaving: (() -> Void)?
    /// A refusal code that asks for a confirmation, and the button that gives it.
    var confirmation: (code: String, button: String)?
    private var confirmed: Bool

    /// Stable for this form: a resubmit after a dropped connection replays.
    private var operationId = EquipmentAuditCommands.newOperationId()

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let submit = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let generalError = UILabel()

    private var groups: [String: UIView] = [:]
    private var errorLabels: [String: UILabel] = [:]
    private var textFields: [String: UITextField] = [:]
    private var textViews: [String: UITextView] = [:]
    private var values: [String: String] = [:]
    private var buttons: [String: UIButton] = [:]
    private var fieldOrder: [String] = []
    private var observers: [NSObjectProtocol] = []

    init(title: String, submitTitle: String, submitColor: UIColor? = nil, confirmed: Bool = false, api: EquipmentAuditAPI = .shared) {
        self.api = api
        self.submitTitle = submitTitle
        self.submitColor = submitColor ?? Palette.green
        self.confirmed = confirmed
        super.init(nibName: nil, bundle: nil)
        self.title = title
        buildScaffold()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    func inSheet() -> UINavigationController {
        let nav = UINavigationController(rootViewController: self)
        nav.modalPresentationStyle = .pageSheet
        nav.overrideUserInterfaceStyle = .dark
        nav.isModalInPresentation = true
        return nav
    }

    /// A message from Kabba stays until the field it is about is changed.
    private func clearError(_ key: String) {
        errorLabels[key]?.isHidden = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.page
        view.accessibilityIdentifier = "equipmentAudit.form"
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancel))
        finishLayout()
    }

    @objc private func cancel() { dismiss(animated: true) }

    // MARK: Building (called before presenting)

    private func buildScaffold() {
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
    }

    private func finishLayout() {
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .interactive
        view.addSubview(scroll)
        scroll.addSubview(stack)

        generalError.font = .systemFont(ofSize: 13, weight: .semibold)
        generalError.textColor = Palette.red
        generalError.numberOfLines = 0
        generalError.isHidden = true
        generalError.accessibilityIdentifier = "equipmentAudit.form.error"
        stack.addArrangedSubview(generalError)

        submit.setTitle(submitTitle, for: .normal)
        submit.titleLabel?.font = .systemFont(ofSize: 16, weight: .bold)
        submit.titleLabel?.numberOfLines = 0
        submit.titleLabel?.textAlignment = .center
        submit.setTitleColor(.white, for: .normal)
        submit.backgroundColor = submitColor
        submit.layer.cornerRadius = 10
        submit.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        submit.accessibilityIdentifier = "equipmentAudit.form.submit"
        submit.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        spinner.color = Palette.cyan
        spinner.hidesWhenStopped = true
        stack.addArrangedSubview(submit)
        stack.addArrangedSubview(spinner)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -32),
        ])
    }

    private func label(_ text: String, size: CGFloat = 13, weight: UIFont.Weight = .semibold, color: UIColor = EquipmentAuditRowCell.Palette.subtle) -> UILabel {
        let l = UILabel()
        l.text = text
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.numberOfLines = 0
        return l
    }

    private func errorLabel(for key: String) -> UILabel {
        let l = label("", size: 12, weight: .medium, color: Palette.red)
        l.isHidden = true
        l.accessibilityIdentifier = "equipmentAudit.form.error.\(key)"
        errorLabels[key] = l
        return l
    }

    private func addGroup(_ key: String, _ views: [UIView]) {
        let group = UIStackView(arrangedSubviews: views)
        group.axis = .vertical
        group.spacing = 4
        groups[key] = group
        stack.addArrangedSubview(group)
    }

    private static let fieldBackground = UIColor(red: 0x14 / 255.0, green: 0x1C / 255.0, blue: 0x26 / 255.0, alpha: 1)

    /// Plain text: the unit, what Kabba shows, what will happen.
    func addInfo(_ text: String, size: CGFloat = 13, bold: Bool = false, color: UIColor? = nil, id: String? = nil) {
        let l = label(text, size: size, weight: bold ? .bold : .medium, color: color ?? (bold ? Palette.ink : Palette.subtle))
        l.accessibilityIdentifier = id
        stack.addArrangedSubview(l)
    }

    /// A choice from a server-owned list, opened in the searchable picker.
    func addChoice(_ key: String, _ title: String, choices: [EquipmentAuditFormChoice], selected: String? = nil,
                   placeholder: String = "Choose…", onChange: ((String?) -> Void)? = nil) {
        let button = UIButton(type: .system)
        button.contentHorizontalAlignment = .leading
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        button.titleLabel?.numberOfLines = 0
        button.setTitleColor(Palette.ink, for: .normal)
        button.backgroundColor = Self.fieldBackground
        button.layer.cornerRadius = 6
        button.layer.borderWidth = 1
        button.layer.borderColor = Palette.border.cgColor
        button.contentEdgeInsets = UIEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
        button.accessibilityIdentifier = "equipmentAudit.form.\(key)"
        buttons[key] = button
        values[key] = selected
        let titleFor: (String?) -> String = { value in
            (value.flatMap { v in choices.first { $0.value == v }?.title }).map { "\($0) ▾" } ?? "\(placeholder) ▾"
        }
        button.setTitle(titleFor(selected), for: .normal)
        button.addAction(UIAction { [weak self, weak button] _ in
            guard let self = self else { return }
            let options = choices.enumerated().map { EquipmentAuditPickerOption(id: $0.offset, title: $0.element.title, subtitle: $0.element.subtitle) }
            let current = self.values[key].flatMap { v in choices.firstIndex { $0.value == v } }
            let picker = EquipmentAuditPickerViewController(title: title.replacingOccurrences(of: " *", with: ""), options: options, selectedId: current) { option in
                guard let index = option.id else { return }
                self.values[key] = choices[index].value
                self.clearError(key)
                button?.setTitle(titleFor(choices[index].value), for: .normal)
                onChange?(choices[index].value)
            }
            self.present(picker.inSheet(), animated: true)
        }, for: .touchUpInside)
        addGroup(key, [label(title), button, errorLabel(for: key)])
    }

    /// A short set of mutually exclusive choices (where it was found).
    func addSegments(_ key: String, _ title: String, choices: [EquipmentAuditFormChoice], selected: String, onChange: ((String) -> Void)? = nil) {
        let control = UISegmentedControl(items: choices.map(\.title))
        control.selectedSegmentIndex = choices.firstIndex { $0.value == selected } ?? 0
        control.accessibilityIdentifier = "equipmentAudit.form.\(key)"
        values[key] = choices[control.selectedSegmentIndex].value
        control.addAction(UIAction { [weak self, weak control] _ in
            guard let self = self, let control = control else { return }
            let value = choices[control.selectedSegmentIndex].value
            self.values[key] = value
            onChange?(value)
        }, for: .valueChanged)
        addGroup(key, [label(title), control, errorLabel(for: key)])
    }

    func addText(_ key: String, _ title: String, placeholder: String = "", multiline: Bool = false, value: String = "",
                 keyboard: UIKeyboardType = .default) {
        let input: UIView
        if multiline {
            let view = UITextView()
            view.font = .systemFont(ofSize: 15)
            view.textColor = Palette.ink
            view.backgroundColor = Self.fieldBackground
            view.layer.cornerRadius = 6
            view.layer.borderWidth = 1
            view.layer.borderColor = Palette.border.cgColor
            view.keyboardAppearance = .dark
            view.isScrollEnabled = false
            view.text = value
            view.textContainerInset = UIEdgeInsets(top: 8, left: 6, bottom: 8, right: 6)
            view.heightAnchor.constraint(greaterThanOrEqualToConstant: 72).isActive = true
            view.accessibilityIdentifier = "equipmentAudit.form.\(key)"
            view.accessibilityLabel = title
            observers.append(NotificationCenter.default.addObserver(forName: UITextView.textDidChangeNotification, object: view, queue: .main) { [weak self] _ in
                self?.clearError(key)
            })
            textViews[key] = view
            input = view
        } else {
            let field = UITextField()
            field.placeholder = placeholder
            field.text = value
            field.keyboardType = keyboard
            field.borderStyle = .roundedRect
            field.backgroundColor = Self.fieldBackground
            field.textColor = Palette.ink
            field.keyboardAppearance = .dark
            field.delegate = self
            field.returnKeyType = .done
            field.accessibilityIdentifier = "equipmentAudit.form.\(key)"
            field.heightAnchor.constraint(equalToConstant: 40).isActive = true
            field.addAction(UIAction { [weak self] _ in self?.clearError(key) }, for: .editingChanged)
            textFields[key] = field
            input = field
        }
        fieldOrder.append(key)
        var views: [UIView] = [label(title), input]
        if multiline, !placeholder.isEmpty { views.append(label(placeholder, size: 11, weight: .regular)) }
        views.append(errorLabel(for: key))
        addGroup(key, views)
    }

    /// A calendar date ("yyyy-MM-dd"); none until chosen.
    func addDate(_ key: String, _ title: String, minimum: Date? = nil, selected: String? = nil) {
        let button = UIButton(type: .system)
        button.contentHorizontalAlignment = .leading
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        button.setTitleColor(Palette.ink, for: .normal)
        button.backgroundColor = Self.fieldBackground
        button.layer.cornerRadius = 6
        button.layer.borderWidth = 1
        button.layer.borderColor = Palette.border.cgColor
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        button.heightAnchor.constraint(equalToConstant: 40).isActive = true
        button.accessibilityIdentifier = "equipmentAudit.form.\(key)"
        values[key] = selected
        let titleFor: (String?) -> String = { value in
            value.flatMap { EquipmentAuditPresentation.dayLabel($0) }.map { "\($0) ▾" } ?? "Choose a date ▾"
        }
        button.setTitle(titleFor(selected), for: .normal)
        button.addAction(UIAction { [weak self, weak button] _ in
            guard let self = self else { return }
            self.view.endEditing(true)
            let sheet = EquipmentAuditDateSheet(title: title.replacingOccurrences(of: " *", with: ""), minimum: minimum,
                                                selected: self.values[key]) { ymd in
                self.values[key] = ymd
                self.clearError(key)
                button?.setTitle(titleFor(ymd), for: .normal)
            }
            self.present(sheet.inSheet(), animated: true)
        }, for: .touchUpInside)
        buttons[key] = button
        addGroup(key, [label(title), button, errorLabel(for: key)])
    }

    func setHidden(_ keys: [String], _ hidden: Bool) {
        for key in keys { groups[key]?.isHidden = hidden }
    }

    // MARK: Reading

    /// A choice, segment or date — nil until one is chosen.
    func value(_ key: String) -> String? { values[key] }

    func int(_ key: String) -> Int? { values[key].flatMap(Int.init) }

    func text(_ key: String) -> String {
        if let field = textFields[key] { return field.text ?? "" }
        return textViews[key]?.text ?? ""
    }

    func isShown(_ key: String) -> Bool { groups[key].map { !$0.isHidden } ?? false }

    // MARK: Submit

    @objc private func submitTapped() {
        view.endEditing(true)
        guard let request = makeRequest?(self, confirmed, operationId) else { return }
        showErrors([:], general: nil)
        submit.isEnabled = false
        submit.alpha = 0.6
        spinner.startAnimating()

        let finish: (Result<Outcome, EquipmentAuditFailure>) -> Void = { [weak self] result in
            guard let self = self else { return }
            self.spinner.stopAnimating()
            self.submit.isEnabled = true
            self.submit.alpha = 1
            switch result {
            case .success(let outcome):
                self.dismiss(animated: true) { self.onDone?(outcome) }
            case .failure(let failure):
                self.refused(failure)
            }
        }
        switch request {
        case .action(let command):
            api.perform(command) { result in finish(result.map { .action($0.0, $0.1) }) }
        case .close(let command):
            api.close(command) { result in finish(result.map { .closed($0.0, $0.1) }) }
        }
    }

    private func refused(_ failure: EquipmentAuditFailure) {
        // A refusal was not recorded: a corrected resubmit is a new request.
        if !failure.isOffline { operationId = EquipmentAuditCommands.newOperationId() }

        if let confirmation = confirmation, failure.code == confirmation.code, !confirmed {
            let alert = UIAlertController(title: title, message: failure.message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: confirmation.button, style: .default) { [weak self] _ in
                self?.confirmed = true
                self?.submitTapped()
            })
            present(alert, animated: true)
            return
        }
        if failure.isValidation {
            showErrors(failure.validationErrors, general: nil)
        } else if failure.isStale || failure.isAuditClosed || failure.code == "INVESTIGATION_NOT_OPEN" {
            close(message: failure.message)
        } else {
            showErrors([:], general: failure.message)
        }
    }

    private func showErrors(_ errors: [String: [String]], general: String?) {
        for (key, label) in errorLabels {
            let message = errors[key]?.first
            label.text = message
            label.isHidden = message == nil
        }
        // A message for a field this form does not show still reaches the employee.
        let stray = errors.first { errorLabels[$0.key] == nil || groups[$0.key]?.isHidden == true }?.value.first
        let text = general ?? stray
        generalError.text = text
        generalError.isHidden = text == nil
        if let first = errors.keys.compactMap({ errorLabels[$0] }).first(where: { !$0.isHidden }) ?? (text != nil ? generalError : nil) {
            scroll.scrollRectToVisible(first.convert(first.bounds, to: scroll).insetBy(dx: 0, dy: -60), animated: true)
        }
    }

    private func close(message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            let closed = self?.onClosedWithoutSaving
            self?.dismiss(animated: true) { closed?() }
        })
        present(alert, animated: true)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

/// A calendar in a small sheet: pick a day, Done.
final class EquipmentAuditDateSheet: UIViewController {
    private let picker = UIDatePicker()
    private let minimum: Date?
    private let selected: String?
    private let onPick: (String) -> Void

    init(title: String, minimum: Date?, selected: String?, onPick: @escaping (String) -> Void) {
        self.minimum = minimum
        self.selected = selected
        self.onPick = onPick
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func inSheet() -> UINavigationController {
        let nav = UINavigationController(rootViewController: self)
        nav.modalPresentationStyle = .pageSheet
        nav.overrideUserInterfaceStyle = .dark
        if let sheet = nav.sheetPresentationController { sheet.detents = [.medium(), .large()] }
        return nav
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = EquipmentAuditRowCell.Palette.page
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(done))
        navigationItem.rightBarButtonItem?.accessibilityIdentifier = "equipmentAudit.date.done"
        picker.datePickerMode = .date
        picker.preferredDatePickerStyle = .inline
        picker.minimumDate = minimum
        if let ymd = selected, let date = Self.parse(ymd) { picker.date = date }
        picker.accessibilityIdentifier = "equipmentAudit.date.picker"
        picker.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(picker)
        NSLayoutConstraint.activate([
            picker.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            picker.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            picker.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
        ])
    }

    private static func parse(_ ymd: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: ymd)
    }

    @objc private func cancel() { dismiss(animated: true) }

    @objc private func done() {
        let ymd = EquipmentAuditPresentation.ymd(picker.date)
        dismiss(animated: true) { [onPick] in onPick(ymd) }
    }
}

// MARK: - The audit's forms

extension EquipmentAuditFormViewController {

    private static let red = UIColor(red: 0xC2 / 255.0, green: 0x41 / 255.0, blue: 0x0C / 255.0, alpha: 1)

    private static func people(_ people: [EquipmentAuditPerson], me: Int?) -> [EquipmentAuditFormChoice] {
        var list = people
        if let me = me, let i = list.firstIndex(where: { $0.id == me }) { list.insert(list.remove(at: i), at: 0) }
        return list.map { EquipmentAuditFormChoice(value: String($0.id), title: $0.name ?? "", subtitle: $0.id == me ? "You" : nil) }
    }

    private static func choices(_ options: [EquipmentAuditOption]) -> [EquipmentAuditFormChoice] {
        options.map { EquipmentAuditFormChoice(value: $0.value, title: $0.label) }
    }

    private static let defaultLocationTypes = [EquipmentAuditOption(value: "store", label: "Store"),
                                               EquipmentAuditOption(value: "customer", label: "Customer Location"),
                                               EquipmentAuditOption(value: "off_site", label: "Off-Site")]

    /// Where it was found: store / customer / off-site, how that was established, notes.
    private func addWhereFound(place: EquipmentAuditObservationForm.Place, storeId: Int?, stores: [EquipmentAuditStore],
                               options: EquipmentAuditOptions?, methodTitle: String) {
        let types = options?.locationTypes.isEmpty == false ? options!.locationTypes : Self.defaultLocationTypes
        let apply: (String) -> Void = { [weak self] value in
            self?.setHidden(["observed_store_id"], value != "store")
            self?.setHidden(["observed_order_number"], value != "customer")
            self?.setHidden(["observed_detail"], value == "store")
        }
        addSegments("location_type", "Found At", choices: types.map { EquipmentAuditFormChoice(value: $0.value, title: Self.short($0.label)) },
                    selected: place.rawValue, onChange: apply)
        addChoice("observed_store_id", "Store *", choices: stores.map { EquipmentAuditFormChoice(value: String($0.id), title: $0.name) },
                  selected: storeId.map(String.init), placeholder: "Choose the store")
        addText("observed_order_number", "Order Number (if known)", keyboard: .numbersAndPunctuation)
        addText("observed_detail", "Where It Was Found", placeholder: "e.g. Smith Farm, 1 Fair Way — or the customer's name")
        addChoice("verification_method", methodTitle, choices: Self.choices(options?.verificationMethods ?? []), placeholder: "Choose how")
        apply(place.rawValue)
    }

    private static func short(_ label: String) -> String {
        label == "Customer Location" ? "Customer" : label
    }

    private func observationForm(place: EquipmentAuditObservationForm.Place) -> EquipmentAuditObservationForm {
        let chosen = EquipmentAuditObservationForm.Place(rawValue: value("location_type") ?? place.rawValue) ?? place
        var form = EquipmentAuditObservationForm(place: chosen, storeId: chosen == .store ? int("observed_store_id") : nil)
        if chosen == .customer { form.orderNumber = text("observed_order_number") }
        if chosen != .store { form.detail = text("observed_detail") }
        form.method = value("verification_method")
        return form
    }

    /// Found somewhere Kabba does not show (or a deliberate observation): recorded,
    /// never moved. `confirmed` when the employee already confirmed the discrepancy.
    static func whereFound(audit: String, row: EquipmentAuditRow, board: EquipmentAuditBoard, place: EquipmentAuditObservationForm.Place,
                           storeId: Int?, verifiedBy: EquipmentAuditPerson, confirmed: Bool, api: EquipmentAuditAPI) -> EquipmentAuditFormViewController {
        let form = EquipmentAuditFormViewController(title: "Where It Was Found", submitTitle: "Record Where It Was Found", confirmed: confirmed, api: api)
        form.addInfo("\(row.equipment.name) · \(row.equipment.equipmentId)", size: 16, bold: true)
        form.addInfo("Kabba shows: \(row.system.label)\nVerified By: \(verifiedBy.name ?? "")")
        form.addInfo("If it is not where Kabba shows it, it is recorded as Verified — Discrepancy. Nothing in Kabba changes — location, status, rental and billing stay as they are. Move it in Equipment if it should be moved.",
                     color: UIColor(red: 0xF5 / 255.0, green: 0xC5 / 255.0, blue: 0x18 / 255.0, alpha: 1), id: "equipmentAudit.form.notice")
        form.addWhereFound(place: place, storeId: storeId, stores: board.stores, options: board.options, methodTitle: "How Was This Established?")
        form.addText("notes", "Notes", multiline: true)
        form.confirmation = (code: "DISCREPANCY_CONFIRMATION_REQUIRED", button: "Record as Verified — Discrepancy")
        form.makeRequest = { f, confirmed, operationId in
            var observation = f.observationForm(place: place)
            observation.notes = f.text("notes")
            return .action(EquipmentAuditCommands.observe(audit: audit, row: row, form: observation, confirmDiscrepancy: confirmed,
                                                          performedBy: verifiedBy.id, operationId: operationId))
        }
        return form
    }

    /// Move to Unresolved — or document an Unresolved unit from before investigations.
    static func moveToUnresolved(audit: String, row: EquipmentAuditRow, board: EquipmentAuditBoard, seenAtStoreId: Int?,
                                 verifiedBy: EquipmentAuditPerson, adopting: Bool, api: EquipmentAuditAPI) -> EquipmentAuditFormViewController {
        let form = EquipmentAuditFormViewController(title: adopting ? "Open Investigation" : "Move to Unresolved",
                                                    submitTitle: adopting ? "Open Investigation" : "Move to Unresolved",
                                                    submitColor: Self.red, api: api)
        form.addInfo("\(row.equipment.name) · \(row.equipment.equipmentId)", size: 16, bold: true)
        form.addInfo("Kabba shows: \(row.system.label)\nRecorded By: \(verifiedBy.name ?? "")")
        form.addInfo(adopting
            ? "This unit was marked Unresolved before investigations existed. Document it now: a Task Manager task is created for the responsible employee."
            : "\(row.equipment.equipmentId) moves to Unresolved and a Task Manager task is created for the responsible employee. Nothing else in Kabba changes. The audit cannot be completed or closed incomplete until the investigation is resolved.",
            color: EquipmentAuditRowCell.Palette.amber, id: "equipmentAudit.form.notice")
        form.addChoice("reason", "Reason *", choices: Self.choices(board.options?.unresolvedReasons ?? []), placeholder: "Choose the reason")
        form.addText("notes", "Circumstances *", multiline: true)
        form.addText("attempted", "What Has Already Been Checked or Attempted *", multiline: true)
        form.addText("follow_up_actions", "Follow-Up Actions Required *", multiline: true)
        form.addChoice("responsible_employee_id", "Responsible Employee *", choices: Self.people(board.employees, me: board.me.isEmployee ? board.me.id : nil),
                       placeholder: "Choose the employee")
        form.addDate("due_date", "Investigation Due Date *", minimum: Calendar.current.startOfDay(for: Date()))
        var seen = [EquipmentAuditFormChoice(value: "", title: "Not seen")]
        seen += board.stores.map { EquipmentAuditFormChoice(value: String($0.id), title: $0.name) }
        form.addChoice("observed_store_id", "Seen At (optional)", choices: seen, selected: seenAtStoreId.map(String.init) ?? "")
        form.makeRequest = { f, _, operationId in
            var details = EquipmentAuditUnresolvedForm()
            details.reason = f.value("reason")
            details.circumstances = f.text("notes")
            details.attempted = f.text("attempted")
            details.followUpActions = f.text("follow_up_actions")
            details.responsibleId = f.int("responsible_employee_id")
            details.dueDate = f.value("due_date")
            details.seenAtStoreId = f.int("observed_store_id")
            return .action(EquipmentAuditCommands.moveToUnresolved(audit: audit, row: row, form: details, performedBy: verifiedBy.id, operationId: operationId))
        }
        return form
    }

    static func resolve(audit: String, investigation i: EquipmentAuditInvestigation, me: EquipmentAuditMe?, api: EquipmentAuditAPI) -> EquipmentAuditFormViewController {
        let form = EquipmentAuditFormViewController(title: "Resolve Investigation", submitTitle: "Resolve Investigation", api: api)
        form.addInfo("\(i.equipment.name ?? "") · \(i.equipment.equipmentId ?? "") · \(i.reference)", size: 16, bold: true)
        form.addInfo("Kabba shows: \(i.current?.locationLabel ?? "—")")
        form.addInfo("Resolving records where it was found and completes its Task Manager task. Kabba is not changed — if it is not where Kabba shows it, it is recorded as Verified — Discrepancy.",
                     color: EquipmentAuditRowCell.Palette.amber, id: "equipmentAudit.form.notice")
        let place: EquipmentAuditObservationForm.Place = i.current?.kind == "customer_rentals" ? .customer : (i.current?.kind == "off_site" ? .offSite : .store)
        form.addWhereFound(place: place, storeId: i.current?.storeId, stores: i.stores, options: i.options, methodTitle: "How Was This Established? *")
        form.addText("findings", "Findings *", multiline: true)
        let mine = me.flatMap { $0.isEmployee ? $0.id : nil }
        form.addChoice("performed_by", "Confirmed By *", choices: Self.people(i.employees, me: mine), selected: mine.map(String.init),
                       placeholder: "Choose the employee")
        form.makeRequest = { f, _, operationId in
            guard let expected = i.current?.expectedKey else { return nil }
            let by = f.int("performed_by") ?? 0
            return .action(EquipmentAuditCommands.resolveInvestigation(audit: audit, investigation: i.id, expectedKey: expected,
                                                                       form: f.observationForm(place: place), findings: f.text("findings"),
                                                                       confirmedBy: by, operationId: operationId))
        }
        return form
    }

    static func addEntry(audit: String, investigation i: EquipmentAuditInvestigation, me: EquipmentAuditMe?, api: EquipmentAuditAPI) -> EquipmentAuditFormViewController {
        let form = EquipmentAuditFormViewController(title: "Add to Investigation", submitTitle: "Add to Investigation", api: api)
        form.addInfo("\(i.equipment.equipmentId ?? "") · \(i.reference)", size: 16, bold: true)
        form.addChoice("kind", "Entry *", choices: Self.choices(i.entryKinds), selected: i.entryKinds.first { $0.value == "investigation_action" }?.value,
                       placeholder: "Choose")
        form.addText("notes", "Details *", multiline: true)
        let mine = me.flatMap { $0.isEmployee ? $0.id : nil }
        form.addChoice("performed_by", "Recorded By *", choices: Self.people(i.employees, me: mine), selected: mine.map(String.init),
                       placeholder: "Choose the employee")
        form.makeRequest = { f, _, operationId in
            .action(EquipmentAuditCommands.addInvestigationEntry(audit: audit, investigation: i.id, kind: f.value("kind") ?? "",
                                                                 text: f.text("notes"), performedBy: f.int("performed_by") ?? 0, operationId: operationId))
        }
        return form
    }

    static func reassign(audit: String, investigation i: EquipmentAuditInvestigation, api: EquipmentAuditAPI) -> EquipmentAuditFormViewController {
        let form = EquipmentAuditFormViewController(title: "Reassign Investigation", submitTitle: "Reassign", api: api)
        form.addInfo("\(i.equipment.equipmentId ?? "") · \(i.reference)", size: 16, bold: true)
        form.addInfo("Currently: \(i.responsible?.name ?? "unassigned")\(i.dueDate.flatMap { EquipmentAuditPresentation.dayLabel($0) }.map { " · due \($0)" } ?? ""). The Task Manager task follows the new assignment.")
        form.addChoice("responsible_employee_id", "Responsible Employee *", choices: Self.people(i.employees, me: nil),
                       selected: i.responsible.map { String($0.id) }, placeholder: "Choose the employee")
        form.addDate("due_date", "Due Date", minimum: Calendar.current.startOfDay(for: Date()), selected: i.dueDate)
        form.addText("reason", "Reason for the Reassignment *", multiline: true)
        form.makeRequest = { f, _, operationId in
            .action(EquipmentAuditCommands.reassignInvestigation(audit: audit, investigation: i.id, responsibleId: f.int("responsible_employee_id") ?? 0,
                                                                 dueDate: f.value("due_date"), reason: f.text("reason"), operationId: operationId))
        }
        return form
    }

    /// Complete Audit / Close Incomplete — the closure the server just allowed, confirmed.
    static func close(audit: EquipmentAuditHeader, incomplete: Bool, closure: EquipmentAuditClosure, me: EquipmentAuditMe, api: EquipmentAuditAPI) -> EquipmentAuditFormViewController {
        let form = EquipmentAuditFormViewController(title: incomplete ? "Close Incomplete" : "Complete Audit",
                                                    submitTitle: incomplete ? "Close Incomplete" : "Complete Audit",
                                                    submitColor: incomplete ? EquipmentAuditRowCell.Palette.amber : nil, api: api)
        let s = closure.summary
        form.addInfo(EquipmentAuditPresentation.auditTitle(audit), size: 16, bold: true)
        form.addInfo("\(s.verified) of \(s.total) Verified (\(EquipmentAuditPresentation.percentageLabel(s)))"
            + ((s.discrepancies ?? 0) > 0 ? " · \(s.discrepancies!) \(s.discrepancies == 1 ? "Discrepancy" : "Discrepancies")" : ""),
            id: "equipmentAudit.form.closureSummary")
        if incomplete {
            let units = closure.needsVerification.map { "• \($0.equipmentName ?? "") — \($0.equipmentId ?? "") (\($0.section ?? ""))" }
            form.addInfo("The audit is archived as Closed — Incomplete with the work recorded so far, and a fresh audit can start. "
                + "\(units.count) \(units.count == 1 ? "unit was" : "units were") not verified:\n" + units.joined(separator: "\n"),
                color: EquipmentAuditRowCell.Palette.amber, id: "equipmentAudit.form.notice")
        } else {
            form.addInfo("Every unit is verified. The results are frozen in the audit history.", color: EquipmentAuditRowCell.Palette.greenText,
                         id: "equipmentAudit.form.notice")
        }
        let mine = me.isEmployee ? me.id : nil
        form.addChoice("performed_by", incomplete ? "Closed By *" : "Completed By *", choices: Self.people(closure.employees, me: mine),
                       selected: mine.map(String.init), placeholder: "Choose the employee")
        form.addText("notes", "Notes", multiline: true)
        form.makeRequest = { f, _, operationId in
            let by = f.int("performed_by") ?? 0
            let notes = f.text("notes")
            return .close(incomplete
                ? EquipmentAuditCommands.closeIncomplete(audit: audit.uniqueId, closedBy: by, notes: notes, operationId: operationId)
                : EquipmentAuditCommands.complete(audit: audit.uniqueId, closedBy: by, notes: notes, operationId: operationId))
        }
        return form
    }
}
