//
//  ManualDispatchDetailViewController.swift
//  RentnKing
//
//  Detail screen for a single Manual Dispatch task. Programmatic UIKit, pushed
//  from the Dispatch list's manual card. Reuses the shared openAddressInMap(...)
//  maps helper and the standard tel:// call pattern. Order-free: it never reads
//  or touches any order/rental/checklist data.
//
//  Restored from the original Manual Dispatch module (removed by a vendor
//  commit) and adapted for Dispatch parity (Phase 6A):
//   - the model is the Sync Core DispatchManualJob (the mixed-feed DTO);
//   - status transitions go through the canonical Sync Engine
//     (ManualDispatchSyncHandler — durable, idempotent, Pending Sync /
//     Synced / Needs Attention) instead of ad-hoc networking.
//

import UIKit
import MessageUI

final class ManualDispatchDetailViewController: UIViewController, UIGestureRecognizerDelegate, MFMessageComposeViewControllerDelegate {

    var item: DispatchManualJob?
    var transferSession: DispatchOfflineSession?

    @objc private func updateTransfer() {
        guard let session = transferSession, session == DispatchOfflineSync.currentSession(),
              let uid = item?.unique_id else { return }
        let list = InventoryTransferList(session: session, selected: uid)
        list.onChange = { [weak self] in
            self?.onChanged?()
            self?.navigationController?.popViewController(animated: false)
        }
        present(UINavigationController(rootViewController: list), animated: true)
    }
    /// Called after a status change was enqueued so the list can refresh + pop back.
    var onChanged: (() -> Void)?

    /// Called ONLY after a durably-recorded Completed transition, so the driver
    /// continues into Next Stop instead of the task ending their route. Every
    /// other transition keeps the existing pop. nil = the plain pop (the task
    /// was opened from somewhere with no workday behind it).
    var onCompleted: (() -> Void)?

    /// Next Stop test seam: the durable transition, as (taskUniqueId, status)
    /// -> operation id. nil (production) is the canonical
    /// ManualDispatchSyncHandler enqueue through the one Sync Engine — this
    /// feature adds no second status writer.
    var enqueueStatus: ((String, String) throws -> String)?

    private enum Palette {
        static let page   = LightTheme.page
        static let card   = LightTheme.card
        static let border = LightTheme.divider
        static let ink    = LightTheme.text
        static let subtle = LightTheme.secondaryText
        /// The mark of a manual task, beside teal deliveries and purple returns.
        static let manual = LightTone.blue.foreground
        static let blue   = LightTone.blue.foreground
        static let green  = LightTheme.confirm
        static let amber  = LightTone.amber.foreground
        static let red    = LightTheme.danger
    }

    private let scrollView = UIScrollView()
    private let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.page
        setupScaffold()
        rebuild()
        // Coming back from Maps re-derives the effective status, so a task
        // whose On My Way is still Pending Sync renders "Navigate", not a
        // second "On My Way – Navigate".
        NotificationCenter.default.addObserver(self, selector: #selector(appBecameActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func appBecameActive() {
        rebuild()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        rebuild()
        AppUtility.PortraitMode()
        self.navigationController?.setNavigationBarHidden(false, animated: animated)
        self.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        self.navigationController?.interactivePopGestureRecognizer?.delegate = self
        self.tabBarController?.tabBar.isHidden = true

        setNavigationBarForButtons(controller: self, title: "Task Details", isTransperent: true,
                                   hideShadowImage: true, leftIcon: "icon_back",
                                   rightIcon: [], isFilter: false) {
            self.navigationController?.popViewController(animated: true)
        } rightActionHandler: { _, _ in }
    }

    private func setupScaffold() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)

        stack.axis = .vertical
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
        ])
    }

    /// Effective status = server feed status ∨ durable local Sync Engine
    /// evidence (Pending Sync / syncing / synced / Needs Attention) — so the
    /// screen shows On My Way the moment the transition is durably saved on
    /// this phone, without waiting for Laravel.
    private func currentEffectiveStatus() -> String? {
        return DispatchManualStatus.effectiveStatus(serverStatus: item?.status,
                                                    operations: KabbaSync.engine?.snapshot() ?? [],
                                                    manualTaskUniqueId: item?.unique_id)
    }

    /// The task's items with durable local confirmations applied — a tap
    /// shows on the row the moment it is saved on this phone.
    private func currentEffectiveItems() -> [DispatchManualJob.ItemRef] {
        return DispatchManualItemProgress.effectiveItems(serverItems: item?.items ?? [],
                                                         operations: KabbaSync.engine?.snapshot() ?? [],
                                                         manualTaskUniqueId: item?.unique_id)
    }

    private func rebuild() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let item = item else { return }
        let effective = currentEffectiveStatus()
        let hasAddress = item.address?.isEmpty == false

        // Header: MANUAL (+ INVENTORY TRANSFER) + type + status
        var pills: [UIView] = [pill("MANUAL", bg: LightTone.blue.background, fg: Palette.manual)]
        if item.dispatch_subtype == "inventory_transfer" {
            pills.append(pill("INVENTORY TRANSFER", bg: LightTone.amber.background, fg: Palette.amber))
        }
        pills.append(UIView())
        pills.append(pill(effective ?? "", bg: LightTone.teal.background, fg: LightTone.teal.foreground))
        let head = UIStackView(arrangedSubviews: pills)
        head.axis = .horizontal; head.alignment = .center; head.spacing = 6
        stack.addArrangedSubview(head)

        let title = UILabel()
        title.text = item.type
        title.font = .systemFont(ofSize: 20, weight: .bold)
        title.textColor = Palette.ink
        title.numberOfLines = 0
        stack.addArrangedSubview(title)

        // Task
        var taskRows: [(String, String?)] = [
            ("Type", item.type),
            ("Description", item.description),
            ("Instructions", item.instructions),
        ]
        // With an item list (2026-11) the Items card names every unit; the
        // single Equipment row is for tasks that carry no item list.
        if (item.items ?? []).isEmpty, let equipment = item.equipment?.name, !equipment.isEmpty {
            taskRows.append(("Equipment", equipment))
        }
        if item.dispatch_subtype == "inventory_transfer" {
            let movement = [item.origin_store?.name, item.destination_store?.name]
                .compactMap { ($0?.isEmpty == false) ? $0 : nil }
                .joined(separator: " → ")
            if !movement.isEmpty { taskRows.append(("Movement", movement)) }
        }
        stack.addArrangedSubview(section("Task", rows: taskRows))
        if item.dispatch_subtype == "inventory_transfer", !DispatchManualStatus.isTerminal(effective),
           let session = transferSession, session == DispatchOfflineSync.currentSession() {
            stack.addArrangedSubview(compactButton("Update Transfer Status", bg: LightTheme.confirm,
                                                   action: #selector(updateTransfer)))
        }

        // Combined dispatch (2026-11): this task travels with others as ONE
        // assignment — one pickup, one destination. Each task is still
        // progressed on its own screen.
        if let combined = item.combined_dispatch, (combined.task_count ?? 0) > 1 {
            stack.addArrangedSubview(section("Combined Dispatch", rows: [
                ("Travels With", "\(combined.task_count ?? 0) tasks on one trip"),
                ("Pickup", combined.pickup ?? item.pickup_location),
                ("Destination", combined.destination ?? item.destination_location),
            ]))
        }

        // Items: every piece of equipment / inventory on this task, confirmed
        // one at a time. Confirming one never marks another, and completing
        // the task never marks an item nobody confirmed.
        let items = currentEffectiveItems()
        if !items.isEmpty {
            stack.addArrangedSubview(itemsSection(items, taskIsTerminal: DispatchManualStatus.isTerminal(effective)))
        }

        // Destination — one compact action below the card: pre-trip it both
        // records On My Way AND opens navigation in a single tap; once the
        // task is effectively On My Way (server-confirmed OR Pending Sync) it
        // becomes plain Navigate and only reopens Maps.
        stack.addArrangedSubview(section("Destination", rows: [
            ("Location", item.location_name),
            ("Address", item.address),
        ]))
        switch DispatchManualStatus.destinationAction(effectiveStatus: effective, hasAddress: hasAddress) {
        case .onMyWayNavigate:
            stack.addArrangedSubview(compactButton("On My Way – Navigate", bg: LightTheme.teal, action: #selector(onMyWayNavigateTapped)))
        case .navigate:
            stack.addArrangedSubview(compactButton("Navigate", bg: LightTheme.teal, action: #selector(navigateTapped)))
        case .none:
            break
        }

        // Contact
        stack.addArrangedSubview(section("Contact", rows: [
            ("Name", item.contact_name),
            ("Phone", item.phone),
        ]))
        if let phone = item.phone, !phone.isEmpty {
            stack.addArrangedSubview(compactButton("Call", bg: Palette.green, action: #selector(callTapped)))
        }

        // Operational
        stack.addArrangedSubview(section("Operational", rows: [
            ("Store", item.store),
            ("Dispatch Date", item.date),
            ("Dispatch Time", item.time),
            ("Priority", item.priority.map { "\($0)" } ?? "Normal"),
            ("Status", effective),
        ]))

        // Status actions (non-terminal only). The On My Way step lives on the
        // combined Destination button when an address exists; an address-less
        // task keeps its plain advance button so the lifecycle is never blocked.
        if !DispatchManualStatus.isTerminal(effective) {
            if let step = DispatchManualStatus.bottomAdvance(effectiveStatus: effective, hasAddress: hasAddress) {
                stack.addArrangedSubview(compactButton(step, bg: LightTheme.teal, action: #selector(advanceTapped)))
            }
            stack.addArrangedSubview(compactButton("Cancel Task", bg: .clear, fg: Palette.red, bordered: true, action: #selector(cancelTapped)))
        }
    }

    // MARK: - Actions

    /// One tap = "I'm leaving now — take me there": durably enqueue the
    /// canonical On My Way transition, then open navigation. Local-first —
    /// Maps is never blocked on Laravel; if durable local persistence itself
    /// fails, no status is claimed and no navigation launches.
    @objc private func onMyWayNavigateTapped() {
        guard let item = item else { return }
        let hasAddress = item.address?.isEmpty == false

        // Re-derive at tap time: already effectively On My Way (fast second
        // tap, or recorded elsewhere) → reopen Maps only, never a second
        // operation.
        guard DispatchManualStatus.destinationAction(effectiveStatus: currentEffectiveStatus(),
                                                     hasAddress: hasAddress) == .onMyWayNavigate else {
            openAddressInMap(address: item.address)
            return
        }

        guard let uid = item.unique_id, let engine = KabbaSync.engine else {
            showAlertMessage(strMessage: str.somethingWentWrong)
            return
        }
        do {
            let operation = try ManualDispatchSyncHandler.enqueue(into: engine,
                                                                  taskUniqueId: uid,
                                                                  status: DispatchManualStatus.onMyWay)
            KabbaSync.showStatusToast(for: operation.id)
            onChanged?()                 // list refresh — the driver stays here
            rebuild()                    // pill → On My Way, button → Navigate
            openAddressInMap(address: item.address)
        } catch {
            // Durable local save failed — no false status, no navigation.
            showAlertMessage(strMessage: str.somethingWentWrong)
        }
    }

    /// One item picked up / delivered: a durable, idempotent Sync Engine
    /// operation of its own. The driver stays on this screen.
    @objc private func itemStepTapped(_ sender: UIButton) {
        let items = currentEffectiveItems()
        guard sender.tag >= 0, sender.tag < items.count else { return }
        let target = items[sender.tag]
        guard let itemId = target.id,
              let step = DispatchManualItemProgress.nextStep(for: target),
              let uid = item?.unique_id, let engine = KabbaSync.engine else { return }
        do {
            let operation = try ManualDispatchItemProgressSyncHandler.enqueue(into: engine,
                                                                              taskUniqueId: uid,
                                                                              itemId: itemId,
                                                                              itemLabel: target.label ?? "Item",
                                                                              step: step)
            KabbaSync.showStatusToast(for: operation.id)
            onChanged?()
            rebuild()
        } catch {
            // Durable local save failed — claim nothing.
            showAlertMessage(strMessage: str.somethingWentWrong)
        }
    }

    @objc private func navigateTapped() {
        openAddressInMap(address: item?.address)
    }

    @objc private func callTapped() {
        guard var number = item?.phone, !number.isEmpty else { return }
        number = number.replacingOccurrences(of: "+1", with: "")
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Call \(number)", style: .default) { _ in
            guard let url = URL(string: "tel://+1\(number)") else { return }
            UIApplication.shared.open(url)
        })
        if MFMessageComposeViewController.canSendText() {
            sheet.addAction(UIAlertAction(title: "Send Message", style: .default) { [weak self] _ in
                let sms = MFMessageComposeViewController()
                sms.recipients = ["+1\(number)"]
                sms.messageComposeDelegate = self
                self?.present(sms, animated: true)
            })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.sourceView = view; pop.sourceRect = view.bounds }
        present(sheet, animated: true)
    }

    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        controller.dismiss(animated: true)
    }

    @objc private func advanceTapped() {
        // Effective status, so a task whose On My Way is still Pending Sync
        // advances to Arrived — never re-offered On My Way.
        guard let next = DispatchManualStatus.next(after: currentEffectiveStatus()) else { return }
        confirm("Mark this task as \(next)?") { [weak self] in
            self?.submitStatus(next)
        }
    }

    @objc private func cancelTapped() {
        confirm("Cancel this manual dispatch task?") { [weak self] in
            self?.submitStatus(DispatchManualStatus.cancelled)
        }
    }

    /// Durable, idempotent transition through the canonical Sync Engine.
    /// Online the engine kicks immediately (the toast lands on "Synced with
    /// Kabba" in moments); offline the operation stays Pending Sync and the
    /// server converges on reconnect. A reassigned-away task answers
    /// 403/409 — non-retryable — and parks as Needs Attention.
    func submitStatus(_ status: String) {
        guard let uid = item?.unique_id else { return }
        do {
            let operationId: String
            if let seam = self.enqueueStatus {
                operationId = try seam(uid, status)
            } else {
                guard let engine = KabbaSync.engine else { return }
                operationId = try ManualDispatchSyncHandler.enqueue(into: engine, taskUniqueId: uid, status: status).id
            }
            KabbaSync.showStatusToast(for: operationId)
            finishAfterChange(status: status)
        } catch {
            // Nothing reached disk, so nothing is announced and the driver is
            // not advanced — the task is genuinely not in its new status.
            showAlertMessage(strMessage: str.somethingWentWrong)
        }
    }

    /// Completed is accomplished work, so the workday continues into Next Stop.
    /// On My Way, Arrived and Cancelled keep the existing pop: the first two are
    /// mid-route and the last is not accomplished work.
    private func finishAfterChange(status: String) {
        onChanged?()

        if status == DispatchManualStatus.completed, let onCompleted = self.onCompleted {
            // Next Stop replaces the stack with Dispatch + the question, so this
            // screen is removed by that transition — no pop of its own.
            onCompleted()
            return
        }
        navigationController?.popViewController(animated: true)
    }

    private func confirm(_ message: String, onYes: @escaping () -> Void) {
        let alert = UIAlertController(title: Application.appName, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: str.yes, style: .default) { _ in onYes() })
        alert.addAction(UIAlertAction(title: str.no, style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - UI helpers
    private func section(_ heading: String, rows: [(String, String?)]) -> UIStackView {
        let head = UILabel()
        head.text = heading.uppercased()
        head.font = .systemFont(ofSize: 12, weight: .bold)
        head.textColor = Palette.subtle

        let inner = UIStackView()
        inner.axis = .vertical; inner.spacing = 10
        inner.isLayoutMarginsRelativeArrangement = true
        inner.layoutMargins = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)

        for (label, value) in rows {
            let v = (value?.isEmpty == false) ? value! : "—"
            let l = UILabel()
            l.font = .systemFont(ofSize: 11, weight: .semibold)
            l.textColor = Palette.subtle
            l.text = label.uppercased()
            let val = UILabel()
            val.font = .systemFont(ofSize: 15)
            val.textColor = Palette.ink
            val.numberOfLines = 0
            val.text = v
            let row = UIStackView(arrangedSubviews: [l, val])
            row.axis = .vertical; row.spacing = 2
            inner.addArrangedSubview(row)
        }

        let cardWrap = UIView()
        cardWrap.backgroundColor = Palette.card
        cardWrap.layer.cornerRadius = 12
        cardWrap.layer.borderWidth = 1
        cardWrap.layer.borderColor = Palette.border.cgColor
        inner.translatesAutoresizingMaskIntoConstraints = false
        cardWrap.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: cardWrap.topAnchor),
            inner.leadingAnchor.constraint(equalTo: cardWrap.leadingAnchor),
            inner.trailingAnchor.constraint(equalTo: cardWrap.trailingAnchor),
            inner.bottomAnchor.constraint(equalTo: cardWrap.bottomAnchor),
        ])

        let outer = UIStackView(arrangedSubviews: [head, cardWrap])
        outer.axis = .vertical; outer.spacing = 8
        return outer
    }

    /// The Items card: one row per item — label, its own instructions, its
    /// own state — with the single next confirmation for that item.
    private func itemsSection(_ items: [DispatchManualJob.ItemRef], taskIsTerminal: Bool) -> UIStackView {
        let head = UILabel()
        head.text = (DispatchManualItemProgress.summary(items) ?? "Items").uppercased()
        head.font = .systemFont(ofSize: 12, weight: .bold)
        head.textColor = Palette.subtle

        let inner = UIStackView()
        inner.axis = .vertical; inner.spacing = 14
        inner.isLayoutMarginsRelativeArrangement = true
        inner.layoutMargins = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)

        for (index, entry) in items.enumerated() {
            let name = UILabel()
            name.font = .systemFont(ofSize: 15, weight: .semibold)
            name.textColor = Palette.ink
            name.numberOfLines = 0
            name.text = entry.label ?? "Item"

            let state = UILabel()
            state.font = .systemFont(ofSize: 12, weight: .bold)
            if entry.delivered == true {
                state.text = "DELIVERED"; state.textColor = Palette.green
            } else if entry.picked_up == true {
                state.text = "PICKED UP — NOT DELIVERED YET"; state.textColor = Palette.blue
            } else {
                state.text = "NOT PICKED UP YET"; state.textColor = Palette.subtle
            }

            let row = UIStackView(arrangedSubviews: [name])
            row.axis = .vertical; row.spacing = 4
            if let note = entry.instructions, !note.isEmpty {
                let instructions = UILabel()
                instructions.font = .systemFont(ofSize: 13)
                instructions.textColor = Palette.subtle
                instructions.numberOfLines = 0
                instructions.text = note
                row.addArrangedSubview(instructions)
            }
            row.addArrangedSubview(state)

            if !taskIsTerminal, let step = DispatchManualItemProgress.nextStep(for: entry) {
                let b = UIButton(type: .system)
                b.setTitle(step == .deliver ? "Mark Delivered" : "Mark Picked Up", for: .normal)
                b.setTitleColor(.white, for: .normal)
                b.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
                b.backgroundColor = step == .deliver ? Palette.green : LightTheme.teal
                b.layer.cornerRadius = 8
                b.heightAnchor.constraint(equalToConstant: 44).isActive = true
                b.tag = index
                b.accessibilityIdentifier = "manual-item-step-\(entry.id ?? 0)"
                b.addTarget(self, action: #selector(itemStepTapped(_:)), for: .touchUpInside)
                row.setCustomSpacing(8, after: state)
                row.addArrangedSubview(b)
            }
            inner.addArrangedSubview(row)
        }

        let cardWrap = UIView()
        cardWrap.backgroundColor = Palette.card
        cardWrap.layer.cornerRadius = 12
        cardWrap.layer.borderWidth = 1
        cardWrap.layer.borderColor = Palette.border.cgColor
        inner.translatesAutoresizingMaskIntoConstraints = false
        cardWrap.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: cardWrap.topAnchor),
            inner.leadingAnchor.constraint(equalTo: cardWrap.leadingAnchor),
            inner.trailingAnchor.constraint(equalTo: cardWrap.trailingAnchor),
            inner.bottomAnchor.constraint(equalTo: cardWrap.bottomAnchor),
        ])

        let outer = UIStackView(arrangedSubviews: [head, cardWrap])
        outer.axis = .vertical; outer.spacing = 8
        return outer
    }

    private func pill(_ text: String, bg: UIColor, fg: UIColor) -> UIView {
        let label = PaddingLabelManual()
        label.text = text
        label.font = .systemFont(ofSize: 10, weight: .bold)
        label.textColor = fg
        label.backgroundColor = bg
        label.layer.cornerRadius = 5
        label.layer.masksToBounds = true
        return label
    }

    /// A compact, centered action button (mockup proportions) — intentional
    /// button, not a section-wide bar. Same palette, typography and corner
    /// radius as before; 48pt touch target.
    private func compactButton(_ title: String, bg: UIColor, fg: UIColor = .white, bordered: Bool = false, action: Selector) -> UIView {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.setTitleColor(fg, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        b.backgroundColor = bg
        b.layer.cornerRadius = 10
        if bordered {
            b.layer.borderWidth = 1
            b.layer.borderColor = fg.withAlphaComponent(0.5).cgColor
        }
        b.heightAnchor.constraint(equalToConstant: 48).isActive = true
        b.widthAnchor.constraint(greaterThanOrEqualToConstant: 210).isActive = true
        b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 24, bottom: 0, right: 24)
        b.addTarget(self, action: action, for: .touchUpInside)

        let wrap = UIStackView(arrangedSubviews: [b])
        wrap.axis = .vertical
        wrap.alignment = .center
        return wrap
    }
}

/// Small padded label used for the MANUAL / status pills.
final class PaddingLabelManual: UILabel {
    private let inset = UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: inset)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + inset.left + inset.right, height: s.height + inset.top + inset.bottom)
    }
}

// Local hex initializer — the app's UIColor(hex:) lives as a file-private
// extension inside each Queue Line file, so this module declares its own
// (same convention, file-private, no collision with the Queue Line ones).
private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                  green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                  blue: CGFloat(hex & 0xFF) / 255.0,
                  alpha: 1.0)
    }
}

// Employee view of the company's open transfers. Nothing here enqueues driver
// milestones, chooses a driver, opens Maps or starts the driver's Next Stop.
final class InventoryTransferList: UITableViewController, UISearchResultsUpdating {
    private struct Reply: Decodable {
        let success: Bool?
        let allowed: Bool?
        let transfers: [OpenInventoryTransfer]?
        let unique_id: String?
        let status: String?
        let message: String?
    }

    private let session: DispatchOfflineSession
    private let selected: String?
    private let search = UISearchController(searchResultsController: nil)
    private var rows: [OpenInventoryTransfer] = []
    private var shown: [OpenInventoryTransfer] = []
    private var busy = false
    var onChange: (() -> Void)?

    init(session: DispatchOfflineSession, selected: String? = nil) {
        self.session = session
        self.selected = selected
        super.init(style: .insetGrouped)
    }
    required init?(coder: NSCoder) { fatalError("Use init(session:selected:)") }

    static func checkAccess(_ session: DispatchOfflineSession, onAllowed: @escaping () -> Void) {
        KabbaAPIClient.shared?.send(method: "GET", path: "dispatch/manual/transfers?access_only=1",
                                   onlyForTenant: session.tenantKey) { result in
            DispatchQueue.main.async {
                guard session == DispatchOfflineSync.currentSession(),
                      case .success(let response) = result, response.isSuccessStatus, let body = response.body,
                      let reply = try? JSONDecoder().decode(Reply.self, from: body),
                      reply.success == true, reply.allowed == true else { return }
                onAllowed()
            }
        }
    }

    static func load(_ session: DispatchOfflineSession, completion: @escaping ([OpenInventoryTransfer]?, String?) -> Void) {
        guard session == DispatchOfflineSync.currentSession(), let api = KabbaAPIClient.shared else {
            completion(nil, "Reopen Dispatch to refresh your session.")
            return
        }
        api.send(method: "GET", path: "dispatch/manual/transfers", onlyForTenant: session.tenantKey) { result in
            DispatchQueue.main.async {
                guard session == DispatchOfflineSync.currentSession(),
                      case .success(let response) = result, response.isSuccessStatus, let body = response.body,
                      let reply = try? JSONDecoder().decode(Reply.self, from: body), reply.success == true,
                      let transfers = reply.transfers else {
                    completion(nil, "Transfers unavailable. Check your connection and Dispatch access, then pull to refresh.")
                    return
                }
                completion(transfers, nil)
            }
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Inventory Transfers"
        tableView.backgroundColor = LightTheme.page
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(closeList))
        if selected == nil {
            search.obscuresBackgroundDuringPresentation = false
            search.searchBar.placeholder = "Equipment ID, name, store or driver"
            search.searchResultsUpdater = self
            navigationItem.searchController = search
            navigationItem.hidesSearchBarWhenScrolling = false
            definesPresentationContext = true
        }
        refreshControl = UIRefreshControl()
        refreshControl?.addTarget(self, action: #selector(refreshTransfers), for: .valueChanged)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        refreshTransfers()
    }

    @objc private func closeList() { navigationController?.dismiss(animated: true) }

    private func showMessage(_ text: String) {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = LightTheme.secondaryText
        label.font = .preferredFont(forTextStyle: .body)
        tableView.backgroundView = label
    }

    @objc private func refreshTransfers() {
        guard !busy else { refreshControl?.endRefreshing(); return }
        busy = true
        rows = []
        shown = []
        tableView.reloadData()
        showMessage("Checking open transfers…")
        Self.load(session) { [weak self] transfers, error in
            guard let self = self else { return }
            self.refreshControl?.endRefreshing()
            self.busy = false
            guard let transfers = transfers else {
                self.showMessage(error ?? "Pull to refresh.")
                return
            }
            self.rows = transfers.filter { self.selected == nil || $0.unique_id == self.selected }
            self.updateSearchResults(for: self.search)
            if self.selected != nil, let row = self.rows.first, self.view.window != nil {
                self.offerActions(row)
            }
        }
    }

    func updateSearchResults(for searchController: UISearchController) {
        guard !busy else { return }
        shown = rows.filter { $0.matches(searchController.searchBar.text ?? "") }
        tableView.reloadData()
        tableView.backgroundView = nil
        if shown.isEmpty { showMessage(rows.isEmpty ? "No open transfers." : "No matching transfers.") }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = shown[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "transfer")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "transfer")
        var content = cell.defaultContentConfiguration()
        content.text = row.items.joined(separator: "\n")
        content.secondaryText = row.route + "\n" + row.status + " · " + (row.driver ?? "Unassigned")
            + "\n" + row.unique_id + " · " + (row.date ?? "")
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.numberOfLines = 0
        content.textProperties.color = LightTheme.text
        content.secondaryTextProperties.color = LightTheme.secondaryText
        cell.contentConfiguration = content
        cell.backgroundColor = LightTheme.card
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard shown.indices.contains(indexPath.row) else { return }
        let row = shown[indexPath.row]
        if search.isActive {
            search.dismiss(animated: true) { [weak self] in self?.offerActions(row) }
        } else {
            offerActions(row)
        }
    }

    private func notice(_ message: String) {
        let alert = UIAlertController(title: "Inventory Transfer", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func offerActions(_ row: OpenInventoryTransfer) {
        guard !busy, session == DispatchOfflineSync.currentSession() else { return }
        guard !row.actions.isEmpty else { notice("Check the saved load and destination in Dispatch."); return }
        let instructions = row.status == DispatchManualStatus.arrived
            ? "The recorded arrival will be preserved."
            : "Choose Arrived or Complete only if the entire load is at the destination. Both update the tracked locations."
        let message = [row.unique_id + " · " + row.status, row.driver ?? "Unassigned",
                       row.items.joined(separator: "\n"), instructions].joined(separator: "\n\n")
        let alert = UIAlertController(title: row.route, message: message, preferredStyle: .alert)
        for status in row.actions {
            let label = status == DispatchManualStatus.completed ? "Mark Complete" : "Mark " + status
            alert.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                self?.submit(row, status: status)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private func submit(_ row: OpenInventoryTransfer, status: String) {
        guard !busy, row.actions.contains(status), session == DispatchOfflineSync.currentSession(),
              let api = KabbaAPIClient.shared else { return }
        let pending = KabbaSync.engine?.snapshot().contains { operation in
            operation.identity.manualTaskUniqueId == row.unique_id &&
            (operation.state == .pending || operation.state == .syncing)
        } ?? false
        guard !pending else { notice("This phone is still syncing this task. Refresh after sync finishes."); return }
        busy = true
        navigationController?.isModalInPresentation = true
        navigationItem.rightBarButtonItem?.isEnabled = false
        tableView.isUserInteractionEnabled = false
        title = "Confirming…"
        let path = "dispatch/manual/" + row.unique_id + "/transfer-status"
        let payload: JSONValue = .object(["status": .string(status), "review": .string(row.review), "confirmed": .bool(true)])
        api.send(method: "POST", path: path, jsonBody: payload, onlyForTenant: session.tenantKey) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.busy = false
                self.navigationController?.isModalInPresentation = false
                self.navigationItem.rightBarButtonItem?.isEnabled = true
                self.tableView.isUserInteractionEnabled = true
                self.title = "Inventory Transfers"
                guard self.session == DispatchOfflineSync.currentSession() else { self.closeList(); return }
                let unknown = "Update unconfirmed. Pull to refresh and check the status before trying again."
                guard case .success(let response) = result, let body = response.body,
                      let reply = try? JSONDecoder().decode(Reply.self, from: body) else {
                    self.notice(unknown)
                    return
                }
                guard response.isSuccessStatus, reply.success == true, reply.unique_id == row.unique_id,
                      reply.status == status else {
                    self.notice(response.statusCode == 422 ? (reply.message ?? unknown) : unknown)
                    return
                }
                if self.selected != nil {
                    self.navigationController?.dismiss(animated: true, completion: self.onChange)
                } else {
                    self.onChange?()
                    self.refreshTransfers()
                }
            }
        }
    }
}
