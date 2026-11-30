//
//  UseNextExerciseLastWarmupRestTimeIntent.swift
//  FitLog
//
//  Set a live rest countdown to the next exercise's most
//  recently logged warm-up rest via Siri / Shortcuts
//  (`like.history.logged`). Does not start a rest timer, skip
//  rest, add/subtract 30 seconds, reset to the focused prescribed
//  rest, double, halve, apply a working-set rest, apply a
//  prescribed rest, apply this workout's last warmup rest from
//  any row, apply this lift's last warmup rest, apply the
//  previous lift's last warmup rest, log a set, or invent rest
//  when none is running (`like.rest.no_nag`). Distinct from
//  RestTimerIntent (starts rest), Hiddenite Use This Exercise
//  Last Warmup Rest Time (focused row), Kunzite Use This Workout
//  Last Warmup Rest Time (any exercise), Sphene Use Previous
//  Exercise Last Warmup Rest Time, Morganite Use Next Exercise
//  Last Working Rest Time, Beryl Use Previous Exercise Last
//  Working Rest Time, Kyanite Use This Exercise Last Working Rest
//  Time, Iolite Use This Workout Last Working Rest Time, Azurite
//  Use This Workout Last Prescribed Rest Time, Malachite Use Next
//  Prescribed Rest Time, Hematite Use Previous Prescribed Rest
//  Time, Sunstone Use This Workout Last Rest Time (any logged rest,
//  including working sets), Larimar Use Next Last Rest Time
//  (including working), Turquoise Use Previous Last Rest Time
//  (including working), Coral Use Last Rest Time (focused logged
//  rest including warm-ups *and* working), Amber Double Rest Time,
//  Jade Halve Rest Time, Zircon Add Rest Time, Obsidian Subtract
//  Rest Time, Fluorite Reset Rest Time (focused prescribed), and
//  Aquamarine Skip Rest.
//

import AppIntents
import Foundation

struct UseNextExerciseLastWarmupRestTimeIntent: AppIntent {
    static var title: LocalizedStringResource = "Use Next Exercise Last Warmup Rest Time"
    static var description = IntentDescription(
        "Set the live rest countdown to the last warm-up rest on the next exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let snapshot = FitLogIntentBridge.loadAndalusiteSessionSnapshot()
        if AndalusiteAskFitLog.canUseLastWarmupRest(snapshot: snapshot) {
            FitLogIntentBridge.queueUseNextExerciseLastWarmupRestTime()
        }
        let message = AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot)
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
