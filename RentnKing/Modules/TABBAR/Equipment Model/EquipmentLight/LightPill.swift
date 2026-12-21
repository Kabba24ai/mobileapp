//
//  LightPill.swift
//  RentnKing — the app's light look (2026-12-20)
//
//  One choice out of a few, side by side in one rounded track: All | Deliveries | Returns,
//  Today | All, Pending | Staged | Completed, Truck | Store | All.
//  Only the look and the tap live here; what a choice means stays with the screen.
//

import UIKit

final class LightPill: UIView {

    struct Option: Equatable {
        let title: String
        var icon: UIImage? = nil
        /// What VoiceOver says when the title alone is not enough.
        var spoken: String? = nil
        var identifier: String? = nil
    }

    enum Size {
        /// The main choice of a screen.
        case regular
        /// Beside something else in a row. Drawn lower; a finger still gets 44 pt.
        case compact

        var height: CGFloat { self == .regular ? 44 : 36 }
        var font: CGFloat { self == .regular ? 14 : 13 }
        var side: CGFloat { self == .regular ? 10 : 8 }
    }

    let size: Size
    private(set) var options: [Option]
    /// nil: nothing chosen yet.
    private(set) var selectedIndex: Int?
    /// A person chose another option. Not called by `select`.
    var onSelect: ((Int) -> Void)?
    /// A person tapped the option that is already chosen (Queue Line reloads then, as its tabs did).
    var onReselect: ((Int) -> Void)?

    private(set) var buttons: [UIButton] = []

    init(_ options: [Option], selected: Int? = 0, size: Size = .regular, identifier: String? = nil) {
        self.options = options
        self.selectedIndex = selected
        self.size = size
        super.init(frame: .zero)
        backgroundColor = LightTheme.pillTrack
        layer.cornerRadius = size.height / 2
        accessibilityIdentifier = identifier
        accessibilityContainerType = .semanticGroup

        buttons = options.enumerated().map { index, option in
            let button = UIButton(type: .custom)
            button.tag = index
            button.setTitle(option.title, for: .normal)
            button.contentEdgeInsets = UIEdgeInsets(top: 0, left: size.side, bottom: 0, right: size.side)
            if let icon = option.icon {
                button.setImage(icon.withRenderingMode(.alwaysTemplate), for: .normal)
                button.imageView?.contentMode = .scaleAspectFit
                button.contentEdgeInsets = UIEdgeInsets(top: 0, left: size.side - 2, bottom: 0, right: size.side + 2)
                button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: -4)
            }
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.75
            button.titleLabel?.lineBreakMode = .byClipping
            button.layer.cornerRadius = size.height / 2 - 3
            button.accessibilityLabel = option.spoken ?? option.title
            button.accessibilityIdentifier = option.identifier
            button.showsLargeContentViewer = true
            button.largeContentTitle = option.title
            button.addTarget(self, action: #selector(pressed(_:)), for: .touchUpInside)
            return button
        }

        // A main choice shares the width evenly; beside something else each takes what it needs.
        let stack = UIStackView.light(buttons, axis: .horizontal, spacing: 2, distribution: size == .regular ? .fillEqually : .fillProportionally)
        stack.pin(to: self, insets: UIEdgeInsets(top: 3, left: 3, bottom: 3, right: 3))
        heightAnchor.constraint(equalToConstant: size.height).isActive = true
        if size == .compact { setContentHuggingPriority(.init(751), for: .horizontal) }
        addInteraction(UILargeContentViewerInteraction())
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// As wide as its words need; a screen may give it more, or less (the words then shrink a little).
    override var intrinsicContentSize: CGSize {
        let words = buttons.map(\.intrinsicContentSize.width)
        let each = size == .regular ? (words.max() ?? 0) * CGFloat(words.count) : words.reduce(0, +)
        return CGSize(width: ceil(each + 6 + 2 * CGFloat(max(0, words.count - 1))), height: size.height)
    }

    func select(_ index: Int?) {
        selectedIndex = index
        refresh()
    }

    /// The button for a choice, by its title.
    func button(_ title: String) -> UIButton? {
        options.firstIndex { $0.title == title }.map { buttons[$0] }
    }

    private func refresh() {
        for button in buttons {
            let on = button.tag == selectedIndex
            button.backgroundColor = on ? LightTheme.teal : .clear
            button.setTitleColor(on ? .white : LightTheme.pillText, for: .normal)
            button.tintColor = on ? .white : LightTheme.pillText
            button.titleLabel?.font = LightFont.font(size.font, on ? .bold : .medium, maximum: size.font + 4)
            button.accessibilityTraits = on ? [.button, .selected] : .button
        }
        invalidateIntrinsicContentSize()
    }

    @objc private func pressed(_ button: UIButton) {
        guard button.tag != selectedIndex else { onReselect?(button.tag); return }
        select(button.tag)
        UIAccessibility.post(notification: .layoutChanged, argument: button)
        onSelect?(button.tag)
    }

    // MARK: - A finger gets 44 pt, also where the pill is drawn lower

    private var reach: CGFloat { max(0, (LightTheme.touch - bounds.height) / 2) }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: 0, dy: -reach).contains(point)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01, self.point(inside: point, with: event) else { return nil }
        let inside = CGPoint(x: point.x, y: min(max(point.y, 4), bounds.height - 4))
        return super.hitTest(inside, with: event)
    }
}

extension UISegmentedControl {
    /// The system's two-way switch in the pill's colors. It can stand with nothing chosen.
    func lightPillLook() {
        backgroundColor = LightTheme.pillTrack
        selectedSegmentTintColor = LightTheme.teal
        layer.borderWidth = 0
        apportionsSegmentWidthsByContent = false
        setTitleTextAttributes([.foregroundColor: LightTheme.pillText, .font: SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Medium, size: 13)], for: .normal)
        setTitleTextAttributes([.foregroundColor: UIColor.white, .font: SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, size: 13)], for: .selected)
    }
}
