//
//  ThisWorkoutFailureSetsLoggedQueryIntent.swift
//  FitLog
//
//  Ask Siri / Shortcuts how many failure sets are already logged in
//  this session, without opening the app (`like.history.logged` /
//  `like.rest.no_nag`). Warm-ups, working sets, drop sets, AMRAP,
//  timed, cardio, and placeholders do not count. Zero-second rest
//  still counts as a logged failure set. Distinct from Pyrite This
//  Exercise Failure Sets Logged, Marcasite Previous Exercise Failure
//  Sets Logged, Chalcopyrite Next Exercise Failure Sets Logged,
//  Clinozoisite This Workout Drop Sets Logged, Allanite Next
//  Exercise Drop Sets Logged, Epidote Previous Exercise Drop Sets
//  Logged, Zoisite This Exercise Drop Sets Logged, Kunzite This
//  Workout Warmup Sets Logged, Iolite This Workout Last Completed
//  Strength, Kyanite This Exercise Working Sets Logged, Beryl
//  Previous Exercise Working Sets Logged, Morganite Next Exercise
//  Working Sets Logged, Spinel This Exercise Sets (includes
//  warm-ups on the focused row), Malachite This Workout Sets
//  Completed, Tanzanite Sets Logged (whole session), and Jade This
//  Exercise Remaining Sets.
//

import AppIntents
import Foundation

struct ThisWorkoutFailureSetsLoggedQueryIntent: AppIntent {
    static var title: LocalizedStringResource = "This Workout Failure Sets Logged"
    static var description = IntentDescription(
        "Hear how many failure sets are already logged in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(
            snapshot: FitLogIntentBridge.loadBorniteSessionSnapshot()
        )
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
