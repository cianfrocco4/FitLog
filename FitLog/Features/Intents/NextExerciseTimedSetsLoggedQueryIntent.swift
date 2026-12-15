//
//  NextExerciseTimedSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many timed sets are already logged on
//  the next exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, AMRAP sets, cardio, the focused
//  row, and other later rows do not count. Zero-second rest still
//  counts as a logged timed set. Distinct from Wulfenite This
//  Exercise Timed Sets Logged, Scheelite Previous Exercise Timed
//  Sets Logged, Pyromorphite Next Exercise AMRAP Sets Logged,
//  Vanadinite Previous Exercise AMRAP Sets Logged, Apatite This
//  Exercise AMRAP Sets Logged, Chalcopyrite Next Exercise Failure
//  Sets Logged, Pyrite This Exercise Failure Sets Logged, Allanite
//  Next Exercise Drop Sets Logged, Andalusite Next Exercise Warmup
//  Sets Logged, Hiddenite This Exercise Warmup Sets Logged, Kunzite
//  This Workout Warmup Sets Logged (any row), Morganite Next
//  Exercise Working Sets Logged, Beryl Previous Exercise Working
//  Sets Logged, Kyanite This Exercise Working Sets Logged, Spinel
//  This Exercise Sets (includes working), Jade This Exercise
//  Remaining Sets, Tanzanite Sets Logged (whole session), and
//  Malachite This Workout Sets Completed.
//

import AppIntents
import Foundation

struct NextExerciseTimedSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Exercise Timed Sets Logged"
    static var description = IntentDescription(
        "Hear how many timed sets are logged on the next exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadPowelliteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
