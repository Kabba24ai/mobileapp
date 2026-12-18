//
//  MachineHoursEntry.swift
//  RentnKing — Sync Core (Foundation only)
//
//  "Machine Hours" on the Rental Ready screen (2026-12-18). Until 1.0.33 the screen always
//  sent "0", so what the employee typed was lost.
//
//  The rules are the server's (App\Support\Equipment\EquipmentHoursReading) and the web's
//  Confirm Equipment Hours dialog, so the phone, the web and the saved reading agree:
//
//      nothing typed          → "0", exactly as before. The server requires the field and reads
//                               a 0 on a unit that already has hours as "no reading"
//      1,234.5                → 1234.5. Commas group thousands; one decimal is kept
//      1234,5 · 12..5 · .     → not a number. The employee is asked to correct it. The server
//                               would read "1234,5" as 12345, so it is never sent
//      lower than on file     → allowed, after Confirm Equipment Hours
//

import Foundation

enum MachineHoursEntry: Equatable {

    /// Nothing was typed.
    case blank
    /// The reading the server will store.
    case reading(Decimal)
    /// Something was typed that is not a usable number.
    case unreadable

    /// The largest reading the server can hold (EquipmentHoursReading::MAX).
    static let maximum = Decimal(string: "9999999.9", locale: Locale(identifier: "en_US_POSIX"))!

    static func read(_ typed: String?) -> MachineHoursEntry {
        let text = (typed ?? "").components(separatedBy: .whitespacesAndNewlines).joined()
        if text.isEmpty { return .blank }

        let grouped = text.range(of: #"^[0-9]{1,3}(,[0-9]{3})+(\.[0-9]*)?$"#, options: .regularExpression) != nil
        let plain = text.range(of: #"^([0-9]+(\.[0-9]*)?|\.[0-9]+)$"#, options: .regularExpression) != nil
        guard grouped || plain,
              let number = Decimal(string: text.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")),
              number <= maximum else { return .unreadable }

        var exact = number
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 1, .plain)   // one decimal, 12.35 → 12.4, as the server does
        return .reading(rounded)
    }

    /// What `equipment_hours` carries. nil = do not send; ask the employee to correct the entry.
    var requestValue: String? {
        switch self {
        case .blank: return "0"
        case .reading(let value): return "\(value)"
        case .unreadable: return nil
        }
    }

    static let unreadableMessage = "Machine Hours must be a number, for example 1234.5. Correct it, or clear it if you did not read the meter."

    // MARK: - Lower than the reading on file

    /// The wording of the web's Confirm Equipment Hours dialog.
    struct Lowered: Equatable {
        let previous: Decimal
        let entered: Decimal

        static let title = "Confirm Equipment Hours"
        static let goBack = "Go Back"
        static let confirm = "Confirm Hours"

        var message: String {
            "The equipment hours you entered are lower than the previously recorded hours.\n\n"
                + "Previous Hours: \(Lowered.format(previous))\nEntered Hours: \(Lowered.format(entered))\n\n"
                + "Please double-check your entry and confirm that the new equipment hours are accurate."
        }

        private static func format(_ value: Decimal) -> String {
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: "en_US")
            formatter.numberStyle = .decimal
            formatter.maximumFractionDigits = 1
            return formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
        }
    }

    /// Set when a real reading is lower than the one on file. A 0 is not asked about: on a unit
    /// with hours the server ignores it.
    func lowered(onFile: String?) -> Lowered? {
        guard case .reading(let entered) = self, entered > 0,
              case .reading(let previous) = MachineHoursEntry.read(onFile),
              entered < previous else { return nil }
        return Lowered(previous: previous, entered: entered)
    }
}

/// What the employee reads when Kabba did not save a Rental Ready inspection. The screen stays
/// open with everything that was entered.
enum RentalReadySaveFailure {

    static let notConfirmed = "Kabba did not confirm that this was saved. Everything you entered is still here. Check the connection and try again."

    /// The server refused: its own words, the machine hours first. nil when the app already shows
    /// its own screen for the answer (signed out, update required).
    static func message(refusal body: [String: Any]) -> String? {
        let error = body["error"] as? [String: Any]
        let code = (error?["code"] as? String) ?? (body["error_code"] as? String)
        if code == "UNAUTHENTICATED" || code == "APP_UPDATE_REQUIRED" { return nil }

        let fields = body["errors"] as? [String: Any] ?? [:]
        let first = { (field: String) -> String? in
            ((fields[field] as? [Any])?.first as? String) ?? (fields[field] as? String)
        }
        let candidates = [first("equipment_hours")] + fields.keys.sorted().map(first)
            + [error?["message"] as? String, body["message"] as? String]
        let words = candidates.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
        guard let words = words else { return notConfirmed }
        return "Not saved. " + words + "\n\nEverything you entered is still here."
    }
}
