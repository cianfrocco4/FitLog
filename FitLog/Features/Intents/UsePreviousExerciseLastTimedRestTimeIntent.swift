//
//  UsePreviousExerciseLastTimedRestTimeIntent.swift
//  FitLog
//
//  Set a live rest countdown to the previous exercise's most
//  recently logged timed rest via Siri / Shortcuts
//  (`like.history.logged`). Does not start a rest timer, skip rest,
//  add/subtract 30 seconds, reset to the focused prescribed rest,
//  double, halve, apply a working-set rest, apply a warmup rest,
//  apply a drop-set rest, apply a failure rest, apply an AMRAP
//  rest, apply a prescribed rest, apply this workout's last timed
//  rest from another earlier row, apply the focused lift's timed
//  rest, log a set, or invent rest when none is running
//  (`like.rest.no_nag`). Distinct from RestTimerIntent (starts
//  rest), Wulfenite Use This Exercise Last Timed Rest Time,
//  Vanadinite Use Previous Exercise Last AMRAP Rest Time, Apatite
//  Use This Exercise Last AMRAP Rest Time, Pyromorphite Use Next
//  Exercise Last AMRAP Rest Time, Mimetite Use This Workout Last
//  AMRAP Rest Time, Marcasite Use Previous Exercise Last Failure
//  Rest Time, Pyrite Use This Exercise Last Failure Rest Time,
//  Chalcopyrite Use Next Exercise Last Failure Rest Time, Bornite
//  Use This Workout Last Failure Rest Time, Epidote Use Previous
//  Exercise Last Drop Set Rest Time, Zoisite Use This Exercise Last
//  Drop Set Rest Time, Sphene Use Previous Exercise Last Warmup
//  Rest Time, Hiddenite Use This Exercise Last Warmup Rest Time,
//  Kunzite Use This Workout Last Warmup Rest Time, Andalusite Use
//  Next Exercise Last Warmup Rest Time, Beryl Use Previous Exercise
//  Last Working Rest Time, Kyanite Use This Exercise Last Working
//  Rest Time, Morganite Use Next Exercise Last Working Rest Time,
//  Iolite Use This Workout Last Working Rest Time, Azurite Use This
//  Workout Last Prescribed Rest Time, Malachite Use Next Prescribed
//  Rest Time, Hematite Use Previous Prescribed Rest Time, Sunstone
//  Use This Workout Last Rest Time (any logged rest, including
//  working sets), Larimar Use Next Last Rest Time, Turquoise Use
//  Previous Last Rest Time (including working), Coral Use Last Rest
//  Time (focused logged rest including warm-ups *and* working),
//  Amber Double Rest Time, Jade Halve Rest Time, Zircon Add Rest
//  Time, Obsidian Subtract Rest Time, Fluorite Reset Rest Time
//  (focused prescribed), and Aquamarine Skip Rest.
//

import AppIntents
import Foundation

struct UsePreviousExerciseLastTimedRestTimeIntent: AppIntent {
    static var title: LocalizedStringResource = "Use Previous Exercise Last Timed Rest Time"
    static var description = IntentDescription(
        "Set the live rest countdown to the last timed rest on the previous exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let snapshot = FitLogIntentBridge.loadScheeliteSessionSnapshot()
        if ScheeliteAskFitLog.canUseLastTimedRest(snapshot: snapshot) {
            FitLogIntentBridge.queueUsePreviousExerciseLastTimedRestTime()
        }
        let message = ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot)
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
