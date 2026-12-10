//
//  PreviousExerciseLastAmrapRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged AMRAP
//  rest on the previous exercise lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure sets, timed holds, cardio, the focused
//  row, other earlier rows, and zero-second rest do not invent a
//  duration. Distinct from Apatite This Exercise Last AMRAP Rest,
//  Marcasite Previous Exercise Last Failure Rest, Pyrite This
//  Exercise Last Failure Rest, Epidote Previous Exercise Last Drop
//  Set Rest, Sphene Previous Exercise Last Warmup Rest, Hiddenite
//  This Exercise Last Warmup Rest, Kunzite This Workout Last Warmup
//  Rest (any exercise), Beryl Previous Exercise Last Working Rest,
//  Kyanite This Exercise Last Working Rest, Coral Use Last Rest
//  Time (focused last rest including working), Hematite This
//  Exercise Last Rest (any rest including working), Turquoise Use
//  Previous Last Rest Time (including working), and Iolite This
//  Workout Last Working Rest.
//

import AppIntents
import Foundation

struct PreviousExerciseLastAmrapRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Exercise Last AMRAP Rest"
    static var description = IntentDescription(
        "Hear the last AMRAP rest on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(
            snapshot: FitLogIntentBridge.loadVanadiniteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
