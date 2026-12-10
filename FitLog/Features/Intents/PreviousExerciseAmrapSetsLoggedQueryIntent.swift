//
//  PreviousExerciseAmrapSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many AMRAP sets are already logged on
//  the previous exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, timed holds, cardio, the focused
//  row, and other earlier rows do not count. Zero-second rest still
//  counts as a logged AMRAP set. Distinct from Apatite This
//  Exercise AMRAP Sets Logged, Marcasite Previous Exercise Failure
//  Sets Logged, Pyrite This Exercise Failure Sets Logged, Epidote
//  Previous Exercise Drop Sets Logged, Sphene Previous Exercise
//  Warmup Sets Logged, Hiddenite This Exercise Warmup Sets Logged,
//  Kunzite This Workout Warmup Sets Logged (any row), Beryl
//  Previous Exercise Working Sets Logged, Kyanite This Exercise
//  Working Sets Logged, Spinel This Exercise Sets (includes
//  working), Jade This Exercise Remaining Sets, Tanzanite Sets
//  Logged (whole session), and Malachite This Workout Sets
//  Completed.
//

import AppIntents
import Foundation

struct PreviousExerciseAmrapSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Exercise AMRAP Sets Logged"
    static var description = IntentDescription(
        "Hear how many AMRAP sets are logged on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadVanadiniteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
