//
//  ThisWorkoutLastAmrapRestQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how long the most recently logged AMRAP
//  rest in this session lasted, without opening the app
//  (`like.history.logged` / `like.rest.no_nag`). Warm-ups, working
//  sets, drop sets, failure, timed, cardio, and zero-second rest do
//  not invent a duration. Distinct from Apatite This Exercise Last
//  AMRAP Rest, Vanadinite Previous Exercise Last AMRAP Rest,
//  Pyromorphite Next Exercise Last AMRAP Rest, Bornite This Workout
//  Last Failure Rest, Pyrite This Exercise Last Failure Rest,
//  Marcasite Previous Exercise Last Failure Rest, Chalcopyrite Next
//  Exercise Last Failure Rest, Clinozoisite This Workout Last Drop
//  Set Rest, Allanite Next Exercise Last Drop Set Rest, Epidote
//  Previous Exercise Last Drop Set Rest, Zoisite This Exercise Last
//  Drop Set Rest, Kunzite This Workout Last Warmup Rest, Iolite
//  This Workout Last Working Rest, Sunstone Use This Workout Last
//  Rest Time (action / any last rest including working), Coral Use
//  Last Rest Time (focused, including warm-ups), Hematite This
//  Exercise Last Rest, and Azurite This Workout Last Prescribed
//  Rest action.
//

import AppIntents
import Foundation

struct ThisWorkoutLastAmrapRestQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Workout Last AMRAP Rest"
    static var description = IntentDescription(
        "Hear the last AMRAP rest in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(
            snapshot: FitLogIntentBridge.loadMimetiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
