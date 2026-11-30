//
//  NextExerciseLastWarmupRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged warm-up
//  rest on the next exercise lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Working sets,
//  cardio, the focused row, later rows beyond next, and
//  zero-second rest do not invent a duration. Distinct from
//  Hiddenite This Exercise Last Warmup Rest (focused), Kunzite
//  This Workout Last Warmup Rest (any exercise), Sphene Previous
//  Exercise Last Warmup Rest, Morganite Next Exercise Last Working
//  Rest, Larimar Use Next Last Rest Time (including working),
//  Hematite This Exercise Last Rest (any rest including working),
//  and Iolite This Workout Last Working Rest.
//

import AppIntents
import Foundation

struct NextExerciseLastWarmupRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Exercise Last Warmup Rest"
    static var description = IntentDescription(
        "Hear the last warm-up rest on the next exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(
            snapshot: FitLogIntentBridge.loadAndalusiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
