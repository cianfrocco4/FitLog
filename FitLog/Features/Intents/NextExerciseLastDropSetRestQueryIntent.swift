//
//  NextExerciseLastDropSetRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged drop-set
//  rest on the next exercise lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets without drop segments, cardio, the focused row, other
//  later rows, and zero-second rest do not invent a duration.
//  Distinct from Epidote Previous Exercise Last Drop Set Rest, Zoisite This Exercise Last Drop Set Rest, Andalusite Next Exercise Last Warmup Rest, Sphene
//  Previous Exercise Last Warmup Rest, Hiddenite This Exercise Last
//  Warmup Rest, Kunzite This Workout Last Warmup Rest (any
//  exercise), Beryl Previous Exercise Last Working Rest, Kyanite
//  This Exercise Last Working Rest, Coral Use Last Rest Time
//  (focused last rest including working), Hematite This Exercise
//  Last Rest (any rest including working), Turquoise Use Previous
//  Last Rest Time (including working), and Iolite This Workout Last
//  Working Rest.
//

import AppIntents
import Foundation

struct NextExerciseLastDropSetRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Exercise Last Drop Set Rest"
    static var description = IntentDescription(
        "Hear the last drop-set rest on the next exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(
            snapshot: FitLogIntentBridge.loadAllaniteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
