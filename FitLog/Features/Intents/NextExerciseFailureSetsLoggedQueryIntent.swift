//
//  NextExerciseFailureSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many failure sets are already logged on
//  the next exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, cardio, the focused row, and other later rows
//  do not count. Zero-second rest still counts as a logged failure
//  set. Distinct from Pyrite This Exercise Failure Sets Logged,
//  Marcasite Previous Exercise Failure Sets Logged,
//  Allanite Next Exercise Drop Sets Logged, Epidote Previous Exercise Drop Sets Logged, Sphene Previous
//  Exercise Warmup Sets Logged, Hiddenite This Exercise Warmup Sets
//  Logged, Kunzite This Workout Warmup Sets Logged (any row), Beryl
//  Previous Exercise Working Sets Logged, Kyanite This Exercise
//  Working Sets Logged, Spinel This Exercise Sets (includes
//  working), Jade This Exercise Remaining Sets, Tanzanite Sets
//  Logged (whole session), and Malachite This Workout Sets
//  Completed.
//

import AppIntents
import Foundation

struct NextExerciseFailureSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Exercise Failure Sets Logged"
    static var description = IntentDescription(
        "Hear how many failure sets are logged on the next exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadChalcopyriteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
