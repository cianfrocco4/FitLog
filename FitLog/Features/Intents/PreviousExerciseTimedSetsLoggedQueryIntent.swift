//
//  PreviousExerciseTimedSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many timed sets are already logged on
//  the previous exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, AMRAP sets, cardio, the focused
//  row, and other earlier rows do not count. Zero-second rest still
//  counts as a logged timed set. Distinct from Wulfenite This
//  Exercise Timed Sets Logged, Vanadinite Previous Exercise AMRAP
//  Sets Logged, Apatite This Exercise AMRAP Sets Logged, Marcasite
//  Previous Exercise Failure Sets Logged, Pyrite This Exercise
//  Failure Sets Logged, Epidote Previous Exercise Drop Sets Logged,
//  Sphene Previous Exercise Warmup Sets Logged, Hiddenite This
//  Exercise Warmup Sets Logged, Kunzite This Workout Warmup Sets
//  Logged (any row), Beryl Previous Exercise Working Sets Logged,
//  Kyanite This Exercise Working Sets Logged, Spinel This Exercise
//  Sets (includes working), Jade This Exercise Remaining Sets,
//  Tanzanite Sets Logged (whole session), and Malachite This
//  Workout Sets Completed.
//

import AppIntents
import Foundation

struct PreviousExerciseTimedSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Exercise Timed Sets Logged"
    static var description = IntentDescription(
        "Hear how many timed sets are logged on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadScheeliteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
