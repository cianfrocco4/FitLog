//
//  UseThisWorkoutLastAmrapRestTimeIntent.swift
//  FitLog
//
//  Set a live rest countdown to this workout's most recently logged
//  AMRAP rest via Siri / Shortcuts (`like.history.logged`).
//  Does not start a rest timer, skip rest, add/subtract 30 seconds,
//  reset to the focused prescribed rest, double, halve, apply a
//  warmup rest, apply a working-set rest, apply a drop-set rest,
//  apply a failure rest, apply a prescribed rest, log a set, or
//  invent rest when none is running (`like.rest.no_nag`). Distinct
//  from RestTimerIntent (starts rest), Apatite Use This Exercise
//  Last AMRAP Rest Time, Vanadinite Use Previous Exercise Last
//  AMRAP Rest Time, Pyromorphite Use Next Exercise Last AMRAP Rest
//  Time, Bornite Use This Workout Last Failure Rest Time, Pyrite
//  Use This Exercise Last Failure Rest Time, Marcasite Use Previous
//  Exercise Last Failure Rest Time, Chalcopyrite Use Next Exercise
//  Last Failure Rest Time, Clinozoisite Use This Workout Last Drop
//  Set Rest Time, Allanite Use Next Exercise Last Drop Set Rest
//  Time, Epidote Use Previous Exercise Last Drop Set Rest Time,
//  Zoisite Use This Exercise Last Drop Set Rest Time, Kunzite Use
//  This Workout Last Warmup Rest Time, Iolite Use This Workout Last
//  Working Rest Time, Kyanite Use This Exercise Last Working Rest
//  Time, Beryl Use Previous Exercise Last Working Rest Time,
//  Morganite Use Next Exercise Last Working Rest Time, Azurite Use
//  This Workout Last Prescribed Rest Time, Malachite Use Next
//  Prescribed Rest Time, Hematite Use Previous Prescribed Rest
//  Time, Sunstone Use This Workout Last Rest Time (any logged rest,
//  including working sets), Larimar Use Next Last Rest Time,
//  Turquoise Use Previous Last Rest Time, Coral Use Last Rest Time
//  (focused logged rest including warm-ups), Amber Double Rest
//  Time, Jade Halve Rest Time, Zircon Add Rest Time, Obsidian
//  Subtract Rest Time, Fluorite Reset Rest Time (focused
//  prescribed), and Aquamarine Skip Rest.
//

import AppIntents
import Foundation

struct UseThisWorkoutLastAmrapRestTimeIntent: AppIntent {
    static var title: LocalizedStringResource = "Use This Workout Last AMRAP Rest Time"
    static var description = IntentDescription(
        "Set the live rest countdown to the last AMRAP rest in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let snapshot = FitLogIntentBridge.loadMimetiteSessionSnapshot()
        if MimetiteAskFitLog.canUseLastAmrapRest(snapshot: snapshot) {
            FitLogIntentBridge.queueUseThisWorkoutLastAmrapRestTime()
        }
        let message = MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot)
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
