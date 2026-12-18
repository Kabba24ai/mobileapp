//
//  RentalReadyMachineHoursHostedTests.swift
//  RentnKingHostedTests — machine hours typed on Rental Ready (2026-12-18)
//
//  The real Rental Ready scene, its real Save button and the app's own web helper, against a
//  small server on this device's loopback address. What arrives there is what Kabba would get.
//

import Network
import ObjectMapper
import XCTest
@testable import RentnKing

final class RentalReadyMachineHoursHostedTests: XCTestCase {

    private var server: RentalReadyLoopback!
    private var savedBaseURL: String?
    private var savedRoot: UIViewController?
    private var window: UIWindow?

    override func setUpWithError() throws {
        try super.setUpWithError()
        server = try RentalReadyLoopback()
        savedBaseURL = UserDefaults.standard.baseURL
        UserDefaults.standard.baseURL = "http://127.0.0.1:\(server.port)/api/admin/v1/"
        window = try XCTUnwrap(GlobalMainConstants.appDelegate?.window)
        savedRoot = window?.rootViewController
    }

    override func tearDown() {
        window?.rootViewController?.dismiss(animated: false)
        window?.rootViewController = savedRoot
        UserDefaults.standard.baseURL = savedBaseURL
        server.stop()
        super.tearDown()
    }

    // MARK: Harness

    private func screen(hoursOnFile: Any = "1234.5") throws -> RantalReadyVC {
        let screen = try XCTUnwrap(UIStoryboard(name: "Equipment", bundle: nil).instantiateViewController(withIdentifier: "RantalReadyVC") as? RantalReadyVC)
        screen.strID = "EQP-TEST-0001"
        screen.selectTequID = "44"
        screen.objRentalReadyData = MachineModel(map: Map(mappingType: .fromJSON, JSON: ["id": 1, "unique_id": "EQP-TEST-0001", "equipment_hours": hoursOnFile]))
        screen.arrRentalReady = [RentalReadyModel(map: Map(mappingType: .fromJSON, JSON: [
            "unique_id": "QST-1", "question_name": "Fuel Level", "selected_answer": "ANS-1",
            "answers": [["unique_id": "ANS-1", "answer_name": "Full", "type": "Rental Ready"]],
        ]))!]
        window?.rootViewController = UINavigationController(rootViewController: screen)
        screen.loadViewIfNeeded()
        pump(0.1)
        return screen
    }

    /// Types through the field's own delegate, as the keyboard does.
    private func type(_ text: String, in screen: RantalReadyVC) {
        let field = screen.txtMachineHr!
        for character in text {
            let end = NSRange(location: (field.text ?? "").utf16.count, length: 0)
            if screen.textField(field, shouldChangeCharactersIn: end, replacementString: String(character)) {
                field.text = (field.text ?? "") + String(character)
            }
        }
    }

    private func save(_ screen: RantalReadyVC) { screen.btnUpdateDataClicked(screen.btnRentalReady) }

    private func pump(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func wait(_ timeout: TimeInterval = 8, until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { pump(0.02) }
    }

    private func alert() throws -> UIAlertController {
        wait { (getTopViewController as? UIAlertController)?.isBeingPresented == false }
        return try XCTUnwrap(getTopViewController as? UIAlertController, "no message on screen")
    }

    private func tap(_ title: String, on alert: UIAlertController) throws {
        typealias Handler = @convention(block) (UIAlertAction) -> Void
        let action = try XCTUnwrap(alert.actions.first { $0.title == title })
        let handler = action.value(forKey: "handler").map { unsafeBitCast($0 as AnyObject, to: Handler.self) }
        alert.dismiss(animated: false)
        wait { getTopViewController !== alert }
        handler?(action)
    }

    /// The app's own "saved" message, closed here so that it cannot appear during the next test.
    private func closeSavedMessage(file: StaticString = #filePath, line: UInt = #line) throws {
        let shown = try alert()
        XCTAssertEqual(shown.message, "Updated successfully.", file: file, line: line)
        shown.dismiss(animated: false)
        wait { getTopViewController !== shown }
    }

    private func savedHours(file: StaticString = #filePath, line: UInt = #line) throws -> String {
        wait { !self.server.saves.isEmpty }
        let body = try XCTUnwrap(server.saves.first, "nothing was sent", file: file, line: line)
        XCTAssertEqual(server.saves.count, 1, file: file, line: line)
        XCTAssertEqual(body["equipment_unique_id"] as? String, "EQP-TEST-0001", file: file, line: line)
        XCTAssertEqual(body["user_id"] as? String, "44", file: file, line: line)
        XCTAssertEqual((body["checklist"] as? [[String: Any]])?.first?["answer_unique_id"] as? String, "ANS-1", file: file, line: line)
        try closeSavedMessage(file: file, line: line)
        return try XCTUnwrap(body["equipment_hours"] as? String, "the server requires a string", file: file, line: line)
    }

    // MARK: What is sent

    func testTheTypedReadingReachesTheServer() throws {
        let screen = try screen()
        type("1,240.5", in: screen)
        XCTAssertEqual(screen.txtMachineHr.text, "1,240.5")
        save(screen)
        XCTAssertEqual(try savedHours(), "1240.5")
    }

    func testNothingTypedSendsZeroAsBefore() throws {
        let screen = try screen()
        save(screen)
        XCTAssertEqual(try savedHours(), "0")
    }

    func testAUnitWithoutHoursTakesItsFirstReading() throws {
        let screen = try screen(hoursOnFile: 0)
        type("12.5", in: screen)
        save(screen)
        XCTAssertEqual(try savedHours(), "12.5")
    }

    func testWhatIsNotANumberIsNotSentAndStaysOnScreen() throws {
        let screen = try screen()
        type("12..5", in: screen)
        save(screen)
        XCTAssertEqual(try alert().message, MachineHoursEntry.unreadableMessage)
        pump(0.3)
        XCTAssertTrue(server.saves.isEmpty)
        XCTAssertEqual(screen.txtMachineHr.text, "12..5")
    }

    // MARK: Lower than the reading on file

    func testALowerReadingIsSentOnlyAfterConfirmHours() throws {
        let screen = try screen()
        type("1200", in: screen)
        save(screen)
        let first = try alert()
        XCTAssertEqual(first.title, "Confirm Equipment Hours")
        XCTAssertTrue(first.message?.contains("Previous Hours: 1,234.5\nEntered Hours: 1,200") == true, first.message ?? "")
        try tap("Go Back", on: first)
        pump(0.3)
        XCTAssertTrue(server.saves.isEmpty, "Go Back saves nothing")
        XCTAssertEqual(screen.txtMachineHr.text, "1200", "and keeps the entry")

        save(screen)
        try tap("Confirm Hours", on: alert())
        XCTAssertEqual(try savedHours(), "1200")
    }

    // MARK: A save that fails

    func testARefusalShowsTheServersWordsAndKeepsWhatWasTyped() throws {
        server.answer = (422, #"{"success":false,"message":"Validation failed.","errors":{"equipment_hours":["The equipment hours field must be a string."]},"error":{"code":"VALIDATION_FAILED","message":"Validation failed.","retryable":false},"error_code":"VALIDATION_FAILED"}"#)
        let screen = try screen()
        type("1300", in: screen)
        save(screen)
        let shown = try alert()
        XCTAssertEqual(shown.message, "Not saved. The equipment hours field must be a string.\n\nEverything you entered is still here.")
        shown.dismiss(animated: false)
        wait { getTopViewController !== shown }

        XCTAssertTrue(getTopViewController === screen, "the inspection stays open")
        screen.setTheView()   // what coming back to the screen does
        XCTAssertEqual(screen.txtMachineHr.text, "1300")

        server.answer = RentalReadyLoopback.saved
        save(screen)
        wait { self.server.saves.count == 2 }
        XCTAssertEqual(server.saves.last?["equipment_hours"] as? String, "1300", "the same reading, sent again")
        try closeSavedMessage()
    }

    func testAnAnswerThatIsNotKabbasShowsPlainWords() throws {
        server.answer = (502, "<html>Bad gateway</html>")
        let screen = try screen()
        type("1300", in: screen)
        save(screen)
        let message = try XCTUnwrap(try alert().message)
        XCTAssertEqual(message, RentalReadySaveFailure.notConfirmed)
        XCTAssertFalse(message.contains("updateRantalReady"))
        XCTAssertEqual(screen.txtMachineHr.text, "1300")
    }
}

/// Answers the Rental Ready save with `answer` and everything else with an empty list.
private final class RentalReadyLoopback {
    static let saved = (200, #"{"success":true,"message":"Checklist saved successfully"}"#)

    private let listener: NWListener
    private let queue = DispatchQueue(label: "rental-ready-loopback")
    private let lock = NSLock()
    private var bodies: [[String: Any]] = []
    private var next = RentalReadyLoopback.saved
    let port: UInt16

    var saves: [[String: Any]] { lock.withLock { bodies } }
    var answer: (Int, String) {
        get { lock.withLock { next } }
        set { lock.withLock { next = newValue } }
    }

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.signal() }
            if case .failed = state { ready.signal() }
        }
        var accept: ((NWConnection) -> Void)?
        listener.newConnectionHandler = { accept?($0) }
        listener.start(queue: queue)
        _ = ready.wait(timeout: .now() + 5)
        port = try XCTUnwrap(listener.port?.rawValue)
        queue.sync { accept = { [weak self] in self?.serve($0) } }
    }

    func stop() { listener.cancel() }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, Data())
    }

    private func receive(_ connection: NWConnection, _ buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, done, error in
            guard let self = self else { return }
            let all = buffer + (data ?? Data())
            guard let split = all.range(of: Data("\r\n\r\n".utf8)) else {
                if !done && error == nil { self.receive(connection, all) }
                return
            }
            let head = String(decoding: all[..<split.lowerBound], as: UTF8.self)
            let length = head.lowercased().components(separatedBy: "\r\n").first { $0.hasPrefix("content-length:") }
                .flatMap { Int($0.dropFirst(15).trimmingCharacters(in: .whitespaces)) } ?? 0
            let body = all[split.upperBound...]
            if body.count < length && !done && error == nil { return self.receive(connection, all) }

            var answer = (200, #"{"success":true,"data":[]}"#)
            if head.hasPrefix("POST"), head.contains("save-rental-ready") {
                self.lock.withLock { self.bodies.append((try? JSONSerialization.jsonObject(with: Data(body)) as? [String: Any]) ?? [:]) }
                answer = self.answer
            }
            let text = "HTTP/1.1 \(answer.0) Test\r\nContent-Type: application/json\r\nContent-Length: \(answer.1.utf8.count)\r\nConnection: close\r\n\r\n\(answer.1)"
            connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
