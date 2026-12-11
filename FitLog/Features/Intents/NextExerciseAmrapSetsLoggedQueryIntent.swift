//
//  NextExerciseAmrapSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many AMRAP sets are already logged on
//  the next exercise, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, timed holds, cardio, the focused
//  row, and other later rows do not count. Zero-second rest still
//  counts as a logged AMRAP set. Distinct from Apatite This
//  Exercise AMRAP Sets Logged, Vanadinite Previous Exercise AMRAP
//  Sets Logged, Chalcopyrite Next Exercise Failure Sets Logged,
//  Marcasite Previous Exercise Failure Sets Logged, Pyrite This
//  Exercise Failure Sets Logged, Allanite Next Exercise Drop Sets
//  Logged, Epidote Previous Exercise Drop Sets Logged, Andalusite
//  Next Exercise Warmup Sets Logged, Sphene Previous Exercise
//  Warmup Sets Logged, Hiddenite This Exercise Warmup Sets Logged,
//  Kunzite This Workout Warmup Sets Logged (any row), Morganite
//  Next Exercise Working Sets Logged, Beryl Previous Exercise
//  Working Sets Logged, Kyanite This Exercise Working Sets Logged,
//  Spinel This Exercise Sets (includes working), Jade This Exercise
//  Remaining Sets, Tanzanite Sets Logged (whole session), and
//  Malachite This Workout Sets Completed.
//

import AppIntents
import Foundation

struct NextExerciseAmrapSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Exercise AMRAP Sets Logged"
    static var description = IntentDescription(
        "Hear how many AMRAP sets are logged on the next exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadPyromorphiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
