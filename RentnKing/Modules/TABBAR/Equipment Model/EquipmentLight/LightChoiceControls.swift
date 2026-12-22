//
//  LightChoiceControls.swift
//  RentnKing — Equipment, light look (1.0.35)
//
//  Two small controls of the 1.0.35 designs: a row of radio choices (Task Relates To) and
//  a row of two buttons of unequal width (Dispatch | Report Damage). Both stack one below
//  the other at the accessibility text sizes, and every choice keeps a 44 pt target.
//

import UIKit

/// Choices side by side, one of them on. Each takes the room its words need; long words wrap.
final class LightRadioRow: UIView {

    var onSelect: ((Int) -> Void)?
    private(set) var selected: Int?
    private var options: [LightRadioOption] = []
    private let spacing: CGFloat = 10
    private var measuredWidth: CGFloat = 0

    init(_ titles: [String], selected: Int?, identifier: String) {
        super.init(frame: .zero)
        options = titles.enumerated().map { index, title in
            let option = LightRadioOption(title)
            option.accessibilityIdentifier = "\(identifier).\(index)"
            option.addAction(UIAction { [weak self] _ in self?.tapped(index) }, for: .touchUpInside)
            addSubview(option)
            return option
        }
        select(selected)
        setContentCompressionResistancePriority(.required, for: .vertical)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func select(_ index: Int?) {
        selected = index
        for (at, option) in options.enumerated() { option.isOn = at == index }
    }

    func setEnabled(_ enabled: Bool, at index: Int) {
        guard options.indices.contains(index) else { return }
        options[index].isEnabled = enabled
    }

    private func tapped(_ index: Int) {
        guard index != selected else { return }
        select(index)
        onSelect?(index)
    }

    /// One choice under the other at every text size (Report Damage's repair assessment).
    var alwaysStacked = false { didSet { invalidateIntrinsicContentSize(); setNeedsLayout() } }

    private var stacked: Bool { alwaysStacked || traitCollection.preferredContentSizeCategory.isAccessibilityCategory }

    /// Each choice gets at least its longest word; what is left goes to the ones that would wrap.
    private func frames(for width: CGFloat) -> [CGRect] {
        guard width > 0, !options.isEmpty else { return options.map { _ in .zero } }
        if stacked {
            var y: CGFloat = 0
            return options.map { option in
                let height = option.height(for: width)
                defer { y += height + (alwaysStacked ? 6 : 2) }
                return CGRect(x: 0, y: y, width: width, height: height)
            }
        }
        let room = width - spacing * CGFloat(options.count - 1)
        let least = options.map(\.leastWidth), most = options.map(\.mostWidth)
        var widths = least
        let extra = room - least.reduce(0, +)
        if extra <= 0 {
            let total = least.reduce(0, +)
            widths = least.map { $0 * room / total }
        } else {
            let wants = zip(most, least).map { max(0, $0 - $1) }
            let wanted = wants.reduce(0, +)
            if wanted >= extra {
                widths = zip(least, wants).map { $0 + extra * $1 / wanted }
            } else {
                let even = (extra - wanted) / CGFloat(options.count)
                widths = most.map { $0 + even }
            }
        }
        var x: CGFloat = 0
        return zip(options, widths).map { option, w in
            defer { x += w + spacing }
            return CGRect(x: x, y: 0, width: w, height: option.height(for: w))
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let all = frames(for: bounds.width)
        let tallest = all.map(\.height).max() ?? 0
        for (option, frame) in zip(options, all) {
            // Side by side, every choice is as tall as the tallest: one line of targets.
            option.frame = stacked ? frame : CGRect(x: frame.minX, y: 0, width: frame.width, height: tallest)
        }
        if measuredWidth != bounds.width {
            measuredWidth = bounds.width
            invalidateIntrinsicContentSize()
        }
    }

    override var intrinsicContentSize: CGSize {
        let width = bounds.width > 0 ? bounds.width : UIScreen.main.bounds.width - 60
        return CGSize(width: UIView.noIntrinsicMetric, height: frames(for: width).map(\.maxY).max() ?? LightTheme.touch)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        guard previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory else { return }
        measuredWidth = 0
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }
}

/// One radio choice: a ring, and the words beside it.
private final class LightRadioOption: UIControl {

    private let ring = UIView()
    private let dot = UIView()
    private let label = UILabel.light(size: 14, weight: .bold)
    private let title: String
    private static let ringSide: CGFloat = 22, gap: CGFloat = 8

    init(_ title: String) {
        self.title = title
        super.init(frame: .zero)
        label.text = title
        label.isUserInteractionEnabled = false
        ring.isUserInteractionEnabled = false
        ring.layer.cornerRadius = Self.ringSide / 2
        ring.layer.borderWidth = 1.5
        ring.backgroundColor = LightTheme.card
        dot.isUserInteractionEnabled = false
        dot.layer.cornerRadius = 6
        dot.backgroundColor = LightTheme.teal
        ring.addSubview(dot)
        addSubview(ring)
        addSubview(label)
        isAccessibilityElement = true
        accessibilityLabel = title
        paint()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var isOn = false { didSet { paint() } }
    override var isEnabled: Bool { didSet { paint() } }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.7 : 1 } }

    private func paint() {
        ring.layer.borderColor = (isOn ? LightTheme.teal : LightTheme.inputBorder).cgColor
        dot.isHidden = !isOn
        label.textColor = isEnabled ? LightTheme.text : LightTheme.secondaryText
        accessibilityTraits = isOn ? [.button, .selected] : (isEnabled ? .button : [.button, .notEnabled])
    }

    private var lead: CGFloat { Self.ringSide + Self.gap }

    var leastWidth: CGFloat {
        let font = label.font ?? LightFont.font(14, .bold)
        let longest = title.split(separator: " ").map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return lead + ceil(longest) + 2
    }

    var mostWidth: CGFloat {
        let font = label.font ?? LightFont.font(14, .bold)
        return lead + ceil((title as NSString).size(withAttributes: [.font: font]).width) + 2
    }

    func height(for width: CGFloat) -> CGFloat {
        let text = label.sizeThatFits(CGSize(width: max(1, width - lead), height: .greatestFiniteMagnitude)).height
        return max(LightTheme.touch, ceil(text) + 8)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = Self.ringSide
        ring.frame = CGRect(x: 0, y: (bounds.height - side) / 2, width: side, height: side)
        dot.frame = CGRect(x: (side - 12) / 2, y: (side - 12) / 2, width: 12, height: 12)
        let width = max(1, bounds.width - lead)
        let height = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        label.frame = CGRect(x: lead, y: (bounds.height - height) / 2, width: width, height: height)
    }
}

/// Two buttons in one row: the first takes `share` of the width, the second the rest.
/// One below the other, both full width, at the accessibility text sizes.
final class LightSplitButtonRow: UIStackView {

    private var proportion: NSLayoutConstraint?

    convenience init(_ first: UIView, _ second: UIView, share: CGFloat = 0.4, spacing: CGFloat = 8) {
        self.init(arrangedSubviews: [first, second])
        self.spacing = spacing
        proportion = first.widthAnchor.constraint(equalTo: second.widthAnchor, multiplier: share / (1 - share))
        arrange()
    }

    private func arrange() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        axis = stacked ? .vertical : .horizontal
        distribution = .fill
        alignment = .fill
        proportion?.isActive = !stacked
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        arrange()
    }
}
