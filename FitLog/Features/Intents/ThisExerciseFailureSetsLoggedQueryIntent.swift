//
//  ThisExerciseFailureSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many failure sets are already logged on
//  the focused exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, cardio, and other exercises do not count.
//  Zero-second rest still counts as a logged failure set.
//  Distinct from Zoisite This Exercise Drop Sets Logged, Hiddenite
//  This Exercise Warmup Sets Logged, Kunzite This Workout Warmup
//  Sets Logged (any row), Kyanite This Exercise Working Sets Logged,
//  Spinel This Exercise Sets (includes working), Jade This Exercise
//  Remaining Sets, Tanzanite Sets Logged (whole session), Malachite
//  This Workout Sets Completed, and Clinozoisite This Workout Drop
//  Sets Logged.
//

import AppIntents
import Foundation

struct ThisExerciseFailureSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Exercise Failure Sets Logged"
    static var description = IntentDescription(
        "Hear how many failure sets are logged on the focused exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadPyriteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
