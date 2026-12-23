//
//  DamagePlanActionViews.swift
//  RentnKing — Equipment, Damages (1.0.35)
//
//  The ordered action plan: the list on the Action plan form, one action's own page, and the
//  numbered lines on the machine's page. An action is a plan item. Saving the plan does nothing
//  else; "Open action" opens the existing flow (Report Damage, Manual Dispatch, Inventory
//  Transfer, billing on the web, Document part) and only that flow's own save does anything.
//

import UIKit

enum DamagePlanActionLook {
    static func tone(_ status: String) -> LightTone {
        switch status {
        case DamagePlanActionList.completed: return .green
        case DamagePlanActionList.inProgress: return .blue
        default: return .amber
        }
    }

    static func statusLabel(_ action: DamagePlanAction, _ catalog: DamagePlanActionCatalog?) -> String {
        action.statusLabel ?? catalog?.statusLabel(action.status) ?? action.status.replacingOccurrences(of: "_", with: " ").capitalized
    }

    /// One numbered action: its words, its status, and Open action when it opens something.
    static func line(_ action: DamagePlanAction, number: Int, catalog: DamagePlanActionCatalog?, identifier: String,
                     open: (() -> Void)?, trailing: [UIView] = []) -> UIView {
        let box = UIStackView.light(spacing: 4)
        box.accessibilityIdentifier = identifier
        let title = UILabel.light("\(number). \(action.label)", size: 14, weight: .bold)
        title.accessibilityIdentifier = "\(identifier).title"
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if trailing.isEmpty {
            box.addArrangedSubview(title)
        } else {
            let ends = UIStackView(arrangedSubviews: trailing)
            ends.spacing = 6
            ends.setContentHuggingPriority(.required, for: .horizontal)
            box.addArrangedSubview(LightSplitLine(title, ends, sideBySide: .top))
        }
        if let detail = action.detail, !detail.isEmpty {
            box.addArrangedSubview(UILabel.light(detail, size: 12, color: LightTheme.secondaryText))
        }
        let badge = LightBadge(statusLabel(action, catalog), tone: tone(action.status))
        badge.accessibilityIdentifier = "\(identifier).status"
        if let open {
            let button = LightButton("Open action ›", style: .outline, size: 13, identifier: "\(identifier).open", action: open)
            button.accessibilityHint = "Opens the existing screen for this action. Nothing is done until you save there."
            let row = UIStackView(arrangedSubviews: [badge, UIView(), button])
            row.alignment = .center
            row.spacing = 8
            box.addArrangedSubview(row)
        } else {
            let row = UIStackView(arrangedSubviews: [badge, UIView()])
            row.alignment = .center
            box.addArrangedSubview(row)
        }
        return box
    }
}

// MARK: - The list on the Action plan form

final class DamagePlanActionsBox: UIView {

    private(set) var list: DamagePlanActionList
    private let catalog: DamagePlanActionCatalog
    private weak var host: UIViewController?
    private let canOpen: (DamagePlanAction) -> Bool
    private let open: (DamagePlanAction) -> Void
    private let changed: (DamagePlanActionList) -> Void
    private let card = LightCard("Next actions")
    private let rows = UIStackView.light(spacing: 0)
    private var problem: UILabel?

    init(_ list: DamagePlanActionList, catalog: DamagePlanActionCatalog, host: UIViewController,
         canOpen: @escaping (DamagePlanAction) -> Bool, open: @escaping (DamagePlanAction) -> Void,
         changed: @escaping (DamagePlanActionList) -> Void) {
        self.list = list
        self.catalog = catalog
        self.host = host
        self.canOpen = canOpen
        self.open = open
        self.changed = changed
        super.init(frame: .zero)
        accessibilityIdentifier = "damage.plan.actions"
        card.pin(to: self)
        card.add(UILabel.light("Actions are planned, not done, when the plan is saved. Use Up and Down to set the order.", size: 12, color: LightTheme.secondaryText))
        card.add(rows)
        render()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(problem words: String?) {
        problem?.removeFromSuperview()
        problem = nil
        guard let words else { return }
        let label = UILabel.light(words, size: 13, weight: .medium, color: LightTone.red.foreground)
        label.accessibilityIdentifier = "damage.plan.actions.problem"
        problem = label
        card.add(label)
        UIAccessibility.post(notification: .layoutChanged, argument: label)
    }

    private func render() {
        rows.removeAllArranged()
        if list.rows.isEmpty {
            rows.addArrangedSubview(UILabel.light("No actions yet. Add what happens next.", size: 14, color: LightTheme.secondaryText))
        }
        for (index, action) in list.rows.enumerated() {
            let line = UIView()
            line.backgroundColor = LightTheme.divider
            line.heightAnchor.constraint(equalToConstant: 1).isActive = true
            rows.addArrangedSubview(line)
            rows.setCustomSpacing(10, after: line)
            let id = "damage.plan.action.\(index)"
            let up = LightButton("↑", size: 13, identifier: "\(id).up") { [weak self] in self?.move(index, by: -1) }
            up.accessibilityLabel = "Move up"
            up.isEnabled = index > 0
            let down = LightButton("↓", size: 13, identifier: "\(id).down") { [weak self] in self?.move(index, by: 1) }
            down.accessibilityLabel = "Move down"
            down.isEnabled = index < list.rows.count - 1
            let edit = LightButton("Edit", size: 13, identifier: "\(id).edit") { [weak self] in self?.edit(index) }
            edit.accessibilityLabel = "Edit action \(index + 1)"
            let view = DamagePlanActionLook.line(action, number: index + 1, catalog: catalog, identifier: id,
                                                 open: canOpen(action) ? { [weak self] in self?.open(action) } : nil, trailing: [up, down, edit])
            rows.addArrangedSubview(view)
            rows.setCustomSpacing(10, after: view)
        }
        let add = LightButton("＋ Add next action", style: .tinted, identifier: "damage.plan.add") { [weak self] in self?.edit(nil) }
        add.isEnabled = !list.isFull
        rows.addArrangedSubview(add)
        if list.isFull { rows.addArrangedSubview(UILabel.light("A plan holds \(list.max) actions at most.", size: 12, color: LightTheme.secondaryText)) }
    }

    private func move(_ index: Int, by step: Int) {
        list.move(from: index, to: index + step)
        render()
        changed(list)
        UIAccessibility.post(notification: .announcement, argument: "Moved to \(index + step + 1)")
    }

    private func edit(_ index: Int?) {
        guard let host else { return }
        show(problem: nil)
        let action = index.map { list.rows[$0] }
        let page = DamagePlanActionEditorViewController(action, keep: index.map { list.keeps($0) } ?? false, catalog: catalog, number: (index ?? list.rows.count) + 1,
            onDone: { [weak self] edited, keep in
                guard let self else { return }
                var list = self.list
                let at: Int
                if let index {
                    at = index
                } else {
                    list.add(edited.kind, label: edited.label)
                    at = list.rows.count - 1
                }
                let label = self.catalog.kind(edited.kind)?.label ?? edited.label
                list.setKind(edited.kind, label: label, at: at)
                if edited.isOther { list.setLabel(edited.label, at: at) }
                list.setDetail(edited.detail ?? "", at: at)
                list.setStatus(edited.status, label: self.catalog.statusLabel(edited.status), at: at)
                list.setKeep(keep, at: at)
                self.list = list
                self.render()
                self.changed(list)
            },
            onRemove: index.map { at in { [weak self] in
                guard let self else { return }
                self.list.remove(at: at)
                self.render()
                self.changed(self.list)
            } })
        host.navigationController?.pushViewController(page, animated: true)
    }
}

// MARK: - One action

final class DamagePlanActionEditorViewController: LightPageViewController {

    private let catalog: DamagePlanActionCatalog
    private var action: DamagePlanAction
    private let isNew: Bool
    private var keep: Bool
    private let onDone: (DamagePlanAction, Bool) -> Void
    private let onRemove: (() -> Void)?
    private var isDone = false
    private let atStart: DamagePlanAction

    private var kindSelect: LightSelect!
    private var statusSelect: LightSelect!
    private var savedSelect: LightSelect?
    private let opens = UILabel.light("", size: 12, color: LightTheme.secondaryText)
    private let label = LightTextField(placeholder: "What is it?", identifier: "damage.plan.action.label")
    private let detail = LightTextField(placeholder: "Optional: where, which part, who", identifier: "damage.plan.action.detail")
    private let keepSwitch = UISwitch()
    private var labelField: LightField!
    private var savedField: LightField?
    private var keepRow: UIView!

    init(_ action: DamagePlanAction?, keep: Bool, catalog: DamagePlanActionCatalog, number: Int,
         onDone: @escaping (DamagePlanAction, Bool) -> Void, onRemove: (() -> Void)?) {
        self.catalog = catalog
        self.isNew = action == nil
        let first = catalog.kinds.first
        self.action = action ?? DamagePlanAction(kind: first?.code ?? DamagePlanActionKind.other.rawValue, label: first?.label ?? "")
        self.atStart = self.action
        self.keep = keep
        self.onDone = onDone
        self.onRemove = onRemove
        super.init(title: action == nil ? "Add next action" : "Action \(number)")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var hasUnsavedWork: Bool { !isDone && current() != atStart }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 12
        scroll.accessibilityIdentifier = "damage.plan.action.page"
        kindSelect = LightSelect("", name: "Next action", identifier: "damage.plan.action.kind") { [weak self] in self?.chooseKind() }
        stack.addArrangedSubview(LightField("Next action", kindSelect))
        opens.accessibilityIdentifier = "damage.plan.action.opens"
        stack.addArrangedSubview(opens)

        label.text = action.isOther ? action.label : ""
        labelField = LightField("What is it?", label)
        stack.addArrangedSubview(labelField)
        if let saved = catalog.saved, !saved.isEmpty {
            let select = LightSelect("Choose saved wording", name: "Saved wording", identifier: "damage.plan.action.saved") { [weak self] in self?.chooseSaved() }
            select.set("Choose saved wording", placeholder: true)
            savedSelect = select
            savedField = LightField("Company list", select)
            stack.addArrangedSubview(savedField!)
        }
        keepSwitch.isOn = keep
        keepSwitch.accessibilityIdentifier = "damage.plan.action.keep"
        keepSwitch.onTintColor = LightTheme.teal
        let keepWords = UILabel.light("Save to the company list for next time", size: 14)
        keepSwitch.accessibilityLabel = keepWords.text
        keepRow = LightSplitLine(keepWords, keepSwitch, sideBySide: .center)
        stack.addArrangedSubview(keepRow)

        detail.text = action.detail
        stack.addArrangedSubview(LightField("Detail", detail))

        statusSelect = LightSelect("", name: "Status", identifier: "damage.plan.action.status") { [weak self] in self?.chooseStatus() }
        stack.addArrangedSubview(LightField("Status", statusSelect))
        stack.addArrangedSubview(UILabel.light("No assignee or date per action: the plan's accountable employee and follow-up date cover the whole plan.", size: 12, color: LightTheme.secondaryText))

        stack.addArrangedSubview(LightButton(isNew ? "Add action" : "Done", style: .primary, identifier: "damage.plan.action.done") { [weak self] in self?.done() })
        if let onRemove {
            stack.addArrangedSubview(LightButton("Remove action", style: .outline, identifier: "damage.plan.action.remove") { [weak self] in
                guard let self else { return }
                LightAlert.show(on: self, title: "Remove this action?", message: "It leaves the plan when the plan is saved.", actions: [
                    .init(title: "Cancel", style: .cancel),
                    .init(title: "Remove") { [weak self] in
                        self?.isDone = true
                        onRemove()
                        self?.leave()
                    },
                ])
            })
        }
        stack.addArrangedSubview(LightButton("Cancel", identifier: "damage.plan.action.cancel") { [weak self] in self?.goBack() })
        show()
    }

    private func current() -> DamagePlanAction {
        var now = action
        if now.isOther { now.label = label.value }
        now.detail = detail.value.isEmpty ? nil : detail.value
        return now
    }

    private func show() {
        let kind = catalog.kind(action.kind)
        kindSelect.set(kind?.label ?? action.label)
        opens.text = kind?.opens
        opens.isHidden = (kind?.opens ?? "").isEmpty
        labelField.isHidden = !action.isOther
        savedField?.isHidden = !action.isOther
        keepRow.isHidden = !action.isOther
        statusSelect.set(catalog.statusLabel(action.status))
    }

    private func chooseKind() {
        view.endEditing(true)
        LightPicker.present(from: self, title: "Next action", items: catalog.kinds.map { LightPickerItem(title: $0.label, detail: $0.opens) },
                            selected: catalog.kinds.firstIndex { $0.code == action.kind }) { [weak self] index in
            guard let self else { return }
            let kind = self.catalog.kinds[index]
            guard kind.code != self.action.kind else { return }
            self.action.kind = kind.code
            self.action.label = kind.code == DamagePlanActionKind.other.rawValue ? "" : kind.label
            self.action.legacy = nil
            if self.action.isOther { self.label.text = "" }
            self.show()
        }
    }

    private func chooseSaved() {
        guard let saved = catalog.saved, !saved.isEmpty else { return }
        view.endEditing(true)
        LightPicker.present(from: self, title: "Company list", items: saved.map { LightPickerItem(title: $0.label) }, selected: nil) { [weak self] index in
            self?.label.text = saved[index].label
            self?.labelField.show(problem: nil)
        }
    }

    private func chooseStatus() {
        view.endEditing(true)
        LightPicker.present(from: self, title: "Status", items: catalog.statuses.map { LightPickerItem(title: $0.label) },
                            selected: catalog.statuses.firstIndex { $0.code == action.status }) { [weak self] index in
            guard let self else { return }
            self.action.status = self.catalog.statuses[index].code
            self.action.statusLabel = self.catalog.statuses[index].label
            self.show()
        }
    }

    private func done() {
        view.endEditing(true)
        labelField.show(problem: nil)
        let now = current()
        if now.isOther, now.label.isEmpty { return showProblem("Say what the action is.", at: labelField) }
        if now.isOther, now.label.count > DamagePlanActionList.labelMax {
            return showProblem("Keep it to \(DamagePlanActionList.labelMax) characters; put the rest in Detail.", at: labelField)
        }
        isDone = true
        onDone(now, now.isOther && keepSwitch.isOn)
        leave()
    }
}
