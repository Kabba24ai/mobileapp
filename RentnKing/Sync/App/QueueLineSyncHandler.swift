//
//  QueueLineSyncHandler.swift
//  RentnKing — Sync App layer (Foundation only)
//
//  Checklist-driven Queue Line (2026-09). The former queue_line.mark_staged
//  operation/handler (fuel/key mini-checklist) is retired: staging is now the
//  Delivery Checklist's explicit Save (delivery_checklist.prepare with
//  mark_staged), handled by ChecklistPrepareSyncHandler. What remains here are
//  the screen-facing helpers the board uses: the local-first overlay built
//  from the durable CHECKLIST operations, and the freshness line.
//

import Foundation

/// Screen-facing helpers over the engine for the Queue Line board.
enum KabbaQueueLineSync {

    private static let lastServerSyncKey = "kQueueLineLastServerSyncAt"
    private static let lastRefreshFailedKey = "kQueueLineLastRefreshFailed"

    /// Lane + chip overlay per order product, from the engine snapshot:
    /// staged/completed/in-transit local evidence, Pending Sync, Sync Issue.
    static func overlay() -> QueueLineLocalOverlay {
        guard let engine = KabbaSync.engine else { return QueueLineLocalOverlay() }
        return QueueLineLocalOverlay.from(engine.snapshot())
    }

    // MARK: Board freshness (server-confirmed vs cached vs pending)
    //
    // Per Show window (1.0.32): each window is its own server list with its own saved copy, so
    // "Updated" / "Offline · showing the list saved at …" always describes the list on screen.
    // `scope` "" is the default window (+ Tomorrow) and keeps the original keys.

    private static func key(_ base: String, scope: String) -> String { scope.isEmpty ? base : "\(base).\(scope)" }

    static func recordServerRefresh(succeeded: Bool, now: Date = Date(), scope: String = "") {
        let defaults = UserDefaults.standard
        if succeeded { defaults.set(now.timeIntervalSince1970, forKey: key(lastServerSyncKey, scope: scope)) }
        defaults.set(!succeeded, forKey: key(lastRefreshFailedKey, scope: scope))
    }

    static func lastServerSyncAt(scope: String = "") -> Date? {
        let raw = UserDefaults.standard.double(forKey: key(lastServerSyncKey, scope: scope))
        return raw > 0 ? Date(timeIntervalSince1970: raw) : nil
    }

    static var lastServerSyncAt: Date? { lastServerSyncAt() }

    static func lastRefreshFailed(scope: String = "") -> Bool { UserDefaults.standard.bool(forKey: key(lastRefreshFailedKey, scope: scope)) }

    static var lastRefreshFailed: Bool { lastRefreshFailed() }

    static func freshnessLine(pendingCount: Int, scope: String = "") -> String {
        QueueLineFreshness.line(lastServerSyncAt: lastServerSyncAt(scope: scope), lastRefreshFailed: lastRefreshFailed(scope: scope),
                                pendingCount: pendingCount)
    }
}
