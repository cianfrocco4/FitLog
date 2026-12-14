//
//  ScheeliteAskFitLog.swift
//  FitLog
//
//  Apply the *previous* exercise's most recently logged *timed*
//  rest to a live rest countdown from Siri / Shortcuts, plus
//  previous-exercise last-timed-rest and previous-exercise
//  timed-sets logged queries, so a mid-session "use the rest I
//  last took after a timed hold on the lift before this one" /
//  "how long was the previous exercise's last timed rest" /
//  "how many timed sets did I log on the previous lift"
//  check does not require hunting through the sheet
//  (`like.history.logged` / `like.rest.no_nag`). Empty / missing
//  sessions, idle rest timers, open placeholders, and rest days
//  are not turned into a rest start, a skip, a set, or a start.
//  Distinct from RestTimerIntent (starts rest), Wulfenite (this
//  *focused* exercise last timed rest / timed sets), Vanadinite
//  (previous-exercise last *AMRAP* rest / AMRAP sets), Apatite
//  (this-exercise last AMRAP rest), Pyromorphite (next-exercise
//  last AMRAP rest), Mimetite (this *workout* last AMRAP rest),
//  Marcasite (previous-exercise last *failure* rest / failure
//  sets), Pyrite (this-exercise last failure rest), Chalcopyrite
//  (next-exercise last failure rest), Bornite (this *workout*
//  last failure rest), Epidote (previous-exercise last *drop-set*
//  rest / drop sets), Zoisite (this-exercise last drop-set rest),
//  Sphene (previous-exercise last *warmup* rest / warmup sets),
//  Hiddenite (this-exercise last warmup rest), Kunzite (this
//  *workout* last warmup rest / warmup sets on any row),
//  Andalusite (next-exercise last warmup rest), Beryl
//  (previous-exercise last *working* rest / working sets),
//  Kyanite (this-exercise last working rest), Morganite
//  (next-exercise last working rest), Iolite (this-workout last
//  working rest / last completed strength), Coral (focused last
//  rest including warm-ups *and* working), Turquoise (previous last
//  rest including working), Sunstone (this-workout last *logged*
//  rest including working), Azurite (last finished strength
//  *prescribed* rest / last cardio duration / last completed
//  including cardio), Malachite (next leftover prescribed /
//  this-workout last prescribed *query* / sets completed), Hematite
//  (previous leftover prescribed / this-exercise last rest including
//  working / exercises completed), Larimar (use next last rest),
//  Amber (double rest), Jade (halve rest), Zircon (add rest),
//  Obsidian (subtract 30s), Fluorite (reset rest to focused
//  prescribed), Aquamarine (skip rest), Tourmaline (use last cardio
//  duration *action*), Spinel (this-exercise sets including
//  warm-ups), Jasper (repeat), Moonstone (skip remaining), Tanzanite
//  (undo / sets logged / elapsed), Alexandrite (remaining exercises
//  row count), Citrine (last-load query), the Siri start series
//  (Onyx → Topaz), 999e (in-app finish-ready banner), Clinozoisite
//  (this-workout last drop-set rest), Allanite (next-exercise last
//  drop-set rest), and Wulfenite (this-exercise last timed rest).
//  Does not change freemium rules.
//

import Foundation

enum ScheeliteAskFitLog {
    static let noInProgressDialog = "No workout in progress."
    static let noRestTimerDialog = "No rest timer running."
    static let noExerciseInFocusDialog = "No exercise in focus."
    static let noPreviousExerciseDialog = "No previous exercise."
    static let noTimedRestDialog = "No timed rest previous exercise."
    static let noTimedSetsDialog = "No timed sets previous exercise."
    static let minRestSeconds = 1
    static let maxRestSeconds = 600

    static func querySnapshot(
        inProgress: WorkoutSession?,
        restEndsAt: Date?,
        now: Date = Date()
    ) -> FitLogIntentBridge.ScheeliteSessionSnapshot {
        guard let live = cleanedInProgress(inProgress) else {
            return FitLogIntentBridge.ScheeliteSessionSnapshot(
                restEndsAtEpoch: restEpoch(restEndsAt, now: now)
            )
        }
        let focused = focusedExercise(in: live)
        let previous = previousExercise(in: live)
        let lastTimedRest = previousLastTimedRest(in: live)
        let timedSets = previousTimedSetsLogged(in: live)
        let finish = finishReadiness(in: live)
        let remaining = remainingRestSeconds(restEndsAt: restEndsAt, now: now)
        return FitLogIntentBridge.ScheeliteSessionSnapshot(
            inProgressWorkoutName: cleanedName(live.workout.name),
            focusedExerciseName: focused?.exerciseName,
            focusedIsIncomplete: focused?.isIncomplete ?? false,
            focusedIsPlaceholder: focused?.isPlaceholder ?? false,
            previousExerciseName: previous?.exerciseName,
            previousIsIncomplete: previous?.isIncomplete ?? false,
            previousIsPlaceholder: previous?.isPlaceholder ?? false,
            lastTimedRestSeconds: lastTimedRest?.seconds,
            lastTimedRestExerciseName: lastTimedRest?.exerciseName,
            timedSetsLogged: timedSets,
            canUseLastTimedRest: canUseLastTimedRest(
                remaining: remaining,
                timedRestSeconds: lastTimedRest?.seconds,
                previousName: previous?.exerciseName,
                previousIsPlaceholder: previous?.isPlaceholder ?? false,
                hasFocus: focused != nil
            ),
            restEndsAtEpoch: restEpoch(restEndsAt, now: now),
            hasOpenPlaceholder: finish.hasOpenPlaceholder,
            isReadyToFinish: finish.isReady
        )
    }

    static func canUseLastTimedRest(
        snapshot: FitLogIntentBridge.ScheeliteSessionSnapshot?,
        now: Date = Date()
    ) -> Bool {
        canUseLastTimedRest(
            remaining: remainingRestSeconds(snapshot: snapshot, now: now),
            timedRestSeconds: snapshot?.lastTimedRestSeconds,
            previousName: snapshot?.previousExerciseName,
            previousIsPlaceholder: snapshot?.previousIsPlaceholder ?? false,
            hasFocus: snapshot?.hasFocus == true
        ) && cleanedName(snapshot?.inProgressWorkoutName) != nil
    }

    static func lastTimedRestTargetSeconds(
        snapshot: FitLogIntentBridge.ScheeliteSessionSnapshot?
    ) -> Int? {
        guard let seconds = snapshot?.lastTimedRestSeconds, seconds > 0 else {
            return nil
        }
        return min(maxRestSeconds, max(minRestSeconds, seconds))
    }

    static func remainingRestSeconds(
        snapshot: FitLogIntentBridge.ScheeliteSessionSnapshot?,
        now: Date = Date()
    ) -> Int? {
        remainingRestSeconds(restEndsAt: snapshot?.restEndsAt, now: now)
    }

    static func remainingRestSeconds(restEndsAt: Date?, now: Date = Date()) -> Int? {
        guard let restEndsAt else { return nil }
        let remaining = Int(ceil(restEndsAt.timeIntervalSince(now)))
        return remaining > 0 ? remaining : nil
    }

    static func usePreviousExerciseLastTimedRestDialog(
        snapshot: FitLogIntentBridge.ScheeliteSessionSnapshot?,
        now: Date = Date()
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        guard remainingRestSeconds(snapshot: snapshot, now: now) != nil else {
            return noRestTimerDialog
        }
        guard snapshot?.hasFocus == true else {
            return noExerciseInFocusDialog
        }
        if snapshot?.previousIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard cleanedName(snapshot?.previousExerciseName) != nil else {
            return noPreviousExerciseDialog
        }
        if let target = lastTimedRestTargetSeconds(snapshot: snapshot) {
            return "Rest now \(CardioMetricsCalculator.spokenDuration(seconds: target))."
        }
        return noTimedRestDialog
    }

    static func previousExerciseLastTimedRestDialog(
        snapshot: FitLogIntentBridge.ScheeliteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        guard snapshot?.hasFocus == true else {
            return noExerciseInFocusDialog
        }
        if snapshot?.previousIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard let previousName = cleanedName(snapshot?.previousExerciseName) else {
            return noPreviousExerciseDialog
        }
        if let seconds = snapshot?.lastTimedRestSeconds, seconds > 0 {
            let spoken = CardioMetricsCalculator.spokenDuration(seconds: seconds)
            return "Last timed rest previous exercise was \(spoken) on \(previousName)."
        }
        return noTimedRestDialog
    }

    static func previousExerciseTimedSetsLoggedDialog(
        snapshot: FitLogIntentBridge.ScheeliteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        guard snapshot?.hasFocus == true else {
            return noExerciseInFocusDialog
        }
        if snapshot?.previousIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard let previousName = cleanedName(snapshot?.previousExerciseName) else {
            return noPreviousExerciseDialog
        }
        let count = snapshot?.timedSetsLogged ?? 0
        if count <= 0 {
            return noTimedSetsDialog
        }
        let noun = count == 1 ? "set" : "sets"
        return "\(count) timed \(noun) logged on \(previousName)."
    }

    // MARK: - Private

    private struct RowExercise: Equatable {
        var exerciseName: String?
        var isIncomplete: Bool
        var isPlaceholder: Bool
    }

    private struct PreviousLastTimedRest: Equatable {
        var exerciseName: String
        var seconds: Int
    }

    private struct FinishReadiness: Equatable {
        var hasOpenPlaceholder: Bool
        var isReady: Bool
    }

    private static func canUseLastTimedRest(
        remaining: Int?,
        timedRestSeconds: Int?,
        previousName: String?,
        previousIsPlaceholder: Bool,
        hasFocus: Bool
    ) -> Bool {
        guard hasFocus else { return false }
        guard !previousIsPlaceholder else { return false }
        guard cleanedName(previousName) != nil else { return false }
        guard let remaining, remaining >= minRestSeconds else { return false }
        guard let timedRestSeconds, timedRestSeconds > 0 else { return false }
        return true
    }

    private static func restEpoch(_ restEndsAt: Date?, now: Date) -> TimeInterval? {
        guard remainingRestSeconds(restEndsAt: restEndsAt, now: now) != nil else {
            return nil
        }
        return restEndsAt?.timeIntervalSince1970
    }

    private static func cleanedInProgress(_ session: WorkoutSession?) -> WorkoutSession? {
        guard let session, session.endTime == nil else { return nil }
        guard cleanedName(session.workout.name) != nil else { return nil }
        return session
    }

    private static func cleanedName(_ name: String?) -> String? {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func focusedLogIndex(in session: WorkoutSession) -> Int? {
        guard let activeId = session.activeExerciseIds.first else { return nil }
        return session.exerciseLogs.firstIndex {
            $0.workoutExercise.exerciseId == activeId
        }
    }

    private static func focusedLog(in session: WorkoutSession) -> ExerciseLog? {
        guard let index = focusedLogIndex(in: session) else { return nil }
        return session.exerciseLogs[index]
    }

    private static func previousLog(in session: WorkoutSession) -> ExerciseLog? {
        guard let index = focusedLogIndex(in: session), index > 0 else { return nil }
        return session.exerciseLogs[index - 1]
    }

    private static func rowExercise(
        _ log: ExerciseLog,
        completedExerciseIds: Set<UUID>
    ) -> RowExercise {
        if log.workoutExercise.isSlotPlaceholder {
            return RowExercise(
                exerciseName: nil,
                isIncomplete: true,
                isPlaceholder: true
            )
        }
        return RowExercise(
            exerciseName: cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog),
            isIncomplete: isIncomplete(log, completedExerciseIds: completedExerciseIds),
            isPlaceholder: false
        )
    }

    private static func focusedExercise(in session: WorkoutSession) -> RowExercise? {
        guard let log = focusedLog(in: session) else { return nil }
        return rowExercise(log, completedExerciseIds: Set(session.completedExerciseIds))
    }

    private static func previousExercise(in session: WorkoutSession) -> RowExercise? {
        guard let log = previousLog(in: session) else { return nil }
        return rowExercise(log, completedExerciseIds: Set(session.completedExerciseIds))
    }

    /// Most recently logged rest (`restTime > 0`) on a *timed set* of
    /// the previous row (the log immediately before the focused one).
    /// Warm-ups, working sets, drop sets (including drop segments),
    /// failure sets, AMRAP sets, cardio rows, interval rest,
    /// placeholders, the focused row, other earlier rows, and
    /// nameless rows are skipped. Latest `timestamp` wins; ties go
    /// to later set index. Distinct from Wulfenite (focused last
    /// timed rest), Vanadinite (previous last AMRAP rest), Marcasite
    /// (previous last failure rest), Epidote (previous last drop-set
    /// rest), Sphene (previous last warmup rest), Beryl (previous
    /// last working rest), and Turquoise (previous last rest
    /// including working).
    private static func previousLastTimedRest(
        in session: WorkoutSession
    ) -> PreviousLastTimedRest? {
        guard let log = previousLog(in: session) else { return nil }
        if log.workoutExercise.isSlotPlaceholder { return nil }
        if isCardioRow(log) { return nil }
        guard let name = cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog) else {
            return nil
        }
        var best: (timestamp: Date, setIndex: Int, seconds: Int)?
        for (setIndex, set) in log.loggedSets.enumerated() {
            guard isTimedSet(set), set.restTime > 0 else { continue }
            let candidate = (set.timestamp, setIndex, set.restTime)
            if let current = best {
                if candidate.0 > current.timestamp
                    || (candidate.0 == current.timestamp && candidate.1 > current.setIndex) {
                    best = (
                        timestamp: candidate.0,
                        setIndex: candidate.1,
                        seconds: candidate.2
                    )
                }
            } else {
                best = (
                    timestamp: candidate.0,
                    setIndex: candidate.1,
                    seconds: candidate.2
                )
            }
        }
        guard let best else { return nil }
        return PreviousLastTimedRest(exerciseName: name, seconds: best.seconds)
    }

    /// Timed sets already logged on the previous row. Warm-ups,
    /// working sets, drop sets, failure sets, AMRAP sets, cardio,
    /// placeholders, the focused row, other earlier rows, and
    /// nameless rows are skipped. Zero-second rest still counts as
    /// a logged timed set. Distinct from Wulfenite this-exercise
    /// timed sets, Vanadinite previous-exercise AMRAP sets,
    /// Marcasite previous-exercise failure sets, Epidote
    /// previous-exercise drop sets, Sphene previous-exercise warmup
    /// sets, Beryl previous-exercise working sets, and Spinel
    /// this-exercise sets (includes working).
    private static func previousTimedSetsLogged(in session: WorkoutSession) -> Int {
        guard let log = previousLog(in: session) else { return 0 }
        if log.workoutExercise.isSlotPlaceholder { return 0 }
        if isCardioRow(log) { return 0 }
        return log.loggedSets.filter(isTimedSet).count
    }

    /// Timed sets are `setType == .timed` with no cardio overlay.
    /// Drop segments / `.dropSet` / warmup / working / failure /
    /// AMRAP never count.
    private static func isTimedSet(_ set: LoggedSet) -> Bool {
        set.setType == .timed && !set.isCardioEntry
    }

    private static func finishReadiness(in session: WorkoutSession) -> FinishReadiness {
        let logs = session.exerciseLogs
        let hasOpenPlaceholder = logs.contains { $0.workoutExercise.isSlotPlaceholder }
        let completed = Set(session.completedExerciseIds)
        let incompleteCount = logs.filter { isIncomplete($0, completedExerciseIds: completed) }.count
        let hasStartable = logs.contains { !$0.workoutExercise.isSlotPlaceholder }
        let isReady = hasStartable && !hasOpenPlaceholder && incompleteCount == 0
        return FinishReadiness(
            hasOpenPlaceholder: hasOpenPlaceholder,
            isReady: isReady
        )
    }

    private static func isIncomplete(_ log: ExerciseLog, completedExerciseIds: Set<UUID>) -> Bool {
        !isRowReady(log, completedExerciseIds: completedExerciseIds)
    }

    /// Matches 999e finish-ready row rules without sharing `WorkoutFinishReadyPolicy`.
    private static func isRowReady(_ log: ExerciseLog, completedExerciseIds: Set<UUID>) -> Bool {
        if log.workoutExercise.isSlotPlaceholder { return false }
        guard cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog) != nil else { return false }
        if let id = log.workoutExercise.exerciseId, completedExerciseIds.contains(id) {
            return true
        }
        if log.meetsRecommendedSets { return true }
        return hasCompletedCardioWork(log)
    }

    private static func hasCompletedCardioWork(_ log: ExerciseLog) -> Bool {
        log.loggedSets.contains { set in
            set.countsTowardCardioTotals && (set.cardioMetrics?.durationSec ?? 0) > 0
        }
    }

    private static func isCardioRow(_ log: ExerciseLog) -> Bool {
        log.workoutExercise.effectiveCardioPrescription != nil
            || log.loggedSets.contains(where: \.isCardioEntry)
    }
}

extension FitLogIntentBridge.ScheeliteSessionSnapshot {
    var restEndsAt: Date? {
        guard let restEndsAtEpoch else { return nil }
        return Date(timeIntervalSince1970: restEndsAtEpoch)
    }

    var hasFocus: Bool {
        focusedIsPlaceholder || cleanedFocusName != nil
    }

    private var cleanedFocusName: String? {
        let trimmed = focusedExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
