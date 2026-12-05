//
//  PyriteAskFitLog.swift
//  FitLog
//
//  Apply the *focused* exercise's most recently logged *failure*
//  rest to a live rest countdown from Siri / Shortcuts, plus
//  this-exercise last-failure-rest and this-exercise failure-sets
//  logged queries, so a mid-session "use the rest I last took
//  after a failure set on this lift" / "how long was this exercise's
//  last failure rest" / "how many failure sets have I logged here"
//  check does not require hunting through the sheet
//  (`like.history.logged` / `like.rest.no_nag`). Empty / missing
//  sessions, idle rest timers, open placeholders, and rest days
//  are not turned into a rest start, a skip, a set, or a start.
//  Distinct from RestTimerIntent (starts rest), Zoisite (this
//  exercise last *drop-set* rest / drop sets), Hiddenite (this
//  exercise last *warmup* rest / warmup sets), Kunzite (this
//  *workout* last warmup rest / warmup sets on any row), Kyanite
//  (this-exercise last *working* rest / working sets), Beryl
//  (previous-exercise last working rest), Morganite (next-exercise
//  last working rest), Andalusite (next-exercise last warmup rest),
//  Sphene (previous-exercise last warmup rest), Iolite (this-workout
//  last working rest / last completed strength), Coral (focused last
//  rest including warm-ups *and* working), Sunstone (this-workout
//  last *logged* rest including working), Azurite (last finished
//  strength *prescribed* rest / last cardio duration / last completed
//  including cardio), Malachite (next leftover prescribed /
//  this-workout last prescribed *query* / sets completed), Hematite
//  (previous leftover prescribed / this-exercise last rest including
//  working / exercises completed), Larimar (use next last rest),
//  Turquoise (use previous last rest), Amber (double rest), Jade
//  (halve rest), Zircon (add rest), Obsidian (subtract 30s),
//  Fluorite (reset rest to focused prescribed), Aquamarine (skip
//  rest), Tourmaline (use last cardio duration *action*), Spinel
//  (this-exercise sets including warm-ups), Jasper (repeat),
//  Moonstone (skip remaining), Tanzanite (undo / sets logged /
//  elapsed), Alexandrite (remaining exercises row count), Citrine
//  (last-load query), the Siri start series (Onyx → Topaz), 999e
//  (in-app finish-ready banner), Clinozoisite (this-workout last
//  drop-set rest), Allanite (next-exercise last drop-set rest),
//  and Epidote (previous-exercise last drop-set rest). Does not
//  change freemium rules.
//

import Foundation

enum PyriteAskFitLog {
    static let noInProgressDialog = "No workout in progress."
    static let noRestTimerDialog = "No rest timer running."
    static let noExerciseInFocusDialog = "No exercise in focus."
    static let noFailureRestDialog = "No failure rest this exercise."
    static let noFailureSetsDialog = "No failure sets this exercise."
    static let minRestSeconds = 1
    static let maxRestSeconds = 600

    static func querySnapshot(
        inProgress: WorkoutSession?,
        restEndsAt: Date?,
        now: Date = Date()
    ) -> FitLogIntentBridge.PyriteSessionSnapshot {
        guard let live = cleanedInProgress(inProgress) else {
            return FitLogIntentBridge.PyriteSessionSnapshot(
                restEndsAtEpoch: restEpoch(restEndsAt, now: now)
            )
        }
        let focused = focusedExercise(in: live)
        let lastFailureRest = focusedLastFailureRest(in: live)
        let failureSets = focusedFailureSetsLogged(in: live)
        let finish = finishReadiness(in: live)
        let remaining = remainingRestSeconds(restEndsAt: restEndsAt, now: now)
        return FitLogIntentBridge.PyriteSessionSnapshot(
            inProgressWorkoutName: cleanedName(live.workout.name),
            focusedExerciseName: focused?.exerciseName,
            focusedIsIncomplete: focused?.isIncomplete ?? false,
            focusedIsPlaceholder: focused?.isPlaceholder ?? false,
            lastFailureRestSeconds: lastFailureRest?.seconds,
            lastFailureRestExerciseName: lastFailureRest?.exerciseName,
            failureSetsLogged: failureSets,
            canUseLastFailureRest: canUseLastFailureRest(
                remaining: remaining,
                failureRestSeconds: lastFailureRest?.seconds,
                focusedName: focused?.exerciseName,
                focusedIsPlaceholder: focused?.isPlaceholder ?? false
            ),
            restEndsAtEpoch: restEpoch(restEndsAt, now: now),
            hasOpenPlaceholder: finish.hasOpenPlaceholder,
            isReadyToFinish: finish.isReady
        )
    }

    static func canUseLastFailureRest(
        snapshot: FitLogIntentBridge.PyriteSessionSnapshot?,
        now: Date = Date()
    ) -> Bool {
        canUseLastFailureRest(
            remaining: remainingRestSeconds(snapshot: snapshot, now: now),
            failureRestSeconds: snapshot?.lastFailureRestSeconds,
            focusedName: snapshot?.focusedExerciseName,
            focusedIsPlaceholder: snapshot?.focusedIsPlaceholder ?? false
        ) && cleanedName(snapshot?.inProgressWorkoutName) != nil
    }

    static func lastFailureRestTargetSeconds(
        snapshot: FitLogIntentBridge.PyriteSessionSnapshot?
    ) -> Int? {
        guard let seconds = snapshot?.lastFailureRestSeconds, seconds > 0 else {
            return nil
        }
        return min(maxRestSeconds, max(minRestSeconds, seconds))
    }

    static func remainingRestSeconds(
        snapshot: FitLogIntentBridge.PyriteSessionSnapshot?,
        now: Date = Date()
    ) -> Int? {
        remainingRestSeconds(restEndsAt: snapshot?.restEndsAt, now: now)
    }

    static func remainingRestSeconds(restEndsAt: Date?, now: Date = Date()) -> Int? {
        guard let restEndsAt else { return nil }
        let remaining = Int(ceil(restEndsAt.timeIntervalSince(now)))
        return remaining > 0 ? remaining : nil
    }

    static func useThisExerciseLastFailureRestDialog(
        snapshot: FitLogIntentBridge.PyriteSessionSnapshot?,
        now: Date = Date()
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        guard remainingRestSeconds(snapshot: snapshot, now: now) != nil else {
            return noRestTimerDialog
        }
        if snapshot?.focusedIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard cleanedName(snapshot?.focusedExerciseName) != nil else {
            return noExerciseInFocusDialog
        }
        if let target = lastFailureRestTargetSeconds(snapshot: snapshot) {
            return "Rest now \(CardioMetricsCalculator.spokenDuration(seconds: target))."
        }
        return noFailureRestDialog
    }

    static func thisExerciseLastFailureRestDialog(
        snapshot: FitLogIntentBridge.PyriteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        if snapshot?.focusedIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard let focusedName = cleanedName(snapshot?.focusedExerciseName) else {
            return noExerciseInFocusDialog
        }
        if let seconds = snapshot?.lastFailureRestSeconds, seconds > 0 {
            let spoken = CardioMetricsCalculator.spokenDuration(seconds: seconds)
            return "Last failure rest this exercise was \(spoken) on \(focusedName)."
        }
        return noFailureRestDialog
    }

    static func thisExerciseFailureSetsLoggedDialog(
        snapshot: FitLogIntentBridge.PyriteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        if snapshot?.focusedIsPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        guard let focusedName = cleanedName(snapshot?.focusedExerciseName) else {
            return noExerciseInFocusDialog
        }
        let count = snapshot?.failureSetsLogged ?? 0
        if count <= 0 {
            return noFailureSetsDialog
        }
        let noun = count == 1 ? "set" : "sets"
        return "\(count) failure \(noun) logged on \(focusedName)."
    }

    // MARK: - Private

    private struct FocusedExercise: Equatable {
        var exerciseName: String?
        var isIncomplete: Bool
        var isPlaceholder: Bool
    }

    private struct FocusedLastFailureRest: Equatable {
        var exerciseName: String
        var seconds: Int
    }

    private struct FinishReadiness: Equatable {
        var hasOpenPlaceholder: Bool
        var isReady: Bool
    }

    private static func canUseLastFailureRest(
        remaining: Int?,
        failureRestSeconds: Int?,
        focusedName: String?,
        focusedIsPlaceholder: Bool
    ) -> Bool {
        guard !focusedIsPlaceholder else { return false }
        guard cleanedName(focusedName) != nil else { return false }
        guard let remaining, remaining >= minRestSeconds else { return false }
        guard let failureRestSeconds, failureRestSeconds > 0 else { return false }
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

    private static func focusedLog(in session: WorkoutSession) -> ExerciseLog? {
        guard let activeId = session.activeExerciseIds.first else { return nil }
        return session.exerciseLogs.first(where: {
            $0.workoutExercise.exerciseId == activeId
        })
    }

    private static func focusedExercise(
        in session: WorkoutSession
    ) -> FocusedExercise? {
        guard let log = focusedLog(in: session) else { return nil }
        let completed = Set(session.completedExerciseIds)
        if log.workoutExercise.isSlotPlaceholder {
            return FocusedExercise(
                exerciseName: nil,
                isIncomplete: true,
                isPlaceholder: true
            )
        }
        return FocusedExercise(
            exerciseName: cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog),
            isIncomplete: isIncomplete(log, completedExerciseIds: completed),
            isPlaceholder: false
        )
    }

    /// Most recently logged rest (`restTime > 0`) on a *failure set* of
    /// the focused row. Warm-ups, working sets, drop sets (including
    /// drop segments), cardio rows, interval rest, placeholders, other
    /// exercises, and nameless rows are skipped. Latest `timestamp`
    /// wins; ties go to later set index. Distinct from Zoisite
    /// (this exercise last drop-set rest), Hiddenite (this exercise
    /// last warmup rest), Kyanite (this exercise last working rest),
    /// and Coral (focused last rest including working).
    private static func focusedLastFailureRest(
        in session: WorkoutSession
    ) -> FocusedLastFailureRest? {
        guard let log = focusedLog(in: session) else { return nil }
        if log.workoutExercise.isSlotPlaceholder { return nil }
        if isCardioRow(log) { return nil }
        guard let name = cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog) else {
            return nil
        }
        var best: (timestamp: Date, setIndex: Int, seconds: Int)?
        for (setIndex, set) in log.loggedSets.enumerated() {
            guard isFailureSet(set), set.restTime > 0 else { continue }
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
        return FocusedLastFailureRest(exerciseName: name, seconds: best.seconds)
    }

    /// Failure sets already logged on the focused row. Warm-ups,
    /// working sets, drop sets, cardio, placeholders, other
    /// exercises, and nameless rows are skipped. Zero-second
    /// rest still counts as a logged failure set. Distinct from
    /// Zoisite this-exercise drop sets, Hiddenite this-exercise
    /// warmup sets, Kyanite this-exercise working sets, and Spinel
    /// this-exercise sets (includes working).
    private static func focusedFailureSetsLogged(in session: WorkoutSession) -> Int {
        guard let log = focusedLog(in: session) else { return 0 }
        if log.workoutExercise.isSlotPlaceholder { return 0 }
        if isCardioRow(log) { return 0 }
        return log.loggedSets.filter(isFailureSet).count
    }

    /// Failure sets are `setType == .failure` with no cardio overlay.
    /// Drop segments / `.dropSet` / warmup / working / AMRAP / timed
    /// never count.
    private static func isFailureSet(_ set: LoggedSet) -> Bool {
        set.setType == .failure && !set.isCardioEntry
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

extension FitLogIntentBridge.PyriteSessionSnapshot {
    var restEndsAt: Date? {
        guard let restEndsAtEpoch else { return nil }
        return Date(timeIntervalSince1970: restEndsAtEpoch)
    }
}
