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
            .withTintColor(LightTheme.danger, renderingMode: .alwaysOriginal)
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

    /// The departure of this delivery that Kabba refused because of damage and nobody dealt with yet.
    static func refusedDeparture(orderProductUniqueId: String, in operations: [SyncOperation]) -> SyncOperation? {
        refusedDepartures(orderProductUniqueId, in: operations).first
    }

    /// On My Way first, then an Arrived that was refused with it.
    static func refusedDepartures(_ orderProductUniqueId: String, in operations: [SyncOperation]) -> [SyncOperation] {
        guard !orderProductUniqueId.isEmpty else { return [] }
        return operations.filter { $0.isRefusedDeparture && $0.payload["order_product_unique_id"]?.stringValue == orderProductUniqueId }
            .sorted { $0.capturedAt < $1.capturedAt }
    }

    private static func notice(refused op: SyncOperation) -> Notice {
        let why = DamageRejectionCatalog.dispatchHold(serverMessage: op.attempts.lastErrorMessage)
        return Notice(title: why.headline, lines: saysWhatToDo(op) ? [why.detail] : [why.detail, callTheOffice])
    }

    /// What the alert says under its title.
    static func alertText(refused op: SyncOperation) -> String {
        let why = DamageRejectionCatalog.dispatchHold(serverMessage: op.attempts.lastErrorMessage)
        return why.detail + (saysWhatToDo(op) ? "" : " " + callTheOffice)
            + "\n\nOn My Way was not recorded. When the damage is cleared, press Load Map & Go again."
    }

    private static let callTheOffice = "Do not take it. Call the office."

    /// Kabba's own sentence names the machine, the damage and the office; it is not said twice.
    private static func saysWhatToDo(_ op: SyncOperation) -> Bool {
        op.attempts.lastErrorMessage?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    // MARK: - Waiting for the answer before the map opens

    /// Kabba can only refuse a departure where Damage Management is on. Everywhere else the map
    /// opens at once, as always.
    static func departureMayBeRefused() -> Bool {
        switch DamageFeature.current {
        case .on, .noAccess: return true
        case .unknown, .off: return false
        }
    }

    /// Calls back once, on the main queue: true when Kabba refused this step because of damage.
    /// No answer within a few seconds (or no connection) is no refusal: the driver goes on, and
    /// is told when the answer comes.
    static func waitForAnswer(_ operationId: String, limit: TimeInterval = 5, done: @escaping (Bool) -> Void) {
        var observer: NSObjectProtocol?
        var isDone = false
        let finish = { (refused: Bool) in
            guard !isDone else { return }
            isDone = true
            if let observer { NotificationCenter.default.removeObserver(observer) }
            done(refused)
        }
        let look = {
            guard let op = KabbaSync.engine?.operation(id: operationId) else { return finish(false) }
            switch op.state {
            case .needsAttention: finish(op.isRefusedDeparture)
            case .synced, .superseded: finish(false)
            // Tried, and the connection did not carry it.
            case .pending where op.attempts.attemptCount > 0 && op.attempts.lastAttemptedAt != nil && op.attempts.lastDisposition != nil: finish(false)
            case .pending, .syncing: break
            }
        }
        observer = NotificationCenter.default.addObserver(forName: .kabbaSyncOperationChanged, object: nil, queue: .main) { note in
            if note.userInfo?["operationId"] as? String == operationId { look() }
        }
        DispatchQueue.main.async(execute: look)
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) { finish(false) }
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

    private var waiting: [String] = []
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .kabbaSyncOperationChanged, object: nil, queue: .main) { [weak self] note in
            guard note.userInfo?["state"] as? String == SyncState.needsAttention.rawValue,
                  let id = note.userInfo?["operationId"] as? String, let op = KabbaSync.engine?.operation(id: id), op.isRefusedDeparture,
                  // Arrived is refused together with its On My Way: that is said once.
                  op.payload["equipment_driver_status"]?.stringValue != DriverStageOverlay.arrivalStatus
                    || DispatchDamageNotice.refusedDepartures(op.payload["order_product_unique_id"]?.stringValue ?? "", in: KabbaSync.engine?.snapshot() ?? []).first?.id == id
            else { return }
            if self?.waiting.contains(id) == false { self?.waiting.append(id) }
            self?.tell()
        })
        // Refused while the driver was in Maps: said when Kabba is opened again.
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.tell()
        })
    }

    private func tell() {
        guard UIApplication.shared.applicationState == .active, let id = waiting.first else { return }
        guard let op = KabbaSync.engine?.operation(id: id), op.isRefusedDeparture else {
            waiting.removeFirst()
            return tell()
        }
        guard let top = UIApplication.getTopViewController(), !(top is UIAlertController), !top.isBeingDismissed, !top.isBeingPresented,
              top.presentedViewController == nil else {
            // Something else is on the screen: again in a moment.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.tell() }
            return
        }
        waiting.removeFirst()
        let why = DamageRejectionCatalog.dispatchHold(serverMessage: op.attempts.lastErrorMessage)
        let alert = UIAlertController(title: why.headline, message: DispatchDamageNotice.alertText(refused: op), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in DispatchQueue.main.async { self?.tell() } })
        top.present(alert, animated: true)
    }
}
