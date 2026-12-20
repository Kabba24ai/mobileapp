//
//  EarlierVideoQuestion.swift
//  RentnKing — Sync App
//
//  Before the app asks for a delivery video, it asks once whether a video that
//  was recorded before the machine was chosen shows that machine (2026-12-19,
//  EarlierDeliveryVideo). Every place that would send the employee to the media
//  screen, and the media screen itself, goes through `settle`, so no road leads
//  to a second recording of a video the phone or Kabba already has.
//

import UIKit

enum EarlierVideoQuestion {

    /// Seam for tests: shows the question and calls back with the answer.
    static var ask: (_ question: EarlierDeliveryVideos.Question, _ screen: UIViewController, _ answer: @escaping (Bool) -> Void) -> Void = present

    /// Answered "No" since the app started: not asked again for the same video and machine.
    private static var declined: Set<String> = []

    /// Asks about each line that has something to ask, in order, then calls `done` with whether a
    /// video was confirmed. With nothing to ask, `done` runs at once, before this returns.
    static func settle(_ contexts: [ChecklistContext], on screen: UIViewController,
                       operations: @escaping () -> [SyncOperation], done: @escaping (_ confirmed: Bool) -> Void) {
        settle(contexts[...], on: screen, operations: operations, confirmed: false, done: done)
    }

    /// Is there a question for this line?
    static func offered(_ context: ChecklistContext?, operations: [SyncOperation]) -> EarlierDeliveryVideo? {
        guard let context, let video = EarlierDeliveryVideos.offered(context: context, operations: operations),
              !declined.contains(key(video, context)) else { return nil }
        return video
    }

    static func forgetAnswers() { declined = [] }

    private static func settle(_ contexts: ArraySlice<ChecklistContext>, on screen: UIViewController,
                               operations: @escaping () -> [SyncOperation], confirmed: Bool, done: @escaping (Bool) -> Void) {
        guard let context = contexts.first else { done(confirmed); return }
        let rest = contexts.dropFirst()
        guard let engine = KabbaSync.engine, let video = offered(context, operations: operations()) else {
            settle(rest, on: screen, operations: operations, confirmed: confirmed, done: done)
            return
        }
        ask(EarlierDeliveryVideos.question(about: video, context: context), screen) { yes in
            var saved = false
            if yes {
                saved = (try? EarlierDeliveryVideoOperation.enqueue(video, context: context, into: engine)) != nil
                if saved { NotificationCenter.default.post(name: .kabbaSyncQueueChanged, object: nil) }
            } else {
                declined.insert(key(video, context))
            }
            settle(rest, on: screen, operations: operations, confirmed: confirmed || saved, done: done)
        }
    }

    private static func key(_ video: EarlierDeliveryVideo, _ context: ChecklistContext) -> String {
        [video.clientMediaId ?? "", video.orderMediaUniqueId ?? "", context.executionId].joined(separator: "|")
    }

    private static func present(_ question: EarlierDeliveryVideos.Question, on screen: UIViewController, answer: @escaping (Bool) -> Void) {
        indicatorHide()                                          // Submit leaves "Loading…" up for a second more; never over the question
        let alert = UIAlertController(title: question.title, message: question.message, preferredStyle: .alert)
        alert.view.accessibilityIdentifier = "earlierVideo.question"
        let yes = UIAlertAction(title: question.yes, style: .default) { _ in answer(true) }
        alert.addAction(yes)
        alert.addAction(UIAlertAction(title: question.no, style: .default) { _ in answer(false) })
        alert.preferredAction = yes
        screen.present(alert, animated: true)
    }
}
