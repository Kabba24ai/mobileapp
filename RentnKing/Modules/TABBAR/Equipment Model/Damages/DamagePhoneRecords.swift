//
//  DamagePhoneRecords.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  "From this phone": the reports, photos, videos and parts of one machine that were saved
//  here, and how far each one is. "Received" stands there only after Kabba confirmed it.
//  When Kabba refused one, the person decides here: try again, put a file on another report,
//  report again, or remove it.
//

import UIKit

/// Which of this phone's records a machine's page shows, and how they belong together.
struct DamagePhoneRecords {

    struct Group {
        /// nil: files and parts whose report or damage Kabba already has.
        let report: DamageSyncItem?
        let others: [DamageSyncItem]
    }

    let groups: [Group]

    /// What is not received yet, and what was received a short time ago, so a person sees it arrive.
    init(_ items: [DamageSyncItem], story: DamageStory?, now: Date = Date(), recent: TimeInterval = 12 * 3600) {
        let shown = items.filter { !$0.isReceived || now.timeIntervalSince($0.capturedAt) < recent }
        let reports = shown.filter { $0.kind == .report || $0.kind == .observation }
        let ids = Set(reports.map(\.id))
        var groups = reports.map { report in Group(report: report, others: shown.filter { $0.id != report.id && $0.clientReportId == report.id }) }
        let loose = shown.filter { item in item.kind != .report && item.kind != .observation && !ids.contains(item.clientReportId ?? "") }
        if !loose.isEmpty { groups.append(Group(report: nil, others: loose)) }
        self.groups = groups
    }

    static func words(_ item: DamageSyncItem) -> String {
        let name: String
        switch item.kind {
        case .report, .observation, .part: name = item.title.components(separatedBy: " · ").dropFirst().joined(separator: " · ")
        case .photo: name = item.caption ?? ""
        case .video: name = item.caption ?? ""
        }
        let kind: String
        switch item.kind {
        case .report: kind = "Damage report"
        case .observation: kind = "Observation"
        case .part: kind = "Part"
        case .photo: kind = "Photo"
        case .video: kind = "Video"
        }
        return name.isEmpty ? kind : "\(kind): \(name)"
    }

    static func tone(_ status: DamageSyncItem.Status) -> LightTone {
        switch status {
        case .waiting, .failed: return .amber
        case .uploading: return .blue
        case .needsAttention: return .red
        case .received: return .green
        }
    }
}

/// The card on the machine's page.
final class DamagePhoneCard: UIView {

    struct Actions {
        var decide: (DamageSyncItem) -> Void
        var addMedia: (DamageSyncItem) -> Void
        var viewMedia: ([DamageSyncItem]) -> Void
    }

    init(_ records: DamagePhoneRecords, actions: Actions) {
        super.init(frame: .zero)
        let card = LightCard("From this phone")
        card.stack.spacing = 10
        card.pin(to: self)
        accessibilityIdentifier = "damage.phone"
        for (index, group) in records.groups.enumerated() {
            if index > 0 {
                let line = UIView()
                line.backgroundColor = LightTheme.divider
                line.heightAnchor.constraint(equalToConstant: 1).isActive = true
                card.add(line)
            }
            if let report = group.report { card.add(Self.row(report, isFirst: true, decide: actions.decide)) }
            group.others.forEach { card.add(Self.row($0, isFirst: group.report == nil, decide: actions.decide)) }
            let files = group.others.filter { ($0.kind == .photo || $0.kind == .video) && $0.fileURL != nil }
            if let report = group.report, !report.isReceived {
                card.add(LightButtonRow([
                    LightButton("Add media", size: 12, identifier: "damage.phone.add") { actions.addMedia(report) },
                    LightButton("View media", size: 12, identifier: "damage.phone.view") { actions.viewMedia(files) },
                ]))
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func row(_ item: DamageSyncItem, isFirst: Bool, decide: @escaping (DamageSyncItem) -> Void) -> UIView {
        let name = UILabel.light(DamagePhoneRecords.words(item), size: 14, weight: isFirst ? .medium : .regular)
        let badge = LightBadge(DamageWords.state(item.status), tone: DamagePhoneRecords.tone(item.status))
        let time = UILabel.light(DamageDates.moment(item.capturedAt), size: 12, color: LightTheme.secondaryText)
        let column = UIStackView.light([name, LightBadgeFlow([badge]), time], spacing: 4)
        if let why = DamageWords.why(item.status) { column.addArrangedSubview(UILabel.light(why, size: 12, color: LightTheme.color(0x795818))) }
        column.isAccessibilityElement = true
        column.accessibilityLabel = [DamagePhoneRecords.words(item), DamageWords.state(item.status), DamageWords.why(item.status), DamageDates.moment(item.capturedAt)].compactMap { $0 }.joined(separator: ", ")
        column.accessibilityIdentifier = "damage.phone.item"
        guard case .needsAttention = item.status else { return column }
        return UIStackView.light([column, LightButton("What to do", size: 13, identifier: "damage.phone.decide") { decide(item) }], spacing: 8)
    }
}
