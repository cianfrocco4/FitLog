//
//  ThisExerciseDropSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many drop sets are already logged on
//  the focused exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets without drop segments, cardio, and other exercises do not
//  count. Zero-second rest still counts as a logged drop set.
//  Distinct from Hiddenite This Exercise Warmup Sets Logged,
//  Kunzite This Workout Warmup Sets Logged (any row), Kyanite This
//  Exercise Working Sets Logged, Spinel This Exercise Sets
//  (includes working), Jade This Exercise Remaining Sets, Tanzanite
//  Sets Logged (whole session), and Malachite This Workout Sets
//  Completed.
//

import AppIntents
import Foundation

struct ThisExerciseDropSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Exercise Drop Sets Logged"
    static var description = IntentDescription(
        "Hear how many drop sets are logged on the focused exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadZoisiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
