//
//  DamageNextStepViews.swift
//  RentnKing — Equipment, Damages (1.0.35)
//
//  Next Step Needed: one step, from what a person saved, a current AI draft (marked as not
//  accepted), or Kabba's rules. A person can rewrite it; Kabba keeps who saved it and when.
//  Nothing here assigns, charges, orders, dispatches or releases anything.
//

import UIKit

/// The amber panel at the top of a machine's damage page.
final class DamageNextStepCard: UIView {

    private static let ink = LightTheme.color(0x795818)

    init(_ panel: DamageNextStepPanel, canEdit: Bool, edit: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = LightTheme.color(0xFFF5DF)
        layer.borderColor = LightTheme.color(0xEAD6A9).cgColor
        layer.borderWidth = 1
        layer.cornerRadius = 9
        accessibilityIdentifier = "damage.nextStep"

        let title = UILabel.light("✦ Next Step Needed", size: 17, weight: .bold, color: Self.ink)
        title.accessibilityTraits = .header
        title.accessibilityLabel = "Next Step Needed"
        let top: UIView
        if canEdit {
            let button = LightButton("Edit", style: .quiet, size: 14, identifier: "damage.nextStep.edit", action: edit)
            button.accessibilityLabel = "Edit the next step"
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            top = LightSplitLine(title, button, sideBySide: .center)
        } else {
            top = title
        }
        let words = UIStackView.light([top], spacing: 5)
        let headline = UILabel.light(panel.headline, size: 15, weight: .bold, color: Self.ink)
        headline.accessibilityIdentifier = "damage.nextStep.headline"
        words.addArrangedSubview(headline)
        if let detail = panel.detail, !detail.isEmpty {
            let label = UILabel.light(detail, size: 14, color: Self.ink)
            label.accessibilityIdentifier = "damage.nextStep.detail"
            words.addArrangedSubview(label)
        }
        if let footer = panel.footer {
            let label = UILabel.light(footer, size: 12, color: Self.ink)
            label.accessibilityIdentifier = "damage.nextStep.footer"
            words.setCustomSpacing(8, after: words.arrangedSubviews.last!)
            words.addArrangedSubview(label)
        }
        if let now = panel.suggestedNow {
            let label = UILabel.light("Kabba suggests now: \(now)", size: 12, color: Self.ink)
            label.accessibilityIdentifier = "damage.nextStep.suggestedNow"
            words.addArrangedSubview(label)
        }
        words.pin(to: self, insets: UIEdgeInsets(top: 12, left: 14, bottom: 12, right: 8))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// Rewrites the next step. Saved online, with the version the page showed.
final class DamageNextStepEditorViewController: LightPageViewController {

    private let unit: DamageUnit
    private let step: DamageNextStep
    private let panel: DamageNextStepPanel
    private let onDone: (String?) -> Void
    private var text: LightTextView!
    private var saveButton: LightButton!
    private var isSaved = false
    private var isSending = false
    private var operationId = UUID().uuidString.lowercased()
    private var lastText: String?

    init(_ unit: DamageUnit, step: DamageNextStep, panel: DamageNextStepPanel, onDone: @escaping (String?) -> Void) {
        self.unit = unit
        self.step = step
        self.panel = panel
        self.onDone = onDone
        super.init(title: "Next Step Needed")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var hasUnsavedWork: Bool { !isSaved && text != nil && text.value != panel.editText.trimmingCharacters(in: .whitespacesAndNewlines) }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 14
        stack.addArrangedSubview(UILabel.light("\(unit.equipmentId) · \(unit.name)", size: 12, color: LightTheme.secondaryText))
        if panel.source == .analysis {
            stack.addArrangedSubview(LightNote("These words come from an AI draft. Check them against the machine before you save them.", tone: .warning))
        }
        text = LightTextView(placeholder: "What should happen next with this machine?", text: panel.editText, identifier: "damage.nextStep.text")
        text.onChange = { [weak self] in
            guard let self else { return }
            if self.text.text.count > 1000 { self.text.text = String(self.text.text.prefix(1000)) }
        }
        stack.addArrangedSubview(LightField("Next step", text))
        let suggestion = step.suggested
        stack.addArrangedSubview(LightCard("Kabba suggests", [
            UILabel.light(suggestion.title, size: 14, weight: .bold),
            UILabel.light(suggestion.detail, size: 13, color: LightTheme.secondaryText),
            LightButton("Use this suggestion", size: 13, identifier: "damage.nextStep.useSuggestion") { [weak self] in
                guard let self else { return }
                self.text.text = suggestion.title + ". " + suggestion.detail
                self.text.textViewDidChange(self.text)
            },
        ]))
        stack.addArrangedSubview(UILabel.light("Saved in the equipment history with your name. A new suggestion never replaces what you save. Saving assigns, orders or moves nothing.", size: 12, color: LightTheme.secondaryText))
        saveButton = LightButton("Save next step", style: .primary, identifier: "damage.nextStep.save") { [weak self] in self?.save() }
        stack.addArrangedSubview(saveButton)
        stack.addArrangedSubview(LightButton("Cancel", identifier: "damage.nextStep.cancel") { [weak self] in self?.goBack() })
    }

    private func save() {
        guard !isSending else { return }
        view.endEditing(true)
        let words = text.value
        if words.isEmpty, step.saved != nil {
            return LightAlert.show(on: self, title: "Clear the saved next step?", message: "Kabba’s own suggestion is shown again.", actions: [
                .init(title: "Cancel", style: .cancel), .init(title: "Clear", style: .destructive) { [weak self] in self?.send("") },
            ])
        }
        guard !words.isEmpty else { return LightAlert.show(on: self, message: "Write the next step first.") }
        send(words)
    }

    private func send(_ words: String) {
        if words != lastText { operationId = UUID().uuidString.lowercased() }
        lastText = words
        isSending = true
        saveButton.isEnabled = false
        LightSpinner.show(on: view, "Saving…", covering: true)
        DamageAPI.shared.saveNextStep(unit.uniqueId, text: words, version: step.version, fromAnalysis: panel.source == .analysis,
                                      suggestionCode: panel.suggestionCode, operationId: operationId) { [weak self] result in
            guard let self else { return }
            self.isSending = false
            self.saveButton.isEnabled = true
            LightSpinner.hide(on: self.view)
            switch result {
            case .success:
                self.isSaved = true
                self.onDone(nil)
                self.leave()
            case .failure(let error) where error.code == "STALE_RECORD":
                // Somebody saved another next step first: the page shows theirs now.
                self.isSaved = true
                self.onDone(DamageWords.failure(error))
                self.leave()
            case .failure(let error):
                LightAlert.show(on: self, title: "Not saved", message: DamageWords.failure(error))
            }
        }
    }
}

/// Edits the steps of an AI plan draft on this phone before they go into the action plan form.
final class DamageDraftPlanEditorViewController: LightPageViewController {

    private let steps: [String]
    private let onDone: ([String]) -> Void
    private var text: LightTextView!
    private var isDone = false

    init(steps: [String], onDone: @escaping ([String]) -> Void) {
        self.steps = steps
        self.onDone = onDone
        super.init(title: "Edit AI plan draft")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var hasUnsavedWork: Bool { !isDone && text != nil && lines != steps }

    private var lines: [String] {
        text.text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = 14
        stack.addArrangedSubview(LightNote("An AI draft. Nothing is saved until you accept it in the action plan form and save that.", tone: .warning))
        text = LightTextView(placeholder: "One step per line", text: steps.joined(separator: "\n"), identifier: "damage.draftPlan.text")
        stack.addArrangedSubview(LightField("Steps, one per line", text))
        stack.addArrangedSubview(LightButton("Done", style: .primary, identifier: "damage.draftPlan.done") { [weak self] in
            guard let self else { return }
            self.isDone = true
            self.onDone(self.lines)
            self.leave()
        })
        stack.addArrangedSubview(LightButton("Cancel", identifier: "damage.draftPlan.cancel") { [weak self] in self?.goBack() })
    }
}
