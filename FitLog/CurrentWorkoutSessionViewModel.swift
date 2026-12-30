//
//  CurrentWorkoutSessionViewModel.swift
//  FitLog
//
//  Created by Anthony Cianfrocco on 2/24/26.
//

import Foundation
import UserNotifications

/// When opening the pull-up sheet from elsewhere (e.g. workout plan), expand this row and optionally present the log-set sheet.
struct PendingPullUpFocus: Equatable {
    let exerciseLogIndex: Int
    let presentLogSetSheet: Bool
}

private enum PersistenceKey {
    static let activeSession = "activeWorkoutSession"
    static let timerTotalPaused = "activeWorkoutTimerTotalPaused"
    static let timerIsPaused = "activeWorkoutTimerIsPaused"
    static let timerPausedAt = "activeWorkoutTimerPausedAt"
}

/// Isolated 1 Hz clock so timer-display views observe only elapsed seconds
/// without subscribing to the full session view-model.
@Observable @MainActor
final class WorkoutTimerClock {
    var elapsedSeconds: Int = 0
}

@Observable @MainActor
final class CurrentWorkoutSessionViewModel {
    /// Injected at init; non-optional because the session VM requires it to persist sessions.
    var dataManager: DataManager

    var currentSession: WorkoutSession?
    var remainingRestTime: Int = 0
    /// Total seconds when the current rest countdown started (for UI progress rings). 0 when idle.
    var restCountdownTotalSeconds: Int = 0
    /// Set to true when a rest countdown naturally reaches zero (not when cancelled).
    var showRestCompleteAlert: Bool = false
    /// Cleared when consumed by `CurrentWorkoutPullUpSheet` on appear.
    var pendingPullUpFocus: PendingPullUpFocus?
    /// Opens the existing swap sheet for this exercise index after the pull-up appears.
    var pendingSwapExerciseIndex: Int?
    /// Bumped after a confirmed in-session Coach Apply so the logger can refresh its draft.
    private(set) var coachApplyEpoch: UInt64 = 0
    /// Log row mutated by the latest Coach Apply.
    private(set) var lastCoachApplyLogId: UUID?
    /// Kind of the latest Coach Apply, used to refresh the logger draft.
    private(set) var lastCoachApplyKind: InSessionCoachActionKind?
    /// Repeat-template cursor before the latest Coach Apply, used to detect templates that Apply skipped.
    private(set) var lastCoachApplyPrefillCursorBefore: Int?
    /// Set when a new personal record is detected while logging a set.
    var recentPersonalRecordEvent: PersonalRecordEvent?
    /// Brief toast after a working set auto-advances inside a persistent superset.
    var supersetAdvanceNotice: SupersetAdvanceNotice?
    /// Populated when a workout is finished; consume to show the completion summary sheet.
    var pendingWorkoutCompletionSummary: WorkoutCompletionSummary?
    /// Session Win Hero built with the completion summary. Cleared with the sheet.
    var pendingSessionWinHero: SessionWinHeroPresentation?

    /// Granular timer clock — views that only need elapsed time observe this instead of the full VM.
    let clock = WorkoutTimerClock()

    /// Elapsed workout time in seconds (excluding paused time). Forwards to the clock.
    var workoutElapsedSeconds: Int {
        get { clock.elapsedSeconds }
        set { clock.elapsedSeconds = newValue }
    }
    
    private var restTimer: Timer?
    /// Bumped when rest starts/cancels so in-flight MainActor timer Tasks from a prior countdown are ignored.
    private var restEpoch: UInt64 = 0
    /// Wall-clock start for the active rest countdown (Live Activity progress uses this with `restEndsAt`).
    private(set) var restStartedAt: Date?
    /// Wall-clock end for the active rest countdown (avoids backlog Tasks subtracting multiple seconds).
    /// Leaf rest views tick from this date so the sheet does not observe `remainingRestTime`.
    private(set) var restEndsAt: Date?
    /// True while a rest countdown is running. Changes only when rest starts, adjusts, or ends.
    var isRestCountdownActive: Bool { restEndsAt != nil }
    /// Exercise row that started the current rest, used for Live Activity labels.
    private var restExerciseIndex: Int?
    /// Bumped when rest is skipped so the workout sheet can apply pending auto-advance.
    private(set) var restSkipEpoch: UInt64 = 0
    private var liveActivityCommandObserver: NSObjectProtocol?
    private var workoutTimer: Timer?
    /// Bumped each second while a cardio timer is active so views refresh elapsed/remaining labels.
    private(set) var cardioTimerTick: Int = 0
    var cardioSteadyTimer: CardioSteadyTimerState?
    var cardioIntervalTimer: CardioIntervalTimerState?
    private var backgroundDate: Date?
    private var wasTimerRunning = false
    
    /// Total time the workout has been paused (accumulated).
    private(set) var totalPausedDuration: TimeInterval = 0
    /// When the user tapped Pause (nil when running).
    private(set) var workoutPausedAt: Date?
    /// Tracks the most recent user activity within an active workout (logging sets, pausing, etc.).
    private var lastActivityDate: Date?
    /// Identifier for the pending \"workout still active\" reminder notification, so it can be rescheduled.
    private var inactivityNotificationIdentifier: String?

    /// Fixed id so the scheduled \"rest over\" notification can be cancelled when the user skips rest or ends the workout.
    private static let restCompleteNotificationIdentifier = RestTimerNotification.completeIdentifier
    
    var isInProgress: Bool { currentSession != nil && currentSession?.endTime == nil }
    var isWorkoutPaused: Bool { workoutPausedAt != nil }
    
    /// ID of the primary \"current\" exercise (first in the active list), if any.
    var primaryActiveExerciseId: UUID? {
        currentSession?.activeExerciseIds.first
    }
    
    init(dataManager: DataManager) {
        self.dataManager = dataManager
        restoreActiveSessionIfNeeded()
        // Rest countdown is not restored after process death, so leftover Lock Screen
        // activities would otherwise keep counting a timer the app is no longer running.
        RestTimerLiveActivityCoordinator.shared.endOrphanedActivitiesIfRestIdle()
        RestTimerLiveActivityCommandBridge.shared.registerHandler { [weak self] command in
            self?.applyLiveActivityRestCommand(command)
        }
        liveActivityCommandObserver = NotificationCenter.default.addObserver(
            forName: .fitlogLiveActivityRestCommand,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let command = notification.object as? RestTimerControlCommand else { return }
            Task { @MainActor [weak self] in
                self?.applyLiveActivityRestCommand(command)
            }
        }
        reconcilePendingLiveActivityRestCommand()
    }
    
    /// Starts a blank in-progress session so Home Screen Quick workout can open immediately.
    func startEmptyWorkout() {
        guard !isInProgress else { return }
        let workout = Workout(id: UUID(), name: "Quick workout", exercises: [])
        let session = WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: Date(),
            endTime: nil,
            exerciseLogs: [],
            sessionPlanOrigin: nil
        )
        beginInProgressSession(session)
    }

    func startWorkout(_ workout: Workout, sessionPlanOrigin: WorkoutPlanRef? = nil) {
        guard !workout.exercises.isEmpty else { return }
        var workout = workout
        RampInRuntime.applyWorkoutOverlay(to: &workout, library: dataManager.globalExercises)
        let logs = workout.exercises.map { ex in
            UnilateralLogging.stampedLog(
                workoutExercise: ex,
                exercises: dataManager.globalExercises,
                prefilledSets: importedPrefillSets(
                    for: ex,
                    in: workout,
                    sessionPlanOrigin: sessionPlanOrigin
                )
            )
        }
        var session = WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: Date(),
            endTime: nil,
            exerciseLogs: logs,
            sessionPlanOrigin: sessionPlanOrigin
        )
        if let firstId = workout.exercises.first?.exerciseId {
            session.activeExerciseIds = [firstId]
        }
        session.completedExerciseIds = []
        let libraryID: UUID = {
            if case .workout(let id) = sessionPlanOrigin { return id }
            return workout.id
        }()
        UserDefaultsRoutineSupersetSidecarStore().apply(to: &session, libraryWorkoutID: libraryID)
        beginInProgressSession(session)
    }

    /// Imported targets seed this workout until it has a completed working set.
    /// Unrelated history and warmup-only sessions still receive the prescribed load.
    private func importedPrefillSets(
        for row: WorkoutExercise,
        in workout: Workout,
        sessionPlanOrigin: WorkoutPlanRef?
    ) -> [LoggedSet] {
        if hasPriorWorkingSets(for: row, in: workout, sessionPlanOrigin: sessionPlanOrigin) {
            return []
        }
        return RoutineSharingExportService.prefilledSets(from: row)
    }

    private func hasPriorWorkingSets(
        for row: WorkoutExercise,
        in workout: Workout,
        sessionPlanOrigin: WorkoutPlanRef?
    ) -> Bool {
        var matchIds = Set<UUID>()
        if let exerciseId = row.exerciseId { matchIds.insert(exerciseId) }
        if let snapshotId = row.snapshot?.exerciseId { matchIds.insert(snapshotId) }
        guard !matchIds.isEmpty else { return false }
        return dataManager.completedSessions.contains { session in
            guard completedSession(session, belongsTo: workout, origin: sessionPlanOrigin) else {
                return false
            }
            return session.exerciseLogs.contains { log in
                guard log.loggedSets.contains(where: { $0.setType != .warmup }) else { return false }
                if let exerciseId = log.workoutExercise.exerciseId, matchIds.contains(exerciseId) {
                    return true
                }
                if let snapshotId = log.workoutExercise.snapshot?.exerciseId, matchIds.contains(snapshotId) {
                    return true
                }
                return false
            }
        }
    }

    private func completedSession(
        _ session: WorkoutSession,
        belongsTo workout: Workout,
        origin: WorkoutPlanRef?
    ) -> Bool {
        guard session.endTime != nil else { return false }
        if session.workout.id == workout.id { return true }
        let libraryId = origin?.libraryWorkoutId ?? workout.id
        if session.sessionPlanOrigin?.libraryWorkoutId == libraryId { return true }
        if session.sessionPlanOrigin == nil, session.workout.id == libraryId { return true }
        return false
    }

    private func beginInProgressSession(_ session: WorkoutSession) {
        currentSession = session
        totalPausedDuration = 0
        workoutPausedAt = nil
        recordWorkoutActivity()
        saveActiveSession()
        saveTimerState()
        startWorkoutTimer()
        updateWorkoutElapsed()
    }
    
    /// - Parameter showCompletionSummary: When true (e.g. user tapped Finish in the workout sheet), publishes `pendingWorkoutCompletionSummary` for the post-workout screen.
    func stopWorkout(showCompletionSummary: Bool = false) {
        guard var session = currentSession else { return }

        normalizeConcreteSnapshotsOnExerciseLogs(&session.exerciseLogs)
        currentSession = session
        flushActiveCardioTimersBeforeStopping()
        guard var session = currentSession else { return }

        session.endTime = Date()
        session.clearRepeatPrefillTemplates()
        let elapsed = workoutElapsedSeconds
        let finishedAt = session.endTime ?? Date()
        let sessionID = session.id
        let isNewCompletion = !dataManager.completedSessions.contains { $0.id == sessionID }

        // Persist first so the streak counters include the session that just finished.
        dataManager.appendCompletedSession(session)
        EaseBackInRampRuntime.recordCompletedSession(
            session,
            library: dataManager.globalExercises
        )
        RampInRuntime.recordCompletedSession(session)
        try? UserDefaultsConsistencyLockStore().reconcile(
            completedWorkouts: ConsistencyLockRuntime.completedWorkoutTimes(from: dataManager.completedSessions),
            now: finishedAt,
            calendar: .current
        )

        let summary: WorkoutCompletionSummary? = showCompletionSummary
            ? dataManager.buildWorkoutCompletionSummary(
                session: session,
                activeElapsedSeconds: elapsed,
                dayStreak: dataManager.currentWorkoutDayStreak(referenceDate: finishedAt),
                weekStreak: dataManager.currentWorkoutWeekStreak(referenceDate: finishedAt)
            )
            : nil
        let hero: SessionWinHeroPresentation? = summary.map { built in
            SessionWinHeroBuilder.make(
                session: session,
                summary: built,
                completedSessions: dataManager.completedSessions,
                musclesForExerciseId: { exerciseId in
                    dataManager.globalExercises.first(where: { $0.id == exerciseId })?.targetedMuscles ?? []
                },
                nextUp: nextUpPreview(after: finishedAt)
            )
        }
        dataManager.syncSessionToHealthIfEnabled(session)
        if isNewCompletion {
            AnalyticsService.shared.trackWorkoutLogged(sessionID: sessionID)
        }
        NotificationCenter.default.post(name: .fitlogWorkoutCompleted, object: nil)

        workoutTimer?.invalidate()
        workoutTimer = nil
        cancelRestTimer()
        currentSession = nil
        recentPersonalRecordEvent = nil
        workoutElapsedSeconds = 0
        clearInactivityReminder()
        clearPersistedActiveSession()
        pendingWorkoutCompletionSummary = summary
        pendingSessionWinHero = hero
    }

    /// Next scheduled workout after `finishedAt`, looking ahead two weeks. Nil when nothing is planned.
    func nextUpPreview(
        after finishedAt: Date,
        calendar: Calendar = .current
    ) -> SessionWinNextUp? {
        let start = calendar.startOfDay(for: finishedAt)
        var upcoming: [SessionWinScheduleDay] = []
        for offset in 1...SessionWinHeroBuilder.nextUpLookaheadDays {
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            switch dataManager.resolvedScheduleDay(for: date, calendar: calendar) {
            case .workout(let ref):
                upcoming.append(
                    SessionWinScheduleDay(
                        date: date,
                        workoutName: dataManager.planLabel(for: ref)
                    )
                )
            case .rest, .unscheduled:
                upcoming.append(SessionWinScheduleDay(date: date, workoutName: nil))
            }
        }
        return SessionWinHeroBuilder.nextUp(from: upcoming, calendar: calendar)
    }

    private func normalizeConcreteSnapshotsOnExerciseLogs(_ logs: inout [ExerciseLog]) {
        for i in logs.indices {
            var we = logs[i].workoutExercise
            guard !we.isSlotPlaceholder else { continue }
            if we.snapshot != nil { continue }
            guard let eid = we.exerciseId,
                  let ex = dataManager.globalExercises.first(where: { $0.id == eid })
            else { continue }
            we.cardioPrescription = we.cardioPrescription ?? we.effectiveCardioPrescription
            we.resolution = .concrete(ExerciseSnapshot(from: ex))
            logs[i].workoutExercise = we
        }
    }

    /// Drops the in-progress workout without writing to history or HealthKit.
    func cancelWorkout() {
        guard currentSession != nil else { return }

        workoutTimer?.invalidate()
        workoutTimer = nil
        cancelRestTimer()
        currentSession = nil
        recentPersonalRecordEvent = nil
        workoutElapsedSeconds = 0
        totalPausedDuration = 0
        workoutPausedAt = nil
        clearInactivityReminder()
        clearPersistedActiveSession()
    }
    
    func pauseWorkout() {
        guard currentSession != nil, workoutPausedAt == nil else { return }
        pauseActiveCardioTimers()
        workoutPausedAt = Date()
        recordWorkoutActivity()
        saveTimerState()
        saveActiveSession()
        workoutTimer?.invalidate()
        workoutTimer = nil
        updateWorkoutElapsed()
    }
    
    func resumeWorkout() {
        guard let pausedAt = workoutPausedAt else { return }
        totalPausedDuration += Date().timeIntervalSince(pausedAt)
        workoutPausedAt = nil
        resumeActiveCardioTimers()
        recordWorkoutActivity()
        saveTimerState()
        saveActiveSession()
        startWorkoutTimer()
        updateWorkoutElapsed()
    }
    
    /// Formatted elapsed time for display (e.g. "12:34" or "1:05:22").
    var workoutElapsedFormatted: String {
        let total = workoutElapsedSeconds
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }
    
    private func computedElapsedSeconds() -> Int {
        guard let session = currentSession else { return 0 }
        let start = session.startTime.timeIntervalSince1970
        let now: TimeInterval
        if let pausedAt = workoutPausedAt {
            now = pausedAt.timeIntervalSince1970
        } else {
            now = Date().timeIntervalSince1970
        }
        return max(0, Int(now - start - totalPausedDuration))
    }
    
    private func updateWorkoutElapsed() {
        clock.elapsedSeconds = computedElapsedSeconds()
    }

    private func startWorkoutTimer() {
        guard currentSession != nil, workoutPausedAt == nil else { return }
        workoutTimer?.invalidate()
        workoutTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateWorkoutElapsed()
                self.tickCardioTimers()
            }
        }
        RunLoop.main.add(workoutTimer!, forMode: .common)
    }
    
    // MARK: - Persistence (background / restart)

    /// Persist the active session to SwiftData so it survives app kills.
    private func saveActiveSession() {
        guard let session = currentSession, session.endTime == nil else { return }
        if !dataManager.sessionStore.upsertActiveSession(session) {
            dataManager.persistenceFailureReporter.report(
                "Could not save your active workout. Progress may be lost if the app closes unexpectedly."
            )
        }
        saveTimerState()
    }

    private func saveTimerState() {
        UserDefaults.standard.set(totalPausedDuration, forKey: PersistenceKey.timerTotalPaused)
        UserDefaults.standard.set(workoutPausedAt != nil, forKey: PersistenceKey.timerIsPaused)
        UserDefaults.standard.set(workoutPausedAt?.timeIntervalSince1970, forKey: PersistenceKey.timerPausedAt)
        CardioSessionTimerPersistence.save(steady: cardioSteadyTimer)
        CardioSessionTimerPersistence.save(interval: cardioIntervalTimer)
    }

    private func clearPersistedActiveSession() {
        dataManager.sessionStore.clearActiveSession()
        UserDefaults.standard.removeObject(forKey: PersistenceKey.activeSession)
        UserDefaults.standard.removeObject(forKey: PersistenceKey.timerTotalPaused)
        UserDefaults.standard.removeObject(forKey: PersistenceKey.timerIsPaused)
        UserDefaults.standard.removeObject(forKey: PersistenceKey.timerPausedAt)
        cardioSteadyTimer = nil
        cardioIntervalTimer = nil
        CardioSessionTimerPersistence.clear()
    }

    private func restoreActiveSessionIfNeeded() {
        // Primary: SwiftData (survives hard app kills and schema migrations)
        if let session = dataManager.sessionStore.loadActiveSession(), session.endTime == nil {
            currentSession = session
            totalPausedDuration = UserDefaults.standard.double(forKey: PersistenceKey.timerTotalPaused)
            let wasPaused = UserDefaults.standard.bool(forKey: PersistenceKey.timerIsPaused)
            let pausedAtInterval = UserDefaults.standard.object(forKey: PersistenceKey.timerPausedAt) as? Double
            workoutPausedAt = wasPaused && pausedAtInterval != nil ? Date(timeIntervalSince1970: pausedAtInterval!) : nil
            cardioSteadyTimer = CardioSessionTimerPersistence.loadSteady()
            cardioIntervalTimer = CardioSessionTimerPersistence.loadInterval()
            migrateLoadedCardioTimersIfNeeded()
            updateWorkoutElapsed()
            if workoutPausedAt == nil { startWorkoutTimer() }
            return
        }
        // Migration path: legacy UserDefaults JSON (users upgrading from pre-Phase B builds)
        guard let data = UserDefaults.standard.data(forKey: PersistenceKey.activeSession),
              let session = try? JSONDecoder().decode(WorkoutSession.self, from: data),
              session.endTime == nil else {
            return
        }
        currentSession = session
        totalPausedDuration = UserDefaults.standard.double(forKey: PersistenceKey.timerTotalPaused)
        let wasPaused = UserDefaults.standard.bool(forKey: PersistenceKey.timerIsPaused)
        let pausedAtInterval = UserDefaults.standard.object(forKey: PersistenceKey.timerPausedAt) as? Double
        workoutPausedAt = wasPaused && pausedAtInterval != nil ? Date(timeIntervalSince1970: pausedAtInterval!) : nil
        // Immediately promote the legacy session into SwiftData so subsequent saves use the new path
        dataManager.sessionStore.upsertActiveSession(session)
        UserDefaults.standard.removeObject(forKey: PersistenceKey.activeSession)
        cardioSteadyTimer = CardioSessionTimerPersistence.loadSteady()
        cardioIntervalTimer = CardioSessionTimerPersistence.loadInterval()
        migrateLoadedCardioTimersIfNeeded()
        updateWorkoutElapsed()
        if workoutPausedAt == nil { startWorkoutTimer() }
    }

    /// Sync the current session's workout and exercise logs with an updated workout definition.
    /// This ensures that exercises added to a workout while a session is in progress
    /// appear in the current session (with empty logs initially).
    func syncExercises(withUpdatedWorkout workout: Workout) {
        guard var session = currentSession, session.workout.id == workout.id else { return }

        // Update the stored workout copy
        session.workout = workout

        // Add ExerciseLog entries for any new exercises that weren't present
        for we in workout.exercises {
            let alreadyLogged = session.exerciseLogs.contains { $0.workoutExercise.id == we.id }
            if !alreadyLogged {
                let newLog = UnilateralLogging.stampedLog(workoutExercise: we, exercises: dataManager.globalExercises)
                session.exerciseLogs.append(newLog)
            }
        }

        let idOrder = workout.exercises.map(\.id)
        session.exerciseLogs.sort { a, b in
            let ai = idOrder.firstIndex(of: a.workoutExercise.id) ?? Int.max
            let bi = idOrder.firstIndex(of: b.workoutExercise.id) ?? Int.max
            return ai < bi
        }

        let validIds = Set(workout.exercises.map(\.id))
        let removedLogs = session.exerciseLogs.filter { !validIds.contains($0.workoutExercise.id) }
        for log in removedLogs {
            cancelCardioTimers(forWorkoutExerciseId: log.workoutExercise.id)
            if let exId = log.workoutExercise.exerciseId {
                let rowId = log.workoutExercise.id
                let stillReferenced = session.exerciseLogs.contains {
                    $0.workoutExercise.id != rowId && $0.workoutExercise.exerciseId == exId
                }
                if !stillReferenced {
                    session.activeExerciseIds.removeAll { $0 == exId }
                    session.completedExerciseIds.removeAll { $0 == exId }
                }
            }
        }
        session.exerciseLogs.removeAll { !validIds.contains($0.workoutExercise.id) }
        SupersetPairing.restampOrderByLogIndex(in: &session)

        currentSession = session
        validateActiveCardioTimersAgainstSession()
        saveActiveSession()
    }

    /// Appends a concrete exercise to the in-memory session workout (e.g. flexible template sessions, whose workout id is not in `userWorkouts`).
    func appendExerciseToSession(
        exercise: Exercise,
        recommendedSets: Int,
        recommendedReps: String,
        configurationFields: [String],
        recommendedConfigBySet: [[String: String]]
    ) {
        guard var session = currentSession else { return }
        let we = WorkoutExercise(
            id: UUID(),
            exercise: exercise,
            recommendedSets: recommendedSets,
            recommendedReps: recommendedReps,
            configurationFields: configurationFields,
            recommendedConfigBySet: recommendedConfigBySet
        )
        session.workout.exercises.append(we)
        session.exerciseLogs.append(
            UnilateralLogging.stampedLog(workoutExercise: we, exercises: dataManager.globalExercises)
        )
        if let exId = we.exerciseId {
            session.activeExerciseIds = ActiveExerciseRound.afterAddingExerciseToWorkout(
                exId,
                in: session.activeExerciseIds
            )
        }
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Appends a cardio row with prescription to the active session (ad-hoc quick cardio).
    /// Session-only — does not mutate library workout templates.
    @discardableResult
    func appendCardioExerciseToSession(exercise: Exercise, prescription: CardioPrescription) -> Bool {
        guard var mutableSession = currentSession else { return false }
        let recommendedSets: Int = {
            switch prescription.kind {
            case .intervals:
                return max(1, prescription.intervals.reduce(0) { $0 + max(1, $1.repeatCount) })
            default:
                return 1
            }
        }()
        let recommendedReps: String = {
            switch prescription.kind {
            case .intervals: return "intervals"
            case .steadyState: return "steady"
            case .circuit: return "circuit"
            case .custom: return "cardio"
            }
        }()
        let we = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(from: exercise)),
            recommendedSets: recommendedSets,
            recommendedReps: recommendedReps,
            configurationFields: [],
            recommendedConfigBySet: [],
            cardioPrescription: prescription
        )
        mutableSession.workout.exercises.append(we)
        mutableSession.exerciseLogs.append(
            UnilateralLogging.stampedLog(workoutExercise: we, exercises: dataManager.globalExercises)
        )
        if let exId = we.exerciseId {
            mutableSession.activeExerciseIds = ActiveExerciseRound.afterAddingExerciseToWorkout(
                exId,
                in: mutableSession.activeExerciseIds
            )
        }
        currentSession = mutableSession
        recordWorkoutActivity()
        saveActiveSession()
        return true
    }

    /// Whether to offer an optional cardio finisher before completing the workout.
    func shouldOfferCardioFinisherOnFinish() -> Bool {
        guard let session = currentSession else { return false }
        if session.workout.workoutKind == .cardio { return false }

        let hasCardioLogged = session.exerciseLogs.contains { log in
            log.loggedSets.contains { $0.countsTowardCardioTotals }
        }
        if hasCardioLogged { return false }

        let hasCardioInSession = session.exerciseLogs.contains { log in
            log.workoutExercise.effectiveCardioPrescription != nil
        }
        if hasCardioInSession { return false }

        let pref = CardioProgramPreference.fromStored(
            SplitBuilderPreferencesStore.load().cardioPreferenceRaw
        )
        return pref.includesPostWorkoutFinishers
    }

    enum FinishWorkoutStep: Equatable {
        case confirmEmptyWorkout
        case confirmUnresolvedExercises([String])
        case offerCardioFinisher
        case ready
    }

    func totalLoggedSetCount() -> Int {
        currentSession?.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count } ?? 0
    }

    /// Names of rows that still need attention before a clean finish:
    /// open placeholders (no exercise chosen) and resolved rows with zero logged sets.
    func resolvedExercisesWithNoSets() -> [String] {
        guard let logs = currentSession?.exerciseLogs else { return [] }
        return Self.exercisesNeedingFinishAttention(
            exerciseLogs: logs,
            displayName: { dataManager.displayName(for: $0) }
        )
    }

    func nextFinishStep(cardioFinisherAlreadyOffered: Bool) -> FinishWorkoutStep {
        Self.evaluateFinishStep(
            exerciseLogs: currentSession?.exerciseLogs ?? [],
            cardioFinisherAlreadyOffered: cardioFinisherAlreadyOffered,
            shouldOfferCardioFinisher: shouldOfferCardioFinisherOnFinish(),
            displayName: { dataManager.displayName(for: $0) }
        )
    }

    /// Pure finish-guard evaluation (shared with unit tests).
    nonisolated static func evaluateFinishStep(
        exerciseLogs: [ExerciseLog],
        cardioFinisherAlreadyOffered: Bool,
        shouldOfferCardioFinisher: Bool,
        displayName: (WorkoutExercise) -> String
    ) -> FinishWorkoutStep {
        let totalSets = exerciseLogs.reduce(0) { $0 + $1.loggedSets.count }
        if totalSets == 0 {
            return .confirmEmptyWorkout
        }
        let unresolved = exercisesNeedingFinishAttention(
            exerciseLogs: exerciseLogs,
            displayName: displayName
        )
        if !unresolved.isEmpty {
            return .confirmUnresolvedExercises(unresolved)
        }
        if !cardioFinisherAlreadyOffered, shouldOfferCardioFinisher {
            return .offerCardioFinisher
        }
        return .ready
    }

    /// Open placeholders and concrete rows with no sets — used by finish confirmation.
    nonisolated static func exercisesNeedingFinishAttention(
        exerciseLogs: [ExerciseLog],
        displayName: (WorkoutExercise) -> String
    ) -> [String] {
        exerciseLogs.compactMap { log in
            if log.workoutExercise.isSlotPlaceholder {
                return displayName(log.workoutExercise)
            }
            guard log.loggedSets.isEmpty else { return nil }
            return displayName(log.workoutExercise)
        }
    }

    func finishWorkoutFromUI(showCompletionSummary: Bool = true) {
        stopWorkout(showCompletionSummary: showCompletionSummary)
    }

    /// Appends a new flexible slot to the backing library workout and a matching row to the active session.
    func appendSlotToFlexibleLibrarySession() {
        guard var session = currentSession,
              case .workout(let libraryId) = session.sessionPlanOrigin,
              let lib = dataManager.workout(id: libraryId),
              lib.hasFlexibleSlots
        else { return }

        let n = dataManager.flexibleSlots(from: lib).count + 1
        let newSlot = TemplateSlot(
            label: "Slot \(n)",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush,
            defaultExerciseId: nil,
            defaultRestTime: 90,
            recommendedSets: 3,
            recommendedReps: "8-12"
        )
        dataManager.appendFlexibleSlot(toWorkoutId: libraryId, slot: newSlot)

        let weId = UUID()
        let we = WorkoutExercise(
            id: weId,
            resolution: .flexible(newSlot.asSlotBlueprint()),
            defaultRestTime: newSlot.defaultRestTime,
            recommendedSets: newSlot.recommendedSets,
            recommendedReps: newSlot.recommendedReps
        )
        session.workout.exercises.append(we)
        session.workout.templateSlotIdByWorkoutExerciseId[weId] = newSlot.id
        session.exerciseLogs.append(
            UnilateralLogging.stampedLog(workoutExercise: we, exercises: dataManager.globalExercises)
        )
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Removes the exercise row at the given log index from the session (and from the saved workout when this session uses a `userWorkouts` definition).
    func removeExerciseFromSession(exerciseLogIndex: Int, undoManager: UndoManager? = nil) {
        guard var session = currentSession,
              exerciseLogIndex >= 0,
              exerciseLogIndex < session.exerciseLogs.count else { return }
        let rowId = session.exerciseLogs[exerciseLogIndex].workoutExercise.id
        let workout = session.workout

        if dataManager.userWorkouts.contains(where: { $0.id == workout.id }) {
            guard let snap = dataManager.deleteExerciseReturningSnapshot(from: workout, exerciseId: rowId) else { return }
            if let updated = dataManager.userWorkouts.first(where: { $0.id == workout.id }) {
                syncExercises(withUpdatedWorkout: updated)
            }
            recordWorkoutActivity()
            if let um = undoManager {
                um.registerUndo(withTarget: um) { [weak self] _ in
                    guard let self else { return }
                    self.dataManager.restoreWorkoutExercise(snap)
                    if let w = self.dataManager.userWorkouts.first(where: { $0.id == snap.workoutId }) {
                        self.syncExercises(withUpdatedWorkout: w)
                    }
                    self.recordWorkoutActivity()
                }
                um.setActionName("Remove Exercise")
            }
            return
        }

        let we = session.exerciseLogs[exerciseLogIndex].workoutExercise
        if case .workout(let libraryId) = session.sessionPlanOrigin,
           let slotId = session.workout.templateSlotIdByWorkoutExerciseId[rowId],
           let lib = dataManager.workout(id: libraryId),
           lib.hasFlexibleSlots {
            dataManager.removeFlexibleSlot(fromWorkoutId: libraryId, slotId: slotId)
        }

        if let exId = we.exerciseId {
            session.activeExerciseIds.removeAll { $0 == exId }
            session.completedExerciseIds.removeAll { $0 == exId }
        }
        session.workout.exercises.removeAll { $0.id == rowId }
        session.workout.templateSlotIdByWorkoutExerciseId.removeValue(forKey: rowId)
        session.exerciseLogs.removeAll { $0.workoutExercise.id == rowId }
        SupersetPairing.cleanupOrphans(in: &session)

        cancelCardioTimers(forWorkoutExerciseId: rowId)
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Reorders exercises for the active session. Library-backed workouts update `userWorkouts` and resync logs; ad-hoc sessions reorder the in-memory workout snapshot and logs together.
    func moveExerciseLogs(fromOffsets source: IndexSet, toOffset destination: Int) {
        guard var session = currentSession else { return }
        let rowCount = session.exerciseLogs.count
        guard rowCount > 0 else { return }

        let safeSource = IndexSet(source.filter { $0 >= 0 && $0 < rowCount })
        guard !safeSource.isEmpty else { return }
        let safeDestination = min(max(0, destination), rowCount)

        let workoutId = session.workout.id
        if dataManager.userWorkouts.contains(where: { $0.id == workoutId }) {
            dataManager.moveExercise(in: session.workout, from: safeSource, to: safeDestination)
            if let updated = dataManager.userWorkouts.first(where: { $0.id == workoutId }) {
                syncExercises(withUpdatedWorkout: updated)
            }
            recordWorkoutActivity()
        } else {
            guard session.workout.exercises.count == rowCount else {
                // Session rows drifted out of sync; avoid index traps and rebuild from workout snapshot.
                syncExercises(withUpdatedWorkout: session.workout)
                return
            }
            session.workout.exercises.move(fromOffsets: safeSource, toOffset: safeDestination)
            session.exerciseLogs.move(fromOffsets: safeSource, toOffset: safeDestination)
            SupersetPairing.restampOrderByLogIndex(in: &session)
            currentSession = session
            recordWorkoutActivity()
            saveActiveSession()
        }
    }

    func setSessionNotes(_ text: String) {
        guard var session = currentSession else { return }
        session.sessionNotes = text
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    func setExerciseLogNotes(at index: Int, notes: String) {
        guard var session = currentSession, session.exerciseLogs.indices.contains(index) else { return }
        session.exerciseLogs[index].notes = notes
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Session-only default rest for the next set when this exercise has no logged sets yet (does not change the library workout).
    func setExerciseLogSessionRestOverride(at index: Int, seconds: Int) {
        guard var session = currentSession, session.exerciseLogs.indices.contains(index) else { return }
        let clamped = SessionRestOverrideBounds.clamped(seconds)
        let planDefault = session.exerciseLogs[index].workoutExercise.defaultRestTime
        session.exerciseLogs[index].sessionRestOverrideSeconds = (clamped == planDefault) ? nil : clamped
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    func clearExerciseLogSessionRestOverride(at index: Int) {
        guard var session = currentSession, session.exerciseLogs.indices.contains(index) else { return }
        session.exerciseLogs[index].sessionRestOverrideSeconds = nil
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Replace a template slot placeholder with a real exercise while preserving `WorkoutExercise.id` (stable for logs).
    /// Swapping an already-resolved exercise clears its logged sets.
    func resolveSlotPlaceholder(workoutExerciseId: UUID, exercise: Exercise) {
        guard var session = currentSession else { return }
        let snap = ExerciseSnapshot(from: exercise)

        if session.workout.templateSlotIdByWorkoutExerciseId[workoutExerciseId] == nil,
           let weForBinding = session.workout.exercises.first(where: { $0.id == workoutExerciseId }),
           let tid = weForBinding.templateSlotId {
            session.workout.templateSlotIdByWorkoutExerciseId[workoutExerciseId] = tid
        }

        if let wi = session.workout.exercises.firstIndex(where: { $0.id == workoutExerciseId }) {
            var we = session.workout.exercises[wi]
            let oldId = we.exerciseId
            let isSwap = oldId != nil && oldId != snap.exerciseId
            if isSwap, let oid = oldId {
                session.activeExerciseIds.removeAll { $0 == oid }
                session.completedExerciseIds.removeAll { $0 == oid }
            }
            we.cardioPrescription = we.cardioPrescription ?? we.effectiveCardioPrescription
            we.resolution = .concrete(snap)
            session.workout.exercises[wi] = we
        }
        if let li = session.exerciseLogs.firstIndex(where: { $0.workoutExercise.id == workoutExerciseId }) {
            var we = session.exerciseLogs[li].workoutExercise
            let oldId = we.exerciseId
            let isSwap = oldId != nil && oldId != snap.exerciseId
            if isSwap {
                session.exerciseLogs[li].loggedSets = []
                if let oid = oldId {
                    session.activeExerciseIds.removeAll { $0 == oid }
                    session.completedExerciseIds.removeAll { $0 == oid }
                }
            }
            we.cardioPrescription = we.cardioPrescription ?? we.effectiveCardioPrescription
            we.resolution = .concrete(snap)
            session.exerciseLogs[li].workoutExercise = we
            session.exerciseLogs[li].isUnilateral = exercise.isUnilateral
            if !exercise.isUnilateral {
                UnilateralLogging.stripSidePayloads(from: &session.exerciseLogs[li])
            }
        }

        if let origin = session.sessionPlanOrigin,
           case .workout(let libraryId) = origin,
           let lib = dataManager.workout(id: libraryId), lib.hasFlexibleSlots,
           let slotId = session.workout.templateSlotIdByWorkoutExerciseId[workoutExerciseId],
           var slot = dataManager.flexibleSlots(from: lib).first(where: { $0.id == slotId }) {
            slot.defaultExerciseId = exercise.id
            dataManager.updateFlexibleSlot(workoutId: libraryId, slot: slot)
        }

        currentSession = session
        saveActiveSession()
    }

    /// Replaces the in-progress session after a confirmed Coach action Apply or Undo.
    func replaceCurrentSessionForCoachAction(_ session: WorkoutSession) {
        guard currentSession?.endTime == nil, session.endTime == nil else { return }
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Swap the exercise at the given log index with a new exercise (mid-session swap).
    /// Clears logged sets by default so history stays attributed to the correct movement.
    func swapExercise(atIndex exerciseIndex: Int, to exercise: Exercise, clearExistingSets: Bool = true) {
        guard var session = currentSession, exerciseIndex < session.exerciseLogs.count else { return }
        let priorExerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId
        let snap = ExerciseSnapshot(from: exercise)
        let workoutExerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.id

        // Update workout exercises snapshot
        if let wi = session.workout.exercises.firstIndex(where: { $0.id == workoutExerciseId }) {
            let oldId = session.workout.exercises[wi].exerciseId
            var we = session.workout.exercises[wi]
            if let oid = oldId, oid != snap.exerciseId {
                session.activeExerciseIds.removeAll { $0 == oid }
                session.completedExerciseIds.removeAll { $0 == oid }
            }
            we.resolution = .concrete(snap)
            session.workout.exercises[wi] = we
        }
        var we = session.exerciseLogs[exerciseIndex].workoutExercise
        we.resolution = .concrete(snap)
        session.exerciseLogs[exerciseIndex].workoutExercise = we
        session.exerciseLogs[exerciseIndex].isUnilateral = exercise.isUnilateral
        if !exercise.isUnilateral {
            UnilateralLogging.stripSidePayloads(from: &session.exerciseLogs[exerciseIndex])
        }
        if clearExistingSets {
            session.exerciseLogs[exerciseIndex].loggedSets = []
            if let priorExerciseId {
                dataManager.reconcilePersonalRecords(forExerciseId: priorExerciseId, activeSession: session)
            }
        }

        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Log another set identical to the last one for this exercise (quick repeat).
    func repeatLastSet(exerciseIndex: Int) {
        guard let session = currentSession, exerciseIndex < session.exerciseLogs.count else { return }
        guard let last = session.exerciseLogs[exerciseIndex].loggedSets.last else { return }
        if last.isCardioEntry, let metrics = last.cardioMetrics {
            logCardioSet(
                exerciseIndex: exerciseIndex,
                durationSec: metrics.durationSec,
                distanceM: metrics.distanceM,
                heartRate: metrics.avgHeartRate,
                calories: metrics.calories,
                setType: last.setType,
                source: metrics.source
            )
            return
        }
        logSet(
            exerciseIndex: exerciseIndex,
            weight: last.weight,
            reps: last.reps,
            restTime: last.restTime,
            setType: last.setType,
            configuration: last.configuration,
            dropSegments: last.dropSegments,
            rpe: last.rpe,
            unilateral: (
                session.exerciseLogs[exerciseIndex].isUnilateral
                    || UnilateralLogging.libraryFlag(
                        exerciseId: session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId,
                        exercises: dataManager.globalExercises
                    )
            ) ? last.unilateral : nil
        )
    }
    
    @discardableResult
    func logSet(
        exerciseIndex: Int,
        weight: Double,
        reps: Int,
        restTime: Int,
        setType: ExerciseSetType = .working,
        configuration: [String: String] = [:],
        dropSegments: [DropSetSegment] = [],
        rpe: Double? = nil,
        unilateral: UnilateralSetEntry? = nil
    ) -> Bool {
        guard var session = currentSession, exerciseIndex < session.exerciseLogs.count else { return false }
        guard let exId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId else { return false }

        let resolvedSetType: ExerciseSetType = {
            if !dropSegments.isEmpty { return .dropSet }
            switch setType {
            case .dropSet:
                return .working
            default:
                return setType
            }
        }()
        var set = LoggedSet(
            id: UUID(),
            weight: weight,
            reps: reps,
            restTime: restTime,
            timestamp: Date(),
            setType: resolvedSetType,
            configuration: configuration,
            dropSegments: dropSegments,
            rpe: rpe,
            unilateral: unilateral
        )
        if let unilateral {
            UnilateralLogging.applyRepresentativeLoad(to: &set, entry: unilateral)
            session.exerciseLogs[exerciseIndex].isUnilateral = true
        }
        let exerciseName = dataManager.displayName(for: session.exerciseLogs[exerciseIndex].workoutExercise)
        let isWarmup = resolvedSetType == .warmup
        // Warm-ups never establish PRs; `updateIfPR` already ignores them, and skipping the call
        // keeps insert/log paths from flashing a celebration.
        let prEvents: [PersonalRecordEvent]
        if isWarmup {
            prEvents = []
        } else {
            prEvents = dataManager.prStore.updateIfPR(
                set: set,
                exerciseId: exId,
                exerciseName: exerciseName,
                sessionId: session.id
            )
        }
        let upcomingTemplate = session.exerciseLogs[exerciseIndex].prefilledSetForUpcomingLog()
        session.exerciseLogs[exerciseIndex].loggedSets.append(set)
        // Imported targets are working-set templates. A warmup must not consume them.
        if resolvedSetType != .warmup || upcomingTemplate?.setType == .warmup {
            session.exerciseLogs[exerciseIndex].advancePrefillCursorAfterLogging()
        }
        promoteLoggedExerciseAsPrimary(exerciseId: exId, session: &session)

        var restToStart = restTime
        var restExercise = exerciseIndex
        if isWarmup {
            restToStart = 0
            supersetAdvanceNotice = nil
        } else if let advance = resolvedSupersetAdvance(
            afterLogging: exerciseIndex,
            setType: resolvedSetType,
            in: session
        ) {
            if let nextId = session.exerciseLogs[advance.notice.nextExerciseIndex].workoutExercise.exerciseId {
                session.activeExerciseIds = ActiveExerciseRound.makingPrimary(
                    nextId,
                    in: session.activeExerciseIds.contains(nextId)
                        ? session.activeExerciseIds
                        : session.activeExerciseIds + [nextId]
                )
            }
            restExercise = advance.notice.nextExerciseIndex
            if advance.notice.isEndOfRound {
                restToStart = restTime > 0
                    ? restTime
                    : defaultRestSeconds(for: session.exerciseLogs[exerciseIndex])
            } else {
                restToStart = 0
            }
            supersetAdvanceNotice = advance.notice
        } else {
            supersetAdvanceNotice = nil
        }

        currentSession = session
        recentPersonalRecordEvent = prioritizedPREvent(from: prEvents)
        recordWorkoutActivity()

        startRestCountdown(seconds: restToStart, exerciseIndex: restExercise)

        if restToStart > 0 {
            scheduleRestNotification(seconds: restToStart)
        } else {
            clearRestCompletionNotification()
        }
        saveActiveSession()
        return true
    }

    /// Inserts generated warm-up sets above working sets. Does not start working rest or PRs.
    func insertWarmupSets(
        exerciseIndex: Int,
        sets: [WarmupSetPrescription],
        replaceExisting: Bool
    ) {
        guard var session = currentSession,
              exerciseIndex < session.exerciseLogs.count,
              !sets.isEmpty
        else { return }

        if replaceExisting {
            var remaining = session.exerciseLogs[exerciseIndex].loggedSets
            while remaining.first?.setType == .warmup {
                remaining.removeFirst()
            }
            session.exerciseLogs[exerciseIndex].loggedSets = remaining
        }

        let inserted: [LoggedSet] = sets.map { prescription in
            LoggedSet(
                id: UUID(),
                weight: prescription.weightLb,
                reps: prescription.reps,
                restTime: 60,
                timestamp: Date(),
                setType: .warmup
            )
        }
        session.exerciseLogs[exerciseIndex].loggedSets.insert(contentsOf: inserted, at: 0)

        if session.activeExerciseIds.isEmpty,
           let exId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            session.activeExerciseIds = [exId]
        }

        currentSession = session
        recentPersonalRecordEvent = nil
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Applies a confirmed in-session Coach action to the live session.
    /// Does not start or restart the rest timer.
    @discardableResult
    func applyInSessionCoachAction(
        _ action: InSessionCoachValidatedAction,
        exerciseIndex: Int,
        allowClearingLoggedSets: Bool = false
    ) -> Bool {
        guard var session = currentSession, session.endTime == nil else { return false }
        let priorExerciseId = session.exerciseLogs.indices.contains(exerciseIndex)
            ? session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId
            : nil
        let prefillCursorBefore = session.exerciseLogs.indices.contains(exerciseIndex)
            ? session.exerciseLogs[exerciseIndex].prefilledSetCursor
            : nil
        guard InSessionCoachSessionMutator.apply(
            action,
            to: &session,
            exerciseIndex: exerciseIndex,
            allowClearingLoggedSets: allowClearingLoggedSets
        ) else {
            return false
        }
        currentSession = session
        if action.kind == .swapExercise, let priorExerciseId {
            dataManager.reconcilePersonalRecords(forExerciseId: priorExerciseId, activeSession: session)
        }
        if session.exerciseLogs.indices.contains(exerciseIndex) {
            lastCoachApplyLogId = session.exerciseLogs[exerciseIndex].id
            lastCoachApplyKind = action.kind
            lastCoachApplyPrefillCursorBefore = prefillCursorBefore
            coachApplyEpoch += 1
        }
        recordWorkoutActivity()
        saveActiveSession()
        return true
    }

    func inSessionCoachLiveContext(
        exerciseIndex: Int,
        displayUnit: WeightDisplayUnit
    ) -> InSessionCoachLiveContext? {
        guard let session = currentSession else { return nil }
        let name: String
        if session.exerciseLogs.indices.contains(exerciseIndex) {
            name = dataManager.displayName(for: session.exerciseLogs[exerciseIndex].workoutExercise)
        } else {
            name = "Exercise"
        }
        return InSessionCoachSessionMutator.liveContext(
            session: session,
            exerciseIndex: exerciseIndex,
            catalog: dataManager.globalExercises,
            displayUnit: displayUnit,
            displayName: name
        )
    }

    func pairSuperset(sourceIndex: Int, partnerIndex: Int) {
        guard var session = currentSession else { return }
        SupersetPairing.pair(sourceIndex: sourceIndex, partnerIndex: partnerIndex, in: &session)
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    func unlinkSuperset(exerciseIndex: Int) {
        guard var session = currentSession else { return }
        SupersetPairing.unlink(exerciseIndex: exerciseIndex, in: &session)
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    func consumeSupersetAdvanceNotice() -> SupersetAdvanceNotice? {
        let notice = supersetAdvanceNotice
        supersetAdvanceNotice = nil
        return notice
    }

    private func resolvedSupersetAdvance(
        afterLogging exerciseIndex: Int,
        setType: ExerciseSetType,
        in session: WorkoutSession
    ) -> (notice: SupersetAdvanceNotice, restSeconds: Int?)? {
        guard var result = SupersetPairing.nextAdvance(
            afterLogging: exerciseIndex,
            setType: setType,
            in: session
        ) else { return nil }
        let nextLog = session.exerciseLogs[result.notice.nextExerciseIndex]
        let nextName = dataManager.displayName(for: nextLog.workoutExercise)
        let fromLetter = SupersetPairing.letter(
            for: session.exerciseLogs[exerciseIndex],
            in: session
        ) ?? "A"
        let toLetter = SupersetPairing.letter(for: nextLog, in: session) ?? "B"
        result.notice.message = "Superset \(fromLetter)→\(toLetter) · Up next: \(nextName)"
        return result
    }

    /// Appends a lighter drop segment to an existing logged set (inline drop-set flow).
    @discardableResult
    func appendDropSegment(exerciseIndex: Int, setIndex: Int, weight: Double, reps: Int) -> Bool {
        guard var session = currentSession,
              exerciseIndex < session.exerciseLogs.count,
              setIndex < session.exerciseLogs[exerciseIndex].loggedSets.count,
              reps > 0
        else { return false }
        session.exerciseLogs[exerciseIndex].loggedSets[setIndex].dropSegments.append(
            DropSetSegment(weight: weight, reps: reps)
        )
        session.exerciseLogs[exerciseIndex].loggedSets[setIndex].setType = .dropSet
        currentSession = session
        recordWorkoutActivity()
        if let exId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            dataManager.reconcilePersonalRecords(forExerciseId: exId, activeSession: session)
        }
        let log = session.exerciseLogs[exerciseIndex]
        let midRound = SupersetPairing.members(containing: log, in: session).count >= 2
            && !SupersetPairing.isLastMember(log, in: session)
        if midRound {
            saveActiveSession()
            return true
        }
        let loggedRest = log.loggedSets[setIndex].restTime
        let restSeconds = loggedRest > 0 ? loggedRest : defaultRestSeconds(for: log)
        startRestCountdown(seconds: restSeconds, exerciseIndex: exerciseIndex)
        if restSeconds > 0 {
            scheduleRestNotification(seconds: restSeconds)
        }
        saveActiveSession()
        return true
    }

    private func defaultRestSeconds(for log: ExerciseLog) -> Int {
        log.sessionRestOverrideSeconds ?? log.workoutExercise.defaultRestTime
    }

    func setUnilateral(exerciseIndex: Int, enabled: Bool) {
        guard var session = currentSession, exerciseIndex < session.exerciseLogs.count else { return }
        session.exerciseLogs[exerciseIndex].isUnilateral = enabled
        if !enabled {
            UnilateralLogging.stripSidePayloads(from: &session.exerciseLogs[exerciseIndex])
        }
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    func updateUnilateralSet(
        exerciseIndex: Int,
        setIndex: Int,
        entry: UnilateralSetEntry,
        setType: ExerciseSetType? = nil
    ) {
        guard var session = currentSession,
              exerciseIndex < session.exerciseLogs.count,
              setIndex < session.exerciseLogs[exerciseIndex].loggedSets.count
        else { return }
        let exerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId
        let effectiveUnilateral = session.exerciseLogs[exerciseIndex].isUnilateral
            || UnilateralLogging.libraryFlag(exerciseId: exerciseId, exercises: dataManager.globalExercises)
        guard effectiveUnilateral else {
            updateSet(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                weight: entry.representativeWeight,
                reps: entry.representativeReps,
                setType: setType
            )
            return
        }
        session.exerciseLogs[exerciseIndex].isUnilateral = true
        UnilateralLogging.applyRepresentativeLoad(
            to: &session.exerciseLogs[exerciseIndex].loggedSets[setIndex],
            entry: entry
        )
        if !session.exerciseLogs[exerciseIndex].loggedSets[setIndex].dropSegments.isEmpty {
            session.exerciseLogs[exerciseIndex].loggedSets[setIndex].setType = .dropSet
        } else if let setType {
            session.exerciseLogs[exerciseIndex].loggedSets[setIndex].setType =
                setType == .dropSet ? .working : setType
        }
        currentSession = session
        recordWorkoutActivity()
        if let exId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            dataManager.reconcilePersonalRecords(forExerciseId: exId, activeSession: session)
        }
        saveActiveSession()
    }

    /// Updates weight/reps (and optional type) on an existing logged set (inline edit).
    /// Saving edits never starts or restarts the rest timer. Only newly logged sets start rest.
    func updateSet(exerciseIndex: Int, setIndex: Int, weight: Double, reps: Int, setType: ExerciseSetType? = nil) {
        guard var session = currentSession,
              exerciseIndex < session.exerciseLogs.count,
              setIndex < session.exerciseLogs[exerciseIndex].loggedSets.count
        else { return }
        session.exerciseLogs[exerciseIndex].loggedSets[setIndex].weight = weight
        session.exerciseLogs[exerciseIndex].loggedSets[setIndex].reps = reps
        if !session.exerciseLogs[exerciseIndex].isUnilateral {
            session.exerciseLogs[exerciseIndex].loggedSets[setIndex].unilateral = nil
        }
        if !session.exerciseLogs[exerciseIndex].loggedSets[setIndex].dropSegments.isEmpty {
            session.exerciseLogs[exerciseIndex].loggedSets[setIndex].setType = .dropSet
        } else if let setType {
            session.exerciseLogs[exerciseIndex].loggedSets[setIndex].setType =
                setType == .dropSet ? .working : setType
        }
        currentSession = session
        recordWorkoutActivity()
        if let exId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            dataManager.reconcilePersonalRecords(forExerciseId: exId, activeSession: session)
        }
        saveActiveSession()
    }

    private func prioritizedPREvent(from events: [PersonalRecordEvent]) -> PersonalRecordEvent? {
        guard !events.isEmpty else { return nil }
        func rank(_ kind: PersonalRecordEvent.Kind) -> Int {
            switch kind {
            case .maxWeight: return 3
            case .estimatedOneRM: return 2
            case .maxVolumeSet: return 1
            case .maxDistance, .bestPace, .longestDuration, .maxCalories: return 0
            }
        }
        return events.max { rank($0.kind) < rank($1.kind) }
    }
    
    private func startRestCountdown(seconds: Int, exerciseIndex: Int? = nil) {
        restTimer?.invalidate()
        restTimer = nil
        restEpoch &+= 1
        let epoch = restEpoch
        let cappedSeconds = max(0, seconds)
        remainingRestTime = cappedSeconds
        restCountdownTotalSeconds = cappedSeconds
        showRestCompleteAlert = false
        let now = Date()
        restStartedAt = cappedSeconds > 0 ? now : nil
        restEndsAt = cappedSeconds > 0 ? now.addingTimeInterval(TimeInterval(cappedSeconds)) : nil
        if let exerciseIndex {
            restExerciseIndex = exerciseIndex
        } else if restExerciseIndex == nil {
            restExerciseIndex = primaryExerciseLogIndex()
        }

        guard cappedSeconds > 0 else {
            restCountdownTotalSeconds = 0
            restStartedAt = nil
            restExerciseIndex = nil
            RestTimerLiveActivityCoordinator.shared.endRestActivity()
            return
        }

        publishLiveActivityRestState()

        restTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.restEpoch == epoch, self.restTimer != nil else { return }
                // Derive remaining from wall clock so queued MainActor ticks cannot skip ahead.
                let remaining: Int
                if let endsAt = self.restEndsAt {
                    remaining = max(0, Int(ceil(endsAt.timeIntervalSinceNow)))
                } else {
                    remaining = 0
                }
                self.remainingRestTime = remaining
                if remaining > 0 {
                    return
                }
                self.finishRestNaturally()
            }
        }
    }

    private static func playRestCompleteFeedback() {
        RestTimerAlertPlayer.playRestComplete()
    }
    
    func cancelRestTimer() {
        restEpoch &+= 1
        restTimer?.invalidate()
        restTimer = nil
        restStartedAt = nil
        restEndsAt = nil
        restExerciseIndex = nil
        remainingRestTime = 0
        restCountdownTotalSeconds = 0
        showRestCompleteAlert = false
        wasTimerRunning = false
        backgroundDate = nil
        clearRestCompletionNotification()
        Task { @MainActor in
            RestTimerLiveActivityCoordinator.shared.endRestActivity()
        }
    }

    /// Nudge the active rest countdown (e.g. +15 / −15) without restarting the timer tick loop.
    func adjustRestCountdown(by delta: Int) {
        guard delta != 0 else { return }
        guard remainingRestTime > 0 || restTimer != nil || restEndsAt != nil else { return }
        let currentRemaining: Int
        if let endsAt = restEndsAt {
            currentRemaining = max(0, Int(ceil(endsAt.timeIntervalSinceNow)))
        } else {
            currentRemaining = remainingRestTime
        }
        let capped = min(600, max(0, currentRemaining + delta))
        if capped == 0 {
            // Hitting zero ends rest the same way the countdown does. Cancelling here
            // clears the completion signal, so the logger never applies a pending advance.
            cancelRestTimer()
            Self.playRestCompleteFeedback()
            showRestCompleteAlert = true
            return
        }
        remainingRestTime = capped
        let now = Date()
        if restStartedAt == nil {
            restStartedAt = now
        }
        restEndsAt = now.addingTimeInterval(TimeInterval(capped))
        restCountdownTotalSeconds = max(restCountdownTotalSeconds, capped)
        clearRestCompletionNotification()
        scheduleRestNotification(seconds: capped)
        publishLiveActivityRestState()
    }

    private func clearRestCompletionNotification() {
        let id = Self.restCompleteNotificationIdentifier
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
    
    private func scheduleRestNotification(seconds: Int) {
        let center = UNUserNotificationCenter.current()
        let id = Self.restCompleteNotificationIdentifier
        center.removePendingNotificationRequests(withIdentifiers: [id])

        let content = UNMutableNotificationContent()
        content.title = "Rest Over! 💪"
        content.body = "Time for the next set"
        content.sound = RestTimerAlertPolicy.unNotificationSound()
        
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        
        center.add(request)
    }

    private func finishRestNaturally() {
        let endedAt = restEndsAt ?? Date()
        let snapshot = currentLiveActivitySnapshot(isCompleted: true)
        restEpoch &+= 1
        restTimer?.invalidate()
        restTimer = nil
        restStartedAt = nil
        restEndsAt = nil
        restExerciseIndex = nil
        remainingRestTime = 0
        restCountdownTotalSeconds = 0
        wasTimerRunning = false
        backgroundDate = nil
        clearRestCompletionNotification()
        if let snapshot {
            RestTimerLiveActivityCoordinator.shared.markCompleted(endDate: endedAt, snapshot: snapshot)
        } else {
            RestTimerLiveActivityCoordinator.shared.endRestActivity()
        }
        Self.playRestCompleteFeedback()
        showRestCompleteAlert = true
    }

    private func finishRestFromLiveActivityDone() {
        restEpoch &+= 1
        restTimer?.invalidate()
        restTimer = nil
        restStartedAt = nil
        restEndsAt = nil
        restExerciseIndex = nil
        remainingRestTime = 0
        restCountdownTotalSeconds = 0
        wasTimerRunning = false
        backgroundDate = nil
        clearRestCompletionNotification()
        RestTimerLiveActivityCoordinator.shared.endRestActivity()
        Self.playRestCompleteFeedback()
        showRestCompleteAlert = true
    }

    private func publishLiveActivityRestState() {
        guard let snapshot = currentLiveActivitySnapshot(isCompleted: false) else { return }
        RestTimerLiveActivityCoordinator.shared.startOrUpdate(snapshot)
    }

    private func currentLiveActivitySnapshot(isCompleted: Bool) -> RestTimerLiveActivitySnapshot? {
        guard let startedAt = restStartedAt, let endDate = restEndsAt else { return nil }
        let labels = liveActivityLabels(exerciseIndex: restExerciseIndex)
        return RestTimerLiveActivitySnapshot(
            startedAt: startedAt,
            endDate: endDate,
            exerciseName: labels.exerciseName,
            nextSetTarget: labels.nextSetTarget,
            setProgressLabel: labels.setProgressLabel,
            workoutName: currentSession?.workout.name ?? "Workout",
            isCompleted: isCompleted
        )
    }

    func reconcilePendingLiveActivityRestCommand() {
        for command in RestTimerLiveActivityCommandBridge.shared.reconcilePendingCommands() {
            applyLiveActivityRestCommand(command)
        }
    }

    func applyLiveActivityRestCommand(_ command: RestTimerControlCommand) {
        guard RestTimerLiveActivityCommandBridge.shared.markProcessedIfNeeded(command.id) else {
            RestTimerLiveActivityCommandBridge.shared.removeQueuedCommand(id: command.id)
            return
        }
        RestTimerLiveActivityCommandBridge.shared.removeQueuedCommand(id: command.id)
        switch command.action {
        case .addSeconds:
            applyLiveActivityAddedTime(command)
        case .skip:
            cancelRestTimer()
            restSkipEpoch &+= 1
        case .done:
            if remainingRestTime > 0 || restTimer != nil || restEndsAt != nil {
                finishRestFromLiveActivityDone()
            } else {
                RestTimerLiveActivityCoordinator.shared.endRestActivity()
            }
        }
    }

    private func applyLiveActivityAddedTime(_ command: RestTimerControlCommand) {
        guard remainingRestTime > 0 || restTimer != nil || restEndsAt != nil else { return }
        let now = Date()
        let proposedEnd = command.newEndDate
            ?? RestTimerLiveActivityClock.extendedEndDate(
                currentEndDate: restEndsAt ?? now,
                now: now
            )
        let cappedEnd = min(
            proposedEnd,
            now.addingTimeInterval(TimeInterval(RestTimerLiveActivityClock.maxRemainingSeconds))
        )
        let remaining = min(
            RestTimerLiveActivityClock.maxRemainingSeconds,
            max(0, Int(ceil(cappedEnd.timeIntervalSince(now))))
        )
        guard remaining > 0 else {
            finishRestNaturally()
            return
        }
        let preservedStart = restStartedAt ?? now
        restEndsAt = cappedEnd
        remainingRestTime = remaining
        restCountdownTotalSeconds = max(restCountdownTotalSeconds, remaining)
        showRestCompleteAlert = false
        if restTimer == nil {
            startRestCountdown(seconds: remaining, exerciseIndex: restExerciseIndex)
        }
        restStartedAt = preservedStart
        restEndsAt = cappedEnd
        remainingRestTime = remaining
        clearRestCompletionNotification()
        scheduleRestNotification(seconds: remaining)
        publishLiveActivityRestState()
    }

    private func liveActivityLabels(exerciseIndex: Int?) -> (
        exerciseName: String,
        nextSetTarget: String?,
        setProgressLabel: String
    ) {
        guard let session = currentSession else {
            return ("Rest", nil, "")
        }
        let loggedIndex = exerciseIndex.flatMap { session.exerciseLogs.indices.contains($0) ? $0 : nil }
            ?? primaryExerciseLogIndex()
        guard let loggedIndex, session.exerciseLogs.indices.contains(loggedIndex) else {
            return (session.workout.name, nil, "")
        }

        let logged = session.exerciseLogs[loggedIndex]
        let exerciseName = dataManager.displayName(for: logged.workoutExercise)
        let upcomingIndex = upcomingExerciseIndex(afterLogging: loggedIndex, in: session)
        let upcoming = session.exerciseLogs[upcomingIndex]
        let nextSetTarget = formattedNextSetTarget(for: upcoming)
        let setProgressLabel = liveActivitySetProgressLabel(
            loggedIndex: loggedIndex,
            upcomingIndex: upcomingIndex,
            session: session
        )
        return (exerciseName, nextSetTarget, setProgressLabel)
    }

    private func upcomingExerciseIndex(afterLogging loggedIndex: Int, in session: WorkoutSession) -> Int {
        let logs = session.exerciseLogs
        guard logs.indices.contains(loggedIndex) else { return loggedIndex }
        if ActiveExerciseRound.isSupersetRound(session.activeExerciseIds),
           let exerciseId = logs[loggedIndex].workoutExercise.exerciseId,
           let position = session.activeExerciseIds.firstIndex(of: exerciseId) {
            let nextPosition = (position + 1) % session.activeExerciseIds.count
            let nextId = session.activeExerciseIds[nextPosition]
            if let nextIndex = logs.firstIndex(where: { $0.workoutExercise.exerciseId == nextId }) {
                return nextIndex
            }
        }
        return loggedIndex
    }

    private func liveActivitySetProgressLabel(
        loggedIndex: Int,
        upcomingIndex: Int,
        session: WorkoutSession
    ) -> String {
        if ActiveExerciseRound.isSupersetRound(session.activeExerciseIds),
           let fromId = session.exerciseLogs[loggedIndex].workoutExercise.exerciseId,
           let toId = session.exerciseLogs[upcomingIndex].workoutExercise.exerciseId,
           let fromPos = session.activeExerciseIds.firstIndex(of: fromId),
           let toPos = session.activeExerciseIds.firstIndex(of: toId) {
            return RestTimerLiveActivityFormatting.supersetProgressLabel(
                fromLetter: RestTimerLiveActivityFormatting.supersetLetter(at: fromPos),
                toLetter: RestTimerLiveActivityFormatting.supersetLetter(at: toPos)
            )
        }
        let log = session.exerciseLogs[loggedIndex]
        let completed = max(log.workingSetCount, 1)
        let target = max(log.workoutExercise.recommendedSets, completed)
        return RestTimerLiveActivityFormatting.setProgressLabel(
            completedSets: completed,
            targetSets: target
        )
    }

    private func formattedNextSetTarget(for log: ExerciseLog) -> String? {
        let unit = currentWeightDisplayUnit()
        if let prefill = log.prefilledSetForUpcomingLog(), prefill.reps > 0 {
            return formatNextSetTarget(storedPounds: prefill.weight, reps: prefill.reps, unit: unit)
        }
        if let last = log.loggedSets.last(where: { $0.reps > 0 }) {
            return formatNextSetTarget(storedPounds: last.weight, reps: last.reps, unit: unit)
        }
        return nil
    }

    private func formatNextSetTarget(
        storedPounds: Double,
        reps: Int,
        unit: WeightDisplayUnit
    ) -> String? {
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        return RestTimerLiveActivityFormatting.nextSetTarget(
            displayWeight: WeightStoreConversion.formatDisplay(display),
            unitLabel: unit.shortLabel,
            reps: reps
        )
    }

    private func currentWeightDisplayUnit() -> WeightDisplayUnit {
        if let raw = UserDefaults.standard.string(forKey: "fitlog.weightDisplayUnit"),
           let unit = WeightDisplayUnit(rawValue: raw) {
            return unit
        }
        return .pounds
    }

    private func primaryExerciseLogIndex() -> Int? {
        guard let session = currentSession else { return nil }
        if let activeId = session.activeExerciseIds.first {
            return session.exerciseLogs.firstIndex { $0.workoutExercise.exerciseId == activeId }
        }
        return session.exerciseLogs.firstIndex { !$0.workoutExercise.isSlotPlaceholder }
    }
    
    func addEmptySet(toExerciseIndex: Int) {
        guard var session = currentSession, toExerciseIndex < session.exerciseLogs.count else { return }
        
        let emptySet = LoggedSet(id: UUID(), weight: 0.0, reps: 0, restTime: 90, timestamp: Date(), isWarmup: false, configuration: [:], dropSegments: [], rpe: nil)
        session.exerciseLogs[toExerciseIndex].loggedSets.append(emptySet)
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Deletes a logged set by identity so a later insert cannot shift Undo onto another row.
    @discardableResult
    func deleteSet(id: UUID) -> Bool {
        guard let session = currentSession,
              let location = LoggedSetUndoLookup.location(of: id, in: session.exerciseLogs)
        else { return false }
        deleteSet(exerciseIndex: location.exerciseIndex, setIndex: location.setIndex)
        return true
    }

    /// Removes the drop at `dropIndex`, keeping later weight/reps edits and any newer drops.
    @discardableResult
    func removeDropSegment(setId: UUID, dropIndex: Int, restoringSetType: ExerciseSetType) -> Bool {
        guard var session = currentSession,
              let location = LoggedSetUndoLookup.location(of: setId, in: session.exerciseLogs)
        else { return false }
        var set = session.exerciseLogs[location.exerciseIndex].loggedSets[location.setIndex]
        guard set.dropSegments.indices.contains(dropIndex) else { return false }
        set.dropSegments.remove(at: dropIndex)
        if set.dropSegments.isEmpty {
            set.setType = restoringSetType == .dropSet ? .working : restoringSetType
        }
        session.exerciseLogs[location.exerciseIndex].loggedSets[location.setIndex] = set
        currentSession = session
        recordWorkoutActivity()
        if let exId = session.exerciseLogs[location.exerciseIndex].workoutExercise.exerciseId {
            dataManager.reconcilePersonalRecords(forExerciseId: exId, activeSession: session)
        }
        saveActiveSession()
        return true
    }

    /// Restores the active / completed round and superset tags after undoing a newly logged set.
    func restoreWorkoutRound(
        activeExerciseIds: [UUID],
        completedExerciseIds: [UUID],
        supersetTagsByLogId: [UUID: ExerciseSupersetTag?]
    ) {
        guard var session = currentSession else { return }
        session.activeExerciseIds = activeExerciseIds
        session.completedExerciseIds = completedExerciseIds
        for index in session.exerciseLogs.indices {
            let logId = session.exerciseLogs[index].id
            if supersetTagsByLogId.keys.contains(logId) {
                session.exerciseLogs[index].supersetTag = supersetTagsByLogId[logId] ?? nil
            }
        }
        currentSession = session
        supersetAdvanceNotice = nil
        recordWorkoutActivity()
        saveActiveSession()
    }

    func deleteSet(exerciseIndex: Int, setIndex: Int) {
        guard var session = currentSession, exerciseIndex < session.exerciseLogs.count, setIndex < session.exerciseLogs[exerciseIndex].loggedSets.count else { return }

        session.exerciseLogs[exerciseIndex].loggedSets.remove(at: setIndex)
        let exId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId
        // If no sets remain, this exercise is no longer active or completed.
        if let exId, session.exerciseLogs[exerciseIndex].loggedSets.isEmpty {
            session.activeExerciseIds.removeAll { $0 == exId }
            session.completedExerciseIds.removeAll { $0 == exId }
        }
        currentSession = session
        recordWorkoutActivity()
        if let exId {
            dataManager.reconcilePersonalRecords(forExerciseId: exId, activeSession: session)
        }
        saveActiveSession()
    }

    /// Restores a set after swipe-delete undo (inserts at clamped index).
    func insertLoggedSet(_ set: LoggedSet, exerciseIndex: Int, at setIndex: Int) {
        guard var session = currentSession, exerciseIndex < session.exerciseLogs.count else { return }
        var sets = session.exerciseLogs[exerciseIndex].loggedSets
        let i = min(max(0, setIndex), sets.count)
        sets.insert(set, at: i)
        session.exerciseLogs[exerciseIndex].loggedSets = sets
        if let exId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            session.activeExerciseIds = ActiveExerciseRound.makingPrimary(
                exId,
                in: session.activeExerciseIds
            )
        }
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }
    
    func appDidEnterBackground() {
        if restEndsAt != nil || remainingRestTime > 0 {
            wasTimerRunning = true
            backgroundDate = Date()
            restTimer?.invalidate()
            restTimer = nil
            if let endsAt = restEndsAt {
                remainingRestTime = max(0, Int(ceil(endsAt.timeIntervalSinceNow)))
            }
            clearRestCompletionNotification()
            scheduleRestNotification(seconds: remainingRestTime)
        }
        if currentSession != nil && currentSession?.endTime == nil {
            saveActiveSession()
            saveTimerState()
        }
    }

    func appDidBecomeActive() {
        if wasTimerRunning {
            let remaining: Int
            if let endsAt = restEndsAt {
                remaining = max(0, Int(ceil(endsAt.timeIntervalSinceNow)))
            } else if let bgDate = backgroundDate {
                let elapsed = Date().timeIntervalSince(bgDate)
                remaining = max(0, remainingRestTime - Int(elapsed))
            } else {
                remaining = remainingRestTime
            }
            remainingRestTime = remaining
            if remaining > 0 {
                startRestCountdown(seconds: remaining, exerciseIndex: restExerciseIndex)
                scheduleRestNotification(seconds: remaining)
            } else {
                finishRestNaturally()
            }
            backgroundDate = nil
            wasTimerRunning = false
        }
        reconcilePendingLiveActivityRestCommand()
        if currentSession != nil && workoutPausedAt == nil {
            updateWorkoutElapsed()
        }
        catchUpCardioTimersAfterForeground()
    }

    // MARK: - Inactivity reminder

    /// Call whenever the user performs an action within an active workout (e.g. log set, pause/resume).
    private func recordWorkoutActivity() {
        guard isInProgress else {
            clearInactivityReminder()
            return
        }
        lastActivityDate = Date()
        scheduleInactivityReminder()
    }

    /// Schedules (or reschedules) a local notification to remind the user that a workout is still active
    /// if there is no further activity for 10 minutes.
    private func scheduleInactivityReminder() {
        guard isInProgress else {
            clearInactivityReminder()
            return
        }

        // Cancel any existing reminder.
        if let id = inactivityNotificationIdentifier {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        }

        let newId = UUID().uuidString
        inactivityNotificationIdentifier = newId

        let content = UNMutableNotificationContent()
        content.title = "Workout still in progress"
        content.body = "You have an active workout in \(AppBrand.name). End it if you're finished."
        content.sound = .default

        // Fire in 10 minutes unless more activity occurs (which will reschedule).
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 10 * 60, repeats: false)
        let request = UNNotificationRequest(identifier: newId, content: content, trigger: trigger)

        UNUserNotificationCenter.current().add(request)
    }

    private func clearInactivityReminder() {
        if let id = inactivityNotificationIdentifier {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        }
        inactivityNotificationIdentifier = nil
    }

    // MARK: - Exercise status helpers (current / superset)

    /// Focus the given exercise. Does not join it to a superset round.
    func setPrimaryExercise(exerciseId: UUID) {
        guard var session = currentSession else { return }
        session.activeExerciseIds = ActiveExerciseRound.makingPrimary(
            exerciseId,
            in: session.activeExerciseIds
        )
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Add or remove this exercise from the superset round. The only path that grows the round.
    func toggleSupersetExercise(exerciseId: UUID) {
        guard var session = currentSession else { return }
        let targetIndex = session.exerciseLogs.firstIndex { $0.workoutExercise.exerciseId == exerciseId }
        let inActiveRound = session.activeExerciseIds.contains(exerciseId) && session.activeExerciseIds.count > 1

        if inActiveRound, let targetIndex {
            SupersetPairing.unlink(exerciseIndex: targetIndex, in: &session)
        } else if let targetIndex {
            let sourceIndex: Int = {
                if let primary = session.activeExerciseIds.first,
                   let idx = session.exerciseLogs.firstIndex(where: { $0.workoutExercise.exerciseId == primary }) {
                    return idx
                }
                return targetIndex
            }()
            if sourceIndex == targetIndex {
                if let groupId = session.exerciseLogs[targetIndex].supersetTag?.groupId,
                   let partnerIndex = session.exerciseLogs.firstIndex(where: {
                       $0.supersetTag?.groupId == groupId && $0.id != session.exerciseLogs[targetIndex].id
                   }) {
                    SupersetPairing.pair(sourceIndex: targetIndex, partnerIndex: partnerIndex, in: &session)
                } else {
                    session.activeExerciseIds = ActiveExerciseRound.togglingSupersetMember(
                        exerciseId,
                        in: session.activeExerciseIds
                    )
                }
            } else {
                SupersetPairing.pair(sourceIndex: sourceIndex, partnerIndex: targetIndex, in: &session)
            }
        } else {
            session.activeExerciseIds = ActiveExerciseRound.togglingSupersetMember(
                exerciseId,
                in: session.activeExerciseIds
            )
        }
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Collapse a superset round back to the current exercise.
    func endSupersetRound() {
        guard var session = currentSession else { return }
        let hasTaggedGroup = session.exerciseLogs.contains { $0.supersetTag != nil }
        guard ActiveExerciseRound.isSupersetRound(session.activeExerciseIds) || hasTaggedGroup else { return }
        SupersetPairing.clearAllGroups(
            in: &session,
            focusExerciseId: session.activeExerciseIds.first
        )
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Explicitly mark an exercise as completed; it will be shown as completed in the UI.
    func markExerciseCompleted(exerciseId: UUID) {
        guard var session = currentSession else { return }
        if !session.completedExerciseIds.contains(exerciseId) {
            session.completedExerciseIds.append(exerciseId)
        }
        // Once completed, it's no longer active unless user reactivates via logging or toggle.
        session.activeExerciseIds.removeAll { $0 == exerciseId }
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Undo an explicit early completion so the exercise shows as in-progress again.
    func markExerciseNotCompleted(exerciseId: UUID) {
        guard var session = currentSession else { return }
        session.completedExerciseIds.removeAll { $0 == exerciseId }
        currentSession = session
        recordWorkoutActivity()
        saveActiveSession()
    }

    /// Mirrors swipe-delete + auto-done undo: reopen when prescribed work is no longer satisfied.
    func reconcileAutoDoneAfterDeletingTriggeringSet(
        exerciseId: UUID,
        workingSetCount: Int,
        recommendedSets: Int,
        deletedSetWasAutoDoneTrigger: Bool
    ) {
        guard let session = currentSession else { return }
        guard ActiveWorkoutAutoDoneUndoQueue.shouldRevertAutoDoneAfterTriggeringSetRemoved(
            exerciseIsCompleted: session.completedExerciseIds.contains(exerciseId),
            workingSetCount: workingSetCount,
            recommendedSets: recommendedSets,
            deletedSetWasAutoDoneTrigger: deletedSetWasAutoDoneTrigger
        ) else { return }
        markExerciseNotCompleted(exerciseId: exerciseId)
    }

    /// Swipe-delete undo for a set that had reverted auto-done completion.
    func reconcileAutoDoneAfterRestoringDeletedTriggeringSet(
        exerciseId: UUID,
        workingSetCount: Int,
        recommendedSets: Int
    ) {
        guard recommendedSets > 0, workingSetCount >= recommendedSets else { return }
        guard let session = currentSession,
              !session.completedExerciseIds.contains(exerciseId)
        else { return }
        markExerciseCompleted(exerciseId: exerciseId)
    }

    // MARK: - Starting a workout while another may be active

    /// Whether the in-progress session is the same logical plan as the workout being started.
    func isActiveSessionMatching(workout: Workout, planRef: WorkoutPlanRef?) -> Bool {
        guard let s = currentSession, s.endTime == nil else { return false }
        if let pr = planRef, let origin = s.sessionPlanOrigin {
            return origin == pr
        }
        return s.workout.id == workout.id
    }

    func resolveStartingWorkout(_ workout: Workout, sessionPlanOrigin: WorkoutPlanRef?) -> WorkoutStartResolution {
        guard isInProgress else {
            return .performStart
        }
        if isActiveSessionMatching(workout: workout, planRef: sessionPlanOrigin) {
            return .noOpAlreadyActive
        }
        return .needsReplaceConfirmation(PendingWorkoutReplace(workout: workout, sessionPlanOrigin: sessionPlanOrigin))
    }

    /// Like `resolveStartingWorkout`, but when a replace is required the payload includes `resumedSession` for apply-after-stop.
    func resolveStartingResumedSession(_ resumed: WorkoutSession) -> WorkoutStartResolution {
        switch resolveStartingWorkout(resumed.workout, sessionPlanOrigin: resumed.sessionPlanOrigin) {
        case .performStart:
            return .performStart
        case .noOpAlreadyActive:
            return .noOpAlreadyActive
        case .needsReplaceConfirmation:
            return .needsReplaceConfirmation(
                PendingWorkoutReplace(
                    workout: resumed.workout,
                    sessionPlanOrigin: resumed.sessionPlanOrigin,
                    resumedSession: resumed
                )
            )
        }
    }

    /// Ends the current session (saved as completed) and starts the new one.
    func stopThenStartWorkout(_ workout: Workout, sessionPlanOrigin: WorkoutPlanRef? = nil) {
        stopWorkout()
        startWorkout(workout, sessionPlanOrigin: sessionPlanOrigin)
    }

    /// Ends the current session (saved) and continues with a resumed in-progress snapshot (same sets/state as when that session was finished).
    /// Repeat prefills overlay Ramp-in after the active session is recorded so later ramp progress is used.
    func stopThenApplyResumedSession(_ resumed: WorkoutSession, repeatsAsPrefill: Bool = false) {
        stopWorkout()
        var session = resumed
        if repeatsAsPrefill {
            applyRepeatRampInOverlay(to: &session)
        }
        beginInProgressSession(session)
    }

    /// Starts immediately, or invokes `onNeedReplaceConfirmation` when the user must confirm replacing the active session.
    func startWorkoutResolvingConflict(
        _ workout: Workout,
        sessionPlanOrigin: WorkoutPlanRef?,
        onNeedReplaceConfirmation: (PendingWorkoutReplace) -> Void
    ) {
        switch resolveStartingWorkout(workout, sessionPlanOrigin: sessionPlanOrigin) {
        case .performStart:
            startWorkout(workout, sessionPlanOrigin: sessionPlanOrigin)
        case .noOpAlreadyActive:
            break
        case .needsReplaceConfirmation(let pending):
            onNeedReplaceConfirmation(pending)
        }
    }

    /// Resumes from a **completed** session (copied logs and UI state). Same replace-active flow as `startWorkoutResolvingConflict`.
    func startWorkoutResumingFromCompleted(
        _ completed: WorkoutSession,
        onNeedReplaceConfirmation: @escaping (PendingWorkoutReplace) -> Void
    ) {
        let resumed = WorkoutSession.resumingFromCompletedSession(completed)
        switch resolveStartingResumedSession(resumed) {
        case .performStart:
            beginInProgressSession(resumed)
        case .noOpAlreadyActive:
            break
        case .needsReplaceConfirmation(let pending):
            onNeedReplaceConfirmation(pending)
        }
    }

    /// Starts a new session today from a completed one. Last sets are a prefill, not restored logs.
    /// Uses the same active-session conflict rules as `startWorkoutResolvingConflict`.
    func startWorkoutRepeatingFromCompleted(
        _ completed: WorkoutSession,
        now: Date = Date(),
        onNeedReplaceConfirmation: @escaping (PendingWorkoutReplace) -> Void
    ) {
        let repeated = WorkoutSession.repeatingFromCompletedSession(completed, now: now)
        switch resolveStartingResumedSession(repeated) {
        case .performStart:
            var session = repeated
            applyRepeatRampInOverlay(to: &session)
            beginInProgressSession(session)
        case .noOpAlreadyActive:
            break
        case .needsReplaceConfirmation(var pending):
            pending.repeatsAsPrefill = true
            onNeedReplaceConfirmation(pending)
        }
    }

    /// Restores library volume, then applies the current Ramp-in envelope to a repeated session.
    private func applyRepeatRampInOverlay(to session: inout WorkoutSession) {
        let libraryID = session.sessionPlanOrigin?.libraryWorkoutId ?? session.workout.id
        let programmedWorkout = dataManager.workout(id: libraryID)
            ?? dataManager.workout(id: session.workout.id)
        RampInRuntime.applyRepeatSessionOverlay(
            to: &session,
            programmedWorkout: programmedWorkout,
            library: dataManager.globalExercises
        )
    }

    // MARK: - Cardio logging & timers

    func logCardioSet(
        exerciseIndex: Int,
        durationSec: Int?,
        distanceM: Double?,
        heartRate: Int? = nil,
        calories: Double? = nil,
        setType: ExerciseSetType = .steadyState,
        source: CardioMetricsSource = .manual
    ) {
        guard var session = currentSession, exerciseIndex < session.exerciseLogs.count else { return }
        guard let exId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId else { return }

        let resolvedType: ExerciseSetType = {
            switch setType {
            case .intervalWork, .intervalRest, .steadyState: return setType
            default: return .steadyState
            }
        }()

        var metrics = CardioMetrics(
            durationSec: durationSec,
            distanceM: distanceM,
            avgHeartRate: heartRate,
            calories: calories,
            source: source
        )
        if let dist = distanceM, dist > 0, let sec = durationSec, sec > 0 {
            metrics.avgPaceSecPerKm = Int(Double(sec) / (dist / 1000.0))
        }

        let set = LoggedSet(
            id: UUID(),
            weight: 0,
            reps: 0,
            restTime: 0,
            timestamp: Date(),
            setType: resolvedType,
            configuration: [:],
            dropSegments: [],
            rpe: nil,
            cardioMetrics: metrics
        )

        session.exerciseLogs[exerciseIndex].loggedSets.append(set)
        session.exerciseLogs[exerciseIndex].advancePrefillCursorAfterLogging()
        activateExerciseIfNeeded(exerciseId: exId, session: &session)
        let exerciseName = dataManager.displayName(for: session.exerciseLogs[exerciseIndex].workoutExercise)
        let prEvents = dataManager.prStore.updateIfPR(
            set: set,
            exerciseId: exId,
            exerciseName: exerciseName,
            sessionId: session.id
        )
        currentSession = session
        recentPersonalRecordEvent = prioritizedPREvent(from: prEvents)
        recordWorkoutActivity()
        saveActiveSession()
    }

    func startCardioSteadyTimer(exerciseIndex: Int) {
        guard let session = currentSession,
              exerciseIndex >= 0,
              exerciseIndex < session.exerciseLogs.count
        else { return }
        let rowId = session.exerciseLogs[exerciseIndex].workoutExercise.id
        cardioIntervalTimer = nil
        cardioSteadyTimer = CardioSteadyTimerState(
            workoutExerciseId: rowId,
            segmentStartedAt: Date(),
            accumulatedSeconds: 0,
            isPaused: false
        )
        saveTimerState()
    }

    func pauseCardioSteadyTimer() {
        guard var steady = cardioSteadyTimer, !steady.isPaused else { return }
        steady.accumulatedSeconds = steadyElapsedSeconds(for: steady)
        steady.isPaused = true
        cardioSteadyTimer = steady
        saveTimerState()
    }

    func resumeCardioSteadyTimer() {
        guard !isWorkoutPaused, var steady = cardioSteadyTimer, steady.isPaused else { return }
        steady.segmentStartedAt = Date()
        steady.isPaused = false
        cardioSteadyTimer = steady
        saveTimerState()
    }

    @discardableResult
    func stopCardioSteadyTimerAndLog(
        exerciseIndex: Int,
        distanceM: Double? = nil,
        heartRate: Int? = nil,
        calories: Double? = nil
    ) -> LoggedSet? {
        guard let session = currentSession,
              let steady = cardioSteadyTimer,
              let rowId = steady.resolvedWorkoutExerciseId(in: session),
              logIndex(forWorkoutExerciseId: rowId) == exerciseIndex
        else { return nil }
        let elapsed = steadyElapsedSeconds(for: steady)
        cardioSteadyTimer = nil
        saveTimerState()
        logCardioSet(
            exerciseIndex: exerciseIndex,
            durationSec: max(1, elapsed),
            distanceM: distanceM,
            heartRate: heartRate,
            calories: calories,
            setType: .steadyState,
            source: .timer
        )
        return currentSession?.exerciseLogs[exerciseIndex].loggedSets.last
    }

    func startCardioIntervalTimer(exerciseIndex: Int, spec: CardioIntervalSpec) {
        guard let session = currentSession,
              exerciseIndex >= 0,
              exerciseIndex < session.exerciseLogs.count
        else { return }
        let rowId = session.exerciseLogs[exerciseIndex].workoutExercise.id
        flushActiveCardioTimerForOtherExercise(than: rowId)
        cardioSteadyTimer = nil
        let workDuration = spec.workDurationSec ?? 60
        cardioIntervalTimer = CardioIntervalTimerState(
            workoutExerciseId: rowId,
            spec: spec,
            phase: .work,
            currentRound: 1,
            phaseStartedAt: Date(),
            phaseDurationSec: max(1, workDuration),
            isPaused: false,
            pausedRemainingSec: nil
        )
        saveTimerState()
    }

    @discardableResult
    func completeCardioInterval(exerciseIndex: Int) -> LoggedSet? {
        guard var interval = cardioIntervalTimer,
              let session = currentSession,
              let rowId = interval.resolvedWorkoutExerciseId(in: session),
              let resolvedIndex = logIndex(forWorkoutExerciseId: rowId),
              resolvedIndex == exerciseIndex
        else { return nil }

        let remaining = intervalPhaseRemainingSeconds(for: interval)
        if remaining <= 0, interval.autoCompletedPhaseStart == interval.phaseStartedAt {
            return nil
        }
        if remaining <= 0 {
            interval.autoCompletedPhaseStart = interval.phaseStartedAt
        }

        let elapsed = max(1, interval.phaseDurationSec - remaining)
        let setType: ExerciseSetType = interval.phase == .work ? .intervalWork : .intervalRest
        logCardioSet(
            exerciseIndex: exerciseIndex,
            durationSec: elapsed,
            distanceM: interval.phase == .work ? interval.spec.workDistanceM : nil,
            heartRate: interval.spec.targetHeartRate,
            setType: setType,
            source: .timer
        )
        let logged = currentSession?.exerciseLogs[exerciseIndex].loggedSets.last

        switch interval.phase {
        case .work:
            if let rest = interval.spec.restDurationSec, rest > 0 {
                interval.phase = .rest
                interval.phaseStartedAt = Date()
                interval.phaseDurationSec = max(1, rest)
                interval.isPaused = false
                interval.pausedRemainingSec = nil
                interval.autoCompletedPhaseStart = nil
                cardioIntervalTimer = interval
            } else {
                advanceIntervalRoundOrFinish(&interval)
            }
        case .rest:
            advanceIntervalRoundOrFinish(&interval)
        }

        saveTimerState()
        return logged
    }

    func cancelCardioTimers(for exerciseIndex: Int? = nil) {
        if let exerciseIndex,
           let session = currentSession,
           exerciseIndex >= 0,
           exerciseIndex < session.exerciseLogs.count {
            cancelCardioTimers(forWorkoutExerciseId: session.exerciseLogs[exerciseIndex].workoutExercise.id)
        } else if exerciseIndex == nil {
            cardioSteadyTimer = nil
            cardioIntervalTimer = nil
            saveTimerState()
        }
    }

    func cancelCardioTimers(forWorkoutExerciseId rowId: UUID) {
        guard let session = currentSession else { return }
        if let steady = cardioSteadyTimer,
           steady.resolvedWorkoutExerciseId(in: session) == rowId {
            cardioSteadyTimer = nil
        }
        if let interval = cardioIntervalTimer,
           interval.resolvedWorkoutExerciseId(in: session) == rowId {
            cardioIntervalTimer = nil
        }
        saveTimerState()
    }

    func logIndex(forWorkoutExerciseId rowId: UUID) -> Int? {
        guard let session = currentSession else { return nil }
        return session.exerciseLogs.firstIndex { $0.workoutExercise.id == rowId }
    }

    func cardioTimerMatches(exerciseIndex: Int, workoutExerciseId rowId: UUID) -> Bool {
        logIndex(forWorkoutExerciseId: rowId) == exerciseIndex
    }

    func steadyElapsedSeconds(for state: CardioSteadyTimerState) -> Int {
        if state.isPaused { return state.accumulatedSeconds }
        return state.accumulatedSeconds + max(0, Int(Date().timeIntervalSince(state.segmentStartedAt)))
    }

    func intervalPhaseRemainingSeconds(for state: CardioIntervalTimerState) -> Int {
        if state.isPaused { return state.pausedRemainingSec ?? state.phaseDurationSec }
        let elapsed = max(0, Int(Date().timeIntervalSince(state.phaseStartedAt)))
        return max(0, state.phaseDurationSec - elapsed)
    }

    private func tickCardioTimers() {
        guard cardioSteadyTimer != nil || cardioIntervalTimer != nil else { return }
        cardioTimerTick &+= 1

        guard !isWorkoutPaused,
              let session = currentSession,
              let interval = cardioIntervalTimer,
              let rowId = interval.resolvedWorkoutExerciseId(in: session),
              let resolvedIndex = logIndex(forWorkoutExerciseId: rowId)
        else { return }
        if intervalPhaseRemainingSeconds(for: interval) <= 0 {
            completeCardioInterval(exerciseIndex: resolvedIndex)
        }
    }

    private func advanceIntervalRoundOrFinish(_ interval: inout CardioIntervalTimerState) {
        let maxRounds = max(1, interval.spec.repeatCount)
        if interval.currentRound >= maxRounds {
            cardioIntervalTimer = nil
            return
        }
        interval.currentRound += 1
        interval.phase = .work
        interval.phaseStartedAt = Date()
        interval.phaseDurationSec = max(1, interval.spec.workDurationSec ?? 60)
        interval.isPaused = false
        interval.pausedRemainingSec = nil
        interval.autoCompletedPhaseStart = nil
        cardioIntervalTimer = interval
    }

    private func pauseActiveCardioTimers() {
        if var steady = cardioSteadyTimer, !steady.isPaused {
            steady.accumulatedSeconds = steadyElapsedSeconds(for: steady)
            steady.isPaused = true
            cardioSteadyTimer = steady
        }
        if var interval = cardioIntervalTimer, !interval.isPaused {
            interval.pausedRemainingSec = intervalPhaseRemainingSeconds(for: interval)
            interval.isPaused = true
            cardioIntervalTimer = interval
        }
    }

    private func resumeActiveCardioTimers() {
        if var steady = cardioSteadyTimer, steady.isPaused {
            steady.segmentStartedAt = Date()
            steady.isPaused = false
            cardioSteadyTimer = steady
        }
        if var interval = cardioIntervalTimer, interval.isPaused {
            let remaining = interval.pausedRemainingSec ?? interval.phaseDurationSec
            interval.phaseDurationSec = max(1, remaining)
            interval.phaseStartedAt = Date()
            interval.isPaused = false
            interval.pausedRemainingSec = nil
            cardioIntervalTimer = interval
        }
    }

    private func migrateLoadedCardioTimersIfNeeded() {
        guard let session = currentSession else { return }
        if var steady = cardioSteadyTimer {
            if steady.resolveWorkoutExerciseId(in: session) {
                cardioSteadyTimer = steady
            } else {
                cardioSteadyTimer = nil
            }
        }
        if var interval = cardioIntervalTimer {
            if interval.resolveWorkoutExerciseId(in: session) {
                cardioIntervalTimer = interval
            } else {
                cardioIntervalTimer = nil
            }
        }
        saveTimerState()
    }

    @discardableResult
    private func logCurrentCardioIntervalPhaseWithoutAdvancing(exerciseIndex: Int) -> LoggedSet? {
        guard let interval = cardioIntervalTimer,
              let session = currentSession,
              let rowId = interval.resolvedWorkoutExerciseId(in: session),
              let resolvedIndex = logIndex(forWorkoutExerciseId: rowId),
              resolvedIndex == exerciseIndex
        else { return nil }

        let remaining = intervalPhaseRemainingSeconds(for: interval)
        let rawElapsed = interval.phaseDurationSec - remaining
        guard rawElapsed >= 1 else { return nil }

        let elapsed = max(1, rawElapsed)
        let setType: ExerciseSetType = interval.phase == .work ? .intervalWork : .intervalRest
        logCardioSet(
            exerciseIndex: exerciseIndex,
            durationSec: elapsed,
            distanceM: interval.phase == .work ? interval.spec.workDistanceM : nil,
            heartRate: interval.spec.targetHeartRate,
            setType: setType,
            source: .timer
        )
        return currentSession?.exerciseLogs[exerciseIndex].loggedSets.last
    }

    private func flushActiveCardioTimerForOtherExercise(than rowId: UUID) {
        guard let session = currentSession else { return }
        if let steady = cardioSteadyTimer,
           let otherId = steady.resolvedWorkoutExerciseId(in: session),
           otherId != rowId,
           let index = logIndex(forWorkoutExerciseId: otherId) {
            _ = stopCardioSteadyTimerAndLog(exerciseIndex: index)
        }
        if let interval = cardioIntervalTimer,
           let otherId = interval.resolvedWorkoutExerciseId(in: session),
           otherId != rowId,
           let index = logIndex(forWorkoutExerciseId: otherId) {
            _ = logCurrentCardioIntervalPhaseWithoutAdvancing(exerciseIndex: index)
            cardioIntervalTimer = nil
            saveTimerState()
        }
    }

    private func validateActiveCardioTimersAgainstSession() {
        guard let session = currentSession else {
            cardioSteadyTimer = nil
            cardioIntervalTimer = nil
            return
        }
        if let steady = cardioSteadyTimer,
           let rowId = steady.resolvedWorkoutExerciseId(in: session),
           logIndex(forWorkoutExerciseId: rowId) == nil {
            cardioSteadyTimer = nil
        }
        if let interval = cardioIntervalTimer,
           let rowId = interval.resolvedWorkoutExerciseId(in: session),
           logIndex(forWorkoutExerciseId: rowId) == nil {
            cardioIntervalTimer = nil
        }
        saveTimerState()
    }

    private func catchUpCardioTimersAfterForeground() {
        guard cardioSteadyTimer != nil || cardioIntervalTimer != nil else { return }
        guard !isWorkoutPaused else {
            cardioTimerTick &+= 1
            return
        }
        var iterations = 0
        while iterations < 32 {
            iterations += 1
            if cardioSteadyTimer != nil || cardioIntervalTimer != nil {
                cardioTimerTick &+= 1
            }
            guard let session = currentSession,
                  let interval = cardioIntervalTimer,
                  let rowId = interval.resolvedWorkoutExerciseId(in: session),
                  let index = logIndex(forWorkoutExerciseId: rowId),
                  intervalPhaseRemainingSeconds(for: interval) <= 0
            else { break }
            if completeCardioInterval(exerciseIndex: index) == nil {
                break
            }
        }
    }

    private func flushActiveCardioTimersBeforeStopping() {
        guard let session = currentSession else {
            cardioSteadyTimer = nil
            cardioIntervalTimer = nil
            return
        }
        if let steady = cardioSteadyTimer,
           let rowId = steady.resolvedWorkoutExerciseId(in: session),
           let index = logIndex(forWorkoutExerciseId: rowId) {
            _ = stopCardioSteadyTimerAndLog(exerciseIndex: index)
        }
        if let interval = cardioIntervalTimer,
           let rowId = interval.resolvedWorkoutExerciseId(in: session),
           let index = logIndex(forWorkoutExerciseId: rowId) {
            _ = logCurrentCardioIntervalPhaseWithoutAdvancing(exerciseIndex: index)
        }
        cardioSteadyTimer = nil
        cardioIntervalTimer = nil
    }

    private func activateExerciseIfNeeded(exerciseId: UUID, session: inout WorkoutSession) {
        promoteLoggedExerciseAsPrimary(exerciseId: exerciseId, session: &session)
    }

    /// Switches primary to the exercise being logged without auto-marking the previous exercise done.
    private func promoteLoggedExerciseAsPrimary(exerciseId: UUID, session: inout WorkoutSession) {
        let isAlreadyActive = session.activeExerciseIds.contains(exerciseId)
        if isAlreadyActive {
            SupersetPairing.stampLegacyActiveRoundIfNeeded(in: &session, loggedExerciseId: exerciseId)
        }

        if let current = session.activeExerciseIds.first,
           current != exerciseId,
           !isAlreadyActive {
            session.activeExerciseIds.removeAll { $0 == current }
        }

        if isAlreadyActive {
            // Already in superset — keep existing order stable.
        } else {
            session.activeExerciseIds.insert(exerciseId, at: 0)
        }

        session.completedExerciseIds.removeAll { $0 == exerciseId }
    }

    // MARK: - App Intents bridge

    func processPendingIntentActions() {
        if let workoutName = FitLogIntentBridge.consumePendingStartWorkoutName() {
            let trimmed = workoutName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty,
               let workout = dataManager.userWorkouts.first(where: {
                   $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame
               }) {
                if !isInProgress {
                    startWorkout(workout, sessionPlanOrigin: .workout(workout.id))
                }
            }
        }

        if let restSeconds = FitLogIntentBridge.consumePendingRestTimerSeconds(),
           isInProgress,
           restSeconds > 0 {
            startRestCountdown(seconds: restSeconds, exerciseIndex: primaryExerciseLogIndex())
            scheduleRestNotification(seconds: restSeconds)
        }

        if let pendingLog = FitLogIntentBridge.consumePendingLogSet() {
            applyPendingLogSet(pendingLog)
        }
    }

    private func applyPendingLogSet(_ payload: FitLogIntentBridge.PendingLogSet) {
        guard currentSession != nil else { return }
        let exerciseIndex: Int?
        if let exerciseId = payload.exerciseId {
            exerciseIndex = currentSession?.exerciseLogs.firstIndex {
                $0.workoutExercise.exerciseId == exerciseId
            }
        } else if let activeId = currentSession?.activeExerciseIds.first {
            exerciseIndex = currentSession?.exerciseLogs.firstIndex {
                $0.workoutExercise.exerciseId == activeId
            }
        } else {
            exerciseIndex = currentSession?.exerciseLogs.firstIndex {
                !$0.workoutExercise.isSlotPlaceholder
            }
        }
        guard let exerciseIndex else { return }
        logSet(
            exerciseIndex: exerciseIndex,
            weight: payload.weight,
            reps: payload.reps,
            restTime: 90,
            rpe: payload.rpe
        )
    }
}

// MARK: - Replace-active confirmation payload

enum WorkoutStartResolution {
    case performStart
    case noOpAlreadyActive
    case needsReplaceConfirmation(PendingWorkoutReplace)
}

struct PendingWorkoutReplace: Identifiable {
    let id = UUID()
    let workout: Workout
    let sessionPlanOrigin: WorkoutPlanRef?
    /// When set, confirming replace applies this in-progress session instead of starting an empty workout from `workout`.
    var resumedSession: WorkoutSession? = nil
    /// True when `resumedSession` is a Repeat workout: sets are an unlogged prefill, not restored history.
    var repeatsAsPrefill: Bool = false
}
