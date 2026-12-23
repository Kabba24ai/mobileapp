//
//  DamageNextStepAnalysisTests.swift
//  KabbaSyncCoreTests
//
//  Next Step Needed and Analyze Damage (1.0.35): the phone reads the server's contract
//  fixtures, shows saved words before any suggestion, marks an AI suggestion as not accepted,
//  drops a stale draft, and says exactly what a draft was based on.
//

import XCTest
@testable import KabbaSyncCore

final class DamageNextStepAnalysisTests: XCTestCase {

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json"))
    }

    private func story(_ name: String) throws -> DamageStory { try DamageDecoding.decode(DamageStory.self, envelope: try fixture(name)) }

    private let suggestion = DamageNextStepSuggestion(code: "make_plan", title: "Assess the damage and plan the repair", detail: "It has no plan yet.")

    private func analysis(stale: Bool = false, next: String = "Have a technician inspect the fitting.") -> DamageAnalysis {
        DamageAnalysis(id: "a1", isStale: stale, simulated: false, requestedAt: nil, requestedByName: "Yuri",
                       draft: DamageAnalysisDraft(observed: ["Oil near a fitting"], possibleCauses: ["Loose fitting"], missingInformation: [],
                                                  nextStep: next, actionPlan: ["Inspect", "Repair"], partsToInvestigate: ["Fitting"], insufficientEvidence: false),
                       coverage: DamageAnalysisCoverage(text: [], brainBoxItems: 0, photosSent: 2, photosTotal: 2, videoFramesSent: 0, videosTotal: 1, media: [], notes: []),
                       disclaimer: "AI draft for review.")
    }

    // MARK: The contract

    func test_the_story_carries_the_suggestion_and_whether_analysis_is_offered() throws {
        let plain = try story("damage_unit_story")
        let step = try XCTUnwrap(plain.details.nextStep)
        XCTAssertEqual(step.suggested.code, "order_parts")
        XCTAssertNil(step.saved)
        XCTAssertEqual(step.version, 0)
        XCTAssertTrue(plain.may(.nextStep))
        XCTAssertFalse(plain.may(.analyze))
        XCTAssertEqual(plain.details.analysis?.available, false)

        let assisted = try story("damage_unit_story_assisted")
        XCTAssertEqual(assisted.details.nextStep?.saved?.text, "Check the hose clamp first")
        XCTAssertEqual(assisted.details.nextStep?.saved?.byName, "Yuri Yard")
        XCTAssertTrue(assisted.may(.analyze))
        let block = try XCTUnwrap(assisted.details.analysis)
        XCTAssertTrue(block.available)
        XCTAssertTrue(block.notice?.contains("Customer names, contact details and billing are not sent") ?? false)
        let latest = try XCTUnwrap(block.latest)
        XCTAssertFalse(latest.isStale)
        XCTAssertFalse(latest.draft.actionPlan.isEmpty)
        XCTAssertTrue(latest.disclaimer.contains("does not clear damage"))
    }

    func test_an_older_server_sends_neither() throws {
        // A story without the 1.0.35 keys decodes, and the page keeps its old reconcile note.
        guard case .object(var all) = try XCTUnwrap(JSONValue.parse(try fixture("damage_unit_story"))), case .object(var data) = all["data"],
              case .object(var unit) = data["unit"] else { return XCTFail("no unit") }
        unit["next_step"] = nil
        unit["analysis"] = nil
        data["unit"] = .object(unit)
        all["data"] = .object(data)
        let old = try DamageDecoding.decode(DamageStory.self, envelope: JSONValue.object(all).serialized())
        XCTAssertNil(old.details.nextStep)
        XCTAssertNil(DamageNextStepPanel(old.details.nextStep, analysis: nil))
    }

    func test_saving_and_analyzing_answers() throws {
        let saved = try DamageDecoding.decode(DamageNextStepSaveResult.self, envelope: try fixture("damage_next_step_saved"))
        XCTAssertEqual(saved.nextStep.version, 13)
        XCTAssertEqual(saved.nextStep.text, "Check the hose clamp first")

        let created = try DamageDecoding.decode(DamageAnalysisResult.self, envelope: try fixture("damage_analysis_created"))
        XCTAssertEqual(created.analysis.simulated, true)
        XCTAssertEqual(created.analysis.coverage.photosSent, 1)
        XCTAssertFalse(created.analysis.draft.possibleCauses.isEmpty)
    }

    func test_refusals_say_kabbas_own_words() throws {
        let off = APIErrorClassifier.classify(statusCode: 404, body: try fixture("damage_error_analysis_off"))
        XCTAssertEqual(off.code, "ANALYSIS_OFF")
        XCTAssertEqual(DamageWords.failure(off), "Analyze Damage is not turned on for this company.")
        let stale = APIErrorClassifier.classify(statusCode: 409, body: try fixture("damage_error_stale"))
        XCTAssertEqual(stale.code, "STALE_RECORD")
        XCTAssertEqual(DamagePaths.nextStep("EQP-1"), DamagePaths.command("EQP-1", "next-step"))
        XCTAssertEqual(DamagePaths.analyze("EQP-1"), DamagePaths.command("EQP-1", "analyze"))
    }

    // MARK: What the panel shows

    func test_saved_words_come_first_and_a_new_suggestion_never_replaces_them() {
        let step = DamageNextStep(suggested: suggestion, saved: DamageNextStepSaved(text: "Call the dealer\nAsk for Tuesday", source: "person", byName: "Gary", at: nil),
                                  version: 4, canEdit: true)
        let panel = DamageNextStepPanel(step, analysis: analysis())
        XCTAssertEqual(panel?.source, .saved)
        XCTAssertEqual(panel?.headline, "Call the dealer")
        XCTAssertEqual(panel?.detail, "Ask for Tuesday")
        XCTAssertEqual(panel?.footer, "Saved by Gary")
        XCTAssertEqual(panel?.suggestedNow, "Assess the damage and plan the repair")
        XCTAssertEqual(panel?.editText, "Call the dealer\nAsk for Tuesday")
    }

    func test_saved_from_an_ai_draft_says_so() {
        let step = DamageNextStep(suggested: suggestion, saved: DamageNextStepSaved(text: "Assess the damage and plan the repair today", source: "analysis_draft", byName: "Gary", at: nil),
                                  version: 4, canEdit: true)
        let panel = DamageNextStepPanel(step, analysis: nil)
        XCTAssertEqual(panel?.footer, "Saved by Gary · from an AI draft")
        XCTAssertNil(panel?.suggestedNow, "the saved words already say it")
    }

    func test_a_current_ai_suggestion_is_marked_as_not_accepted() {
        let step = DamageNextStep(suggested: suggestion, saved: nil, version: 0, canEdit: true)
        let panel = DamageNextStepPanel(step, analysis: analysis())
        XCTAssertEqual(panel?.source, .analysis)
        XCTAssertEqual(panel?.headline, "Have a technician inspect the fitting.")
        XCTAssertEqual(panel?.footer, "AI suggestion · not yet accepted")
    }

    func test_a_stale_draft_gives_way_to_the_rules() {
        let step = DamageNextStep(suggested: suggestion, saved: nil, version: 0, canEdit: true)
        let panel = DamageNextStepPanel(step, analysis: analysis(stale: true))
        XCTAssertEqual(panel?.source, .rules)
        XCTAssertEqual(panel?.headline, "Assess the damage and plan the repair")
        XCTAssertEqual(panel?.detail, "It has no plan yet.")
        XCTAssertNil(panel?.footer)
    }

    func test_cleared_words_show_the_suggestion_again() {
        let step = DamageNextStep(suggested: suggestion, saved: DamageNextStepSaved(text: "  ", source: "person", byName: "Gary", at: nil), version: 5, canEdit: true)
        XCTAssertEqual(DamageNextStepPanel(step, analysis: nil)?.source, .rules)
    }

    // MARK: What a draft was based on

    func test_coverage_in_one_line() {
        func line(_ sent: Int, _ total: Int, frames: Int = 0, videos: Int = 0) -> String {
            DamageWords.coverage(DamageAnalysisCoverage(text: [], brainBoxItems: 0, photosSent: sent, photosTotal: total,
                                                        videoFramesSent: frames, videosTotal: videos, media: [], notes: []))
        }
        XCTAssertEqual(line(2, 2), "2 photos reviewed.")
        XCTAssertEqual(line(1, 3), "1 of 3 photos reviewed.")
        XCTAssertEqual(line(0, 0, videos: 1), "No photos; 1 video not analyzed.")
        XCTAssertEqual(line(1, 1, frames: 1, videos: 1), "1 photo reviewed; 1 video: 1 still frame only.")
    }

    /// The disclosure names what was used and every file that was not, with the server's reason.
    func test_coverage_details_list_every_file_not_used() throws {
        let created = try DamageDecoding.decode(DamageAnalysisResult.self, envelope: try fixture("damage_analysis_created"))
        let coverage = created.analysis.coverage
        let lines = DamageWords.coverageDetails(coverage)
        if !coverage.text.isEmpty { XCTAssertEqual(lines.first, "From the record: " + coverage.text.joined(separator: ", ") + ".") }
        for item in coverage.media {
            guard let note = item.note, !note.isEmpty else { continue }
            XCTAssertTrue(lines.contains { $0.hasSuffix(item.id + ": " + note) }, "missing: \(item.id)")
        }
        for note in coverage.notes { XCTAssertTrue(lines.contains(note)) }
        let quiet = DamageAnalysisCoverage(text: [], brainBoxItems: 2, photosSent: 1, photosTotal: 1, videoFramesSent: 0, videosTotal: 1,
                                           media: [DamageAnalysisMediaUse(id: "EDM-1", kind: "video", used: nil, note: "Not analyzed: no still frame was saved with this video"),
                                                   DamageAnalysisMediaUse(id: "EDM-2", kind: "photo", used: "photo", note: nil)], notes: [" "])
        XCTAssertEqual(DamageWords.coverageDetails(quiet), ["Brain Box: 2 approved notes for this product.",
                                                            "Video EDM-1: Not analyzed: no still frame was saved with this video"])
    }
}

/// 1.0.35 (package §4C): the history shows the three latest events; the rest opens and closes in place.
final class DamageHistoryShownTests: XCTestCase {

    func test_three_events_then_show_more_show_less_and_older_pages() {
        XCTAssertEqual(DamageHistoryShown(events: 0, expanded: false, hasMore: false),
                       DamageHistoryShown(events: 0, expanded: true, hasMore: false), "nothing to fold")
        let few = DamageHistoryShown(events: 3, expanded: false, hasMore: false)
        XCTAssertEqual(few.count, 3)
        XCTAssertFalse(few.showMore || few.showLess || few.showOlder, "three events: no buttons")

        let folded = DamageHistoryShown(events: 12, expanded: false, hasMore: true)
        XCTAssertEqual(folded.count, 3)
        XCTAssertTrue(folded.showMore)
        XCTAssertFalse(folded.showLess || folded.showOlder, "older pages only once it is open")

        let open = DamageHistoryShown(events: 12, expanded: true, hasMore: true)
        XCTAssertEqual(open.count, 12, "every loaded event, in full")
        XCTAssertTrue(open.showLess && open.showOlder)
        XCTAssertFalse(open.showMore)

        let lastPage = DamageHistoryShown(events: 60, expanded: true, hasMore: false)
        XCTAssertTrue(lastPage.showLess)
        XCTAssertFalse(lastPage.showOlder)

        let morePagesOnly = DamageHistoryShown(events: 2, expanded: false, hasMore: true)
        XCTAssertEqual(morePagesOnly.count, 2)
        XCTAssertTrue(morePagesOnly.showMore, "the server has older events: Show more opens the way to them")
    }
}
