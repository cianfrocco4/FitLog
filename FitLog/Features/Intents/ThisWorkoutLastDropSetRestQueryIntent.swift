//
//  ThisWorkoutLastDropSetRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged drop-set
//  rest in this session lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets without drop segments, cardio, and zero-second rest do
//  not invent a duration. Distinct from Allanite Next Exercise
//  Last Drop Set Rest, Epidote Previous Exercise Last Drop Set
//  Rest, Zoisite This Exercise Last Drop Set Rest, Kunzite This
//  Workout Last Warmup Rest, Iolite This Workout Last Working
//  Rest, Sunstone Use This Workout Last Rest Time (action / any
//  last rest including working), Coral Use Last Rest Time
//  (focused, including warm-ups), Hematite This Exercise Last
//  Rest, and Azurite This Workout Last Prescribed Rest action.
//

import AppIntents
import Foundation

struct ThisWorkoutLastDropSetRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Workout Last Drop Set Rest"
    static var description = IntentDescription(
        "Hear the last drop-set rest in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(
            snapshot: FitLogIntentBridge.loadClinozoisiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
