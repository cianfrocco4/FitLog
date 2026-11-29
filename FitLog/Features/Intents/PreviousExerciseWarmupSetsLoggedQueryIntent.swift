//
//  PreviousExerciseWarmupSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many warm-up sets are already logged
//  on the previous exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Working sets,
//  cardio, the focused row, and other earlier rows do not count.
//  Zero-second rest still counts as a logged warm-up set. Distinct
//  from Hiddenite This Exercise Warmup Sets Logged (focused),
//  Kunzite This Workout Warmup Sets Logged (any row), Beryl
//  Previous Exercise Working Sets Logged, Spinel This Exercise Sets
//  (includes working), Jade This Exercise Remaining Sets, Tanzanite
//  Sets Logged (whole session), and Malachite This Workout Sets
//  Completed.
//

import AppIntents
import Foundation

struct PreviousExerciseWarmupSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Exercise Warmup Sets Logged"
    static var description = IntentDescription(
        "Hear how many warm-up sets are logged on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadSpheneSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
