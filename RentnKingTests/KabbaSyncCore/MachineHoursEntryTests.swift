//
//  MachineHoursEntryTests.swift
//  KabbaSyncCoreTests — machine hours typed on Rental Ready (2026-12-18)
//

import Foundation
import XCTest
#if canImport(KabbaSyncCore)
@testable import KabbaSyncCore
#endif

final class MachineHoursEntryTests: XCTestCase {

    private func sent(_ typed: String?) -> String? { MachineHoursEntry.read(typed).requestValue }

    func testNothingTypedSendsWhatTheAppAlwaysSent() {
        for typed in [nil, "", "  ", "\n", "\u{00A0}"] as [String?] {
            XCTAssertEqual(MachineHoursEntry.read(typed), .blank)
            XCTAssertEqual(sent(typed), "0")
        }
    }

    func testTheTypedReadingIsSent() {
        XCTAssertEqual(sent("1234"), "1234")
        XCTAssertEqual(sent("1234.5"), "1234.5")
        XCTAssertEqual(sent(" 1234.5 "), "1234.5")
        XCTAssertEqual(sent("007"), "7")
        XCTAssertEqual(sent("12."), "12")
        XCTAssertEqual(sent(".5"), "0.5")
        XCTAssertEqual(sent("0"), "0")
    }

    func testOneDecimalIsKeptTheWayTheServerRounds() {
        XCTAssertEqual(sent("12.34"), "12.3")
        XCTAssertEqual(sent("12.35"), "12.4")
        XCTAssertEqual(sent("1234.96"), "1235")
    }

    func testCommasGroupThousandsOnly() {
        XCTAssertEqual(sent("1,234.5"), "1234.5")
        XCTAssertEqual(sent("12,345"), "12345")
        XCTAssertEqual(sent("1,234,567.8"), "1234567.8")
        // The server strips every comma: "1234,5" would become 12345 hours.
        for typed in ["1234,5", "1,23", "12,34.5", ",5", "1,", "1,2345"] {
            XCTAssertNil(sent(typed), typed)
        }
    }

    func testWhatIsNotANumberIsNeverSentAndNeverBecomesZero() {
        for typed in [".", "12..5", "1.2.3", "abc", "n/a", "-5", "+5", "1e5", "1234h"] {
            XCTAssertEqual(MachineHoursEntry.read(typed), .unreadable, typed)
            XCTAssertNil(sent(typed), typed)
        }
    }

    func testTheLargestReadingTheServerHolds() {
        XCTAssertEqual(sent("9999999.9"), "9999999.9")
        XCTAssertNil(sent("9999999.94"), "rounds to the limit, but the server refuses the number as typed")
        XCTAssertNil(sent("10000000"))
        XCTAssertNil(sent("99999999999999999999999999999999999999999999999999"))
    }

    // MARK: Lower than the reading on file

    func testALowerReadingAsksFirst() {
        let lowered = MachineHoursEntry.read("1,200.5").lowered(onFile: "1234.5")
        XCTAssertEqual(lowered, .init(previous: Decimal(string: "1234.5")!, entered: Decimal(string: "1200.5")!))
        XCTAssertEqual(lowered?.message,
                       "The equipment hours you entered are lower than the previously recorded hours.\n\n"
                        + "Previous Hours: 1,234.5\nEntered Hours: 1,200.5\n\n"
                        + "Please double-check your entry and confirm that the new equipment hours are accurate.")
    }

    func testNothingIsAskedWhenTheReadingIsNotLower() {
        XCTAssertNil(MachineHoursEntry.read("1234.5").lowered(onFile: "1234.5"))
        XCTAssertNil(MachineHoursEntry.read("1300").lowered(onFile: "1234.5"))
        XCTAssertNil(MachineHoursEntry.read("5").lowered(onFile: ""), "no hours on file")
        XCTAssertNil(MachineHoursEntry.read("5").lowered(onFile: nil))
        XCTAssertNil(MachineHoursEntry.read("5").lowered(onFile: "0"))
        XCTAssertNil(MachineHoursEntry.read("").lowered(onFile: "1234.5"), "nothing typed")
        XCTAssertNil(MachineHoursEntry.read("0").lowered(onFile: "1234.5"), "the server ignores a 0 here")
        XCTAssertNil(MachineHoursEntry.read("12..5").lowered(onFile: "1234.5"))
    }

    // MARK: A save that was not accepted

    func testARefusalBecauseOfTheHoursShowsTheServersWords() {
        let body: [String: Any] = [
            "success": false, "message": "Validation failed.",
            "errors": ["checklist": ["The checklist field is required."], "equipment_hours": ["The equipment hours field is required."]],
            "error": ["code": "VALIDATION_FAILED", "message": "Validation failed.", "retryable": false],
        ]
        let message = RentalReadySaveFailure.message(refusal: body)
        XCTAssertEqual(message, "Not saved. The equipment hours field is required.\n\nEverything you entered is still here.")
    }

    func testAnyOtherRefusalIsShownToo() {
        let rented: [String: Any] = [
            "success": false, "message": "Rental Ready inspection cannot be submitted while equipment is currently rented to a customer.",
            "errors": [String: Any](), "error": ["code": "EQUIPMENT_CURRENTLY_RENTED", "message": "", "retryable": false],
        ]
        XCTAssertEqual(RentalReadySaveFailure.message(refusal: rented),
                       "Not saved. Rental Ready inspection cannot be submitted while equipment is currently rented to a customer.\n\nEverything you entered is still here.")
        XCTAssertEqual(RentalReadySaveFailure.message(refusal: ["success": false]), RentalReadySaveFailure.notConfirmed)
    }

    func testSignedOutAndUpdateRequiredKeepTheirOwnScreens() {
        XCTAssertNil(RentalReadySaveFailure.message(refusal: ["error": ["code": "UNAUTHENTICATED", "message": "Unauthenticated."]]))
        XCTAssertNil(RentalReadySaveFailure.message(refusal: ["error_code": "APP_UPDATE_REQUIRED", "message": "Update"]))
    }
}
