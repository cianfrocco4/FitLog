//
//  NextExerciseDropSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many drop sets are already logged on
//  the next exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets without drop segments, cardio, the focused row, and other
//  later rows do not count. Zero-second rest still counts as a
//  logged drop set. Distinct from Epidote Previous Exercise Drop Sets Logged, Zoisite This Exercise Drop Sets
//  Logged, Sphene Previous Exercise Warmup Sets Logged, Hiddenite
//  This Exercise Warmup Sets Logged, Kunzite This Workout Warmup
//  Sets Logged (any row), Beryl Previous Exercise Working Sets
//  Logged, Kyanite This Exercise Working Sets Logged, Spinel This
//  Exercise Sets (includes working), Jade This Exercise Remaining
//  Sets, Tanzanite Sets Logged (whole session), and Malachite This
//  Workout Sets Completed.
//

import AppIntents
import Foundation

struct NextExerciseDropSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Exercise Drop Sets Logged"
    static var description = IntentDescription(
        "Hear how many drop sets are logged on the next exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadAllaniteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
