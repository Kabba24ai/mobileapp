//
//  EquipmentLightTheme.swift
//  RentnKing — Equipment, light look (2026-12-18)
//
//  The colors, fonts and sizes of the Equipment screens (Rental Ready and Damages).
//  Only these screens use them: the app's own colors, color assets and helpers are
//  unchanged, and so is every other screen.
//

import UIKit

enum LightTheme {

    // Surfaces and text
    static let page = color(0xF4F6F7)
    static let card = color(0xFFFFFF)
    static let text = color(0x152C3C)
    static let secondaryText = color(0x5E7180)
    static let divider = color(0xE1E7EB)

    // Teal
    static let teal = color(0x087E83)
    static let tealPressed = color(0x086B70)
    static let activeBackground = color(0xE4F4F4)
    static let activeBorder = color(0x89C3C4)
    static let activeText = color(0x06696D)
    static let focus = color(0x52B9BD)

    // Header
    static let roundButton = color(0xEDF4F5)
    static let roundButtonBorder = color(0xCFDEE0)
    static let roundButtonActive = color(0xD9EFEF)
    static let roundButtonActiveText = color(0x075D63)
    static let roundButtonActiveBorder = color(0x7DBBBD)
    static let pillTrack = color(0xE8EDEF)
    static let pillText = color(0x405664)

    // Fields and panels
    static let searchBorder = color(0x69A5AD)
    static let inputBorder = color(0xCFD8DE)
    static let panel = color(0xF4FAFB)
    static let panelBorder = color(0xBDD2D5)
    static let thumbnail = color(0xE5EDF0)
    static let timeline = color(0xC8DBE1)
    static let timelineDot = color(0x4D9296)

    // Customer Billing Needed
    static let billing = color(0xFFF4E4)
    static let billingBorder = color(0xE8BC78)
    static let billingText = color(0x79450B)
    static let billingOn = color(0xA45B08)

    static let cornerRadius: CGFloat = 8
    /// Every control is at least this high to the finger.
    static let touch: CGFloat = 44
    static let margin: CGFloat = 15

    static func color(_ rgb: UInt32) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

/// Background and text of a badge.
enum LightTone: String, CaseIterable {
    case red, amber, green, blue, purple, teal, grey

    var background: UIColor {
        switch self {
        case .red: return LightTheme.color(0xFCE7E5)
        case .amber: return LightTheme.color(0xFFF1D5)
        case .green: return LightTheme.color(0xE4F3E9)
        case .blue: return LightTheme.color(0xE6F1FB)
        case .purple: return LightTheme.color(0xEEE9F8)
        case .teal: return LightTheme.color(0xE1F3F3)
        case .grey: return LightTheme.color(0xEDF1F3)
        }
    }

    var foreground: UIColor {
        switch self {
        case .red: return LightTheme.color(0x9C3836)
        case .amber: return LightTheme.color(0x865719)
        case .green: return LightTheme.color(0x31754C)
        case .blue: return LightTheme.color(0x23689F)
        case .purple: return LightTheme.color(0x7351A0)
        case .teal: return LightTheme.color(0x176F74)
        case .grey: return LightTheme.color(0x546874)
        }
    }

    /// The machine's own status, as Kabba names it.
    static func status(_ status: String) -> LightTone {
        switch status.lowercased() {
        case "damaged": return .red
        case "maint. hold", "maintenance hold", "maintenance": return .amber
        case "available", "rental ready": return .green
        case "rented": return .blue
        default: return .grey
        }
    }

    /// The damage record's place in the work, as the office screens color it.
    static func bucket(_ bucket: String) -> LightTone {
        switch bucket {
        case "yard", "triage", "reconcile": return .amber
        case "rent", "rented", "customer": return .blue
        case "service": return .purple
        case "dealer": return .teal
        case "finance", "billing": return .green
        default: return .grey
        }
    }
}

/// The app's Roboto, growing with the text size the person chose on this iPhone.
enum LightFont {

    enum Weight: String {
        case regular = "Roboto-Regular", medium = "Roboto-Medium", bold = "Roboto-Bold"
    }

    static func font(_ size: CGFloat, _ weight: Weight = .regular, style: UIFont.TextStyle = .body,
                     maximum: CGFloat? = nil, traits: UITraitCollection? = nil) -> UIFont {
        let base = UIFont(name: weight.rawValue, size: size) ?? .systemFont(ofSize: size, weight: weight == .regular ? .regular : .semibold)
        let metrics = UIFontMetrics(forTextStyle: style)
        if let maximum { return metrics.scaledFont(for: base, maximumPointSize: maximum, compatibleWith: traits) }
        return metrics.scaledFont(for: base, compatibleWith: traits)
    }
}

extension UILabel {
    /// A label of the light Equipment screens: wraps, and follows the text size.
    static func light(_ text: String? = nil, size: CGFloat = 14, weight: LightFont.Weight = .regular, color: UIColor = LightTheme.text, lines: Int = 0) -> UILabel {
        let label = UILabel()
        label.font = LightFont.font(size, weight)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = lines
        label.text = text
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        return label
    }
}

extension UIStackView {
    static func light(_ views: [UIView] = [], axis: NSLayoutConstraint.Axis = .vertical, spacing: CGFloat = 7,
                      alignment: UIStackView.Alignment = .fill, distribution: UIStackView.Distribution = .fill) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = axis
        stack.spacing = spacing
        stack.alignment = alignment
        stack.distribution = distribution
        return stack
    }

    func removeAllArranged() {
        arrangedSubviews.forEach { $0.removeFromSuperview() }
    }
}

extension UIView {
    /// Fills `parent` (or its margins) with this view.
    func pin(to parent: UIView, insets: UIEdgeInsets = .zero) {
        translatesAutoresizingMaskIntoConstraints = false
        if superview !== parent { parent.addSubview(self) }
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: parent.topAnchor, constant: insets.top),
            leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: insets.left),
            trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -insets.right),
            bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -insets.bottom),
        ])
    }
}
