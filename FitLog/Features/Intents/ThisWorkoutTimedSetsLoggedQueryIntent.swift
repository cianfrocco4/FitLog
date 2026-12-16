//
//  ThisWorkoutTimedSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many timed sets are already logged in
//  this session, without opening the app (`like.history.logged` /
//  `like.rest.no_nag`). Warm-ups, working sets, drop sets, failure,
//  AMRAP, cardio, and placeholders do not count. Zero-second rest
//  still counts as a logged timed set. Distinct from Wulfenite This
//  Exercise Timed Sets Logged, Scheelite Previous Exercise Timed
//  Sets Logged, Powellite Next Exercise Timed Sets Logged, Mimetite
//  This Workout AMRAP Sets Logged, Apatite This Exercise AMRAP Sets
//  Logged, Vanadinite Previous Exercise AMRAP Sets Logged,
//  Pyromorphite Next Exercise AMRAP Sets Logged, Bornite This
//  Workout Failure Sets Logged, Pyrite This Exercise Failure Sets
//  Logged, Marcasite Previous Exercise Failure Sets Logged,
//  Chalcopyrite Next Exercise Failure Sets Logged, Clinozoisite
//  This Workout Drop Sets Logged, Allanite Next Exercise Drop Sets
//  Logged, Epidote Previous Exercise Drop Sets Logged, Zoisite This
//  Exercise Drop Sets Logged, Kunzite This Workout Warmup Sets
//  Logged, Iolite This Workout Last Completed Strength, Kyanite
//  This Exercise Working Sets Logged, Beryl Previous Exercise
//  Working Sets Logged, Morganite Next Exercise Working Sets
//  Logged, Spinel This Exercise Sets (includes warm-ups on the
//  focused row), Malachite This Workout Sets Completed, Tanzanite
//  Sets Logged (whole session), and Jade This Exercise Remaining
//  Sets.
//

import AppIntents
import Foundation

struct ThisWorkoutTimedSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Workout Timed Sets Logged"
    static var description = IntentDescription(
        "Hear how many timed sets are already logged in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadWolframiteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
