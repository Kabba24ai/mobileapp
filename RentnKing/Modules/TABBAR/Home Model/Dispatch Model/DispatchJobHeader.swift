//
//  DispatchJobHeader.swift
//  RentnKing — Dispatch, light look (2026-12-20)
//
//  The head of a job, the same on the Dispatch list, the Driver Checklist and On My Way:
//  date · time and driver, customer and phone, the machine, From / To, Directions.
//
//    • `DispatchJobPresentation` is what it says — read from the dispatch row, nothing
//      stored and no new workflow state: "in progress" is the saved driver progress the
//      list's green border stood for until now.
//    • Directions only shows the way (the customer's address in Maps). It saves nothing:
//      leaving is Load Map & Go, on the Driver Checklist.
//

import UIKit

struct DispatchJobPresentation: Equatable {

    var isDelivery = true
    /// "12/20/2026 · 9:00 AM"
    var dateTime = ""
    /// nil: nobody is assigned yet.
    var driver: String?
    /// "#5960"
    var orderNumber = ""
    var customer = ""
    var phone = ""
    var product = ""
    var from = DispatchJobPresentation.unknownPlace
    var to = DispatchJobPresentation.unknownPlace
    var isOverdue = false
    /// The driver has started this leg (saved Driver Checklist progress, or On My Way).
    var isInProgress = false
    /// The customer's address, for Directions.
    var customerAddress = ""

    static let unknownPlace = "Pending"

    var actionTitle: String {
        (isInProgress ? "Resume " : "Start ") + (isDelivery ? "Delivery" : "Return")
    }

    /// Start / Resume: teal for a delivery, purple for a return.
    var actionColor: UIColor { isDelivery ? LightTheme.teal : LightTheme.returnPurple }

    var hasDirections: Bool { !customerAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    init() {}

    /// `row` with the driver's durable trip stage applied (DriverStagePresentation);
    /// `hasSavedProgress`: a saved Driver Checklist for this machine and leg.
    init(row: SchedulesModel, hasSavedProgress: Bool) {
        isDelivery = row.is_delivered == false
        orderNumber = "#\(row.order?.id ?? 0)"
        customer = row.order?.customer_name ?? ""
        phone = row.order?.customer_phone ?? ""
        product = row.product_name ?? ""
        customerAddress = row.order?.objDeliveryAddress?.full_address ?? ""

        let store = row.objEquipment?.equipment_store?.name ?? Self.unknownPlace
        let customerPlace = customerAddress.isEmpty ? Self.unknownPlace : customerAddress
        if isDelivery {
            driver = row.delivery_employee?.name
            dateTime = Self.line(row.delivery_date, row.delivery_time)
            (from, to) = (store, customerPlace)
            isOverdue = row.is_delivery_overdue ?? false
            isInProgress = hasSavedProgress || !(row.delivery_checklist?.ready_to_go_at ?? "").isEmpty
        } else {
            driver = row.pickup_employee?.name
            dateTime = Self.line(row.pickup_date, row.pickup_time)
            (from, to) = (customerPlace, store)
            isOverdue = row.is_pickup_overdue ?? false
            isInProgress = hasSavedProgress || !(row.pickup_checklist?.ready_to_go_at ?? "").isEmpty
        }
    }

    private static func line(_ date: String?, _ time: String?) -> String {
        [date, time].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// From and To, one above the other, with the marks of the design: ○ where it starts, ◆ where it goes.
final class LightRoute: UIView {

    let fromLabel = UILabel.light(size: 14, color: LightTheme.secondaryText)
    let toLabel = UILabel.light(size: 14, color: LightTheme.secondaryText)
    private let start = UIImageView(image: UIImage(systemName: "circle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold)))
    private let end = UIImageView(image: UIImage(systemName: "diamond.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)))
    private let stem = UIView()

    init() {
        super.init(frame: .zero)
        stem.backgroundColor = LightTheme.timeline
        for mark in [start, end] {
            mark.tintColor = LightTheme.teal
            mark.contentMode = .center
            mark.isAccessibilityElement = false
        }
        for view in [stem, start, end, fromLabel, toLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            fromLabel.topAnchor.constraint(equalTo: topAnchor),
            fromLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            fromLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            toLabel.topAnchor.constraint(equalTo: fromLabel.bottomAnchor, constant: 10),
            toLabel.leadingAnchor.constraint(equalTo: fromLabel.leadingAnchor),
            toLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            toLabel.bottomAnchor.constraint(equalTo: bottomAnchor),
            start.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            start.centerYAnchor.constraint(equalTo: fromLabel.firstBaselineAnchor, constant: -5),
            end.centerXAnchor.constraint(equalTo: start.centerXAnchor),
            end.centerYAnchor.constraint(equalTo: toLabel.firstBaselineAnchor, constant: -5),
            stem.centerXAnchor.constraint(equalTo: start.centerXAnchor),
            stem.widthAnchor.constraint(equalToConstant: 1),
            stem.topAnchor.constraint(equalTo: start.bottomAnchor, constant: 2),
            stem.bottomAnchor.constraint(equalTo: end.topAnchor, constant: -2),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(from: String, to: String) {
        fromLabel.attributedText = Self.line("From: ", from)
        toLabel.attributedText = Self.line("To: ", to)
    }

    private static func line(_ word: String, _ place: String) -> NSAttributedString {
        let text = NSMutableAttributedString(string: word, attributes: [.foregroundColor: LightTheme.secondaryText, .font: LightFont.font(14)])
        text.append(NSAttributedString(string: place, attributes: [.foregroundColor: LightTheme.text, .font: LightFont.font(14, .medium)]))
        return text
    }
}

/// The head of a job. The Dispatch list adds Start / Resume beside Directions; the Driver
/// Checklist shows the machine and Review Assembly under it (`footer`).
final class DispatchJobHeader: UIView {

    let dateLabel = UILabel.light(size: 14, weight: .medium, color: LightTheme.secondaryText)
    /// The driver: a button on the Dispatch list (assign another), words on the Driver Checklist.
    let driverButton = DispatchJobHeader.iconButton(UIImage(named: "icon_users"), identifier: "dispatch.job.driver")
    let customerLabel = UILabel.light(size: 16, weight: .bold)
    let phoneButton = DispatchJobHeader.iconButton(UIImage(named: "icon_call"), identifier: "dispatch.job.phone")
    let productLabel = UILabel.light(size: 18, weight: .bold)
    /// The machine's options (Driver Checklist).
    let optionsLabel = UILabel.light(size: 14, color: LightTheme.secondaryText)
    let route = LightRoute()
    let progressBadge = LightBadge("In Progress", tone: .green)
    let directionsButton = LightButton("Directions", style: .outline, identifier: "dispatch.job.directions")
    let actionButton = LightButton("Start Delivery", style: .filled(LightTheme.teal), identifier: "dispatch.job.start")
    /// Under a line, below Directions.
    let footer = UIStackView.light(axis: .vertical, spacing: 8)

    private let topRow = UIStackView.light(axis: .horizontal, spacing: 8, alignment: .center)
    private let customerRow = UIStackView.light(axis: .horizontal, spacing: 8, alignment: .center)
    private let badges = UIStackView.light(axis: .horizontal, spacing: 6)
    private let buttons = UIStackView.light(axis: .horizontal, spacing: 8, alignment: .center)
    private let footerLine = UIView()

    init(hasAction: Bool) {
        super.init(frame: .zero)
        backgroundColor = LightTheme.card
        layer.cornerRadius = 12
        layer.borderWidth = 1
        layer.borderColor = LightTheme.divider.cgColor

        directionsButton.set(icon: UIImage(systemName: "arrow.triangle.turn.up.right.diamond"))
        actionButton.isHidden = !hasAction
        productLabel.accessibilityIdentifier = "dispatch.job.product"
        customerLabel.accessibilityIdentifier = "dispatch.job.customer"
        progressBadge.accessibilityIdentifier = "dispatch.job.inProgress"
        optionsLabel.isHidden = true

        [dateLabel, UIView(), driverButton].forEach(topRow.addArrangedSubview)
        [customerLabel, UIView(), phoneButton].forEach(customerRow.addArrangedSubview)
        for end in [driverButton, phoneButton] { end.setContentCompressionResistancePriority(.init(760), for: .horizontal) }
        customerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        dateLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        [progressBadge, UIView()].forEach(badges.addArrangedSubview)
        [directionsButton, actionButton].forEach(buttons.addArrangedSubview)
        // Compact, in the middle — never the full width.
        let centered = UIStackView.light([buttons], axis: .vertical, alignment: .center)
        footerLine.backgroundColor = LightTheme.divider
        footerLine.heightAnchor.constraint(equalToConstant: 1).isActive = true
        footerLine.isHidden = true
        footer.isHidden = true

        let stack = UIStackView.light([topRow, customerRow, productLabel, optionsLabel, route, badges, centered, footerLine, footer], spacing: 8)
        stack.setCustomSpacing(0, after: topRow)
        stack.setCustomSpacing(2, after: customerRow)
        stack.setCustomSpacing(12, after: badges)
        stack.setCustomSpacing(12, after: route)
        stack.setCustomSpacing(12, after: centered)
        stack.pin(to: self, insets: UIEdgeInsets(top: 4, left: 14, bottom: 12, right: 14))
        arrange()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ job: DispatchJobPresentation, showsOrderNumber: Bool) {
        dateLabel.text = job.dateTime
        Self.set(driverButton, title: job.driver ?? "+ Assign")
        driverButton.accessibilityLabel = job.driver.map { "Driver: \($0)" } ?? "Assign a driver"
        customerLabel.attributedText = Self.customerLine(job, showsOrderNumber: showsOrderNumber)
        customerLabel.accessibilityLabel = [job.isOverdue && showsOrderNumber ? "Overdue" : "", showsOrderNumber ? "Order \(job.orderNumber)" : "", job.customer]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        Self.set(phoneButton, title: job.phone)
        phoneButton.accessibilityLabel = "Call or message \(job.phone)"
        phoneButton.isHidden = job.phone.isEmpty
        productLabel.text = job.product
        route.show(from: job.from, to: job.to)
        badges.isHidden = !job.isInProgress || actionButton.isHidden
        directionsButton.isEnabled = job.hasDirections
        directionsButton.accessibilityLabel = "Directions"
        directionsButton.accessibilityHint = "Opens the customer's address in Maps. It does not record a departure."
        actionButton.set(style: .filled(job.actionColor))
        actionButton.set(title: job.actionTitle)
        actionButton.set(icon: job.isInProgress ? UIImage(systemName: "play.fill") : nil)
    }

    /// The machine and Review Assembly (Driver Checklist).
    func setFooter(_ view: UIView) {
        footer.removeAllArranged()
        footer.addArrangedSubview(view)
        footer.isHidden = false
        footerLine.isHidden = false
    }

    private static func customerLine(_ job: DispatchJobPresentation, showsOrderNumber: Bool) -> NSAttributedString {
        let font = LightFont.font(16, .bold)
        let text = NSMutableAttributedString()
        if showsOrderNumber {
            if job.isOverdue {
                let sign = NSTextAttachment()
                sign.image = UIImage(systemName: "exclamationmark.triangle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: font.pointSize - 2, weight: .bold))?
                    .withTintColor(LightTheme.danger, renderingMode: .alwaysOriginal)
                text.append(NSAttributedString(attachment: sign))
                text.append(NSAttributedString(string: " ", attributes: [.font: font]))
            }
            text.append(NSAttributedString(string: job.orderNumber + " ", attributes: [.font: font, .foregroundColor: LightTheme.text]))
        }
        text.append(NSAttributedString(string: job.customer, attributes: [.font: font, .foregroundColor: LightTheme.text]))
        return text
    }

    // At the largest text sizes the driver and the phone go under the words beside them.
    private func arrange() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        for row in [topRow, customerRow] {
            row.axis = stacked ? .vertical : .horizontal
            row.alignment = stacked ? .leading : .center
            row.arrangedSubviews[1].isHidden = stacked
        }
        buttons.axis = stacked ? .vertical : .horizontal
        buttons.alignment = stacked ? .fill : .center
        // On its own line the phone number and the driver wrap instead of being cut off.
        for button in [driverButton, phoneButton] {
            button.configuration?.titleLineBreakMode = stacked ? .byWordWrapping : .byTruncatingTail
        }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        arrange()
    }

    /// Teal words behind one of the app's own icons, as high as a finger needs.
    private static func iconButton(_ icon: UIImage?, identifier: String) -> UIButton {
        let button = UIButton(type: .system)
        var look = UIButton.Configuration.plain()
        look.image = icon?.withRenderingMode(.alwaysTemplate).resized(toHeight: 15)
        look.imagePadding = 6
        look.baseForegroundColor = LightTheme.teal
        look.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 0)
        look.titleLineBreakMode = .byTruncatingTail
        look.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = LightFont.font(15, .bold)
            return attributes
        }
        button.configuration = look
        button.accessibilityIdentifier = identifier
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: LightTheme.touch).isActive = true
        button.setContentHuggingPriority(.required, for: .horizontal)
        return button
    }

    private static func set(_ button: UIButton, title: String) {
        button.configuration?.title = title
    }
}

/// Directions could not open the address. Unlike the notice after Load Map & Go, nothing was saved.
enum DirectionsNotice {
    static let title = "Directions Unavailable"
    static let message = "Maps could not find this address. Check the address and your cellular or Wi-Fi service, then try again."

    static func alert() -> UIAlertController {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        return alert
    }
}

extension UIImage {
    /// The same picture drawn at another height, as wide as it then is; still a template.
    func resized(toHeight height: CGFloat) -> UIImage {
        guard size.height > 0 else { return self }
        let target = CGSize(width: size.width * height / size.height, height: height)
        return UIGraphicsImageRenderer(size: target).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
            .withRenderingMode(renderingMode)
    }
}
