//
//  ThisExerciseTimedSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many timed sets are already logged on
//  the focused exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, AMRAP sets, cardio, and other
//  exercises do not count. Zero-second rest still counts as a
//  logged timed set. Distinct from Apatite This Exercise AMRAP
//  Sets Logged, Pyrite This Exercise Failure Sets Logged, Zoisite
//  This Exercise Drop Sets Logged, Hiddenite This Exercise Warmup
//  Sets Logged, Kunzite This Workout Warmup Sets Logged (any row),
//  Kyanite This Exercise Working Sets Logged, Spinel This Exercise
//  Sets (includes working), Jade This Exercise Remaining Sets,
//  Tanzanite Sets Logged (whole session), Malachite This Workout
//  Sets Completed, Bornite This Workout Failure Sets Logged,
//  Mimetite This Workout AMRAP Sets Logged, and Clinozoisite This
//  Workout Drop Sets Logged.
//

import AppIntents
import Foundation

struct ThisExerciseTimedSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Exercise Timed Sets Logged"
    static var description = IntentDescription(
        "Hear how many timed sets are logged on the focused exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadWulfeniteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
