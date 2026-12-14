//
//  PreviousExerciseLastTimedRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged timed
//  rest on the previous exercise lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, AMRAP sets, cardio, the focused
//  row, other earlier rows, and zero-second rest do not invent a
//  duration. Distinct from Wulfenite This Exercise Last Timed Rest,
//  Vanadinite Previous Exercise Last AMRAP Rest, Apatite This
//  Exercise Last AMRAP Rest, Marcasite Previous Exercise Last
//  Failure Rest, Pyrite This Exercise Last Failure Rest, Epidote
//  Previous Exercise Last Drop Set Rest, Sphene Previous Exercise
//  Last Warmup Rest, Hiddenite This Exercise Last Warmup Rest,
//  Kunzite This Workout Last Warmup Rest (any exercise), Beryl
//  Previous Exercise Last Working Rest, Kyanite This Exercise Last
//  Working Rest, Coral Use Last Rest Time (focused last rest
//  including working), Hematite This Exercise Last Rest (any rest
//  including working), Turquoise Use Previous Last Rest Time
//  (including working), and Iolite This Workout Last Working Rest.
//

import AppIntents
import Foundation

struct PreviousExerciseLastTimedRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Exercise Last Timed Rest"
    static var description = IntentDescription(
        "Hear the last timed rest on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(
            snapshot: FitLogIntentBridge.loadScheeliteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
