//
//  BorniteAskFitLog.swift
//  FitLog
//
//  Apply this workout's most recently logged *failure* rest to a
//  live rest countdown from Siri / Shortcuts, plus this-workout
//  last-failure-rest and failure-sets-logged queries, so a
//  mid-session "use the rest I last took after a failure set" /
//  "how long was last failure rest" / "how many failure sets have I
//  logged" check does not require hunting through the sheet
//  (`like.history.logged` / `like.rest.no_nag`). Empty /
//  missing sessions, idle rest timers, open placeholders, and rest
//  days are not turned into a rest start, a skip, a set, or a
//  start. Distinct from RestTimerIntent (starts rest), Pyrite
//  (this *focused* exercise last failure rest / failure sets),
//  Marcasite (previous-exercise last failure rest / failure sets),
//  Chalcopyrite (next-exercise last failure rest / failure sets),
//  Clinozoisite (this *workout* last *drop-set* rest / drop sets),
//  Allanite (next-exercise last drop-set rest), Epidote
//  (previous-exercise last drop-set rest), Zoisite (this-exercise
//  last drop-set rest), Kunzite (this-workout last *warmup* rest /
//  warmup sets), Hiddenite (this-exercise last warmup rest),
//  Sphene (previous-exercise last warmup rest), Andalusite
//  (next-exercise last warmup rest), Iolite (this-workout last
//  *working* rest / last completed strength), Kyanite
//  (this-exercise last working rest), Beryl (previous-exercise
//  last working rest), Morganite (next-exercise last working
//  rest), Sunstone (this-workout last *logged* rest including
//  warm-ups *and* working), Coral (focused last rest including
//  warm-ups *and* working), Azurite (use last finished strength
//  *prescribed* rest / last cardio duration / last completed
//  exercise including cardio), Malachite (use next leftover
//  prescribed rest / this-workout last prescribed rest *query* /
//  this-workout sets completed), Hematite (use previous leftover
//  prescribed rest / this-exercise last rest / this-workout
//  exercises completed), Larimar (use next last rest / previous
//  prescribed rest query / this-workout last rest), Turquoise
//  (use previous last rest), Amber (double rest), Jade (halve
//  rest), Zircon (add rest), Obsidian (subtract 30s), Fluorite
//  (reset rest to focused prescribed), Aquamarine (skip rest),
//  Tourmaline (use last cardio duration *action*), Spinel (go to
//  previous), Jasper (repeat), Moonstone (skip remaining),
//  Tanzanite (undo / sets logged / elapsed), Alexandrite
//  (remaining exercises row count), Citrine (last-load query),
//  the Siri start series (Onyx → Topaz), and 999e (in-app
//  finish-ready banner). Does not change freemium rules.
//

import Foundation

enum BorniteAskFitLog {
    static let noInProgressDialog = "No workout in progress."
    static let noRestTimerDialog = "No rest timer running."
    static let noFailureRestDialog = "No failure rest this workout."
    static let noFailureSetsDialog = "No failure sets this workout."
    static let minRestSeconds = 1
    static let maxRestSeconds = 600

    static func querySnapshot(
        inProgress: WorkoutSession?,
        restEndsAt: Date?,
        now: Date = Date()
    ) -> FitLogIntentBridge.BorniteSessionSnapshot {
        guard let live = cleanedInProgress(inProgress) else {
            return FitLogIntentBridge.BorniteSessionSnapshot(
                restEndsAtEpoch: restEpoch(restEndsAt, now: now)
            )
        }
        let focused = focusedExercise(in: live)
        let lastFailureRest = sessionLastFailureRest(in: live)
        let failureSets = sessionFailureSetsLogged(in: live)
        let finish = finishReadiness(in: live)
        let remaining = remainingRestSeconds(restEndsAt: restEndsAt, now: now)
        return FitLogIntentBridge.BorniteSessionSnapshot(
            inProgressWorkoutName: cleanedName(live.workout.name),
            focusedExerciseName: focused?.exerciseName,
            focusedIsIncomplete: focused?.isIncomplete ?? false,
            lastFailureRestSeconds: lastFailureRest?.seconds,
            lastFailureRestExerciseName: lastFailureRest?.exerciseName,
            failureSetsLogged: failureSets,
            canUseLastFailureRest: canUseLastFailureRest(
                remaining: remaining,
                failureRestSeconds: lastFailureRest?.seconds
            ),
            restEndsAtEpoch: restEpoch(restEndsAt, now: now),
            hasOpenPlaceholder: finish.hasOpenPlaceholder,
            isReadyToFinish: finish.isReady
        )
    }

    static func canUseLastFailureRest(
        snapshot: FitLogIntentBridge.BorniteSessionSnapshot?,
        now: Date = Date()
    ) -> Bool {
        canUseLastFailureRest(
            remaining: remainingRestSeconds(snapshot: snapshot, now: now),
            failureRestSeconds: snapshot?.lastFailureRestSeconds
        ) && cleanedName(snapshot?.inProgressWorkoutName) != nil
    }

    static func lastFailureRestTargetSeconds(
        snapshot: FitLogIntentBridge.BorniteSessionSnapshot?
    ) -> Int? {
        guard let seconds = snapshot?.lastFailureRestSeconds, seconds > 0 else {
            return nil
        }
        return min(maxRestSeconds, max(minRestSeconds, seconds))
    }

    static func remainingRestSeconds(
        snapshot: FitLogIntentBridge.BorniteSessionSnapshot?,
        now: Date = Date()
    ) -> Int? {
        remainingRestSeconds(restEndsAt: snapshot?.restEndsAt, now: now)
    }

    static func remainingRestSeconds(restEndsAt: Date?, now: Date = Date()) -> Int? {
        guard let restEndsAt else { return nil }
        let remaining = Int(ceil(restEndsAt.timeIntervalSince(now)))
        return remaining > 0 ? remaining : nil
    }

    static func useThisWorkoutLastFailureRestDialog(
        snapshot: FitLogIntentBridge.BorniteSessionSnapshot?,
        now: Date = Date()
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        guard remainingRestSeconds(snapshot: snapshot, now: now) != nil else {
            return noRestTimerDialog
        }
        if let target = lastFailureRestTargetSeconds(snapshot: snapshot) {
            return "Rest now \(CardioMetricsCalculator.spokenDuration(seconds: target))."
        }
        if snapshot?.hasOpenPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        return noFailureRestDialog
    }

    static func thisWorkoutLastFailureRestDialog(
        snapshot: FitLogIntentBridge.BorniteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        if let seconds = snapshot?.lastFailureRestSeconds, seconds > 0 {
            let spoken = CardioMetricsCalculator.spokenDuration(seconds: seconds)
            if let name = cleanedName(snapshot?.lastFailureRestExerciseName) {
                return "Last failure rest this workout was \(spoken) on \(name)."
            }
            return "Last failure rest this workout was \(spoken)."
        }
        if snapshot?.hasOpenPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        return noFailureRestDialog
    }

    static func thisWorkoutFailureSetsLoggedDialog(
        snapshot: FitLogIntentBridge.BorniteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        let count = snapshot?.failureSetsLogged ?? 0
        if count > 0 {
            if count == 1 {
                return "1 failure set logged this workout."
            }
            return "\(count) failure sets logged this workout."
        }
        if snapshot?.hasOpenPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        return noFailureSetsDialog
    }

    // MARK: - Private

    private struct FocusedExercise: Equatable {
        var exerciseName: String
        var isIncomplete: Bool
    }

    private struct SessionLastFailureRest: Equatable {
        var exerciseName: String
        var seconds: Int
    }

    private struct FinishReadiness: Equatable {
        var hasOpenPlaceholder: Bool
        var isReady: Bool
    }

    private static func canUseLastFailureRest(
        remaining: Int?,
        failureRestSeconds: Int?
    ) -> Bool {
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

    private static func focusedExercise(
        in session: WorkoutSession
    ) -> FocusedExercise? {
        guard let activeId = session.activeExerciseIds.first,
              let log = session.exerciseLogs.first(where: {
                  $0.workoutExercise.exerciseId == activeId
              }),
              let name = cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog)
        else { return nil }
        let completed = Set(session.completedExerciseIds)
        return FocusedExercise(
            exerciseName: name,
            isIncomplete: isIncomplete(log, completedExerciseIds: completed)
        )
    }

    /// Most recently logged rest (`restTime > 0`) on a *failure* set.
    /// Warm-ups, working sets, drop sets (including drop segments),
    /// AMRAP, timed, cardio rows, interval rest, placeholders, and
    /// nameless rows are skipped. Latest `timestamp` wins; ties go
    /// to later row then later set. Distinct from Pyrite (focused
    /// failure rest), Marcasite (previous-row failure rest),
    /// Chalcopyrite (next-row failure rest), Clinozoisite (drop-set
    /// rest only), Kunzite (warmup rest only), Iolite (working-set
    /// rest only), and Sunstone (any last rest, including working).
    private static func sessionLastFailureRest(
        in session: WorkoutSession
    ) -> SessionLastFailureRest? {
        var best: (timestamp: Date, logIndex: Int, setIndex: Int, name: String, seconds: Int)?
        for (logIndex, log) in session.exerciseLogs.enumerated() {
            if log.workoutExercise.isSlotPlaceholder { continue }
            if isCardioRow(log) { continue }
            guard let name = cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog) else {
                continue
            }
            for (setIndex, set) in log.loggedSets.enumerated() {
                guard isFailureSet(set), set.restTime > 0 else { continue }
                let candidate = (set.timestamp, logIndex, setIndex, name, set.restTime)
                if let current = best {
                    if candidate.0 > current.timestamp
                        || (candidate.0 == current.timestamp && candidate.1 > current.logIndex)
                        || (candidate.0 == current.timestamp
                            && candidate.1 == current.logIndex
                            && candidate.2 > current.setIndex) {
                        best = (
                            timestamp: candidate.0,
                            logIndex: candidate.1,
                            setIndex: candidate.2,
                            name: candidate.3,
                            seconds: candidate.4
                        )
                    }
                } else {
                    best = (
                        timestamp: candidate.0,
                        logIndex: candidate.1,
                        setIndex: candidate.2,
                        name: candidate.3,
                        seconds: candidate.4
                    )
                }
            }
        }
        guard let best else { return nil }
        return SessionLastFailureRest(exerciseName: best.name, seconds: best.seconds)
    }

    /// Failure sets already logged this session. Warm-ups, working
    /// sets, drop sets, AMRAP, timed, cardio rows, placeholders, and
    /// nameless rows are skipped. Zero-second rest still counts as
    /// a logged failure set.
    private static func sessionFailureSetsLogged(in session: WorkoutSession) -> Int {
        var count = 0
        for log in session.exerciseLogs {
            if log.workoutExercise.isSlotPlaceholder { continue }
            if isCardioRow(log) { continue }
            guard cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog) != nil else {
                continue
            }
            count += log.loggedSets.filter(isFailureSet).count
        }
        return count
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

extension FitLogIntentBridge.BorniteSessionSnapshot {
    var restEndsAt: Date? {
        guard let restEndsAtEpoch else { return nil }
        return Date(timeIntervalSince1970: restEndsAtEpoch)
    }
}
