//
//  ClinozoisiteAskFitLog.swift
//  FitLog
//
//  Apply this workout's most recently logged *drop-set* rest to a
//  live rest countdown from Siri / Shortcuts, plus this-workout
//  last-drop-set-rest and drop-sets-logged queries, so a
//  mid-session "use the rest I last took after a drop set" /
//  "how long was last drop-set rest" / "how many drop sets have I
//  logged" check does not require hunting through the sheet
//  (`like.history.logged` / `like.rest.no_nag`). Empty /
//  missing sessions, idle rest timers, open placeholders, and rest
//  days are not turned into a rest start, a skip, a set, or a
//  start. Distinct from RestTimerIntent (starts rest), Allanite
//  (next-exercise last drop-set rest / drop sets), Epidote
//  (previous-exercise last drop-set rest / drop sets), Zoisite
//  (this *focused* exercise last drop-set rest / drop sets),
//  Kunzite (this *workout* last *warmup* rest / warmup sets),
//  Hiddenite (this-exercise last warmup rest), Sphene
//  (previous-exercise last warmup rest), Andalusite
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

enum ClinozoisiteAskFitLog {
    static let noInProgressDialog = "No workout in progress."
    static let noRestTimerDialog = "No rest timer running."
    static let noDropSetRestDialog = "No drop set rest this workout."
    static let noDropSetsDialog = "No drop sets this workout."
    static let minRestSeconds = 1
    static let maxRestSeconds = 600

    static func querySnapshot(
        inProgress: WorkoutSession?,
        restEndsAt: Date?,
        now: Date = Date()
    ) -> FitLogIntentBridge.ClinozoisiteSessionSnapshot {
        guard let live = cleanedInProgress(inProgress) else {
            return FitLogIntentBridge.ClinozoisiteSessionSnapshot(
                restEndsAtEpoch: restEpoch(restEndsAt, now: now)
            )
        }
        let focused = focusedExercise(in: live)
        let lastDropSetRest = sessionLastDropSetRest(in: live)
        let dropSets = sessionDropSetsLogged(in: live)
        let finish = finishReadiness(in: live)
        let remaining = remainingRestSeconds(restEndsAt: restEndsAt, now: now)
        return FitLogIntentBridge.ClinozoisiteSessionSnapshot(
            inProgressWorkoutName: cleanedName(live.workout.name),
            focusedExerciseName: focused?.exerciseName,
            focusedIsIncomplete: focused?.isIncomplete ?? false,
            lastDropSetRestSeconds: lastDropSetRest?.seconds,
            lastDropSetRestExerciseName: lastDropSetRest?.exerciseName,
            dropSetsLogged: dropSets,
            canUseLastDropSetRest: canUseLastDropSetRest(
                remaining: remaining,
                dropSetRestSeconds: lastDropSetRest?.seconds
            ),
            restEndsAtEpoch: restEpoch(restEndsAt, now: now),
            hasOpenPlaceholder: finish.hasOpenPlaceholder,
            isReadyToFinish: finish.isReady
        )
    }

    static func canUseLastDropSetRest(
        snapshot: FitLogIntentBridge.ClinozoisiteSessionSnapshot?,
        now: Date = Date()
    ) -> Bool {
        canUseLastDropSetRest(
            remaining: remainingRestSeconds(snapshot: snapshot, now: now),
            dropSetRestSeconds: snapshot?.lastDropSetRestSeconds
        ) && cleanedName(snapshot?.inProgressWorkoutName) != nil
    }

    static func lastDropSetRestTargetSeconds(
        snapshot: FitLogIntentBridge.ClinozoisiteSessionSnapshot?
    ) -> Int? {
        guard let seconds = snapshot?.lastDropSetRestSeconds, seconds > 0 else {
            return nil
        }
        return min(maxRestSeconds, max(minRestSeconds, seconds))
    }

    static func remainingRestSeconds(
        snapshot: FitLogIntentBridge.ClinozoisiteSessionSnapshot?,
        now: Date = Date()
    ) -> Int? {
        remainingRestSeconds(restEndsAt: snapshot?.restEndsAt, now: now)
    }

    static func remainingRestSeconds(restEndsAt: Date?, now: Date = Date()) -> Int? {
        guard let restEndsAt else { return nil }
        let remaining = Int(ceil(restEndsAt.timeIntervalSince(now)))
        return remaining > 0 ? remaining : nil
    }

    static func useThisWorkoutLastDropSetRestDialog(
        snapshot: FitLogIntentBridge.ClinozoisiteSessionSnapshot?,
        now: Date = Date()
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        guard remainingRestSeconds(snapshot: snapshot, now: now) != nil else {
            return noRestTimerDialog
        }
        if let target = lastDropSetRestTargetSeconds(snapshot: snapshot) {
            return "Rest now \(CardioMetricsCalculator.spokenDuration(seconds: target))."
        }
        if snapshot?.hasOpenPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        return noDropSetRestDialog
    }

    static func thisWorkoutLastDropSetRestDialog(
        snapshot: FitLogIntentBridge.ClinozoisiteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        if let seconds = snapshot?.lastDropSetRestSeconds, seconds > 0 {
            let spoken = CardioMetricsCalculator.spokenDuration(seconds: seconds)
            if let name = cleanedName(snapshot?.lastDropSetRestExerciseName) {
                return "Last drop set rest this workout was \(spoken) on \(name)."
            }
            return "Last drop set rest this workout was \(spoken)."
        }
        if snapshot?.hasOpenPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        return noDropSetRestDialog
    }

    static func thisWorkoutDropSetsLoggedDialog(
        snapshot: FitLogIntentBridge.ClinozoisiteSessionSnapshot?
    ) -> String {
        guard let workoutName = cleanedName(snapshot?.inProgressWorkoutName) else {
            return noInProgressDialog
        }
        let count = snapshot?.dropSetsLogged ?? 0
        if count > 0 {
            if count == 1 {
                return "1 drop set logged this workout."
            }
            return "\(count) drop sets logged this workout."
        }
        if snapshot?.hasOpenPlaceholder == true {
            return "\(workoutName) still has an open slot."
        }
        return noDropSetsDialog
    }

    // MARK: - Private

    private struct FocusedExercise: Equatable {
        var exerciseName: String
        var isIncomplete: Bool
    }

    private struct SessionLastDropSetRest: Equatable {
        var exerciseName: String
        var seconds: Int
    }

    private struct FinishReadiness: Equatable {
        var hasOpenPlaceholder: Bool
        var isReady: Bool
    }

    private static func canUseLastDropSetRest(
        remaining: Int?,
        dropSetRestSeconds: Int?
    ) -> Bool {
        guard let remaining, remaining >= minRestSeconds else { return false }
        guard let dropSetRestSeconds, dropSetRestSeconds > 0 else { return false }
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

    /// Most recently logged rest (`restTime > 0`) on a *drop set*.
    /// Warm-ups, working sets without drop segments, cardio rows,
    /// interval rest, placeholders, and nameless rows are skipped.
    /// Latest `timestamp` wins; ties go to later row then later set.
    /// Distinct from Allanite (next-row drop-set rest), Epidote
    /// (previous-row drop-set rest), Zoisite (focused drop-set rest),
    /// Kunzite (warmup rest only), Iolite (working-set rest only),
    /// and Sunstone (any last rest, including working).
    private static func sessionLastDropSetRest(
        in session: WorkoutSession
    ) -> SessionLastDropSetRest? {
        var best: (timestamp: Date, logIndex: Int, setIndex: Int, name: String, seconds: Int)?
        for (logIndex, log) in session.exerciseLogs.enumerated() {
            if log.workoutExercise.isSlotPlaceholder { continue }
            if isCardioRow(log) { continue }
            guard let name = cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog) else {
                continue
            }
            for (setIndex, set) in log.loggedSets.enumerated() {
                guard isDropSet(set), set.restTime > 0 else { continue }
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
        return SessionLastDropSetRest(exerciseName: best.name, seconds: best.seconds)
    }

    /// Drop sets already logged this session. Warm-ups, working
    /// sets without drop segments, cardio rows, placeholders, and
    /// nameless rows are skipped. Zero-second rest still counts as
    /// a logged drop set.
    private static func sessionDropSetsLogged(in session: WorkoutSession) -> Int {
        var count = 0
        for log in session.exerciseLogs {
            if log.workoutExercise.isSlotPlaceholder { continue }
            if isCardioRow(log) { continue }
            guard cleanedName(log.workoutExercise.snapshot?.nameAtTimeOfLog) != nil else {
                continue
            }
            count += log.loggedSets.filter(isDropSet).count
        }
        return count
    }

    /// Drop sets are `setType == .dropSet` or have drop segments
    /// (inline drop-set flow can attach segments before rewriting
    /// type). Cardio overlays never count. Warm-ups and working
    /// sets without segments are skipped by this predicate.
    private static func isDropSet(_ set: LoggedSet) -> Bool {
        (set.setType == .dropSet || !set.dropSegments.isEmpty) && !set.isCardioEntry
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

extension FitLogIntentBridge.ClinozoisiteSessionSnapshot {
    var restEndsAt: Date? {
        guard let restEndsAtEpoch else { return nil }
        return Date(timeIntervalSince1970: restEndsAtEpoch)
    }
}
