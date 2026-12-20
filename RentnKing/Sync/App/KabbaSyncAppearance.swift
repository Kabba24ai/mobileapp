//
//  KabbaSyncAppearance.swift
//  RentnKing — Sync App layer (app-specific glue)
//
//  Maps the app's design language (Colour.xcassets + Roboto) onto the
//  self-contained sync UI, and offers the one-line toast helper call sites use.
//

import UIKit

extension SyncStatusTheme {
    /// Kabba's light palette: teal accent, gray secondary text, Roboto.
    static var kabba: SyncStatusTheme {
        SyncStatusTheme(
            background: UIColor.background,
            card: UIColor.backgroundDark,
            accent: UIColor.secondary,
            text: LightTheme.text,
            secondaryText: LightTheme.secondaryText,
            success: LightTone.green.foreground,
            warning: LightTone.amber.foreground,
            bold: { SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Bold, size: Double($0)) },
            regular: { SetTheFont(fontName: GlobalMainConstants.APP_FONT_Roboto_Regular, size: Double($0)) }
        )
    }
}

extension KabbaSync {
    /// Shows the "Saved · Pending Sync → Synced / Needs Attention" toast for an operation
    /// that was just enqueued. No-op when the engine is unavailable or the id is nil.
    static func showStatusToast(for operationId: String?) {
        guard let operationId = operationId else { return }
        DispatchQueue.main.async {
            SyncStatusToast.show(operationId: operationId,
                                 in: GlobalMainConstants.appDelegate?.window,
                                 theme: .kabba)
        }
    }

    /// A brief non-blocking confirmation (no button, ~1.3s, survives the
    /// navigation that follows). Means DURABLE LOCAL success — never implies
    /// the server already synchronized.
    static func showConfirmationToast(_ text: String, duration: TimeInterval = 1.3) {
        DispatchQueue.main.async {
            SyncStatusToast.showMessage(text,
                                        in: GlobalMainConstants.appDelegate?.window,
                                        theme: .kabba,
                                        duration: duration)
        }
    }

    /// The one way a screen finishes after a DURABLE save on this phone (MOBILE-QUALITY-01,
    /// item 06): a ~1 s confirmation that needs no tap, and the screen moves on at once. A
    /// blocking alert followed by a timed pop raced UIKit — the OK looked disabled and the pop
    /// was dropped, leaving the employee on the screen with several Backs to go. Call it only
    /// after the save is on disk; the words must never claim Kabba already has it.
    static func confirmSavedOnPhone(_ text: String, then route: () -> Void) {
        showConfirmationToast(text, duration: 1.0)
        route()
    }
}
