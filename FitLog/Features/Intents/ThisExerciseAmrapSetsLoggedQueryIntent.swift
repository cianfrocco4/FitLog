//
//  ThisExerciseAmrapSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many AMRAP sets are already logged on
//  the focused exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, timed holds, cardio, and other
//  exercises do not count. Zero-second rest still counts as a
//  logged AMRAP set. Distinct from Pyrite This Exercise Failure
//  Sets Logged, Zoisite This Exercise Drop Sets Logged, Hiddenite
//  This Exercise Warmup Sets Logged, Kunzite This Workout Warmup
//  Sets Logged (any row), Kyanite This Exercise Working Sets
//  Logged, Spinel This Exercise Sets (includes working), Jade This
//  Exercise Remaining Sets, Tanzanite Sets Logged (whole session),
//  Malachite This Workout Sets Completed, Bornite This Workout
//  Failure Sets Logged, and Clinozoisite This Workout Drop Sets
//  Logged.
//

import AppIntents
import Foundation

struct ThisExerciseAmrapSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Exercise AMRAP Sets Logged"
    static var description = IntentDescription(
        "Hear how many AMRAP sets are logged on the focused exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadApatiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
