//
//  DamagePhoneRecords.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  "From this phone": the reports, photos, videos and parts of one machine that this phone still
//  has to send, newest first, and how far each one is. What Kabba confirmed while the page is open
//  is one short line, and is gone the next time: it stands in the damage story then.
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
        /// The report Kabba has already, when only its files still wait.
        var sentReport: DamageSyncItem? = nil

        var newest: Date { (report ?? sentReport)?.capturedAt ?? others.map(\.capturedAt).max() ?? .distantPast }
    }

    /// Waiting, being sent, or refused.
    let groups: [Group]
    /// "Received: report, 1 photo, 1 video"; nil when nothing arrived since the page was opened.
    let receivedLine: String?

    /// - Parameter receivedBefore: the operations Kabba had when the page was opened.
    init(_ items: [DamageSyncItem], receivedBefore: Set<String> = []) {
        let open = items.filter { !$0.isReceived }
        let isReport = { (item: DamageSyncItem) in item.kind == .report || item.kind == .observation }
        let reports = open.filter(isReport), ids = Set(reports.map(\.id))
        let newestFirst = { (items: [DamageSyncItem]) in items.sorted { $0.capturedAt > $1.capturedAt } }
        // A photo of a part goes where its part goes.
        let partReports = Dictionary(items.filter { $0.kind == .part }.map { ($0.id, $0.clientReportId) }, uniquingKeysWith: { a, _ in a })
        let reportId = { (item: DamageSyncItem) -> String? in item.clientReportId ?? item.clientPartId.flatMap { partReports[$0] ?? nil } }
        var groups = reports.map { report in Group(report: report, others: newestFirst(open.filter { $0.id != report.id && reportId($0) == report.id })) }
        let loose = open.filter { !isReport($0) && !ids.contains(reportId($0) ?? "") }
        for (parent, files) in Dictionary(grouping: loose, by: { reportId($0) ?? $0.clientPartId ?? ($0.kind == .part ? $0.id : $0.findingId.map(String.init) ?? "") }) {
            groups.append(Group(report: nil, others: newestFirst(files), sentReport: items.first { isReport($0) && $0.id == parent }))
        }
        self.groups = groups.sorted { $0.newest > $1.newest }
        receivedLine = Self.receivedLine(items.filter { $0.isReceived && !receivedBefore.contains($0.operationId) })
    }

    private static func receivedLine(_ items: [DamageSyncItem]) -> String? {
        let parts: [String] = [(DamageSyncItem.Kind.report, "report"), (.observation, "observation"), (.photo, "photo"), (.video, "video"), (.part, "part")].compactMap { kind, word in
            let n = items.filter { $0.kind == kind }.count
            guard n > 0 else { return nil }
            return n == 1 && (kind == .report || kind == .observation) ? word : DamageWords.count(n, word)
        }
        return parts.isEmpty ? nil : "Received: " + parts.joined(separator: ", ")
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
        case .received, .stored: return .green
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
            if let sent = group.sentReport { card.add(UILabel.light(DamagePhoneRecords.words(sent), size: 14, weight: .medium)) }
            if let report = group.report { card.add(Self.row(report, isFirst: true, decide: actions.decide)) }
            group.others.forEach { card.add(Self.row($0, isFirst: group.report == nil && group.sentReport == nil, decide: actions.decide)) }
            let files = group.others.filter { ($0.kind == .photo || $0.kind == .video) && $0.fileURL != nil }
            if let report = group.report {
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
