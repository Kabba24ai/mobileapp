//
//  EquipmentListViews.swift
//  RentnKing — Equipment, light look (2026-12-18)
//
//  The parts of the Equipment list: one card per machine, and what stands above the
//  cards (search, filters, and the choices of each mode).
//

import UIKit

// MARK: - One machine

struct EquipmentCard: Equatable {

    struct Badge: Equatable {
        let text: String
        let tone: LightTone
    }

    var code: String
    /// Beside the ID, at the right.
    var date: String? = nil
    var name: String
    var detail: String
    var badges: [Badge]
    /// "Customer Billing Needed", for people who may see billing.
    var billing: String? = nil
    var note: String? = nil

    var spoken: String {
        ([code, name, detail] + badges.map(\.text) + [billing, note, date].compactMap { $0 }).filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

final class EquipmentCardCell: UITableViewCell {

    static let reuse = "EquipmentCardCell"

    private let card = UIView()
    private let code = UILabel.light(size: 12, weight: .medium, color: LightTheme.secondaryText)
    private let date = UILabel.light(size: 12, color: LightTheme.secondaryText)
    private let name = UILabel.light(size: 15, weight: .bold)
    private let detail = UILabel.light(size: 12, color: LightTheme.secondaryText)
    private let note = UILabel.light(size: 12, color: LightTheme.text)
    private let badges = LightBadgeFlow()
    private let first: LightSplitLine

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        first = LightSplitLine(code, date, sideBySide: .firstBaseline)
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        contentView.backgroundColor = .clear
        card.backgroundColor = LightTheme.card
        card.layer.cornerRadius = LightTheme.cornerRadius
        card.layer.borderWidth = 1
        card.layer.borderColor = LightTheme.divider.cgColor
        card.pin(to: contentView, insets: UIEdgeInsets(top: 0, left: LightTheme.margin, bottom: 8, right: LightTheme.margin))

        code.setContentHuggingPriority(.defaultLow, for: .horizontal)
        date.setContentHuggingPriority(.required, for: .horizontal)
        let words = UIStackView.light([first, name, detail, badges, note], spacing: 3)
        words.setCustomSpacing(6, after: detail)
        words.setCustomSpacing(6, after: badges)
        let chevron = UIImageView(image: UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
        chevron.tintColor = LightTheme.secondaryText
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
        UIStackView.light([words, chevron], axis: .horizontal, spacing: 8, alignment: .center).pin(to: card, insets: UIEdgeInsets(top: 13, left: 13, bottom: 13, right: 13))
        isAccessibilityElement = true
        accessibilityTraits = .button
        chevronWidth = chevron.intrinsicContentSize.width
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var chevronWidth: CGFloat = 0

    func show(_ row: EquipmentCard) {
        code.text = row.code
        date.text = row.date
        date.isHidden = (row.date ?? "").isEmpty
        name.text = row.name
        detail.text = row.detail
        detail.isHidden = row.detail.isEmpty
        note.text = row.note
        note.isHidden = (row.note ?? "").isEmpty
        badges.set(row.badges.map { LightBadge($0.text, tone: $0.tone) } + (row.billing.map { [LightBadge.billing($0)] } ?? []))
        accessibilityLabel = row.spoken
        accessibilityIdentifier = "equipment.row.\(row.code)"
    }

    override func systemLayoutSizeFitting(_ target: CGSize, withHorizontalFittingPriority h: UILayoutPriority, verticalFittingPriority v: UILayoutPriority) -> CGSize {
        badges.arrange(width: target.width - 2 * LightTheme.margin - 26 - 8 - chevronWidth)
        return super.systemLayoutSizeFitting(target, withHorizontalFittingPriority: h, verticalFittingPriority: v)
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        card.backgroundColor = highlighted ? LightTheme.activeBackground : LightTheme.card
        card.layer.borderColor = (highlighted ? LightTheme.activeBorder : LightTheme.divider).cgColor
    }
}

// MARK: - Filters

/// The funnel's panel, under the search field. A choice applies at once.
final class EquipmentFilterPanel: UIView {

    struct Choice {
        let name: String
        let value: String
        let isChosen: Bool
        let identifier: String
        let open: () -> Void
    }

    private let stack = UIStackView.light(spacing: 8)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = LightTheme.panel
        layer.cornerRadius = LightTheme.cornerRadius
        layer.borderWidth = 1
        layer.borderColor = LightTheme.panelBorder.cgColor
        accessibilityIdentifier = "equipment.filter.panel"
        stack.pin(to: self, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// `payment`: nil hides the button (the person may not see billing, or Rental Ready).
    /// `search`: Damages (1.0.35) keeps its Equipment ID or name field here, above the choices.
    func show(_ choices: [Choice], search: UIView? = nil, payment: Bool?, onPayment: @escaping () -> Void, onReset: @escaping () -> Void) {
        // Redrawn while someone types (an answer arrives): the keyboard stays where it is.
        let typing = search?.isFirstResponder ?? false
        stack.removeAllArranged()
        let title = UILabel.light("Filters", size: 15, weight: .bold)
        title.accessibilityTraits = .header
        let reset = LightButton("Reset", size: 12, identifier: "equipment.filter.reset", action: onReset)
        reset.setContentHuggingPriority(.required, for: .horizontal)
        reset.widthAnchor.constraint(greaterThanOrEqualToConstant: 64).isActive = true
        stack.addArrangedSubview(UIStackView.light([title, reset], axis: .horizontal, spacing: 8, alignment: .center))
        if let search {
            stack.addArrangedSubview(LightField("Equipment ID or name", search))
            if typing { search.becomeFirstResponder() }
        }

        let fields = choices.map { choice -> LightField in
            let select = LightSelect(choice.value, name: choice.name, identifier: choice.identifier, action: choice.open)
            if choice.isChosen { select.layer.borderColor = LightTheme.activeBorder.cgColor }
            return LightField(choice.name, select)
        }
        // Side by side, two in a row; one below the other at the largest text sizes.
        var index = 0
        while index < fields.count {
            let pair = Array(fields[index..<min(index + 2, fields.count)])
            let row = LightButtonRow(pair.count == 2 ? pair : pair + [UIView()], spacing: 8)
            row.sideBySide = .bottom
            stack.addArrangedSubview(row)
            index += 2
        }
        if let payment {
            let button = LightButton("Payment outstanding", identifier: "equipment.filter.payment", action: onPayment)
            button.isOn = payment
            stack.addArrangedSubview(button)
        }
    }
}

/// A box to tick, with its words.
final class LightCheckbox: UIControl {

    private let box = UIImageView()
    private let action: () -> Void

    var isOn: Bool {
        didSet { refresh() }
    }

    init(_ text: String, isOn: Bool, identifier: String, action: @escaping () -> Void) {
        self.action = action
        self.isOn = isOn
        super.init(frame: .zero)
        box.contentMode = .scaleAspectFit
        box.tintColor = LightTheme.teal
        box.setContentHuggingPriority(.required, for: .horizontal)
        let row = UIStackView.light([box, UILabel.light(text, size: 14, weight: .medium)], axis: .horizontal, spacing: 8, alignment: .center)
        row.isUserInteractionEnabled = false
        row.pin(to: self)
        heightAnchor.constraint(greaterThanOrEqualToConstant: LightTheme.touch).isActive = true
        isAccessibilityElement = true
        accessibilityLabel = text
        accessibilityIdentifier = identifier
        addTarget(self, action: #selector(pressed), for: .touchUpInside)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func refresh() {
        let look = UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        box.image = UIImage(systemName: isOn ? "checkmark.square.fill" : "square", withConfiguration: look)
        accessibilityTraits = isOn ? [.button, .selected] : .button
        accessibilityValue = isOn ? "On" : "Off"
    }

    @objc private func pressed() { action() }
}

// MARK: - Above the cards

final class EquipmentListHeader: UIView {

    let search = LightSearchField()
    let panel = EquipmentFilterPanel()
    let summary = UILabel.light(size: 12, color: LightTheme.secondaryText)
    private(set) var assigned: LightCheckbox!
    private(set) var allEquipment: LightButton!
    private(set) var damagedOnly: LightButton!
    private(set) var billing: LightButton!
    private(set) var scope: LightButtonRow!
    let problem = LightNote("", tone: .warning)
    private let stack = UIStackView.light(spacing: 11)

    var onAssigned: () -> Void = {}
    var onScope: (Bool) -> Void = { _ in }
    var onBilling: () -> Void = {}

    override init(frame: CGRect) {
        super.init(frame: frame)
        assigned = LightCheckbox("Currently Assigned", isOn: true, identifier: "equipment.assigned") { [weak self] in self?.onAssigned() }
        allEquipment = LightButton("All equipment", identifier: "equipment.scope.all") { [weak self] in self?.onScope(true) }
        damagedOnly = LightButton("Damaged", identifier: "equipment.scope.damaged") { [weak self] in self?.onScope(false) }
        billing = LightButton("Customer Billing Needed", style: .billing, leading: true, identifier: "equipment.billingNeeded") { [weak self] in self?.onBilling() }
        scope = LightButtonRow([allEquipment, damagedOnly], spacing: 8)
        for view in [search, panel, summary, assigned, scope, billing, problem] as [UIView] { stack.addArrangedSubview(view) }
        stack.setCustomSpacing(4, after: summary)
        stack.pin(to: self, insets: UIEdgeInsets(top: LightTheme.margin, left: LightTheme.margin, bottom: 11, right: LightTheme.margin))
        panel.isHidden = true
        summary.isHidden = true
        problem.isHidden = true
        summary.accessibilityIdentifier = "equipment.filter.summary"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// 1.0.35: Damages has no search field of its own above the cards; the same field sits in its Filters panel
    /// (the panel adds it when it opens). Rental Ready keeps it on top.
    func placeSearch(inPanel: Bool) {
        if inPanel {
            if search.superview === stack { stack.removeArrangedSubview(search); search.removeFromSuperview() }
        } else if search.superview !== stack {
            search.removeFromSuperview()
            stack.insertArrangedSubview(search, at: 0)
        }
    }
}
