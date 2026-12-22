//
//  EquipmentLightControls.swift
//  RentnKing — Equipment, light look (2026-12-18)
//
//  Badges, buttons, notes, cards and fields of the light Equipment screens.
//

import UIKit

// MARK: - Badge

final class LightBadge: UIView {

    private let label = UILabel.light(size: 11, weight: .bold)

    init(_ text: String, tone: LightTone) {
        super.init(frame: .zero)
        layer.cornerRadius = 4
        label.pin(to: self, insets: UIEdgeInsets(top: 4, left: 7, bottom: 4, right: 7))
        label.setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
        label.text = text
        label.textColor = tone.foreground
        // Grows with the text size up to 16 pt, then stays whole: a status is never cut off.
        label.font = LightFont.font(11, .bold, maximum: LightBadge.largest)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        backgroundColor = tone.background
    }

    static let largest: CGFloat = 16

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// "Customer Billing Needed" on a row.
    static func billing(_ text: String) -> LightBadge {
        let badge = LightBadge(text, tone: .amber)
        badge.backgroundColor = LightTheme.color(0xFFF1D9)
        badge.label.textColor = LightTheme.color(0x8C4809)
        badge.layer.borderWidth = 1
        badge.layer.borderColor = LightTheme.color(0xE7BD81).cgColor
        return badge
    }
}

/// Badges side by side; one that does not fit starts the next line.
final class LightBadgeFlow: UIView {

    private let gap: CGFloat = 6
    private var height: NSLayoutConstraint!

    init(_ badges: [UIView] = []) {
        super.init(frame: .zero)
        height = heightAnchor.constraint(equalToConstant: 0)
        height.priority = .init(999)
        height.isActive = true
        set(badges)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func set(_ badges: [UIView]) {
        subviews.forEach { $0.removeFromSuperview() }
        badges.forEach(addSubview)
        isHidden = badges.isEmpty
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        arrange(width: bounds.width)
    }

    /// Rows are measured before they have a width: they call this first.
    func arrange(width: CGFloat) {
        guard width > 0 else { return }
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        for view in subviews {
            var size = view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            if size.width > width {
                size = view.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
                size.width = width
            }
            if x > 0, x + size.width > width { x = 0; y += line + gap; line = 0 }
            view.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            x += size.width + gap
            line = max(line, size.height)
        }
        guard height.constant != y + line else { return }
        height.constant = y + line
        LightTable.around(self)?.headChanged()
    }
}

// MARK: - Table

/// A table whose first part (`head`) is as high as its content needs, also after the content,
/// the width or the text size changed.
final class LightTable: UITableView {

    var head: UIView? { didSet { tableHeaderView = head; headChanged() } }
    private var measuredWidth: CGFloat = 0
    private var measuredText: UIContentSizeCategory?

    convenience init(head: UIView) {
        self.init(frame: .zero, style: .plain)
        backgroundColor = LightTheme.page
        separatorStyle = .none
        rowHeight = UITableView.automaticDimension
        if #available(iOS 15.0, *) { sectionHeaderTopPadding = 0 }
        self.head = head
        tableHeaderView = head      // didSet does not run inside init
    }

    /// Something in `head` was shown, hidden or reworded.
    func headChanged() {
        measuredWidth = 0
        setNeedsLayout()
    }

    static func around(_ view: UIView) -> LightTable? {
        var above = view.superview
        while let current = above {
            if let table = current as? LightTable { return table }
            above = current.superview
        }
        return nil
    }

    override func layoutSubviews() {
        if let head, bounds.width > 0, measuredWidth != bounds.width || measuredText != traitCollection.preferredContentSizeCategory {
            measuredWidth = bounds.width
            measuredText = traitCollection.preferredContentSizeCategory
            let height = head.systemLayoutSizeFitting(CGSize(width: bounds.width, height: 0), withHorizontalFittingPriority: .required,
                                                      verticalFittingPriority: .fittingSizeLevel).height
            if abs(head.frame.height - height) > 0.5 || head.frame.width != bounds.width {
                head.frame = CGRect(x: 0, y: 0, width: bounds.width, height: height)
                tableHeaderView = head
            }
        }
        super.layoutSubviews()
    }
}

// MARK: - Button

final class LightButton: UIButton {

    enum Style {
        case primary, secondary, billing, danger, quiet
        /// White with teal words: beside a filled button (Directions, Review Assembly).
        case outline
        /// Filled in a color with white words (Start Return, Arrived).
        case filled(UIColor)
        /// Filled in the color of a machine's status.
        case status(LightTone)
        /// Light teal with teal words: beside a filled button, a little quieter (Dispatch, Analyze Damage).
        case tinted
    }

    private(set) var style: Style = .secondary
    private var textSize: CGFloat = 14
    private var action: (() -> Void)?

    /// A choice that is switched on (a segment, a filter).
    var isOn = false {
        didSet {
            if isOn { accessibilityTraits.insert(.selected) } else { accessibilityTraits.remove(.selected) }
            setNeedsUpdateConfiguration()
        }
    }

    convenience init(_ title: String, style: Style = .secondary, size: CGFloat = 14, leading: Bool = false, identifier: String? = nil, action: (() -> Void)? = nil) {
        self.init(type: .custom)
        self.style = style
        self.textSize = size
        self.action = action
        accessibilityIdentifier = identifier
        var look = UIButton.Configuration.plain()
        look.title = title
        look.titleAlignment = leading ? .leading : .center
        let side: CGFloat = size < 13 ? 4 : 12
        look.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: side, bottom: 8, trailing: side)
        look.cornerStyle = .fixed
        look.background.cornerRadius = 7
        configuration = look
        contentHorizontalAlignment = leading ? .leading : .center
        configurationUpdateHandler = { button in (button as? LightButton)?.paint() }
        heightAnchor.constraint(greaterThanOrEqualToConstant: LightTheme.touch).isActive = true
        setContentCompressionResistancePriority(.required, for: .vertical)
        addTarget(self, action: #selector(pressed), for: .touchUpInside)
    }

    func set(title: String) {
        configuration?.title = title
        invalidateIntrinsicContentSize()
    }

    func set(style: Style) {
        self.style = style
        setNeedsUpdateConfiguration()
    }

    /// A small picture before the words.
    func set(icon: UIImage?) {
        configuration?.image = icon?.withRenderingMode(.alwaysTemplate)
        configuration?.imagePadding = 6
        configuration?.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: textSize - 1, weight: .bold)
        invalidateIntrinsicContentSize()
    }

    @objc private func pressed() { action?() }

    private func paint() {
        guard var look = configuration else { return }
        var background = LightTheme.card, border = LightTheme.inputBorder, ink = LightTheme.text
        switch style {
        case .primary:
            (background, border, ink) = (isHighlighted ? LightTheme.tealPressed : LightTheme.teal, .clear, .white)
        case .secondary:
            if isOn || isHighlighted { (background, border) = (LightTheme.activeBackground, LightTheme.activeBorder) }
            if isOn { ink = LightTheme.activeText }
        case .billing:
            (background, border, ink) = isOn ? (LightTheme.billingOn, LightTheme.billingOn, .white)
                                             : (LightTheme.billing, LightTheme.billingBorder, LightTheme.billingText)
        case .danger:
            (background, border, ink) = (LightTheme.color(0xFCEBEA), LightTheme.color(0xEFC7C5), LightTheme.color(0x8A3735))
        case .quiet:
            (background, border, ink) = (.clear, .clear, LightTheme.teal)
        case .outline:
            (background, border, ink) = (isHighlighted ? LightTheme.activeBackground : LightTheme.card, LightTheme.outlineBorder, LightTheme.teal)
        case .filled(let color):
            (background, border, ink) = (color.withAlphaComponent(isHighlighted ? 0.8 : 1), .clear, .white)
        case .status(let tone):
            (background, border, ink) = (tone.foreground.withAlphaComponent(isHighlighted ? 0.8 : 1), .clear, .white)
        case .tinted:
            (background, border, ink) = (isHighlighted ? LightTheme.color(0xCFE6E7) : LightTheme.activeBackground, .clear, LightTheme.teal)
        }
        if !isEnabled { (background, border, ink) = (LightTheme.pillTrack, LightTheme.divider, LightTheme.secondaryText) }
        look.background.backgroundColor = background
        look.background.strokeColor = border
        look.background.strokeWidth = 1
        look.baseForegroundColor = ink
        let font = LightFont.font(textSize, .bold, traits: traitCollection)
        look.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = font
            attributes.foregroundColor = ink
            return attributes
        }
        configuration = look
    }

    // A plain UIButton does not grow with a title of several lines.
    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        guard bounds.width > 0 else { return size }
        let fitted = sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: size.width, height: max(LightTheme.touch, fitted))
    }

    private var measuredWidth: CGFloat = 0

    override func layoutSubviews() {
        super.layoutSubviews()
        titleLabel?.numberOfLines = 0
        if measuredWidth != bounds.width {
            measuredWidth = bounds.width
            invalidateIntrinsicContentSize()
        }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            measuredWidth = 0
            setNeedsUpdateConfiguration()
        }
    }
}

/// Buttons of equal width in one row; one below the other at the largest text sizes.
final class LightButtonRow: UIStackView {

    /// How they line up while they are in one row. One below the other, each takes the full width.
    var sideBySide: UIStackView.Alignment = .fill {
        didSet { arrange() }
    }

    convenience init(_ buttons: [UIView], spacing: CGFloat = 6) {
        self.init(arrangedSubviews: buttons)
        self.spacing = spacing
        arrange()
    }

    private func arrange() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        axis = stacked ? .vertical : .horizontal
        distribution = stacked ? .fill : .fillEqually
        alignment = stacked ? .fill : sideBySide
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        arrange()
    }
}

/// Words, and a date or a badge at the right; one below the other, at the left, at the largest text sizes.
final class LightSplitLine: UIStackView {

    private var words: UILabel?
    private var end: UIView?
    private var sideBySide: UIStackView.Alignment = .firstBaseline

    convenience init(_ words: UILabel, _ end: UIView, sideBySide: UIStackView.Alignment) {
        self.init(arrangedSubviews: [words, end])
        self.words = words
        self.end = end
        self.sideBySide = sideBySide
        spacing = 8
        arrange()
    }

    private func arrange() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        axis = stacked ? .vertical : .horizontal
        alignment = stacked ? .leading : sideBySide
        (end as? UILabel)?.textAlignment = stacked ? .natural : .right
    }

    /// Beside a badge, UIKit keeps long words on one line and cuts them off, unless the label is told its width.
    override func layoutSubviews() {
        super.layoutSubviews()
        guard let words else { return }
        let room = words.bounds.width
        let wraps = axis == .horizontal && words.textRect(forBounds: CGRect(x: 0, y: 0, width: 10_000, height: 10_000), limitedToNumberOfLines: 1).width > room + 0.5
        let width = wraps ? room : 0
        if abs(words.preferredMaxLayoutWidth - width) > 0.5 { words.preferredMaxLayoutWidth = width }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        arrange()
    }
}

// MARK: - Notes and cards

/// Words in a tinted box: a label, so a screen can show, hide and reword it as one.
final class LightNoteLabel: UILabel {

    private let insets = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)

    func dress(_ tone: LightTone, size: CGFloat = 14) {
        font = LightFont.font(size)
        adjustsFontForContentSizeCategory = true
        textColor = tone.foreground
        backgroundColor = tone.background
        numberOfLines = 0
        layer.cornerRadius = LightTheme.cornerRadius
        clipsToBounds = true
    }

    override func textRect(forBounds bounds: CGRect, limitedToNumberOfLines lines: Int) -> CGRect {
        let text = super.textRect(forBounds: bounds.inset(by: insets), limitedToNumberOfLines: lines)
        return text.inset(by: UIEdgeInsets(top: -insets.top, left: -insets.left, bottom: -insets.bottom, right: -insets.right))
    }

    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
}

final class LightNote: UIView {

    enum Tone { case warning, danger, billing, info }

    let label: UILabel

    init(_ text: String, tone: Tone = .warning, title: String? = nil) {
        let colors: (UIColor, UIColor, UIColor)
        switch tone {
        case .warning: colors = (LightTheme.color(0xFFF5DF), LightTheme.color(0xEAD6A9), LightTheme.color(0x795818))
        case .danger: colors = (LightTheme.color(0xFCEBEA), LightTheme.color(0xEFC7C5), LightTheme.color(0x8A3735))
        case .billing: colors = (LightTheme.billing, LightTheme.billingBorder, LightTheme.billingText)
        case .info: colors = (LightTheme.activeBackground, LightTheme.activeBorder, LightTheme.activeText)
        }
        label = .light(text, size: 12, color: colors.2)
        super.init(frame: .zero)
        backgroundColor = colors.0
        layer.borderColor = colors.1.cgColor
        layer.borderWidth = 1
        layer.cornerRadius = 7
        let stack = UIStackView.light(spacing: 3)
        if let title { stack.addArrangedSubview(UILabel.light(title, size: 13, weight: .bold, color: colors.2)) }
        stack.addArrangedSubview(label)
        stack.pin(to: self, insets: UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

final class LightCard: UIView {

    let stack = UIStackView.light()

    init(_ title: String? = nil, _ views: [UIView] = []) {
        super.init(frame: .zero)
        backgroundColor = LightTheme.card
        layer.cornerRadius = 9
        layer.borderWidth = 1
        layer.borderColor = LightTheme.divider.cgColor
        stack.pin(to: self, insets: UIEdgeInsets(top: 13, left: 13, bottom: 13, right: 13))
        if let title {
            let heading = UILabel.light(title, size: 15, weight: .bold)
            heading.accessibilityTraits = .header
            stack.addArrangedSubview(heading)
        }
        views.forEach(stack.addArrangedSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func add(_ views: UIView?...) { views.compactMap { $0 }.forEach(stack.addArrangedSubview) }
}

/// Nothing to show, or something went wrong: one sentence, and a button when it helps.
final class LightEmptyView: UIView {

    private let label = UILabel.light(size: 14, color: LightTheme.secondaryText)
    private let button = LightButton("Try again", identifier: "equipment.retry")
    private var retry: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.textAlignment = .center
        label.accessibilityIdentifier = "equipment.empty"
        let stack = UIStackView.light([label, button], spacing: 12, alignment: .center)
        stack.pin(to: self, insets: UIEdgeInsets(top: 25, left: 25, bottom: 25, right: 25))
        button.addTarget(self, action: #selector(pressed), for: .touchUpInside)
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 130).isActive = true
        show(nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ text: String?, retry: (() -> Void)? = nil) {
        isHidden = text == nil
        label.text = text
        self.retry = retry
        button.isHidden = retry == nil
    }

    @objc private func pressed() { retry?() }
}

// MARK: - Fields

/// 40 pt high, 44 pt to the finger.
final class LightSearchField: UITextField {

    private let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        font = LightFont.font(15)
        adjustsFontForContentSizeCategory = true
        textColor = LightTheme.text
        tintColor = LightTheme.teal
        backgroundColor = LightTheme.card
        layer.cornerRadius = LightTheme.cornerRadius
        layer.borderWidth = 1
        layer.borderColor = LightTheme.searchBorder.cgColor
        keyboardAppearance = .light
        returnKeyType = .search
        autocorrectionType = .no
        autocapitalizationType = .none
        clearButtonMode = .always
        icon.tintColor = LightTheme.teal
        icon.contentMode = .scaleAspectFit
        leftView = icon
        leftViewMode = .always
        accessibilityIdentifier = "equipment.search"
        accessibilityLabel = "Search equipment ID or name"
        attributedPlaceholder = NSAttributedString(string: "Search by equipment ID or name", attributes: [.foregroundColor: LightTheme.secondaryText])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: max(40, ceil((font?.lineHeight ?? 18) + 18)))
    }

    private func area(_ bounds: CGRect) -> CGRect { bounds.inset(by: UIEdgeInsets(top: 0, left: 38, bottom: 0, right: 34)) }
    override func textRect(forBounds bounds: CGRect) -> CGRect { area(bounds) }
    override func editingRect(forBounds bounds: CGRect) -> CGRect { area(bounds) }
    override func placeholderRect(forBounds bounds: CGRect) -> CGRect { area(bounds) }
    override func leftViewRect(forBounds bounds: CGRect) -> CGRect { CGRect(x: 12, y: (bounds.height - 18) / 2, width: 18, height: 18) }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let extra = max(0, (LightTheme.touch - bounds.height) / 2)
        return bounds.insetBy(dx: 0, dy: -extra).contains(point)
    }

    override func becomeFirstResponder() -> Bool {
        layer.borderColor = LightTheme.focus.cgColor
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        layer.borderColor = LightTheme.searchBorder.cgColor
        return super.resignFirstResponder()
    }
}

/// A label above a control, and what is wrong below it.
final class LightField: UIStackView {

    private(set) var control = UIView()
    private let problem = UILabel.light(size: 12, weight: .medium, color: LightTheme.color(0x8A3735))

    convenience init(_ text: String, _ control: UIView) {
        self.init(frame: .zero)
        axis = .vertical
        spacing = 5
        self.control = control
        let title = UILabel.light(text, size: 12, weight: .bold)
        title.isAccessibilityElement = false      // the control says it
        addArrangedSubview(title)
        addArrangedSubview(control)
        addArrangedSubview(problem)
        problem.isHidden = true
        if control.accessibilityLabel == nil { control.accessibilityLabel = text }
    }

    func show(problem text: String?) {
        problem.text = text
        problem.isHidden = text == nil
        control.layer.borderColor = (text == nil ? LightTheme.inputBorder : LightTone.red.foreground).cgColor
    }
}

/// Looks like a closed list; opens LightPicker.
final class LightSelect: UIControl {

    private let label = UILabel.light(size: 14, lines: 2)
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)))
    private let action: () -> Void

    init(_ text: String, name: String, identifier: String, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        backgroundColor = LightTheme.card
        layer.cornerRadius = 7
        layer.borderWidth = 1
        layer.borderColor = LightTheme.inputBorder.cgColor
        chevron.tintColor = LightTheme.secondaryText
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = UIStackView.light([label, chevron], axis: .horizontal, spacing: 6, alignment: .center)
        row.isUserInteractionEnabled = false
        row.pin(to: self, insets: UIEdgeInsets(top: 8, left: 10, bottom: 8, right: 10))
        heightAnchor.constraint(greaterThanOrEqualToConstant: LightTheme.touch).isActive = true
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = name
        accessibilityIdentifier = identifier
        accessibilityHint = "Opens a list"
        addTarget(self, action: #selector(pressed), for: .touchUpInside)
        set(text)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var text: String { label.text ?? "" }

    func set(_ text: String, placeholder: Bool = false) {
        label.text = text
        label.textColor = placeholder ? LightTheme.secondaryText : LightTheme.text
        accessibilityValue = text
    }

    override var isHighlighted: Bool { didSet { backgroundColor = isHighlighted ? LightTheme.activeBackground : LightTheme.card } }
    override var isEnabled: Bool { didSet { alpha = isEnabled ? 1 : 0.5 } }

    @objc private func pressed() { action() }
}

final class LightTextField: UITextField {

    convenience init(placeholder: String = "", text: String? = nil, keyboard: UIKeyboardType = .default, identifier: String) {
        self.init(frame: .zero)
        font = LightFont.font(15)
        adjustsFontForContentSizeCategory = true
        textColor = LightTheme.text
        tintColor = LightTheme.teal
        backgroundColor = LightTheme.card
        layer.cornerRadius = 7
        layer.borderWidth = 1
        layer.borderColor = LightTheme.inputBorder.cgColor
        keyboardAppearance = .light
        keyboardType = keyboard
        accessibilityIdentifier = identifier
        attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: LightTheme.secondaryText])
        heightAnchor.constraint(greaterThanOrEqualToConstant: LightTheme.touch).isActive = true
        self.text = text
    }

    override func textRect(forBounds bounds: CGRect) -> CGRect { bounds.insetBy(dx: 10, dy: 0) }
    override func editingRect(forBounds bounds: CGRect) -> CGRect { bounds.insetBy(dx: 10, dy: 0) }
    override func placeholderRect(forBounds bounds: CGRect) -> CGRect { bounds.insetBy(dx: 10, dy: 0) }

    var value: String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
}

final class LightTextView: UITextView, UITextViewDelegate {

    private let hint = UILabel.light(size: 15, color: LightTheme.secondaryText)
    var onChange: (() -> Void)?

    convenience init(placeholder: String, text: String = "", identifier: String) {
        self.init(frame: .zero, textContainer: nil)
        font = LightFont.font(15)
        adjustsFontForContentSizeCategory = true
        textColor = LightTheme.text
        tintColor = LightTheme.teal
        backgroundColor = LightTheme.card
        layer.cornerRadius = 7
        layer.borderWidth = 1
        layer.borderColor = LightTheme.inputBorder.cgColor
        keyboardAppearance = .light
        isScrollEnabled = false
        textContainerInset = UIEdgeInsets(top: 10, left: 6, bottom: 10, right: 6)
        accessibilityIdentifier = identifier
        heightAnchor.constraint(greaterThanOrEqualToConstant: 88).isActive = true
        hint.text = placeholder
        hint.isAccessibilityElement = false
        hint.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hint)
        NSLayoutConstraint.activate([hint.topAnchor.constraint(equalTo: topAnchor, constant: 10),
                                     hint.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 11),
                                     hint.widthAnchor.constraint(equalTo: widthAnchor, constant: -22)])
        delegate = self
        self.text = text
        textViewDidChange(self)
    }

    func textViewDidChange(_ textView: UITextView) {
        hint.isHidden = !text.isEmpty
        onChange?()
    }

    var value: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension UITableViewCell {

    /// A white card behind the content of an older list's row, instead of a line under it.
    func lightCard(insets: UIEdgeInsets = UIEdgeInsets(top: 5, left: 8, bottom: 5, right: 8)) {
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        guard !contentView.subviews.contains(where: { $0 is LightCardBackground }) else { return }
        let card = LightCardBackground()
        card.backgroundColor = LightTheme.card
        card.layer.cornerRadius = 12
        card.layer.borderWidth = 1
        card.layer.borderColor = LightTheme.divider.cgColor
        card.isUserInteractionEnabled = false
        contentView.insertSubview(card, at: 0)
        card.pin(to: contentView, insets: insets)
    }
}

extension UIView {

    /// The box around a search field of the older screens.
    func lightSearchField() {
        backgroundColor = LightTheme.card
        layer.cornerRadius = 10
        layer.borderWidth = 1
        layer.borderColor = LightTheme.inputBorder.cgColor
    }

    /// A white card behind part of an older screen's layout: from the top of one view to the bottom of another.
    func lightCard(from first: UIView, to last: UIView, above: CGFloat, below: CGFloat) {
        let card = LightCardBackground()
        card.backgroundColor = LightTheme.card
        card.layer.cornerRadius = 12
        card.layer.borderWidth = 1
        card.layer.borderColor = LightTheme.divider.cgColor
        card.isUserInteractionEnabled = false
        card.translatesAutoresizingMaskIntoConstraints = false
        insertSubview(card, at: 0)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            card.topAnchor.constraint(equalTo: first.topAnchor, constant: -above),
            card.bottomAnchor.constraint(equalTo: last.bottomAnchor, constant: below),
        ])
    }
}

private final class LightCardBackground: UIView {}
