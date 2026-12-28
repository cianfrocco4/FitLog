//
//  AppDataBackupService.swift
//  FitLog
//
//  JSON rotating backups, snapshot restore / merge-import, and erase-all
//  persistence. Callers own in-memory collections and post-restore reconciliation.
//

import Foundation

/// Mutable library snapshot used while backup restore / merge writes through stores.
@MainActor
final class AppDataLiveState {
    var globalExercises: [Exercise]
    var userWorkouts: [Workout]
    var completedSessions: [WorkoutSession]
    var trainingProgram: TrainingProgramState
    var exerciseLocalDisplayNames: [UUID: String]
    var dynamicProgramState: DynamicProgramState?

    init(
        globalExercises: [Exercise],
        userWorkouts: [Workout],
        completedSessions: [WorkoutSession],
        trainingProgram: TrainingProgramState,
        exerciseLocalDisplayNames: [UUID: String],
        dynamicProgramState: DynamicProgramState?
    ) {
        self.globalExercises = globalExercises
        self.userWorkouts = userWorkouts
        self.completedSessions = completedSessions
        self.trainingProgram = trainingProgram
        self.exerciseLocalDisplayNames = exerciseLocalDisplayNames
        self.dynamicProgramState = dynamicProgramState
    }
}

@MainActor
final class AppDataBackupService {
    static let maxBackups = 7

    private let workoutPersistence: WorkoutStore
    private let sessionPersistence: SessionStore
    private let exercisePersistence: ExerciseStore
    private let programPersistence: TrainingProgramStore
    private let dynamicPersistence: DynamicProgramStore
    private let splitPresetPersistence: SplitPresetStore
    private let personalRecordPersistence: PersonalRecordStore
    private let coachChatPersistence: CoachChatStore
    private let readinessPersistence: ReadinessStore
    private let bodyMetricsPersistence: BodyMetricsStore
    private let failureReporter: PersistenceFailureReporter
    private let limitationStore: any LimitationStoring
    private let exerciseLibraryService: ExerciseLibraryService
    private let workoutLibraryService: WorkoutLibraryService

    init(
        workoutPersistence: WorkoutStore,
        sessionPersistence: SessionStore,
        exercisePersistence: ExerciseStore,
        programPersistence: TrainingProgramStore,
        dynamicPersistence: DynamicProgramStore,
        splitPresetPersistence: SplitPresetStore,
        personalRecordPersistence: PersonalRecordStore,
        coachChatPersistence: CoachChatStore,
        readinessPersistence: ReadinessStore,
        bodyMetricsPersistence: BodyMetricsStore,
        failureReporter: PersistenceFailureReporter,
        limitationStore: any LimitationStoring,
        exerciseLibraryService: ExerciseLibraryService,
        workoutLibraryService: WorkoutLibraryService
    ) {
        self.workoutPersistence = workoutPersistence
        self.sessionPersistence = sessionPersistence
        self.exercisePersistence = exercisePersistence
        self.programPersistence = programPersistence
        self.dynamicPersistence = dynamicPersistence
        self.splitPresetPersistence = splitPresetPersistence
        self.personalRecordPersistence = personalRecordPersistence
        self.coachChatPersistence = coachChatPersistence
        self.readinessPersistence = readinessPersistence
        self.bodyMetricsPersistence = bodyMetricsPersistence
        self.failureReporter = failureReporter
        self.limitationStore = limitationStore
        self.exerciseLibraryService = exerciseLibraryService
        self.workoutLibraryService = workoutLibraryService
    }

    // MARK: - Snapshot

    func makeBackupSnapshot(
        globalExercises: [Exercise],
        userWorkouts: [Workout],
        completedSessions: [WorkoutSession],
        trainingProgram: TrainingProgramState,
        exerciseLocalDisplayNames: [UUID: String],
        dynamicProgramState: DynamicProgramState?
    ) -> BackupSnapshot {
        BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: globalExercises,
            workouts: userWorkouts,
            sessions: completedSessions,
            program: trainingProgram,
            displayNames: exerciseLocalDisplayNames,
            dynamicProgram: dynamicProgramState,
            splitPresets: MigrationSnapshotExtras.splitPresets(from: splitPresetPersistence.loadPresets()),
            personalRecords: personalRecordPersistence.loadAllForBackup(),
            trainingLimitations: limitationStore.loadEnvelope(),
            consistencyLock: UserDefaultsConsistencyLockStore().loadEnvelope()
        )
    }

    // MARK: - Rotating backups

    func rotateBackup(snapshot: BackupSnapshot) {
        let dir = URL.applicationSupportDirectory.appending(path: "Backups", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        guard let data = try? JSONEncoder().encode(snapshot) else {
            #if DEBUG
            print("[Backup] Failed to encode snapshot")
            #endif
            return
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        let fileName = "backup_\(formatter.string(from: Date())).json"
        let fileURL = dir.appending(path: fileName)

        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            #if DEBUG
            print("[Backup] Write failed: \(error.localizedDescription)")
            #endif
        }

        Self.pruneRotatingBackups(in: dir, keepingNewest: Self.maxBackups)
    }

    /// Prunes only `backup_*.json` rotating snapshots. Migration safety files (`pre_v*`, unified-slots, etc.) are never deleted.
    nonisolated static func pruneRotatingBackups(in dir: URL, keepingNewest maxBackups: Int) {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        let rotating = urls
            .filter { $0.lastPathComponent.hasPrefix("backup_") && $0.pathExtension.lowercased() == "json" }
            .filter { !FitLogMigrationPlan.isProtectedMigrationBackupFileName($0.lastPathComponent) }
            .sorted {
                let da = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                let db = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return da > db
            }

        for old in rotating.dropFirst(maxBackups) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    /// Deletes rotating `backup_*.json` snapshots of user data. Migration safety files (`pre_v*`, unified-slots, etc.) are kept.
    func purgeRotatingUserBackups() {
        let dir = URL.applicationSupportDirectory.appending(path: "Backups", directoryHint: .isDirectory)
        Self.pruneRotatingBackups(in: dir, keepingNewest: 0)
    }

    // MARK: - Restore helpers

    /// Applies Training Limitations from a backup snapshot.
    /// Missing `trainingLimitations` (legacy backups) leaves the current store unchanged.
    func restoreTrainingLimitations(from snapshot: BackupSnapshot) {
        guard let envelope = snapshot.trainingLimitations else { return }
        try? limitationStore.saveEnvelope(TrainingLimitationBackupSanitizer.sanitize(envelope))
        NotificationCenter.default.post(name: .fitlogDidRestoreUserBackup, object: nil)
    }

    /// Applies Consistency Lock windows from a backup snapshot.
    /// Missing `consistencyLock` (legacy backups) leaves the current store unchanged.
    func restoreConsistencyLock(from snapshot: BackupSnapshot) {
        guard let envelope = snapshot.consistencyLock else { return }
        try? UserDefaultsConsistencyLockStore().saveEnvelope(envelope)
        NotificationCenter.default.post(name: .fitlogDidRestoreUserBackup, object: nil)
    }

    func overwriteWithImportedSnapshot(
        _ snapshot: BackupSnapshot,
        state: AppDataLiveState,
        syncTrainingProgramFromDynamicProgram: () -> Void,
        saveCompletedSessions: () -> Void,
        reconcilePersonalRecords: (UUID, WorkoutSession?) -> Void
    ) {
        // `saveSessions` rewrites every session row, including the in-progress workout.
        let activeSession = sessionPersistence.loadActiveSession()
        let liveExercises = state.globalExercises
        let liveWorkouts = state.userWorkouts
        let liveDisplayNames = state.exerciseLocalDisplayNames
        state.globalExercises = snapshot.exercises
        state.userWorkouts = snapshot.workouts
        state.completedSessions = snapshot.sessions
        state.trainingProgram = snapshot.program
        state.exerciseLocalDisplayNames = Dictionary(
            uniqueKeysWithValues: snapshot.displayNames.compactMap { key, value in
                guard let id = UUID(uuidString: key) else { return nil }
                return (id, value)
            }
        )

        if let dyn = snapshot.dynamicProgram {
            state.dynamicProgramState = dyn
            dynamicPersistence.saveActiveState(dyn)
            syncTrainingProgramFromDynamicProgram()
        } else {
            state.dynamicProgramState = nil
            dynamicPersistence.clearActiveState()
        }

        saveExercises(state.globalExercises)
        saveWorkouts(&state.userWorkouts, globalExercises: state.globalExercises)
        saveCompletedSessions()
        if let activeSession {
            _ = sessionPersistence.upsertActiveSession(activeSession)
        }
        saveTrainingProgram(state.trainingProgram)
        exerciseLibraryService.saveDisplayNames(state.exerciseLocalDisplayNames)
        splitPresetPersistence.replaceAllFromBackup(snapshot.splitPresets)
        personalRecordPersistence.replaceAllFromBackup(snapshot.personalRecords)
        if let activeSession {
            reattachPreservedActiveSession(
                activeSession,
                liveExercises: liveExercises,
                liveWorkouts: liveWorkouts,
                liveDisplayNames: liveDisplayNames,
                state: state,
                reconcilePersonalRecords: reconcilePersonalRecords
            )
        }
        restoreTrainingLimitations(from: snapshot)
        restoreConsistencyLock(from: snapshot)
    }

    /// Appends Hevy/Strong sessions without replacing the library, history, or programs.
    /// Re-importing the same file is a no-op for sessions already stored under the same start time and workout name.
    /// A rotating backup is written before any mutation. Program state is left untouched (no schedule reconcile).
    func mergeImportedSessions(
        _ sessions: [WorkoutSession],
        state: AppDataLiveState,
        rotateBackup: () -> Void,
        publishIntentExerciseLibrary: () -> Void,
        reconcilePersonalRecords: (UUID, WorkoutSession?) -> Void
    ) {
        rotateBackup()

        var existingExerciseIDs = Set(state.globalExercises.map(\.id))
        var exercisesToAdd: [Exercise] = []
        var seenWorkoutNames = Set(state.userWorkouts.map { ExerciseNameResolution.normalizationKey($0.name) })
        var workoutsToAdd: [Workout] = []
        var existingSessionKeys = Set(
            state.completedSessions.map {
                DataTransferService.importedSessionIdentity(start: $0.startTime, workoutName: $0.workout.name)
            }
        )
        var sessionsToAdd: [WorkoutSession] = []

        for session in sessions {
            let key = DataTransferService.importedSessionIdentity(
                start: session.startTime,
                workoutName: session.workout.name
            )
            if existingSessionKeys.contains(key) { continue }
            existingSessionKeys.insert(key)

            for log in session.exerciseLogs {
                guard let snapshot = log.workoutExercise.snapshot else { continue }
                if existingExerciseIDs.contains(snapshot.exerciseId) { continue }
                existingExerciseIDs.insert(snapshot.exerciseId)
                exercisesToAdd.append(
                    Exercise(
                        id: snapshot.exerciseId,
                        name: snapshot.nameAtTimeOfLog,
                        description: "",
                        targetedMuscles: [.other],
                        isCustom: true
                    )
                )
            }

            let workoutKey = ExerciseNameResolution.normalizationKey(session.workout.name)
            if !seenWorkoutNames.contains(workoutKey) {
                seenWorkoutNames.insert(workoutKey)
                workoutsToAdd.append(session.workout)
            }

            sessionsToAdd.append(session)
        }

        if !exercisesToAdd.isEmpty {
            state.globalExercises.append(contentsOf: exercisesToAdd)
            _ = saveExercises(state.globalExercises)
            publishIntentExerciseLibrary()
        }
        if !workoutsToAdd.isEmpty {
            state.userWorkouts.append(contentsOf: workoutsToAdd)
            _ = saveWorkouts(&state.userWorkouts, globalExercises: state.globalExercises)
        }
        if !sessionsToAdd.isEmpty {
            // `saveSessions` rewrites every session row, including the in-progress workout.
            let activeSession = sessionPersistence.loadActiveSession()
            state.completedSessions.append(contentsOf: sessionsToAdd)
            if !sessionPersistence.saveSessions(state.completedSessions) {
                failureReporter.report("Could not save workout history.")
            }
            if let activeSession {
                _ = sessionPersistence.upsertActiveSession(activeSession)
            }
            var importedExerciseIDs = Set<UUID>()
            for session in sessionsToAdd {
                for log in session.exerciseLogs {
                    if let exerciseID = log.workoutExercise.exerciseId {
                        importedExerciseIDs.insert(exerciseID)
                    }
                }
            }
            for exerciseID in importedExerciseIDs {
                reconcilePersonalRecords(exerciseID, activeSession)
            }
        }
    }

    /// Wipes persisted user stores and UserDefaults while leaving Health samples untouched.
    func erasePersistedUserData(emptyProgram: TrainingProgramState) {
        _ = exercisePersistence.saveExercises([])
        _ = workoutPersistence.saveWorkouts([])
        _ = sessionPersistence.saveSessions([])
        _ = programPersistence.saveProgram(emptyProgram)
        dynamicPersistence.clearActiveState()
        splitPresetPersistence.replaceAllFromBackup([])
        personalRecordPersistence.replaceAllFromBackup([])
        sessionPersistence.clearActiveSession()
        coachChatPersistence.deleteAllConversations()
        try? readinessPersistence.deleteAllSnapshots()
        bodyMetricsPersistence.eraseAll()
        CardioSessionTimerPersistence.clear()
        WidgetSnapshotStore.clear()
        Self.clearActiveWorkoutSessionUserDefaults()
        Self.clearUserContentUserDefaults()
        if let defaultsStore = limitationStore as? UserDefaultsLimitationStore {
            defaultsStore.clear()
        } else {
            try? limitationStore.saveEnvelope(.empty)
        }
        UserDefaultsConsistencyLockStore().clear()
        UserDefaultsConsistencyLockPromptStore().clear()
        UserDefaultsWeeklyRecapStore().clear()
        UserDefaultsCSVExerciseRemapStore().clear()
        UserDefaultsRoutineSupersetSidecarStore().clear()
        UserDefaultsEaseBackInRampStore().clear()
        UserDefaultsExerciseSkipReasonStore().clear()
        UserDefaultsConservativeTrainingPresetStore().clear()
        UserDefaultsRampInStore().clear()
    }

    // MARK: - Private

    /// Keeps the live workout, its library rows, and PRs consistent after a snapshot overwrite.
    private func reattachPreservedActiveSession(
        _ session: WorkoutSession,
        liveExercises: [Exercise],
        liveWorkouts: [Workout],
        liveDisplayNames: [UUID: String],
        state: AppDataLiveState,
        reconcilePersonalRecords: (UUID, WorkoutSession?) -> Void
    ) {
        let liveExercisesByID = Dictionary(uniqueKeysWithValues: liveExercises.map { ($0.id, $0) })
        var existingExerciseIDs = Set(state.globalExercises.map(\.id))
        var addedExercise = false
        var referencedExerciseIDs = Set<UUID>()
        for log in session.exerciseLogs {
            if let exerciseID = log.workoutExercise.exerciseId {
                referencedExerciseIDs.insert(exerciseID)
            }
        }
        let workoutToKeep = liveWorkouts.first(where: { $0.id == session.workout.id }) ?? session.workout
        for exercise in workoutToKeep.exercises {
            if let exerciseID = exercise.exerciseId {
                referencedExerciseIDs.insert(exerciseID)
            }
        }
        for exerciseID in referencedExerciseIDs where !existingExerciseIDs.contains(exerciseID) {
            if let live = liveExercisesByID[exerciseID] {
                state.globalExercises.append(live)
            } else {
                let name = session.exerciseLogs
                    .first { $0.workoutExercise.exerciseId == exerciseID }?
                    .workoutExercise.snapshot?.nameAtTimeOfLog
                    ?? workoutToKeep.exercises.first { $0.exerciseId == exerciseID }?.slotLabel
                    ?? "Exercise"
                state.globalExercises.append(
                    Exercise(
                        id: exerciseID,
                        name: name.isEmpty ? "Exercise" : name,
                        description: "",
                        targetedMuscles: [.other],
                        isCustom: true
                    )
                )
            }
            existingExerciseIDs.insert(exerciseID)
            if let displayName = liveDisplayNames[exerciseID] {
                state.exerciseLocalDisplayNames[exerciseID] = displayName
            }
            addedExercise = true
        }
        if addedExercise {
            _ = saveExercises(state.globalExercises)
            exerciseLibraryService.saveDisplayNames(state.exerciseLocalDisplayNames)
        }

        if let liveWorkout = liveWorkouts.first(where: { $0.id == session.workout.id }) {
            if let index = state.userWorkouts.firstIndex(where: { $0.id == liveWorkout.id }) {
                state.userWorkouts[index] = liveWorkout
            } else {
                state.userWorkouts.append(liveWorkout)
            }
            _ = saveWorkouts(&state.userWorkouts, globalExercises: state.globalExercises)
        } else if let index = state.userWorkouts.firstIndex(where: { $0.id == session.workout.id }) {
            state.userWorkouts[index] = session.workout
            _ = saveWorkouts(&state.userWorkouts, globalExercises: state.globalExercises)
        } else {
            state.userWorkouts.append(session.workout)
            _ = saveWorkouts(&state.userWorkouts, globalExercises: state.globalExercises)
        }

        var exerciseIDsWithLiveSets = Set<UUID>()
        for log in session.exerciseLogs where !log.loggedSets.isEmpty {
            if let exerciseID = log.workoutExercise.exerciseId {
                exerciseIDsWithLiveSets.insert(exerciseID)
            }
        }
        for exerciseID in exerciseIDsWithLiveSets {
            reconcilePersonalRecords(exerciseID, session)
        }
    }

    @discardableResult
    private func saveExercises(_ exercises: [Exercise]) -> Bool {
        exerciseLibraryService.saveExercises(exercises)
    }

    @discardableResult
    private func saveWorkouts(_ userWorkouts: inout [Workout], globalExercises: [Exercise]) -> Bool {
        workoutLibraryService.saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    private func saveTrainingProgram(_ program: TrainingProgramState) {
        if !programPersistence.saveProgram(program) {
            failureReporter.report("Could not save your training program.")
        }
    }

    private static func clearActiveWorkoutSessionUserDefaults() {
        let defaults = UserDefaults.standard
        for key in [
            "activeWorkoutSession",
            "activeWorkoutTimerTotalPaused",
            "activeWorkoutTimerIsPaused",
            "activeWorkoutTimerPausedAt",
        ] {
            defaults.removeObject(forKey: key)
        }
    }

    private static func clearUserContentUserDefaults() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: ExercisePickerPersistence.favoritesKey)
        defaults.removeObject(forKey: ExercisePickerPersistence.recentKey)
        defaults.removeObject(forKey: UserDefaultsLimitationStore.storageKey)
        defaults.removeObject(forKey: LimitationCopy.firstSaveNoticeShownKey)
        defaults.removeObject(forKey: UserDefaultsConsistencyLockStore.storageKey)
        defaults.removeObject(forKey: UserDefaultsConsistencyLockPromptStore.storageKey)
        defaults.removeObject(forKey: UserDefaultsWeeklyRecapStore.storageKey)
        defaults.removeObject(forKey: UserDefaultsCSVExerciseRemapStore.storageKey)
        defaults.removeObject(forKey: UserDefaultsRoutineSupersetSidecarStore.storageKey)
        defaults.removeObject(forKey: UserDefaultsEaseBackInRampStore.storageKey)
        defaults.removeObject(forKey: UserDefaultsExerciseSkipReasonStore.storageKey)
        defaults.removeObject(forKey: UserDefaultsRampInStore.storageKey)
        CloudAIUsageQuota.resetAll(defaults: defaults)
        FunnelAnalyticsStore.resetAll(defaults: defaults)
    }
}
