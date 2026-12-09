//
//  ThisExerciseLastAmrapRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged AMRAP
//  rest on the focused exercise lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, timed holds, cardio, other
//  exercises, and zero-second rest do not invent a duration.
//  Distinct from Pyrite This Exercise Last Failure Rest, Zoisite
//  This Exercise Last Drop Set Rest, Hiddenite This Exercise Last
//  Warmup Rest, Kunzite This Workout Last Warmup Rest (any
//  exercise), Kyanite This Exercise Last Working Rest, Coral Use
//  Last Rest Time (focused last rest including working), Hematite
//  This Exercise Last Rest (any rest including working), Iolite
//  This Workout Last Working Rest, Bornite This Workout Last
//  Failure Rest, and Clinozoisite This Workout Last Drop Set Rest.
//

import AppIntents
import Foundation

struct ThisExerciseLastAmrapRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Exercise Last AMRAP Rest"
    static var description = IntentDescription(
        "Hear the last AMRAP rest on the focused exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(
            snapshot: FitLogIntentBridge.loadApatiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
