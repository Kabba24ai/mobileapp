//
//  DamageTicketHandoffViewController.swift
//  RentnKing — Equipment, Damages (1.0.35)
//
//  After "Save Damage & Continue to Service Ticket": the damage is saved once, on this phone,
//  and sent by the Sync Engine as every report is (a yard without reception included). When
//  Kabba has it, this page continues to the existing service ticket form, filled in from the
//  damage — or to the open ticket already linked to it. The ticket is created only by that
//  form's own submit. Nothing here sends the report twice or creates a ticket by itself.
//

import SafariServices
import UIKit

final class DamageTicketHandoffViewController: LightPageViewController {

    private let machine: DamageMachine
    private let reportId: String
    private let state: () -> DamageTicketHandoffState
    private let status = UIStackView.light(spacing: 10)
    private var shown: DamageTicketHandoffState?

    init(_ machine: DamageMachine, reportId: String, state: (() -> DamageTicketHandoffState)? = nil) {
        self.machine = machine
        self.reportId = reportId
        self.state = state ?? { DamageTicketHandoffState.of(KabbaDamageSync.operation(reportId)) }
        super.init(title: "Service ticket")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 12
        scroll.accessibilityIdentifier = "damage.handoff.page"
        stack.addArrangedSubview(UILabel.light([machine.code, machine.name].filter { !$0.isEmpty }.joined(separator: " · "), size: 12, color: LightTheme.secondaryText))
        let saved = LightNote("The damage is saved. It is sent to Kabba once, like every report from this phone.", tone: .info, title: "Damage saved")
        saved.accessibilityIdentifier = "damage.handoff.saved"
        stack.addArrangedSubview(saved)
        stack.addArrangedSubview(status)
        stack.addArrangedSubview(LightButton("Done", identifier: "damage.handoff.done") { [weak self] in self?.leave() })
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: KabbaDamageSync.didChange, object: nil)
        show()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func changed() { show() }

    private func show() {
        let now = state()
        guard now != shown else { return }
        shown = now
        status.removeAllArranged()
        let line: (String) -> UILabel = { words in
            let label = UILabel.light(words, size: 14)
            label.accessibilityIdentifier = "damage.handoff.status"
            return label
        }
        switch now {
        case .waiting:
            status.addArrangedSubview(line("Waiting to send the damage report to Kabba. It goes as soon as there is a connection; this page continues by itself."))
        case .sending:
            status.addArrangedSubview(line("Sending the damage report to Kabba…"))
        case .retrying(let why):
            status.addArrangedSubview(LightNote("Not sent yet: \(why) It is tried again by itself.", tone: .warning))
        case .needsAttention(let why):
            let note = LightNote("\(why)\nThe report is kept on this phone. Open the machine's page to decide what happens to it. No service ticket was started.", tone: .danger, title: "The damage report did not reach Kabba")
            note.accessibilityIdentifier = "damage.handoff.failed"
            status.addArrangedSubview(note)
        case .noHandoff:
            status.addArrangedSubview(LightNote("Kabba has the damage. This Kabba does not open the service ticket form from the phone: create the ticket in Kabba on the web.", tone: .info))
        case .unknown:
            status.addArrangedSubview(LightNote("This report is no longer on this phone. Check the machine's page for the damage and its service ticket.", tone: .info))
        case .ready(let handoff):
            ready(handoff)
        }
        UIAccessibility.post(notification: .layoutChanged, argument: status)
    }

    private func ready(_ handoff: DamageServiceTicketHandoff) {
        if handoff.isLinked {
            let number = handoff.ticket.map { $0.number ?? "Ticket \($0.id)" } ?? "A service ticket"
            let note = LightNote("\(number) is already open for this damage. No new ticket is needed.", tone: .info, title: "Service ticket linked")
            note.accessibilityIdentifier = "damage.handoff.linked"
            status.addArrangedSubview(note)
            if let url = handoff.webURL {
                status.addArrangedSubview(LightButton("Open \(number) in Kabba", style: .outline, identifier: "damage.handoff.open") { [weak self] in self?.open(url) })
            }
            return
        }
        let words = UILabel.light("Kabba has the damage. Continue to the service ticket form: it is filled in from the damage. The ticket is created only when you submit that form.", size: 14)
        words.accessibilityIdentifier = "damage.handoff.ready"
        status.addArrangedSubview(words)
        if let url = handoff.webURL {
            status.addArrangedSubview(LightButton("Continue to Service Ticket", style: .primary, identifier: "damage.handoff.continue") { [weak self] in self?.open(url) })
            status.addArrangedSubview(UILabel.light("Opens Kabba on the web. Sign in there if asked.", size: 12, color: LightTheme.secondaryText))
        }
    }

    private func open(_ url: URL) {
        present(SFSafariViewController(url: url), animated: true)
    }
}
