//
//  DamageReportViewController.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  Report damage, add an observation to known damage, and add photos or videos to it.
//
//  Saving never waits for the network: KabbaDamageSync keeps the report and its files on this
//  phone and sends them. Without a photo and a video a new report needs a reason.
//

import UIKit

/// The machine a form is about.
struct DamageMachine {
    let uniqueId: String
    let code: String
    let name: String

    var title: String { "\(code) · \(name)" }

    init(uniqueId: String, code: String, name: String) { self.uniqueId = uniqueId; self.code = code; self.name = name }
    init(_ unit: DamageUnit) { self.init(uniqueId: unit.uniqueId, code: unit.equipmentId, name: unit.name) }
}

/// Handing captured files to the Sync Engine.
enum DamageSaving {

    /// Hands over every file that can be saved. Returns the others, and why.
    static func save(_ files: [DamageCapturedFile], purpose: String, caption: String?, parent: DamageMediaParent, machine: DamageMachine) -> (unsaved: [DamageCapturedFile], problem: String?) {
        var unsaved: [DamageCapturedFile] = [], problem: String?
        for file in files {
            do {
                _ = try KabbaDamageSync.enqueueMedia(fileURL: file.url, isVideo: file.isVideo, purpose: purpose, caption: caption, capturedAt: file.capturedAt,
                                                     thumbnailJPEG: file.thumbnailJPEG, width: file.width, height: file.height, durationSeconds: file.durationSeconds,
                                                     parent: parent, equipmentUniqueId: machine.uniqueId, equipmentId: 0)
            } catch {
                unsaved.append(file)
                problem = words(error)
            }
        }
        return (unsaved, problem)
    }

    static func words(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? "This phone could not save it. Try again."
    }
}

// MARK: - Report damage / Add observation

final class DamageReportViewController: LightPageViewController {

    enum Purpose {
        case newDamage
        /// More about damage Kabba already has.
        case observation(DamageFinding)
        /// In place of a report from this phone that Kabba refused.
        case replacement(clientReportId: String, summary: String)
    }

    private let machine: DamageMachine
    private let options: DamageOptions?
    private var purpose: Purpose
    private var form: DamageReportForm?
    private var question: DamageQuestion?
    /// The person said it is the damage that is already open.
    private var existing: DamageOpenFinding?
    private let onSaved: () -> Void

    private var box: DamageCaptureBox!
    private var place: LightSelect!
    private var impact: LightSelect!
    private let similar = UIStackView.light(spacing: 8)
    private let note = LightTextView(placeholder: "What is wrong?", identifier: "damage.report.note")
    private let reason = LightTextField(placeholder: "Unsafe, inaccessible, camera unavailable…", identifier: "damage.report.reason")
    private let hours = LightTextField(placeholder: "Optional", keyboard: .decimalPad, identifier: "damage.report.hours")
    private let whereabouts = LightTextField(placeholder: "Optional", identifier: "damage.report.location")
    private var noteField: LightField!
    private var reasonField: LightField!
    private var hoursField: LightField!
    private var placeField: LightField!
    private let heading = UILabel.light(size: 18, weight: .bold)
    private var impactValue: String?
    private var isSaving = false
    /// 1.0.35: is a service ticket needed? nil = not answered. Shown where Kabba takes it.
    private var assessment: DamageRepairAssessment?
    private var assessmentHint: UILabel?
    private var saveButton: LightButton!

    init(_ machine: DamageMachine, options: DamageOptions?, purpose: Purpose, assessment: DamageRepairAssessment? = nil, onSaved: @escaping () -> Void) {
        self.machine = machine
        self.options = options
        self.purpose = purpose
        self.assessment = assessment
        self.onSaved = onSaved
        if case .observation = purpose { super.init(title: "Add observation") } else { super.init(title: "Report damage") }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var finding: DamageFinding? { if case .observation(let finding) = purpose { return finding } else { return nil } }
    private var isAddition: Bool { finding != nil || existing != nil }

    override var hasUnsavedWork: Bool { !isSaving && box != nil && (!note.value.isEmpty || !box.files.isEmpty || box.isPreparing) }
    override var unsavedQuestion: String { "The text, photos and videos on this page are not saved yet." }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 14
        let name = UILabel.light(machine.title, size: 12, color: LightTheme.secondaryText)
        heading.accessibilityTraits = .header

        place = LightSelect("Other / unknown", name: "Category / checklist section", identifier: "damage.report.question") { [weak self] in self?.choosePlace() }
        placeField = LightField("Category / checklist section", place)
        impact = LightSelect("", name: "Observed impact", identifier: "damage.report.impact") { [weak self] in self?.chooseImpact() }
        noteField = LightField("Observation", note)
        reasonField = LightField("Reason if photo/video missing", reason)
        hoursField = LightField("Machine hours", hours)
        box = DamageCaptureBox(host: self)

        stack.addArrangedSubview(name)
        stack.setCustomSpacing(2, after: name)
        stack.addArrangedSubview(heading)
        if let finding { stack.addArrangedSubview(LightNote(finding.headline, tone: .info, title: finding.section)) }
        stack.addArrangedSubview(placeField)
        stack.addArrangedSubview(similar)
        stack.addArrangedSubview(noteField)
        stack.addArrangedSubview(LightField("Observed impact", impact))
        stack.addArrangedSubview(box)
        stack.addArrangedSubview(reasonField)
        if options?.supports("hour_reading") ?? false {
            stack.addArrangedSubview(hoursField)
            stack.addArrangedSubview(LightField("Where is the machine now?", whereabouts))
        }
        if let card = assessmentCard() { stack.addArrangedSubview(card) }
        stack.addArrangedSubview(LightNote("If this is unsafe, stop using the equipment and escalate now. No automatic customer charge.", tone: .danger))
        saveButton = LightButton("Save and send", style: .primary, identifier: "damage.report.save") { [weak self] in self?.save() }
        stack.addArrangedSubview(saveButton)
        stack.addArrangedSubview(LightButton("Cancel", identifier: "damage.report.cancel") { [weak self] in self?.goBack() })

        if case .replacement(_, let summary) = purpose { note.text = summary; note.textViewDidChange(note) }
        setImpact((options?.observedImpacts ?? []).first { $0.value == (finding?.observedImpact?.value ?? "unknown") } ?? DamageOption(value: "unknown", label: "Unknown: needs assessment"))
        showAssessment()
        refresh()
        if finding == nil { loadForm() }
    }

    private func loadForm() {
        form = DamageAPI.shared.keptReportForm(machine.uniqueId)
        refresh()
        DamageAPI.shared.reportForm(machine.uniqueId) { [weak self] result in
            guard let self, case .success(let form) = result else { return }      // offline: what is kept, or "Other / unknown"
            self.form = form
            self.refresh()
        }
    }

    private func refresh() {
        heading.text = isAddition ? "Add evidence" : "New damage finding"
        placeField.isHidden = isAddition
        reasonField.isHidden = isAddition
        if isAddition {
            box.say("Add photos or video", "Wide view, close-up and short video.")
        } else {
            box.say("Required: photos and video", "Wide view, close-up and short video. If either is unavailable, record why; never delay urgent safety reports.")
        }
        place.set(question.map { q in [section(of: q), q.name].compactMap { $0 }.joined(separator: " · ") } ?? "Other / unknown")

        similar.removeAllArranged()
        if let existing {
            similar.addArrangedSubview(LightNote(existing.summary.components(separatedBy: "\n")[0], tone: .info, title: "Added to this damage"))
            similar.addArrangedSubview(LightButton("It is new damage instead", identifier: "damage.report.new") { [weak self] in
                self?.existing = nil
                self?.refresh()
            })
        } else if finding == nil, let form {
            let open = form.similar(toQuestion: question?.id)
            if !open.isEmpty {
                let title = UILabel.light("Already reported. Is it one of these?", size: 13, weight: .bold)
                title.accessibilityTraits = .header
                similar.addArrangedSubview(title)
            }
            for (index, item) in open.prefix(4).enumerated() {
                let since = DamageDates.moment(item.lastObservedAt ?? item.detectedAt)
                let words = [item.section, since].compactMap { $0 }.joined(separator: " · ")
                similar.addArrangedSubview(LightCard(nil, [
                    UILabel.light(item.summary.components(separatedBy: "\n")[0], size: 14, weight: .bold),
                    UILabel.light(words, size: 12, color: LightTheme.secondaryText),
                    LightButton("Yes, add to this damage", size: 13, identifier: "damage.report.same.\(index)") { [weak self] in
                        self?.existing = item
                        self?.refresh()
                        UIAccessibility.post(notification: .layoutChanged, argument: self?.heading)
                    },
                ]))
            }
        }
        similar.isHidden = similar.arrangedSubviews.isEmpty
    }

    // MARK: Repair assessment (1.0.35)

    private var takesAssessment: Bool { options?.supports("repair_assessment") ?? false }

    private func assessmentCard() -> UIView? {
        guard takesAssessment else { assessment = nil; return nil }
        let choices = DamageRepairAssessment.allCases
        let radios = LightRadioRow(choices.map(\.label), selected: assessment.flatMap { choices.firstIndex(of: $0) }, identifier: "damage.report.assessment")
        radios.alwaysStacked = true
        radios.onSelect = { [weak self] index in
            self?.assessment = choices[index]
            self?.showAssessment()
        }
        let question = UILabel.light("Is a service ticket needed?", size: 13, color: LightTheme.secondaryText)
        let hint = UILabel.light("Continues to the existing service-ticket form after the damage is saved. The ticket is created only when that form is submitted.", size: 12, color: LightTheme.secondaryText)
        hint.accessibilityIdentifier = "damage.report.assessment.hint"
        assessmentHint = hint
        let card = LightCard("Repair assessment", [question, radios, hint])
        card.accessibilityIdentifier = "damage.report.assessment"
        return card
    }

    private func showAssessment() {
        let continues = assessment == .serviceTicket
        assessmentHint?.isHidden = !continues
        saveButton?.set(title: continues ? "Save Damage & Continue to Service Ticket" : "Save and send")
    }

    private func section(of question: DamageQuestion) -> String? {
        form?.sections.first { $0.questions.contains(question) }?.section
    }

    private func choosePlace() {
        view.endEditing(true)
        let all = (form?.sections ?? []).flatMap { section in section.questions.map { (section.section, $0) } }
        let items = [LightPickerItem(title: "Other / unknown")] + all.map { LightPickerItem(title: $0.1.name, detail: $0.0) }
        let selected = question.flatMap { q in all.firstIndex { $0.1 == q } }.map { $0 + 1 } ?? 0
        LightPicker.present(from: self, title: "Where is the damage?", items: items, selected: selected) { [weak self] index in
            self?.question = index == 0 ? nil : all[index - 1].1
            self?.refresh()
        }
    }

    private func chooseImpact() {
        view.endEditing(true)
        let choices = options?.observedImpacts ?? []
        guard !choices.isEmpty else { return }
        LightPicker.present(from: self, title: "Observed impact", items: choices.map { LightPickerItem(title: $0.label) }, selected: choices.firstIndex { $0.value == impactValue }) { [weak self] in
            self?.setImpact(choices[$0])
        }
    }

    private func setImpact(_ choice: DamageOption) {
        impactValue = choice.value
        impact.set(choice.label)
    }

    // MARK: Saving

    private func save() {
        view.endEditing(true)
        [noteField, reasonField, hoursField].forEach { $0?.show(problem: nil) }
        guard !note.value.isEmpty else { return showProblem("Say what is wrong.", at: noteField) }
        guard !box.isPreparing else { return LightAlert.show(on: self, message: "A photo or video is still being prepared. Try again in a moment.") }
        let missing = !(box.hasPhoto && box.hasVideo)
        // Known damage may get a word without pictures; new damage needs both, or the reason.
        if !isAddition, missing, reason.value.isEmpty {
            let what = box.hasPhoto ? "Add a video" : (box.hasVideo ? "Add a photo" : "Add a photo and a video")
            return showProblem("\(what), or say why not.", at: reasonField)
        }
        var reading: Double?
        if !hours.value.isEmpty {
            reading = Double(hours.value.replacingOccurrences(of: ",", with: "."))
            guard let reading, reading >= 0 else { return showProblem("Enter the hours as a number.", at: hoursField) }
        }
        let target = finding?.id ?? existing?.id
        let exception = !isAddition && missing ? reason.value : nil
        let draft = DamageReportDraft(equipmentUniqueId: machine.uniqueId, equipmentId: 0, questionId: target == nil ? question?.id : nil,
                                      questionLabel: target == nil ? question?.name : nil, summary: note.value, observedImpact: impactValue ?? "unknown",
                                      findingId: target, evidenceExceptionReason: exception, hourReading: reading,
                                      locationNote: whereabouts.value.isEmpty ? nil : whereabouts.value, capturedAt: Date(),
                                      repairAssessment: takesAssessment ? assessment?.rawValue : nil)
        let id: String
        do {
            if case .replacement(let old, _) = purpose { id = try KabbaDamageSync.replaceReport(old, with: draft) } else { id = try KabbaDamageSync.enqueueReport(draft) }
        } catch {
            return LightAlert.show(on: self, title: "Not saved", message: DamageSaving.words(error))
        }
        let files = DamageSaving.save(box.files, purpose: "damage", caption: nil, parent: .report(clientReportId: id), machine: machine)
        isSaving = true
        box.clear()
        onSaved()
        let navigation = navigationController
        if takesAssessment, assessment == .serviceTicket, let navigation {
            // Saved once; the next page continues to the ticket form when Kabba has the damage.
            var pages = navigation.viewControllers.filter { $0 !== self }
            pages.append(DamageTicketHandoffViewController(machine, reportId: id))
            navigation.setViewControllers(pages, animated: true)
        } else {
            leave()
        }
        if let problem = files.problem, let next = navigation?.topViewController {
            LightAlert.show(on: next, title: "The report is saved", message: "\(DamageWords.count(files.unsaved.count, "file")) could not be saved. \(problem)")
        }
    }

    override func leave() {
        if !isSaving { box.clear() }
        super.leave()
    }
}

// MARK: - Add media

/// Photos and videos for damage that is known, for a report still on this phone, or for the machine.
final class DamageAddMediaViewController: LightPageViewController {

    struct Target {
        let title: String
        let parent: DamageMediaParent
        var isPart = false
    }

    private let machine: DamageMachine
    private let options: DamageOptions?
    private let targets: [Target]
    private var target: Int
    private var purposeValue = ""
    private let onSaved: () -> Void
    private var box: DamageCaptureBox!
    private var where_: LightSelect!
    private var purpose: LightSelect!
    private let caption = LightTextField(placeholder: "Location, detail, or comparison", identifier: "damage.media.caption")
    private var isSaving = false

    init(_ machine: DamageMachine, options: DamageOptions?, targets: [Target], selected: Int, onSaved: @escaping () -> Void) {
        self.machine = machine
        self.options = options
        self.targets = targets
        self.target = selected
        self.onSaved = onSaved
        super.init(title: "Add media")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var hasUnsavedWork: Bool { !isSaving && box != nil && (!box.files.isEmpty || box.isPreparing) }
    override var unsavedQuestion: String { "The photos and videos on this page are not saved yet." }

    private var purposes: [DamageOption] { (targets[target].isPart ? options?.partPurposes : options?.damagePurposes) ?? [] }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 14
        stack.addArrangedSubview(UILabel.light(machine.title, size: 12, color: LightTheme.secondaryText))
        where_ = LightSelect("", name: "Link to damage finding", identifier: "damage.media.target") { [weak self] in self?.chooseTarget() }
        purpose = LightSelect("", name: "Purpose", identifier: "damage.media.purpose") { [weak self] in self?.choosePurpose() }
        box = DamageCaptureBox(host: self)
        box.say("Photos and video", "Up to 10 at once from the library. A video from the camera is at most 30 seconds.")
        stack.addArrangedSubview(LightField(targets[target].isPart ? "Part" : "Link to damage finding", where_))
        stack.addArrangedSubview(LightField("Purpose", purpose))
        stack.addArrangedSubview(LightField("Caption / what does this show?", caption))
        stack.addArrangedSubview(box)
        stack.addArrangedSubview(LightButton("Add media", style: .primary, identifier: "damage.media.save") { [weak self] in self?.save() })
        stack.addArrangedSubview(LightButton("Cancel", identifier: "damage.media.cancel") { [weak self] in self?.goBack() })
        show()
    }

    private func show() {
        where_.set(targets[target].title)
        where_.isEnabled = targets.count > 1
        if !purposes.contains(where: { $0.value == purposeValue }) { purposeValue = purposes.first?.value ?? (targets[target].isPart ? "part_location" : "damage") }
        purpose.set(purposes.first { $0.value == purposeValue }?.label ?? "Damage")
    }

    private func chooseTarget() {
        view.endEditing(true)
        LightPicker.present(from: self, title: "What does it belong to?", items: targets.map { LightPickerItem(title: $0.title) }, selected: target) { [weak self] in
            self?.target = $0
            self?.show()
        }
    }

    private func choosePurpose() {
        view.endEditing(true)
        let choices = purposes
        guard !choices.isEmpty else { return }
        LightPicker.present(from: self, title: "Purpose", items: choices.map { LightPickerItem(title: $0.label) }, selected: choices.firstIndex { $0.value == purposeValue }) { [weak self] in
            self?.purposeValue = choices[$0].value
            self?.show()
        }
    }

    private func save() {
        view.endEditing(true)
        guard !box.isPreparing else { return LightAlert.show(on: self, message: "A photo or video is still being prepared. Try again in a moment.") }
        guard !box.files.isEmpty else { return LightAlert.show(on: self, message: "Add at least one photo or video.") }
        let files = DamageSaving.save(box.files, purpose: purposeValue, caption: caption.value.isEmpty ? nil : caption.value, parent: targets[target].parent, machine: machine)
        box.keep(only: files.unsaved)
        onSaved()
        if let problem = files.problem { return LightAlert.show(on: self, title: "Not everything was saved", message: problem) }
        isSaving = true
        leave()
    }

    override func leave() {
        if !isSaving { box.clear() }
        super.leave()
    }
}
