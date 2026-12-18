//
//  PreviousExerciseLastIntervalRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged interval
//  rest on the previous exercise lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Interval work,
//  steady-state, timed holds, warm-ups, working sets, drop sets,
//  failure sets, AMRAP sets, the focused row, other earlier rows,
//  and zero-duration rest do not invent a duration. Distinct from
//  Huebnerite This Exercise Last Interval Rest, Wulfenite This
//  Exercise Last Timed Rest, Scheelite Previous Exercise Last
//  Timed Rest, Vanadinite Previous Exercise Last AMRAP Rest,
//  Apatite This Exercise Last AMRAP Rest, Marcasite Previous
//  Exercise Last Failure Rest, Pyrite This Exercise Last Failure
//  Rest, Epidote Previous Exercise Last Drop Set Rest, Sphene
//  Previous Exercise Last Warmup Rest, Hiddenite This Exercise
//  Last Warmup Rest, Beryl Previous Exercise Last Working Rest,
//  Kyanite This Exercise Last Working Rest, Coral Use Last Rest
//  Time (focused last rest including working), Hematite This
//  Exercise Last Rest (any rest including working), Turquoise Use
//  Previous Last Rest Time (including working), and Wolframite
//  This Workout Last Timed Rest.
//

import AppIntents
import Foundation

struct PreviousExerciseLastIntervalRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Exercise Last Interval Rest"
    static var description = IntentDescription(
        "Hear the last interval rest on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(
            snapshot: FitLogIntentBridge.loadFerberiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
