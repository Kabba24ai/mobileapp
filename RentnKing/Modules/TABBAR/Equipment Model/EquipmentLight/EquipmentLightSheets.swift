//
//  EquipmentLightSheets.swift
//  RentnKing — Equipment, light look (2026-12-18)
//
//  What opens over a light Equipment screen: a list to choose from, a date, an alert,
//  and the wait sign. They lie over the screen instead of replacing it, so the header
//  and the status bar stay as they are.
//

import UIKit

struct LightPickerItem: Equatable {
    let title: String
    var detail: String? = nil
    var isEnabled = true
}

// MARK: - A panel from the bottom

/// Dims the screen and slides a light panel up. Tapping outside closes it.
class LightPanelViewController: UIViewController {

    let panel = UIView()
    let content = UIStackView.light(spacing: 10)
    private let dim = UIControl()
    private let heading: String
    private let doneTitle: String?

    init(title: String, done: String?) {
        heading = title
        doneTitle = done
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
        overrideUserInterfaceStyle = .light
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        dim.pin(to: view)
        dim.addTarget(self, action: #selector(close), for: .touchUpInside)
        dim.isAccessibilityElement = false

        panel.backgroundColor = LightTheme.card
        panel.layer.cornerRadius = 16
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.accessibilityViewIsModal = true
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)

        let cancel = LightButton("Cancel", style: .quiet, identifier: "equipment.panel.cancel") { [weak self] in self?.close() }
        let title = UILabel.light(heading, size: 16, weight: .bold)
        title.textAlignment = .center
        title.accessibilityTraits = .header
        let done: UIView = doneTitle.map { LightButton($0, style: .quiet, identifier: "equipment.panel.done") { [weak self] in self?.done() } } ?? UIView()
        for button in [cancel, done] {
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        let header = UIStackView.light([cancel, title, done], axis: .horizontal, spacing: 4, alignment: .center)
        done.widthAnchor.constraint(equalTo: cancel.widthAnchor).isActive = true
        let all = UIStackView.light([header, content], spacing: 6)
        all.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(all)

        let width = panel.widthAnchor.constraint(equalTo: view.widthAnchor)
        width.priority = .init(999)
        NSLayoutConstraint.activate([
            width, panel.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
            panel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            panel.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            all.topAnchor.constraint(equalTo: panel.topAnchor, constant: 8),
            all.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 10),
            all.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -10),
            all.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -10),
        ])
    }

    @objc func close() { dismiss(animated: true) }
    func done() { close() }
    override func accessibilityPerformEscape() -> Bool { close(); return true }
}

// MARK: - Choose one

final class LightPicker: LightPanelViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {

    private let items: [LightPickerItem]
    private let selected: Int?
    private let onPick: (Int) -> Void
    private var shown: [Int]
    private let table = UITableView(frame: .zero, style: .plain)
    private let search = LightSearchField()
    private var height: NSLayoutConstraint!

    /// Same contract as the app's `actionPicker`: the index of the chosen row, or no call at all.
    @discardableResult
    static func present(from controller: UIViewController, title: String, items: [LightPickerItem], selected: Int?, onPick: @escaping (Int) -> Void) -> LightPicker {
        let picker = LightPicker(title: title, items: items, selected: selected, onPick: onPick)
        controller.present(picker, animated: true)
        return picker
    }

    private init(title: String, items: [LightPickerItem], selected: Int?, onPick: @escaping (Int) -> Void) {
        self.items = items
        self.selected = selected
        self.onPick = onPick
        shown = Array(items.indices)
        super.init(title: title, done: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        if items.count > 12 {
            let hint = "Search this list"
            search.attributedPlaceholder = NSAttributedString(string: hint, attributes: [.foregroundColor: LightTheme.secondaryText])
            search.accessibilityLabel = hint
            search.accessibilityIdentifier = "equipment.picker.search"
            search.addTarget(self, action: #selector(filter), for: .editingChanged)
            search.delegate = self
            content.addArrangedSubview(search)
        }
        table.dataSource = self
        table.delegate = self
        table.backgroundColor = LightTheme.card
        table.separatorColor = LightTheme.divider
        table.separatorInset = .zero
        table.keyboardDismissMode = .onDrag
        table.accessibilityIdentifier = "equipment.picker"
        table.register(UITableViewCell.self, forCellReuseIdentifier: "choice")
        if #available(iOS 15.0, *) { table.sectionHeaderTopPadding = 0 }
        content.addArrangedSubview(table)
        height = table.heightAnchor.constraint(equalToConstant: CGFloat(max(items.count, 2)) * 54)
        height.priority = .defaultHigh
        height.isActive = true
    }

    /// As high as its rows, up to 60% of the screen; a search does not make it jump.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard shown.count == items.count else { return }
        let wanted = min(max(table.contentSize.height, 2 * 54), view.bounds.height * 0.6)
        if abs(height.constant - wanted) > 1 { height.constant = wanted }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let selected, let row = shown.firstIndex(of: selected) {
            table.scrollToRow(at: IndexPath(row: row, section: 0), at: .middle, animated: false)
        }
    }

    @objc private func filter() {
        let term = (search.text ?? "").trimmingCharacters(in: .whitespaces)
        shown = items.indices.filter { term.isEmpty || items[$0].title.localizedCaseInsensitiveContains(term) || (items[$0].detail ?? "").localizedCaseInsensitiveContains(term) }
        table.reloadData()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool { textField.resignFirstResponder() }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "choice", for: indexPath)
        let item = items[shown[indexPath.row]], isSelected = shown[indexPath.row] == selected
        var look = UIListContentConfiguration.subtitleCell()
        look.text = item.title
        look.textProperties.font = LightFont.font(16, isSelected ? .bold : .regular)
        look.textProperties.color = item.isEnabled ? LightTheme.text : LightTheme.secondaryText
        look.secondaryText = item.detail
        look.secondaryTextProperties.font = LightFont.font(12)
        look.secondaryTextProperties.color = LightTheme.secondaryText
        look.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 12, leading: 8, bottom: 12, trailing: 8)
        cell.contentConfiguration = look
        cell.backgroundColor = LightTheme.card
        cell.tintColor = LightTheme.teal
        cell.accessoryType = isSelected ? .checkmark : .none
        cell.accessibilityLabel = [item.title, item.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        cell.accessibilityTraits = isSelected ? [.button, .selected] : .button
        if !item.isEnabled { cell.accessibilityTraits.insert(.notEnabled) }
        return cell
    }

    func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool { items[shown[indexPath.row]].isEnabled }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let index = shown[indexPath.row]
        guard items[index].isEnabled else { return }
        dismiss(animated: true) { [onPick] in onPick(index) }
    }
}

// MARK: - Choose a date

final class LightDatePicker: LightPanelViewController {

    private let picker = UIDatePicker()
    private let onPick: (Date) -> Void

    static func present(from controller: UIViewController, title: String, date: Date?, minimum: Date?, onPick: @escaping (Date) -> Void) {
        let sheet = LightDatePicker(title: title, onPick: onPick)
        sheet.picker.datePickerMode = .date
        sheet.picker.preferredDatePickerStyle = .inline
        sheet.picker.minimumDate = minimum
        sheet.picker.date = date ?? Date()
        sheet.picker.tintColor = LightTheme.teal
        controller.present(sheet, animated: true)
    }

    private init(title: String, onPick: @escaping (Date) -> Void) {
        self.onPick = onPick
        super.init(title: title, done: "Done")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        content.addArrangedSubview(picker)
    }

    override func done() {
        let date = picker.date
        dismiss(animated: true) { [onPick] in onPick(date) }
    }
}

// MARK: - Alerts and waiting

enum LightAlert {

    struct Action {
        let title: String
        var style: UIAlertAction.Style = .default
        var run: () -> Void = {}
    }

    static func show(on controller: UIViewController, title: String? = nil, message: String, actions: [Action] = [Action(title: "OK")]) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.overrideUserInterfaceStyle = .light
        alert.view.tintColor = LightTheme.teal
        for action in actions { alert.addAction(UIAlertAction(title: action.title, style: action.style) { _ in action.run() }) }
        controller.present(alert, animated: true)
    }
}

/// The wait sign of a light screen. It covers only that screen's own content, never the app.
final class LightSpinner: UIView {

    static func show(on view: UIView, _ text: String, covering: Bool = false) {
        hide(on: view)
        let spinner = LightSpinner(text)
        spinner.backgroundColor = covering ? LightTheme.page.withAlphaComponent(0.75) : .clear
        spinner.isUserInteractionEnabled = covering
        spinner.accessibilityViewIsModal = covering
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            spinner.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor),
            spinner.heightAnchor.constraint(equalTo: view.safeAreaLayoutGuide.heightAnchor),
        ])
    }

    static func hide(on view: UIView) { view.subviews.filter { $0 is LightSpinner }.forEach { $0.removeFromSuperview() } }

    private init(_ text: String) {
        super.init(frame: .zero)
        let wheel = UIActivityIndicatorView(style: .medium)
        wheel.color = LightTheme.teal
        wheel.startAnimating()
        let label = UILabel.light(text, size: 14, weight: .medium, color: LightTheme.secondaryText)
        label.textAlignment = .center
        let stack = UIStackView.light([wheel, label], spacing: 8, alignment: .center)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo: centerXAnchor), stack.centerYAnchor.constraint(equalTo: centerYAnchor),
                                     stack.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -40)])
        accessibilityIdentifier = "equipment.loading"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
