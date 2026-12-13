//
//  ThisExerciseLastTimedRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged timed
//  rest on the focused exercise lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, AMRAP sets, cardio, other
//  exercises, and zero-second rest do not invent a duration.
//  Distinct from Apatite This Exercise Last AMRAP Rest, Pyrite
//  This Exercise Last Failure Rest, Zoisite This Exercise Last
//  Drop Set Rest, Hiddenite This Exercise Last Warmup Rest,
//  Kunzite This Workout Last Warmup Rest (any exercise), Kyanite
//  This Exercise Last Working Rest, Coral Use Last Rest Time
//  (focused last rest including working), Hematite This Exercise
//  Last Rest (any rest including working), Iolite This Workout
//  Last Working Rest, Bornite This Workout Last Failure Rest,
//  Mimetite This Workout Last AMRAP Rest, and Clinozoisite This
//  Workout Last Drop Set Rest.
//

import AppIntents
import Foundation

struct ThisExerciseLastTimedRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Exercise Last Timed Rest"
    static var description = IntentDescription(
        "Hear the last timed rest on the focused exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(
            snapshot: FitLogIntentBridge.loadWulfeniteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
