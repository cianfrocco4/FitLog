//
//  UseThisExerciseLastIntervalRestTimeIntent.swift
//  FitLog
//
//  Set a live rest countdown to the focused exercise's most recently
//  logged interval rest via Siri / Shortcuts (`like.history.logged`).
//  Does not start a rest timer, skip rest, add/subtract 30 seconds,
//  reset to the focused prescribed rest, double, halve, apply a
//  working-set rest, apply a warmup rest, apply a drop-set rest,
//  apply a failure rest, apply an AMRAP rest, apply a timed rest,
//  apply a prescribed rest, apply this workout's last timed rest
//  from another exercise, log a set, or invent rest when none is
//  running (`like.rest.no_nag`). Distinct from RestTimerIntent
//  (starts rest), Wulfenite Use This Exercise Last Timed Rest
//  Time, Wolframite Use This Workout Last Timed Rest Time,
//  Scheelite Use Previous Exercise Last Timed Rest Time,
//  Powellite Use Next Exercise Last Timed Rest Time, Apatite Use
//  This Exercise Last AMRAP Rest Time, Vanadinite Use Previous
//  Exercise Last AMRAP Rest Time, Pyromorphite Use Next Exercise
//  Last AMRAP Rest Time, Mimetite Use This Workout Last AMRAP
//  Rest Time, Pyrite Use This Exercise Last Failure Rest Time,
//  Marcasite Use Previous Exercise Last Failure Rest Time,
//  Chalcopyrite Use Next Exercise Last Failure Rest Time, Bornite
//  Use This Workout Last Failure Rest Time, Zoisite Use This
//  Exercise Last Drop Set Rest Time, Hiddenite Use This Exercise
//  Last Warmup Rest Time, Kunzite Use This Workout Last Warmup
//  Rest Time, Andalusite Use Next Exercise Last Warmup Rest Time,
//  Sphene Use Previous Exercise Last Warmup Rest Time, Kyanite
//  Use This Exercise Last Working Rest Time, Beryl Use Previous
//  Exercise Last Working Rest Time, Morganite Use Next Exercise
//  Last Working Rest Time, Iolite Use This Workout Last Working
//  Rest Time, Azurite Use This Workout Last Prescribed Rest Time,
//  Malachite Use Next Prescribed Rest Time, Hematite Use Previous
//  Prescribed Rest Time, Sunstone Use This Workout Last Rest Time
//  (any logged rest, including working sets), Larimar Use Next
//  Last Rest Time, Turquoise Use Previous Last Rest Time, Coral
//  Use Last Rest Time (focused logged rest including warm-ups
//  *and* working), Amber Double Rest Time, Jade Halve Rest Time,
//  Zircon Add Rest Time, Obsidian Subtract Rest Time, Fluorite
//  Reset Rest Time (focused prescribed), Aquamarine Skip Rest,
//  Clinozoisite Use This Workout Last Drop Set Rest Time,
//  Allanite Use Next Exercise Last Drop Set Rest Time, and
//  Epidote Use Previous Exercise Last Drop Set Rest Time.
//

import AppIntents
import Foundation

struct UseThisExerciseLastIntervalRestTimeIntent: AppIntent {
    static var title: LocalizedStringResource = "Use This Exercise Last Interval Rest Time"
    static var description = IntentDescription(
        "Set the live rest countdown to the last interval rest on the focused exercise in the current Workout Log AI session"
    )
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let snapshot = FitLogIntentBridge.loadHuebneriteSessionSnapshot()
        if HuebneriteAskFitLog.canUseLastIntervalRest(snapshot: snapshot) {
            FitLogIntentBridge.queueUseThisExerciseLastIntervalRestTime()
        }
        let message = HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot)
        return .result(value: message, dialog: IntentDialog(stringLiteral: message))
    }
}
