//
//  DispatchDamageNotice.swift
//  RentnKing
//
//  Equipment Damage Management, what a driver must know on the Dispatch row and
//  on the Driver Checklist:
//   - a machine that is coming back has known damage (the server's
//     `return_attention`, present only with the module on), and
//   - a machine was refused at On My Way because it is on hold for damage.
//  Both are said under the machine's name, in the dark screens' own style: the
//  red triangle the row already uses for "overdue". No money, no customer.
//

import UIKit

enum DispatchDamageNotice {

    /// More than this does not fit a row; the rest is counted.
    private static let shownFindings = 3

    struct Notice: Equatable {
        let title: String
        let lines: [String]
    }

    /// What the machine's line says besides its name; nil when there is nothing to say.
    static func notice(for row: SchedulesModel, operations: [SyncOperation]) -> Notice? {
        if row.is_delivered == false {
            guard let refused = refusedDeparture(orderProductUniqueId: row.unique_id ?? "", in: operations) else { return nil }
            return notice(refused: refused)
        }
        guard row.is_returned != true, let known = DamageReturnAttention.from(any: row.return_attention) else { return nil }
        var lines = Array(known.lines.prefix(shownFindings))
        let more = known.openFindings - lines.count
        if more > 0, !lines.isEmpty { lines.append(more == 1 ? "1 more" : "\(more) more") }
        return Notice(title: known.title, lines: lines)
    }

    /// The machine's name with the notice under it. Nothing to say gives exactly the plain name.
    static func apply(_ notice: Notice?, name: String, to label: UILabel) {
        guard let notice else {
            label.accessibilityLabel = nil
            label.text = name
            return
        }
        let font = label.font ?? SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, size: 18)
        let color = label.textColor ?? .primary
        let small = SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, size: 14)
        let regular = SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, size: 14)

        let text = NSMutableAttributedString(string: name, attributes: [.font: font, .foregroundColor: color])
        text.append(NSAttributedString(string: "\n", attributes: [.font: small]))
        let sign = NSTextAttachment()
        sign.image = UIImage(systemName: "exclamationmark.triangle.fill",
                             withConfiguration: UIImage.SymbolConfiguration(pointSize: small.pointSize, weight: .bold))?
            .withTintColor(.systemRed, renderingMode: .alwaysOriginal)
        text.append(NSAttributedString(attachment: sign))
        text.append(NSAttributedString(string: "  " + notice.title, attributes: [.font: small, .foregroundColor: color]))
        for line in notice.lines {
            text.append(NSAttributedString(string: "\n" + line, attributes: [.font: regular, .foregroundColor: color]))
        }
        label.numberOfLines = 0
        label.attributedText = text
        label.accessibilityLabel = ([name, notice.title] + notice.lines).joined(separator: ". ")
    }

    // MARK: - On My Way refused

    static let refusalCode = "DAMAGE_HOLD"

    /// The departure of this delivery that Kabba refused because of damage and nobody dealt with yet.
    static func refusedDeparture(orderProductUniqueId: String, in operations: [SyncOperation]) -> SyncOperation? {
        guard !orderProductUniqueId.isEmpty else { return nil }
        return operations.last {
            isRefusal($0) && $0.payload["order_product_unique_id"]?.stringValue == orderProductUniqueId
        }
    }

    static func isRefusal(_ op: SyncOperation) -> Bool {
        op.type == EffectiveFieldState.driverChecklistType && op.state == .needsAttention && op.attempts.lastErrorCode == refusalCode
    }

    private static func notice(refused op: SyncOperation) -> Notice {
        let why = DamageRejectionCatalog.dispatchHold(serverMessage: op.attempts.lastErrorMessage)
        return Notice(title: why.headline, lines: [why.detail, "Do not take it. Call the office."])
    }
}

/// Tells the driver at once, wherever the app is: the answer to On My Way can arrive while the
/// checklist is already left, or much later when the phone has service again.
final class DamageHoldAlert {

    private static var shared: DamageHoldAlert?

    static func start() {
        guard shared == nil else { return }
        shared = DamageHoldAlert()
    }

    private var told: Set<String> = []
    private var waiting: [String] = []
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .kabbaSyncOperationChanged, object: nil, queue: .main) { [weak self] note in
            guard note.userInfo?["state"] as? String == SyncState.needsAttention.rawValue,
                  let id = note.userInfo?["operationId"] as? String else { return }
            self?.refused(id)
        })
        // Refused while the driver was in Maps: said when Kabba is opened again.
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.tell()
        })
    }

    private func refused(_ id: String) {
        guard let op = KabbaSync.engine?.operation(id: id), DispatchDamageNotice.isRefusal(op) else {
            return
        }
        if !waiting.contains(id) { waiting.append(id) }
        tell()
    }

    private func tell() {
        guard UIApplication.shared.applicationState == .active else { return }
        while let id = waiting.first {
            guard let op = KabbaSync.engine?.operation(id: id), DispatchDamageNotice.isRefusal(op),
                  told.insert("\(id)|\(op.attempts.attemptCount)").inserted else {
                waiting.removeFirst()
                continue
            }
            guard let top = UIApplication.getTopViewController(),
                  !(top is UIAlertController), !top.isBeingDismissed, !top.isBeingPresented else {
                // Something else is on the screen: again in a moment.
                told.remove("\(id)|\(op.attempts.attemptCount)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.tell() }
                return
            }
            waiting.removeFirst()
            let why = DamageRejectionCatalog.dispatchHold(serverMessage: op.attempts.lastErrorMessage)
            let alert = UIAlertController(title: why.headline, message: "\(why.detail)\n\n\(why.advice)", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
                DispatchQueue.main.async { self?.tell() }
            })
            top.present(alert, animated: true)
            return
        }
    }
}
