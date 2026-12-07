//
//  EquipmentAuditInvestigationViewController.swift
//  RentnKing
//
//  One Unresolved unit's investigation (1.0.33), worked here — never in Task
//  Manager. Everything shown is GET equipment-audits/{audit}/investigations/{id}:
//  why it is Unresolved, where Kabba showed it then and shows it now, the
//  linked Task Manager task, the history, and the actions this account may
//  take (`can`, decided by Laravel): add an action / finding / note, reassign
//  (Audit Lead, Master Admin or an employee granted it), resolve, and link a
//  replacement task when the original was closed or deleted. Resolving
//  completes the task; nothing in Kabba is moved.
//

import UIKit

final class EquipmentAuditInvestigationViewController: UIViewController, UIGestureRecognizerDelegate {

    private typealias Palette = EquipmentAuditRowCell.Palette

    private let auditUniqueId: String
    private let investigationId: Int
    private let me: EquipmentAuditMe?
    private let api: EquipmentAuditAPI
    /// Something was recorded: the board behind re-reads.
    var onChanged: (() -> Void)?

    private var investigation: EquipmentAuditInvestigation?
    private var confirmation: String?
    private var failure: EquipmentAuditFailure?
    private var isLoading = false

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let refresh = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .large)

    init(auditUniqueId: String, investigationId: Int, me: EquipmentAuditMe?, api: EquipmentAuditAPI = .shared) {
        self.auditUniqueId = auditUniqueId
        self.investigationId = investigationId
        self.me = me
        self.api = api
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.page
        view.accessibilityIdentifier = "equipmentAudit.investigation"

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        refresh.tintColor = Palette.cyan
        refresh.addTarget(self, action: #selector(load), for: .valueChanged)
        scroll.refreshControl = refresh
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        spinner.color = Palette.cyan
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -32),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppUtility.PortraitMode()
        navigationController?.setNavigationBarHidden(false, animated: animated)
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        navigationController?.interactivePopGestureRecognizer?.delegate = self
        tabBarController?.tabBar.isHidden = true
        setNavigationBarFor(controller: self, title: "Investigation", isTransperent: true, hideShadowImage: true,
                            leftIcon: "icon_back", rightIcon: "", isDetailsScree: false,
                            leftActionHandler: { [weak self] in self?.navigationController?.popViewController(animated: true) })
        load()
    }

    @objc private func load() {
        guard !isLoading else { return }
        isLoading = true
        if investigation == nil { spinner.startAnimating() }
        api.loadInvestigation(audit: auditUniqueId, id: investigationId) { [weak self] result in
            guard let self = self else { return }
            self.isLoading = false
            self.spinner.stopAnimating()
            self.refresh.endRefreshing()
            switch result {
            case .success(let investigation):
                self.investigation = investigation
                self.failure = nil
            case .failure(let failure):
                self.failure = failure
            }
            self.render()
        }
    }

    // MARK: Rendering

    private func label(_ text: String, size: CGFloat = 14, weight: UIFont.Weight = .medium, color: UIColor = EquipmentAuditRowCell.Palette.ink,
                       id: String? = nil) -> UILabel {
        let l = UILabel()
        l.text = text
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.numberOfLines = 0
        l.accessibilityIdentifier = id
        return l
    }

    private func card(_ title: String?, _ views: [UIView], border: UIColor = EquipmentAuditRowCell.Palette.border, id: String? = nil) -> UIView {
        let card = UIView()
        card.backgroundColor = UIColor(red: 0x14 / 255.0, green: 0x1C / 255.0, blue: 0x26 / 255.0, alpha: 1)
        card.layer.cornerRadius = 12
        card.layer.borderWidth = 1
        card.layer.borderColor = border.cgColor
        card.accessibilityIdentifier = id
        let inner = UIStackView(arrangedSubviews: (title.map { [label($0.uppercased(), size: 11, weight: .heavy, color: Palette.subtle)] } ?? []) + views)
        inner.axis = .vertical
        inner.spacing = 6
        inner.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
        ])
        return card
    }

    /// "Label: value" with the label muted.
    private func fact(_ name: String, _ value: String?, id: String? = nil) -> UILabel {
        let text = NSMutableAttributedString(string: "\(name): ", attributes: [.font: UIFont.systemFont(ofSize: 13, weight: .semibold),
                                                                                 .foregroundColor: Palette.subtle])
        text.append(NSAttributedString(string: (value?.isEmpty == false ? value! : "—"),
                                       attributes: [.font: UIFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: Palette.ink]))
        let l = UILabel()
        l.attributedText = text
        l.numberOfLines = 0
        l.accessibilityIdentifier = id
        return l
    }

    private func button(_ title: String, color: UIColor, id: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 16, weight: .bold)
        // Dark text on the bright accent, white on everything else.
        b.setTitleColor(color == Palette.cyan ? Palette.page : .white, for: .normal)
        b.backgroundColor = color
        b.layer.cornerRadius = 10
        b.heightAnchor.constraint(equalToConstant: 46).isActive = true
        b.accessibilityIdentifier = id
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func render() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let i = investigation else {
            if let failure = failure {
                stack.addArrangedSubview(label(failure.isForbidden ? "Your account does not have access to this investigation." : failure.message,
                                               color: Palette.subtle, id: "equipmentAudit.investigation.message"))
            }
            return
        }

        if let confirmation = confirmation {
            stack.addArrangedSubview(label("✓ " + confirmation, size: 13, weight: .semibold, color: Palette.greenText, id: "equipmentAudit.investigation.confirmation"))
        }

        // Header
        let status = i.isOpen ? (i.overdue ? "OPEN · OVERDUE" : "OPEN") : "RESOLVED"
        let statusColor = i.isOpen ? (i.overdue ? Palette.red : Palette.amber) : Palette.greenText
        var header: [UIView] = [
            label("\(i.equipment.name ?? "") — \(i.equipment.equipmentId ?? "")", size: 17, weight: .bold, id: "equipmentAudit.investigation.title"),
            label("\(i.reference) · \(status)", size: 13, weight: .heavy, color: statusColor, id: "equipmentAudit.investigation.status"),
        ]
        if let audit = i.audit { header.append(label("\(audit.title) · \(audit.reference)", size: 12, color: Palette.subtle)) }
        header.append(fact("Responsible", i.responsible?.name, id: "equipmentAudit.investigation.responsible"))
        header.append(fact("Due", i.dueDate.flatMap { EquipmentAuditPresentation.dayLabel($0) }, id: "equipmentAudit.investigation.due"))
        if let opened = i.openedAt.flatMap({ EquipmentAuditPresentation.timeLabel($0) }) {
            header.append(fact("Opened", "\(opened)\(i.openedBy?.name.map { " by \($0)" } ?? "")"))
        }
        stack.addArrangedSubview(card(nil, header, border: statusColor))

        if let departed = i.departedReason, !departed.isEmpty {
            stack.addArrangedSubview(label("⚠︎ \(departed)", size: 13, weight: .semibold, color: Palette.amber, id: "equipmentAudit.investigation.departed"))
        }

        stack.addArrangedSubview(card(i.isOpen ? "Why It Is Unresolved" : "Why It Was Unresolved", [
            fact("Reason", i.reason.label),
            fact("Circumstances", i.circumstances),
            fact("Already checked or attempted", i.attempted),
            fact("Follow-up actions required", i.followUpActions),
        ], id: "equipmentAudit.investigation.why"))

        var whereViews: [UIView] = [fact("Kabba showed", i.original?.locationLabel)]
        if let status = i.original?.statusLabel { whereViews.append(fact("Status then", status)) }
        if let order = i.original?.orderNumber { whereViews.append(fact("Order", "\(order)\(i.original?.customerName.map { " · \($0)" } ?? "")")) }
        if let seen = i.original?.seenAt { whereViews.append(fact("Seen at", seen)) }
        whereViews.append(fact("Kabba shows now", i.current?.locationLabel, id: "equipmentAudit.investigation.current"))
        stack.addArrangedSubview(card("Location", whereViews))

        // The Task Manager task: a pointer to this screen, completed by resolving here.
        var taskViews: [UIView] = []
        if let task = i.task {
            taskViews.append(fact("Task #\(task.id)", "\(task.title) · \(task.statusLabel)", id: "equipmentAudit.investigation.task"))
            if let who = task.assignedTo?.name { taskViews.append(fact("Assigned to", who)) }
        }
        if i.taskUnavailable {
            taskViews.append(label("The linked task was closed or deleted. The investigation stays open until it is resolved here.",
                                   size: 13, weight: .semibold, color: Palette.amber, id: "equipmentAudit.investigation.taskUnavailable"))
            if i.can.replaceTask {
                taskViews.append(button("Create Replacement Task", color: Palette.cyan, id: "equipmentAudit.investigation.replaceTask") { [weak self] in
                    self?.replaceTask()
                })
            }
        } else if i.isOpen {
            taskViews.append(label("Resolving the investigation here completes the task.", size: 12, color: Palette.subtle))
        }
        if !taskViews.isEmpty { stack.addArrangedSubview(card("Task Manager", taskViews)) }

        if let r = i.resolution {
            var views: [UIView] = [
                fact("Result", r.result == "discrepancy" ? "Verified — Discrepancy" : "Verified"),
                fact("Found at", r.locationLabel),
                fact("How", r.method),
                fact("Findings", r.findings),
                fact("Confirmed by", r.confirmedBy),
            ]
            if let at = r.at.flatMap({ EquipmentAuditPresentation.timeLabel($0) }) { views.append(fact("Resolved", at)) }
            stack.addArrangedSubview(card("Resolution", views, border: Palette.green, id: "equipmentAudit.investigation.resolution"))
        }

        // Actions — exactly what Laravel allows this account.
        if i.isOpen {
            if i.can.resolve {
                stack.addArrangedSubview(button("Resolve Investigation", color: Palette.green, id: "equipmentAudit.investigation.resolve") { [weak self] in
                    self?.open { audit, inv in EquipmentAuditFormViewController.resolve(audit: audit, investigation: inv, me: self?.me, api: self?.api ?? .shared) }
                })
            }
            if i.can.addEntry {
                stack.addArrangedSubview(button("Add Action, Finding or Note", color: Palette.cyan, id: "equipmentAudit.investigation.addEntry") { [weak self] in
                    self?.open { audit, inv in EquipmentAuditFormViewController.addEntry(audit: audit, investigation: inv, me: self?.me, api: self?.api ?? .shared) }
                })
            }
            if i.can.reassign {
                stack.addArrangedSubview(button("Reassign", color: UIColor(red: 0x4B / 255.0, green: 0x55 / 255.0, blue: 0x63 / 255.0, alpha: 1),
                                                id: "equipmentAudit.investigation.reassign") { [weak self] in
                    self?.open { audit, inv in EquipmentAuditFormViewController.reassign(audit: audit, investigation: inv, api: self?.api ?? .shared) }
                })
            }
        }

        // History, oldest first (the record as it happened).
        let history = i.history.map { entry -> UIView in
            var lines = [entry.label]
            if let detail = entry.detail, !detail.isEmpty { lines.append(detail) }
            if let notes = entry.notes, !notes.isEmpty { lines.append("“\(notes)”") }
            let who = [entry.by?.name, entry.at.flatMap { EquipmentAuditPresentation.timeLabel($0) }].compactMap { $0 }.joined(separator: " · ")
            let l = label(lines.joined(separator: "\n"), size: 13)
            let meta = label(who + (entry.enteredBy?.name.map { " (entered by \($0))" } ?? ""), size: 11, color: Palette.subtle)
            let row = UIStackView(arrangedSubviews: [l, meta])
            row.axis = .vertical
            row.spacing = 2
            return row
        }
        stack.addArrangedSubview(card("History", history.isEmpty ? [label("Nothing recorded yet.", size: 13, color: Palette.subtle)] : history,
                                      id: "equipmentAudit.investigation.history"))
    }

    // MARK: Actions

    private func open(_ make: (String, EquipmentAuditInvestigation) -> EquipmentAuditFormViewController) {
        guard let investigation = investigation else { return }
        let form = make(auditUniqueId, investigation)
        form.onDone = { [weak self] outcome in
            guard case .action(let result, let message) = outcome else { return }
            self?.applied(result, message: message)
        }
        form.onClosedWithoutSaving = { [weak self] in self?.load() }
        present(form.inSheet(), animated: true)
    }

    private func replaceTask() {
        let alert = UIAlertController(title: "Create Replacement Task",
                                      message: "A new Task Manager task is created for the responsible employee and linked to this investigation.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Create Task", style: .default) { [weak self] _ in
            guard let self = self else { return }
            self.api.perform(EquipmentAuditCommands.replaceInvestigationTask(audit: self.auditUniqueId, investigation: self.investigationId)) { result in
                switch result {
                case .success(let (outcome, message)): self.applied(outcome, message: message)
                case .failure(let failure): self.show(failure.message)
                }
            }
        })
        present(alert, animated: true)
    }

    private func applied(_ result: EquipmentAuditActionResult, message: String?) {
        if let fresh = result.investigation { investigation = fresh }
        confirmation = message ?? "Saved."
        render()
        scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: true)
        onChanged?()
        load()
    }

    private func show(_ message: String) {
        let alert = UIAlertController(title: "Investigation", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in self?.load() })
        present(alert, animated: true)
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        (navigationController?.viewControllers.count ?? 0) > 1
    }
}
