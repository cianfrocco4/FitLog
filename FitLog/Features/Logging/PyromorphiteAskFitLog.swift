//
//  PyromorphiteAskFitLog.swift
//  FitLog
//
//  Apply the *next* exercise's most recently logged *AMRAP*
//  rest to a live rest countdown from Siri / Shortcuts, plus
//  next-exercise last-AMRAP-rest and next-exercise
//  AMRAP-sets logged queries, so a mid-session "use the rest I
//  last took after an AMRAP set on the lift after this one" /
//  "how long was the next exercise's last AMRAP rest" /
//  "how many AMRAP sets did I log on the next lift"
//  check does not require hunting through the sheet
//  (`like.history.logged` / `like.rest.no_nag`). Empty / missing
//  sessions, idle rest timers, open placeholders, and rest days
//  are not turned into a rest start, a skip, a set, or a start.
//  Distinct from RestTimerIntent (starts rest), Apatite (this
//  *focused* exercise last AMRAP rest / AMRAP sets), Vanadinite
//  (previous-exercise last AMRAP rest / AMRAP sets), Chalcopyrite
//  (next-exercise last *failure* rest / failure sets), Marcasite
//  (previous-exercise last failure rest), Pyrite (this-exercise
//  last failure rest), Bornite (this *workout* last failure rest),
//  Allanite (next-exercise last *drop-set* rest / drop sets),
//  Epidote (previous-exercise last drop-set rest), Zoisite
//  (this-exercise last drop-set rest), Andalusite (next-exercise
//  last warmup rest), Sphene (previous-exercise last warmup rest),
//  Hiddenite (this-exercise last warmup rest), Kunzite (this
//  *workout* last warmup rest / warmup sets on any row), Morganite
//  (next-exercise last *working* rest / working sets), Beryl
//  (previous-exercise last working rest), Kyanite (this-exercise
//  last working rest), Iolite (this-workout last working rest /
//  last completed strength), Coral (focused last rest including
//  warm-ups *and* working), Turquoise (previous last rest
//  including working), Sunstone (this-workout last *logged* rest
//  including working), Azurite (last finished strength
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
//  (Onyx → Topaz), 999e (in-app finish-ready banner), and
//  Clinozoisite (this-workout last drop-set rest).
//  Does not change freemium rules.
//

import Foundation

enum PyromorphiteAskFitLog {
    static let noInProgressDialog = "No workout in progress."
    static let noRestTimerDialog = "No rest timer running."
    static let noExerciseInFocusDialog = "No exercise in focus."
    static let noNextExerciseDialog = "No next exercise."
    static let noAmrapRestDialog = "No AMRAP rest next exercise."
    static let noAmrapSetsDialog = "No AMRAP sets next exercise."
    static let minRestSeconds = 1
    static let maxRestSeconds = 600

    static func querySnapshot(
        inProgress: WorkoutSession?,
        restEndsAt: Date?,
        now: Date = Date()
    ) -> FitLogIntentBridge.PyromorphiteSessionSnapshot {
        guard let live = cleanedInProgress(inProgress) else {
            return FitLogIntentBridge.PyromorphiteSessionSnapshot(
                restEndsAtEpoch: restEpoch(restEndsAt, now: now)
            )
        }
        let focused = focusedExercise(in: live)
        let next = nextExercise(in: live)
        let lastAmrapRest = nextLastAmrapRest(in: live)
        let amrapSets = nextAmrapSetsLogged(in: live)
        let finish = finishReadiness(in: live)
        let remaining = remainingRestSeconds(restEndsAt: restEndsAt, now: now)
        return FitLogIntentBridge.PyromorphiteSessionSnapshot(
            inProgressWorkoutName: cleanedName(live.workout.name),
            focusedExerciseName: focused?.exerciseName,
            focusedIsIncomplete: focused?.isIncomplete ?? false,
            focusedIsPlaceholder: focused?.isPlaceholder ?? false,
            nextExerciseName: next?.exerciseName,
            nextIsIncomplete: next?.isIncomplete ?? false,
            nextIsPlaceholder: next?.isPlaceholder ?? false,
            lastAmrapRestSeconds: lastAmrapRest?.seconds,
            lastAmrapRestExerciseName: lastAmrapRest?.exerciseName,
            amrapSetsLogged: amrapSets,
            canUseLastAmrapRest: canUseLastAmrapRest(
                remaining: remaining,
                amrapRestSeconds: lastAmrapRest?.seconds,
                nextName: next?.exerciseName,
                nextIsPlaceholder: next?.isPlaceholder ?? false,
                hasFocus: focused != nil
            ),
            restEndsAtEpoch: restEpoch(restEndsAt, now: now),
            hasOpenPlaceholder: finish.hasOpenPlaceholder,
            isReadyToFinish: finish.isReady
        )
    }

    static func canUseLastAmrapRest(
        snapshot: FitLogIntentBridge.PyromorphiteSessionSnapshot?,
        now: Date = Date()
    ) -> Bool {
        canUseLastAmrapRest(
            remaining: remainingRestSeconds(snapshot: snapshot, now: now),
            amrapRestSeconds: snapshot?.lastAmrapRestSeconds,
            nextName: snapshot?.nextExerciseName,
            nextIsPlaceholder: snapshot?.nextIsPlaceholder ?? false,
            hasFocus: snapshot?.hasFocus == true
        ) && cleanedName(snapshot?.inProgressWorkoutName) != nil
    }

    static func lastAmrapRestTargetSeconds(
        snapshot: FitLogIntentBridge.PyromorphiteSessionSnapshot?
    ) -> Int? {
        guard let seconds = snapshot?.lastAmrapRestSeconds, seconds > 0 else {
            return nil
        }
        return min(maxRestSeconds, max(minRestSeconds, seconds))
    }

    static func remainingRestSeconds(
        snapshot: FitLogIntentBridge.PyromorphiteSessionSnapshot?,
        now: Date = Date()
    ) -> Int? {
        remainingRestSeconds(restEndsAt: snapshot?.restEndsAt, now: now)
    }

    static func remainingRestSeconds(restEndsAt: Date?, now: Date = Date()) -> Int? {
        guard let restEndsAt else { return nil }
        let remaining = Int(ceil(restEndsAt.timeIntervalSince(now)))
        return remaining > 0 ? remaining : nil
    }

    static func useNextExerciseLastAmrapRestDialog(
        snapshot: FitLogIntentBridge.PyromorphiteSessionSnapshot?,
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
        if snapshot?.nextIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard cleanedName(snapshot?.nextExerciseName) != nil else {
            return noNextExerciseDialog
        }
        if let target = lastAmrapRestTargetSeconds(snapshot: snapshot) {
            return "Rest now \(CardioMetricsCalculator.spokenDuration(seconds: target))."
        }
        return noAmrapRestDialog
    }

    static func nextExerciseLastAmrapRestDialog(
        snapshot: FitLogIntentBridge.PyromorphiteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        guard snapshot?.hasFocus == true else {
            return noExerciseInFocusDialog
        }
        if snapshot?.nextIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard let nextName = cleanedName(snapshot?.nextExerciseName) else {
            return noNextExerciseDialog
        }
        if let seconds = snapshot?.lastAmrapRestSeconds, seconds > 0 {
            let spoken = CardioMetricsCalculator.spokenDuration(seconds: seconds)
            return "Last AMRAP rest next exercise was \(spoken) on \(nextName)."
        }
        return noAmrapRestDialog
    }

    static func nextExerciseAmrapSetsLoggedDialog(
        snapshot: FitLogIntentBridge.PyromorphiteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        guard snapshot?.hasFocus == true else {
            return noExerciseInFocusDialog
        }
        if snapshot?.nextIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard let nextName = cleanedName(snapshot?.nextExerciseName) else {
            return noNextExerciseDialog
        }
        let count = snapshot?.amrapSetsLogged ?? 0
        if count <= 0 {
            return noAmrapSetsDialog
        }
        let noun = count == 1 ? "set" : "sets"
        return "\(count) AMRAP \(noun) logged on \(nextName)."
    }

    // MARK: - Private

    private struct RowExercise: Equatable {
        var exerciseName: String?
        var isIncomplete: Bool
        var isPlaceholder: Bool
    }

    private struct NextLastAmrapRest: Equatable {
        var exerciseName: String
        var seconds: Int
    }

    private struct FinishReadiness: Equatable {
        var hasOpenPlaceholder: Bool
        var isReady: Bool
    }

    private static func canUseLastAmrapRest(
        remaining: Int?,
        amrapRestSeconds: Int?,
        nextName: String?,
        nextIsPlaceholder: Bool,
        hasFocus: Bool
    ) -> Bool {
        guard hasFocus else { return false }
        guard !nextIsPlaceholder else { return false }
        guard cleanedName(nextName) != nil else { return false }
        guard let remaining, remaining >= minRestSeconds else { return false }
        guard let amrapRestSeconds, amrapRestSeconds > 0 else { return false }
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

    private static func nextLog(in session: WorkoutSession) -> ExerciseLog? {
        guard let index = focusedLogIndex(in: session) else { return nil }
        let nextIndex = index + 1
        guard nextIndex < session.exerciseLogs.count else { return nil }
        return session.exerciseLogs[nextIndex]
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

    private static func nextExercise(in session: WorkoutSession) -> RowExercise? {
        guard let log = nextLog(in: session) else { return nil }
        return rowExercise(log, completedExerciseIds: Set(session.completedExerciseIds))
    }

    /// Most recently logged rest (`restTime > 0`) on an *AMRAP set* of
    /// the next row (the log immediately after the focused one).
    /// Warm-ups, working sets, drop sets (including drop segments),
    /// failure sets, timed holds, cardio rows, interval rest,
    /// placeholders, the focused row, other later rows, and
    /// nameless rows are skipped. Latest `timestamp` wins; ties go
    /// to later set index. Distinct from Apatite (focused last AMRAP
    /// rest), Vanadinite (previous last AMRAP rest), Chalcopyrite
    /// (next last failure rest), Allanite (next last drop-set rest),
    /// Andalusite (next last warmup rest), Morganite (next last
    /// working rest), and Larimar (next last rest including working).
    private static func nextLastAmrapRest(
        in session: WorkoutSession
    ) -> NextLastAmrapRest? {
        guard let log = nextLog(in: session) else { return nil }
        if log.workoutExercise.isSlotPlaceholder { return nil }
        if isCardioRow(log) { return nil }
        guard let name = cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog) else {
            return nil
        }
        var best: (timestamp: Date, setIndex: Int, seconds: Int)?
        for (setIndex, set) in log.loggedSets.enumerated() {
            guard isAmrapSet(set), set.restTime > 0 else { continue }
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
        return NextLastAmrapRest(exerciseName: name, seconds: best.seconds)
    }

    /// AMRAP sets already logged on the next row. Warm-ups,
    /// working sets, drop sets, failure sets, timed holds, cardio,
    /// placeholders, the focused row, other later rows, and
    /// nameless rows are skipped. Zero-second rest still counts as
    /// a logged AMRAP set. Distinct from Apatite this-exercise AMRAP
    /// sets, Vanadinite previous-exercise AMRAP sets, Chalcopyrite
    /// next-exercise failure sets, Allanite next-exercise drop sets,
    /// Andalusite next-exercise warmup sets, Morganite next-exercise
    /// working sets, and Spinel this-exercise sets (includes working).
    private static func nextAmrapSetsLogged(in session: WorkoutSession) -> Int {
        guard let log = nextLog(in: session) else { return 0 }
        if log.workoutExercise.isSlotPlaceholder { return 0 }
        if isCardioRow(log) { return 0 }
        return log.loggedSets.filter(isAmrapSet).count
    }

    /// AMRAP sets are `setType == .amrap` with no cardio overlay.
    /// Drop segments / `.dropSet` / warmup / working / failure /
    /// timed never count.
    private static func isAmrapSet(_ set: LoggedSet) -> Bool {
        set.setType == .amrap && !set.isCardioEntry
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

extension FitLogIntentBridge.PyromorphiteSessionSnapshot {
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
