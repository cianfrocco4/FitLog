//
//  PreviousExerciseLastWarmupRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged warm-up
//  rest on the previous exercise lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Working sets,
//  cardio, the focused row, other earlier rows, and zero-second
//  rest do not invent a duration. Distinct from Hiddenite This
//  Exercise Last Warmup Rest (focused), Kunzite This Workout Last
//  Warmup Rest (any exercise), Beryl Previous Exercise Last Working
//  Rest, Turquoise Use Previous Last Rest Time (including working),
//  Hematite This Exercise Last Rest (any rest including working),
//  and Iolite This Workout Last Working Rest.
//

import AppIntents
import Foundation

struct PreviousExerciseLastWarmupRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Exercise Last Warmup Rest"
    static var description = IntentDescription(
        "Hear the last warm-up rest on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = SpheneAskFitLog.previousExerciseLastWarmupRestDialog(
            snapshot: FitLogIntentBridge.loadSpheneSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
