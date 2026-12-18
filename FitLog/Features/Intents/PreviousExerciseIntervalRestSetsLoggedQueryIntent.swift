//
//  PreviousExerciseIntervalRestSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many interval rest sets are already
//  logged on the previous exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Interval work,
//  steady-state, timed holds, warm-ups, working sets, drop sets,
//  failure sets, AMRAP sets, the focused row, and other earlier
//  rows do not count. Zero-duration interval rest still counts as
//  a logged interval rest set. Distinct from Huebnerite This
//  Exercise Interval Rest Sets Logged, Wulfenite This Exercise
//  Timed Sets Logged, Scheelite Previous Exercise Timed Sets
//  Logged, Vanadinite Previous Exercise AMRAP Sets Logged, Apatite
//  This Exercise AMRAP Sets Logged, Marcasite Previous Exercise
//  Failure Sets Logged, Pyrite This Exercise Failure Sets Logged,
//  Epidote Previous Exercise Drop Sets Logged, Sphene Previous
//  Exercise Warmup Sets Logged, Hiddenite This Exercise Warmup
//  Sets Logged, Beryl Previous Exercise Working Sets Logged,
//  Kyanite This Exercise Working Sets Logged, Spinel This Exercise
//  Sets (includes working), Jade This Exercise Remaining Sets,
//  Tanzanite Sets Logged (whole session), Malachite This Workout
//  Sets Completed, and Wolframite This Workout Timed Sets Logged.
//

import AppIntents
import Foundation

struct PreviousExerciseIntervalRestSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Exercise Interval Rest Sets Logged"
    static var description = IntentDescription(
        "Hear how many interval rest sets are logged on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadFerberiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
