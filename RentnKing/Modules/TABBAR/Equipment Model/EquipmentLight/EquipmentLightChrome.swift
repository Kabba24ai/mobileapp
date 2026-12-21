//
//  EquipmentLightChrome.swift
//  RentnKing — the header of the app's light screens
//
//    • The navigation bar is shared. `barAppearance()` is its one look: the older screens
//      put it on the bar (setNavigation), the Equipment screens on their navigationItem.
//    • The status bar is app-wide here (UIViewControllerBasedStatusBarAppearance is
//      NO). Its text is dark, like the app. A camera or a full-screen player is black:
//      it asks for white text while it is in front (`enterDark` / `leaveDark`).
//

import UIKit

enum LightChrome {

    /// Who asked for its own status bar text last. Weak: a screen that is gone cannot hold it.
    private(set) weak static var owner: UIViewController?

    /// Replaced in tests.
    static var setStatusBar: (UIStatusBarStyle) -> Void = { UIApplication.shared.setLightEquipmentStatusBar($0) }

    /// From viewWillAppear of a light screen.
    static func enter(_ controller: UIViewController) {
        owner = controller
        setStatusBar(.darkContent)
    }

    /// From viewWillDisappear. When another light screen already took over, nothing changes.
    static func leave(_ controller: UIViewController) {
        guard owner === controller || owner == nil else { return }
        owner = nil
        setStatusBar(.darkContent)
    }

    /// A black screen (camera, player) comes to the front.
    static func enterDark(_ controller: UIViewController) {
        owner = controller
        setStatusBar(.lightContent)
    }

    /// It leaves: the app is light again.
    static func leaveDark(_ controller: UIViewController) { leave(controller) }

    static func barAppearance() -> UINavigationBarAppearance {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = LightTheme.card
        appearance.backgroundEffect = nil
        appearance.shadowColor = LightTheme.divider
        appearance.titleTextAttributes = [.foregroundColor: LightTheme.text,
                                          .font: UIFont(name: LightFont.Weight.bold.rawValue, size: 17) ?? .boldSystemFont(ofSize: 17)]
        return appearance
    }

    /// The light bar, for this screen only.
    static func dress(_ item: UINavigationItem) {
        let appearance = barAppearance()
        item.standardAppearance = appearance
        item.scrollEdgeAppearance = appearance
        item.compactAppearance = appearance
        item.compactScrollEdgeAppearance = appearance
        item.largeTitleDisplayMode = .never
    }

    /// The round look of the light header for the older screens' own header buttons.
    static func round(_ button: UIButton) {
        let side = LightTheme.touch
        button.frame = CGRect(x: 0, y: 0, width: side, height: side)
        button.contentEdgeInsets = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        button.imageView?.contentMode = .scaleAspectFit
        button.backgroundColor = LightTheme.roundButton
        button.layer.cornerRadius = side / 2
        button.layer.borderWidth = 1
        button.layer.borderColor = LightTheme.roundButtonBorder.cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([button.widthAnchor.constraint(equalToConstant: side), button.heightAnchor.constraint(equalToConstant: side)])
    }

    /// iOS 26 puts its own glass behind bar buttons; the round ones bring their own shape.
    static func plain(_ item: UIBarButtonItem) {
        if #available(iOS 26.0, *) { item.hidesSharedBackground = true }
    }

    static func barButton(_ button: UIView) -> UIBarButtonItem {
        let item = UIBarButtonItem(customView: button)
        // iOS 26 puts its own glass behind bar buttons; these bring their own shape.
        if #available(iOS 26.0, *) { item.hidesSharedBackground = true }
        return item
    }

    /// As wide as a header button, so the pill stays in the middle of a header without a second button.
    static func spacer() -> UIBarButtonItem {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: LightTheme.touch, height: LightTheme.touch))
        view.widthAnchor.constraint(equalToConstant: LightTheme.touch).isActive = true
        view.heightAnchor.constraint(equalToConstant: LightTheme.touch).isActive = true
        view.isUserInteractionEnabled = false
        return barButton(view)
    }
}

private extension UIApplication {
    func setLightEquipmentStatusBar(_ style: UIStatusBarStyle) {
        // The only way while the app's status bar is not controller-based. Changing that
        // setting would change every screen of the app.
        guard statusBarStyle != style else { return }
        setStatusBarStyle(style, animated: true)
    }
}

/// The 44 pt round button of the light header.
final class LightRoundButton: UIButton {

    private var action: (() -> Void)?

    /// On: a filter is chosen.
    var isOn = false { didSet { refresh() } }

    convenience init(icon: UIImage?, label: String, identifier: String, action: @escaping () -> Void) {
        self.init(type: .custom)
        self.action = action
        setImage(icon?.withRenderingMode(.alwaysTemplate), for: .normal)
        accessibilityLabel = label
        accessibilityIdentifier = identifier
        layer.cornerRadius = LightTheme.touch / 2
        layer.borderWidth = 1
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: LightTheme.touch), heightAnchor.constraint(equalToConstant: LightTheme.touch)])
        addTarget(self, action: #selector(pressed), for: .touchUpInside)
        showsLargeContentViewer = true
        largeContentTitle = label
        addInteraction(UILargeContentViewerInteraction())
        refresh()
    }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    private func refresh() {
        backgroundColor = isOn ? LightTheme.roundButtonActive : LightTheme.roundButton
        layer.borderColor = (isOn ? LightTheme.roundButtonActiveBorder : LightTheme.roundButtonBorder).cgColor
        tintColor = isOn ? LightTheme.roundButtonActiveText : LightTheme.teal
        if isOn { accessibilityTraits.insert(.selected) } else { accessibilityTraits.remove(.selected) }
    }

    @objc private func pressed() { action?() }

    static func back(_ label: String = "Back", action: @escaping () -> Void) -> LightRoundButton {
        let image = UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        return LightRoundButton(icon: image, label: label, identifier: "equipment.back", action: action)
    }

    static func funnel(action: @escaping () -> Void) -> LightRoundButton {
        LightRoundButton(icon: funnelImage, label: "Filters", identifier: "equipment.filter", action: action)
    }

    /// The design's funnel, drawn: the app's own icon is a different shape.
    private static let funnelImage: UIImage = {
        let size = CGSize(width: 19, height: 18)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let points: [(CGFloat, CGFloat)] = [(0, 0), (1, 0), (0.62, 0.48), (0.62, 1), (0.38, 0.85), (0.38, 0.48)]
            let path = UIBezierPath()
            for (index, point) in points.enumerated() {
                let p = CGPoint(x: point.0 * size.width, y: point.1 * size.height)
                index == 0 ? path.move(to: p) : path.addLine(to: p)
            }
            path.close()
            UIColor.black.setFill()
            path.fill()
        }
    }()
}

/// `Rental Ready | Damages` in the header.
final class EquipmentModePill: UIView {

    private let buttons: [UIButton]
    private(set) var selected: EquipmentMode
    var onSelect: ((EquipmentMode) -> Void)?

    init(selected: EquipmentMode, damagesTitle: String = EquipmentMode.damages.title) {
        self.selected = selected
        buttons = EquipmentMode.allCases.map { _ in UIButton(type: .custom) }
        super.init(frame: CGRect(x: 0, y: 0, width: 255, height: 44))
        backgroundColor = LightTheme.pillTrack
        layer.cornerRadius = 22
        accessibilityIdentifier = "equipment.pill"

        let stack = UIStackView.light(buttons, axis: .horizontal, spacing: 2, distribution: .fillEqually)
        stack.pin(to: self, insets: UIEdgeInsets(top: 3, left: 3, bottom: 3, right: 3))
        for (mode, button) in zip(EquipmentMode.allCases, buttons) {
            button.tag = mode.rawValue
            button.layer.cornerRadius = 19
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.7
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            button.accessibilityIdentifier = mode == .rentalReady ? "equipment.mode.rentalReady" : "equipment.mode.damages"
            button.showsLargeContentViewer = true
            button.addTarget(self, action: #selector(pressed(_:)), for: .touchUpInside)
        }
        // There is no room for the largest sizes in a header; a long press shows the words large.
        addInteraction(UILargeContentViewerInteraction())
        setTitle(damagesTitle, for: .damages)
        setTitle(EquipmentMode.rentalReady.title, for: .rentalReady)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: CGSize { CGSize(width: 255, height: 44) }

    func setTitle(_ title: String, for mode: EquipmentMode) {
        buttons[mode.rawValue].setTitle(title, for: .normal)
        buttons[mode.rawValue].largeContentTitle = title
    }

    func select(_ mode: EquipmentMode) {
        selected = mode
        refresh()
    }

    private func refresh() {
        for button in buttons {
            let on = button.tag == selected.rawValue
            button.backgroundColor = on ? LightTheme.teal : .clear
            button.setTitleColor(on ? .white : LightTheme.pillText, for: .normal)
            button.titleLabel?.font = LightFont.font(13, on ? .bold : .medium, maximum: 17)
            button.accessibilityTraits = on ? [.button, .selected] : .button
        }
    }

    @objc private func pressed(_ button: UIButton) {
        guard let mode = EquipmentMode(rawValue: button.tag), mode != selected else { return }
        select(mode)
        UIAccessibility.post(notification: .layoutChanged, argument: button)
        onSelect?(mode)
    }
}
