//
//  DataManager.swift
//  FitLog
//
//  Created by Anthony Cianfrocco on 2/24/26.
//
//  Thin façade that composes focused stores (WorkoutStore, SessionStore,
//  ExerciseStore, TrainingProgramStore) while remaining the single
//  @EnvironmentObject injection point for all SwiftUI views.
//

import Foundation
import os
import SwiftData

private let unifiedSlotsMigrationLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.acianfrocco.FitLog",
    category: "UnifiedSlotsMigration"
)

private let cardioSchemaMigrationLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.acianfrocco.FitLog",
    category: "CardioSchemaMigration"
)

/// Captures a removed library row for Undo restore.
struct WorkoutExerciseDeletionSnapshot: Equatable {
    let workoutId: UUID
    let insertionIndex: Int
    let workoutExercise: WorkoutExercise
    let templateSlotId: UUID?
}

@Observable @MainActor
final class DataManager {
    var userWorkouts: [Workout] = []
    var globalExercises: [Exercise] = []
    private(set) var exerciseLocalDisplayNames: [UUID: String] = [:]
    var completedSessions: [WorkoutSession] = []
    var trainingProgram: TrainingProgramState = TrainingProgramState.empty(anchorDayKey: TrainingProgramState.dayKey(for: Date()))
    /// Active periodized / dynamic program; when set, schedule fields sync into `trainingProgram`.
    var dynamicProgramState: DynamicProgramState?

    /// In-memory only: avoids duplicate block-transition toasts across reconciliations.
    private var lastNotifiedDynamicProgramId: UUID?
    private var lastNotifiedDynamicBlockId: UUID?

    let storeContainer: StoreContainer
    let limitationStore: any LimitationStoring
    private let exerciseLibraryService: ExerciseLibraryService
    private let trainingProgramService: TrainingProgramService
    private let workoutLibraryService: WorkoutLibraryService

    /// Nested alias so existing `DataManager.OutstandingMissedMakeup` call sites stay unchanged.
    typealias OutstandingMissedMakeup = TrainingProgramService.OutstandingMissedMakeup

    var workoutStore: WorkoutStore { storeContainer.workoutStore }
    var sessionStore: SessionStore { storeContainer.sessionStore }
    var exerciseStore: ExerciseStore { storeContainer.exerciseStore }
    var programStore: TrainingProgramStore { storeContainer.programStore }
    var dynamicProgramStore: DynamicProgramStore { storeContainer.dynamicProgramStore }
    var splitPresetStore: SplitPresetStore { storeContainer.splitPresetStore }
    var prStore: PersonalRecordStore { storeContainer.prStore }
    var coachChatStore: CoachChatStore { storeContainer.coachChatStore }
    var readinessStore: ReadinessStore { storeContainer.readinessStore }
    let healthSyncService: HealthKitSyncService
    let dataTransferService: DataTransferServiceClient
    var healthSyncEnabled: Bool = false
    var healthSyncStatusMessage: String?
    var persistenceFailureReporter: PersistenceFailureReporter { storeContainer.persistenceFailureReporter }

    private var bodyMetricsStore: BodyMetricsStore { storeContainer.bodyMetricsStore }
    var bodyMetricEntries: [BodyMetricEntry] = []
    var progressPhotoRecords: [ProgressPhotoRecord] = []

    // MARK: - Lifecycle

    init(
        storeContainer: StoreContainer,
        limitationStore: any LimitationStoring = UserDefaultsLimitationStore()
    ) {
        self.storeContainer = storeContainer
        self.limitationStore = limitationStore
        self.exerciseLibraryService = ExerciseLibraryService(
            store: storeContainer.exerciseStore,
            failureReporter: storeContainer.persistenceFailureReporter
        )
        self.trainingProgramService = TrainingProgramService(
            programPersistence: storeContainer.programStore,
            dynamicPersistence: storeContainer.dynamicProgramStore,
            failureReporter: storeContainer.persistenceFailureReporter
        )
        self.workoutLibraryService = WorkoutLibraryService(
            store: storeContainer.workoutStore,
            failureReporter: storeContainer.persistenceFailureReporter
        )
        self.healthSyncService = HealthKitSyncService()
        self.dataTransferService = DataTransferServiceClient(dataManagerProvider: { nil })
        loadAll()
        self.dataTransferService.attachDataManager(self)
        healthSyncEnabled = healthSyncService.syncEnabled
        healthSyncStatusMessage = healthSyncService.statusMessage
    }

    convenience init(modelContainer: ModelContainer) {
        self.init(storeContainer: StoreContainer(modelContainer: modelContainer))
    }

    convenience init(modelContainer: ModelContainer, limitationStore: any LimitationStoring) {
        self.init(
            storeContainer: StoreContainer(modelContainer: modelContainer),
            limitationStore: limitationStore
        )
    }

    func loadAll() {
        globalExercises = exerciseLibraryService.loadExercises()
        exerciseLocalDisplayNames = exerciseLibraryService.loadDisplayNames()
        userWorkouts = workoutStore.loadWorkouts()
        completedSessions = sessionStore.loadSessions()

        if let program = programStore.loadProgram() {
            trainingProgram = program
        }

        if let dyn = dynamicProgramStore.loadActiveState() {
            dynamicProgramState = dyn
            syncTrainingProgramFromDynamicProgram()
            saveTrainingProgram()
        } else {
            dynamicProgramState = nil
        }

        pruneStaleFrozenCalendarDays()

        if globalExercises.isEmpty {
            preloadFullExerciseLibrary()
        } else {
            mergeBuiltInStrengthExerciseLibraryIfNeeded()
        }
        preloadCardioExerciseLibraryIfNeeded()
        seedExerciseSetupOptionsIfNeeded()

        migrateLegacyCustomExercises()
        backfillStrengthExerciseMetadataIfNeeded()
        migrateWorkoutsToUnifiedSlotsIfNeeded()
        migrateCardioSchemaIfNeeded()
        repairSessionConcreteSnapshotsIfNeeded()
        rotateBackup()
        freezeYesterdayPlanAssignmentIfNeeded()
        reconcileSkippedCycleTrainingDays()
        publishIntentExerciseLibrary()
        reloadBodyAndPhotosFromDisk()
    }

    /// Converts legacy `.concrete` rows in **library workouts and historical session snapshots** to `.flexible` blueprints. Runs once (UserDefaults flag).
    /// Session snapshots were previously omitted, which left History decoding fragile and could strand plan/session data out of sync with the library model.
    private func migrateWorkoutsToUnifiedSlotsIfNeeded() {
        let key = WorkoutUnifiedSlotsMigration.completedUserDefaultsKey
        guard !UserDefaults.standard.bool(forKey: key) else { return }

        let hasConcreteLibraryRow = userWorkouts.contains { workout in
            workout.exercises.contains { we in
                if case .concrete = we.resolution { return true }
                return false
            }
        }
        let hasConcreteSessionSnapshot = completedSessions.contains {
            WorkoutUnifiedSlotsMigration.embeddedWorkoutHasConcreteRow($0.workout)
        }

        if hasConcreteLibraryRow || hasConcreteSessionSnapshot {
            let snapshot = BackupSnapshot(
                schemaVersion: currentSchemaVersion,
                exercises: globalExercises,
                workouts: userWorkouts,
                sessions: completedSessions,
                program: trainingProgram,
                displayNames: exerciseLocalDisplayNames
            )
            guard WorkoutUnifiedSlotsMigration.writePreMigrationBackupVerified(snapshot) else {
                unifiedSlotsMigrationLog.error("Pre-migration backup missing or failed JSON verification; unified slots migration skipped.")
                return
            }
            unifiedSlotsMigrationLog.notice("Pre-migration backup written and verified (workouts=\(snapshot.workouts.count), sessions=\(snapshot.sessions.count)).")
        }

        var migratedLibrary = userWorkouts
        let libraryChanged = WorkoutUnifiedSlotsMigration.migrateWorkoutsInPlace(&migratedLibrary, globalExercises: globalExercises)

        var migratedSessions = completedSessions
        let sessionsChanged = WorkoutUnifiedSlotsMigration.migrateAllSessionsConcreteSnapshotsInPlace(
            &migratedSessions,
            globalExercises: globalExercises
        )

        if !libraryChanged && !sessionsChanged {
            UserDefaults.standard.set(true, forKey: key)
            unifiedSlotsMigrationLog.notice("Unified slots migration: no concrete rows in library or session snapshots; marked complete.")
            return
        }

        if libraryChanged {
            guard WorkoutUnifiedSlotsMigration.validateWorkoutsEncode(migratedLibrary) else {
                unifiedSlotsMigrationLog.error("Unified slots migration aborted: migrated workouts failed to encode.")
                return
            }
            guard WorkoutUnifiedSlotsMigration.validateWorkoutsCodableRoundTrip(migratedLibrary) else {
                unifiedSlotsMigrationLog.error("Unified slots migration aborted: workouts JSON round-trip failed.")
                return
            }
        }

        if sessionsChanged {
            guard WorkoutUnifiedSlotsMigration.validateSessionsCodableRoundTrip(migratedSessions) else {
                unifiedSlotsMigrationLog.error("Unified slots migration aborted: migrated sessions failed JSON round-trip.")
                return
            }
        }

        let postSnapshot = BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: globalExercises,
            workouts: migratedLibrary,
            sessions: migratedSessions,
            program: trainingProgram,
            displayNames: exerciseLocalDisplayNames
        )
        guard WorkoutUnifiedSlotsMigration.validateFullSnapshotCodableRoundTrip(postSnapshot) else {
            unifiedSlotsMigrationLog.error("Unified slots migration aborted: full app snapshot round-trip failed.")
            return
        }

        if libraryChanged {
            guard WorkoutUnifiedSlotsMigration.libraryHasNoConcreteRows(migratedLibrary) else {
                unifiedSlotsMigrationLog.error("Unified slots migration aborted: concrete rows still present in library after transform.")
                return
            }
        }

        let previousLibrary = userWorkouts
        let previousSessions = completedSessions

        if libraryChanged {
            userWorkouts = migratedLibrary
            guard saveWorkouts() else {
                userWorkouts = previousLibrary
                unifiedSlotsMigrationLog.error("Unified slots migration aborted: SwiftData workout save failed.")
                return
            }
            let reloaded = workoutStore.loadWorkouts()
            guard Self.workoutsMatchAfterUnifiedMigration(persisted: reloaded, expected: migratedLibrary) else {
                userWorkouts = reloaded
                unifiedSlotsMigrationLog.error("Unified slots migration aborted: reloaded workouts did not match migrated state; using disk. Will retry next launch.")
                return
            }
            guard WorkoutUnifiedSlotsMigration.libraryHasNoConcreteRows(reloaded) else {
                userWorkouts = reloaded
                unifiedSlotsMigrationLog.error("Unified slots migration aborted: reloaded library still has concrete rows.")
                return
            }
            userWorkouts = reloaded
        }

        if sessionsChanged {
            completedSessions = migratedSessions
            guard sessionStore.saveSessions(completedSessions) else {
                completedSessions = previousSessions
                if libraryChanged {
                    userWorkouts = previousLibrary
                    _ = saveWorkouts()
                }
                unifiedSlotsMigrationLog.error("Unified slots migration aborted: SwiftData session save failed; reverted in-memory state.")
                return
            }
            let reloadedSessions = sessionStore.loadSessions()
            guard reloadedSessions.count == migratedSessions.count else {
                completedSessions = sessionStore.loadSessions()
                unifiedSlotsMigrationLog.error("Unified slots migration: session count mismatch after save; using disk state.")
                return
            }
            completedSessions = reloadedSessions
        }

        UserDefaults.standard.set(true, forKey: key)
        let finalWorkoutCount = userWorkouts.count
        let finalSessionCount = completedSessions.count
        unifiedSlotsMigrationLog.notice(
            "Unified slots migration completed (libraryWorkouts=\(finalWorkoutCount), sessions=\(finalSessionCount), libraryChanged=\(libraryChanged), sessionsChanged=\(sessionsChanged))."
        )
    }

    /// One-time cardio schema domain migration: backup, derive `workoutKind`, re-save if needed.
    private func migrateCardioSchemaIfNeeded() {
        let key = CardioSchemaMigration.completedUserDefaultsKey
        guard !UserDefaults.standard.bool(forKey: key) else { return }

        let snapshot = BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: globalExercises,
            workouts: userWorkouts,
            sessions: completedSessions,
            program: trainingProgram,
            displayNames: exerciseLocalDisplayNames
        )
        guard CardioSchemaMigration.writePreMigrationBackupVerified(snapshot) else {
            cardioSchemaMigrationLog.error("Pre-cardio backup missing or failed verification; cardio migration skipped.")
            return
        }
        cardioSchemaMigrationLog.notice(
            "Pre-cardio backup written (exercises=\(snapshot.exercises.count), workouts=\(snapshot.workouts.count), sessions=\(snapshot.sessions.count))."
        )

        var migratedWorkouts = userWorkouts
        var migratedSessions = completedSessions
        let changed = CardioSchemaMigration.normalizeInPlace(
            exercises: globalExercises,
            workouts: &migratedWorkouts,
            sessions: &migratedSessions
        )

        let postSnapshot = BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: globalExercises,
            workouts: migratedWorkouts,
            sessions: migratedSessions,
            program: trainingProgram,
            displayNames: exerciseLocalDisplayNames
        )
        guard CardioSchemaMigration.validateFullSnapshotCodableRoundTrip(postSnapshot) else {
            cardioSchemaMigrationLog.error("Cardio migration aborted: full snapshot round-trip failed.")
            return
        }

        if changed {
            let previousWorkouts = userWorkouts
            let previousSessions = completedSessions
            userWorkouts = migratedWorkouts
            guard saveWorkouts() else {
                userWorkouts = previousWorkouts
                cardioSchemaMigrationLog.error("Cardio migration aborted: workout save failed.")
                return
            }
            completedSessions = migratedSessions
            guard sessionStore.saveSessions(completedSessions) else {
                userWorkouts = previousWorkouts
                completedSessions = previousSessions
                _ = saveWorkouts()
                cardioSchemaMigrationLog.error("Cardio migration aborted: session save failed.")
                return
            }
            userWorkouts = workoutStore.loadWorkouts()
            completedSessions = sessionStore.loadSessions()
        }

        guard userWorkouts.count == snapshot.workouts.count,
              completedSessions.count == snapshot.sessions.count,
              globalExercises.count == snapshot.exercises.count else {
            cardioSchemaMigrationLog.error("Cardio migration aborted: count mismatch after save.")
            return
        }

        UserDefaults.standard.set(true, forKey: key)
        cardioSchemaMigrationLog.notice("Cardio schema migration completed (changed=\(changed)).")
    }

    /// Fixes users who already ran an older build that migrated the library but not embedded session workouts (History / round-trip issues).
    private func repairSessionConcreteSnapshotsIfNeeded() {
        guard UserDefaults.standard.bool(forKey: WorkoutUnifiedSlotsMigration.completedUserDefaultsKey) else { return }
        var sessions = completedSessions
        guard WorkoutUnifiedSlotsMigration.migrateAllSessionsConcreteSnapshotsInPlace(&sessions, globalExercises: globalExercises) else {
            return
        }
        guard WorkoutUnifiedSlotsMigration.validateSessionsCodableRoundTrip(sessions) else {
            unifiedSlotsMigrationLog.error("Session concrete repair aborted: JSON round-trip failed.")
            return
        }
        guard sessionStore.saveSessions(sessions) else {
            unifiedSlotsMigrationLog.error("Session concrete repair aborted: SwiftData save failed.")
            return
        }
        completedSessions = sessionStore.loadSessions()
        let repairedCount = completedSessions.count
        unifiedSlotsMigrationLog.notice("Repaired session snapshots: concrete→flexible (count=\(repairedCount)).")
    }

    /// Per-workout exercise row ids and counts must match after save → load.
    private static func workoutsMatchAfterUnifiedMigration(persisted: [Workout], expected: [Workout]) -> Bool {
        guard persisted.count == expected.count else { return false }
        let expectedById = Dictionary(uniqueKeysWithValues: expected.map { ($0.id, $0) })
        for w in persisted {
            guard let exp = expectedById[w.id] else { return false }
            guard w.exercises.count == exp.exercises.count else { return false }
            let idsP = Set(w.exercises.map(\.id))
            let idsE = Set(exp.exercises.map(\.id))
            guard idsP == idsE else { return false }
        }
        return true
    }

    // MARK: - Rotating backups

    private static let maxBackups = 7

    func rotateBackup() {
        let dir = URL.applicationSupportDirectory.appending(path: "Backups", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let snapshot = backupSnapshot()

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

    // MARK: - Workouts

    @discardableResult
    func createWorkout(name: String) -> UUID {
        var workouts = userWorkouts
        let id = workoutLibraryService.createWorkout(
            name: name,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
        return id
    }

    @discardableResult
    func createCardioWorkout(name: String, kind: WorkoutKind = .cardio) -> UUID {
        var workouts = userWorkouts
        let id = workoutLibraryService.createCardioWorkout(
            name: name,
            kind: kind,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
        return id
    }

    func workout(id: UUID) -> Workout? {
        workoutLibraryService.workout(id: id, in: userWorkouts)
    }

    func setWorkoutKind(_ workout: Workout, kind: WorkoutKind) {
        var workouts = userWorkouts
        workoutLibraryService.setWorkoutKind(
            workout,
            kind: kind,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    func refreshWorkoutKind(workoutId: UUID) {
        var workouts = userWorkouts
        workoutLibraryService.refreshWorkoutKind(
            workoutId: workoutId,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    func uniqueWorkoutName(_ base: String, excludingWorkoutId: UUID? = nil) -> String {
        workoutLibraryService.uniqueWorkoutName(
            base,
            excludingWorkoutId: excludingWorkoutId,
            userWorkouts: userWorkouts
        )
    }

    func applySplitBuilderTemplates(
        workouts: [(templateName: String, exercises: [(exercise: Exercise, sets: Int, reps: String)])],
        sessionsPerWeek: Int,
        preferredWeekdays: [Int],
        updateTrainingProgram: Bool,
        anchorDate: Date = Date()
    ) {
        var library = userWorkouts
        let newIds = workoutLibraryService.applySplitBuilderTemplates(
            workouts: workouts,
            userWorkouts: &library,
            globalExercises: globalExercises
        )
        userWorkouts = library
        if updateTrainingProgram, !newIds.isEmpty {
            applyTrainingProgramSuggestion(
                cycleEntries: newIds.map { .workout($0) },
                sessionsPerWeek: sessionsPerWeek,
                preferredWeekdays: preferredWeekdays,
                anchorDate: anchorDate
            )
        }
    }

    func deleteWorkout(_ workout: Workout) {
        var workouts = userWorkouts
        var program = trainingProgram
        let sessions = completedSessions
        workoutLibraryService.deleteWorkout(
            workout,
            userWorkouts: &workouts,
            trainingProgram: &program,
            globalExercises: globalExercises,
            completedSessions: sessions
        )
        userWorkouts = workouts
        trainingProgram = program
        saveTrainingProgram()
    }

    func renameWorkout(_ workout: Workout, newName: String) {
        var workouts = userWorkouts
        workoutLibraryService.renameWorkout(
            workout,
            newName: newName,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    /// Slot blueprints in list order (flexible rows only).
    func flexibleSlots(from workout: Workout) -> [TemplateSlot] {
        workoutLibraryService.flexibleSlots(from: workout)
    }

    /// Appends a new flexible slot to a library workout. Returns the slot blueprint id, or nil if the workout was not found.
    @discardableResult
    func appendFlexibleSlot(toWorkoutId workoutId: UUID, slot: TemplateSlot) -> UUID? {
        var workouts = userWorkouts
        let slotId = workoutLibraryService.appendFlexibleSlot(
            toWorkoutId: workoutId,
            slot: slot,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
        return slotId
    }

    /// Removes a flexible slot from the library workout by stable slot blueprint id.
    func removeFlexibleSlot(fromWorkoutId workoutId: UUID, slotId: UUID) {
        var workouts = userWorkouts
        workoutLibraryService.removeFlexibleSlot(
            fromWorkoutId: workoutId,
            slotId: slotId,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    /// Updates one flexible row’s blueprint (stable slot id).
    func updateFlexibleSlot(workoutId: UUID, slot: TemplateSlot) {
        var workouts = userWorkouts
        workoutLibraryService.updateFlexibleSlot(
            workoutId: workoutId,
            slot: slot,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    func moveWorkout(from source: IndexSet, to destination: Int) {
        var workouts = userWorkouts
        workoutLibraryService.moveWorkout(
            from: source,
            to: destination,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    @discardableResult
    func saveWorkouts() -> Bool {
        var workouts = userWorkouts
        let ok = workoutLibraryService.saveWorkouts(&workouts, globalExercises: globalExercises)
        userWorkouts = workouts
        return ok
    }

    // MARK: - Workouts with flexible (open) slots

    /// Creates a library workout whose rows are flexible slot blueprints (same shape as a migrated template).
    @discardableResult
    func createWorkoutWithFlexibleSlots(name: String, slots: [TemplateSlot] = []) -> UUID {
        let id = UUID()
        let w = Workout.fromLegacyTemplate(WorkoutTemplate(id: id, name: name, slots: slots))
        userWorkouts.append(w)
        saveWorkouts()
        return id
    }

    /// After applying a split, new workouts are created by appending. Home (and similar UIs) show a
    /// prefix of the library when the list is long, so users only saw older workouts. Move new ids
    /// to the front in proposal order, then persist.
    private func reorderWorkoutsPlacingIdsFirst(_ orderedLibraryIds: [UUID]) {
        var workouts = userWorkouts
        workoutLibraryService.reorderWorkoutsPlacingIdsFirst(orderedLibraryIds, userWorkouts: &workouts)
        userWorkouts = workouts
    }

    func applyWorkoutSplitProposal(
        _ proposal: WorkoutSplitProposal,
        updateTrainingProgram: Bool,
        anchorDate: Date = Date()
    ) {
        var createdByPlanKey: [String: Exercise] = [:]
        var entries: [WorkoutPlanRef] = []
        for day in proposal.workouts {
            guard let id = createFlexWorkoutFromProposalDay(day, createdByPlanKey: &createdByPlanKey) else { continue }
            entries.append(.workout(id))
        }
        reorderWorkoutsPlacingIdsFirst(entries.map(\.libraryWorkoutId))
        saveWorkouts()
        if updateTrainingProgram, !entries.isEmpty {
            applyTrainingProgramSuggestion(
                cycleEntries: entries,
                sessionsPerWeek: proposal.sessionsPerWeek,
                preferredWeekdays: proposal.preferredWeekdays,
                anchorDate: anchorDate
            )
        }
    }

    /// Builds flexible `TemplateSlot` rows for one split proposal day (shared by split apply and dynamic program materialization).
    private func buildTemplateSlots(
        for day: WorkoutSplitProposalDay,
        createdByPlanKey: inout [String: Exercise]
    ) -> [TemplateSlot]? {
        func resolveOrCreateExercise(
            planName: String,
            overrideId: UUID?,
            musclesIfCreatingCustom: [MuscleGroup]
        ) -> Exercise? {
            if let oid = overrideId,
               let ex = globalExercises.first(where: { $0.id == oid }) {
                return ex
            }
            let trimmed = planName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            guard let result = ExerciseNameResolution.resolve(planName: trimmed, library: globalExercises) else { return nil }
            switch result {
            case .linked(let ex):
                return ex
            case .createCustom(let displayName):
                let key = ExerciseNameResolution.dedupeKey(forPlanName: displayName)
                if let cached = createdByPlanKey[key] { return cached }
                let muscles = musclesIfCreatingCustom.isEmpty ? [MuscleGroup.other] : musclesIfCreatingCustom
                let new = addNewExercise(name: displayName, description: "", muscles: muscles)
                createdByPlanKey[key] = new
                return new
            }
        }

        let slotSources: [WorkoutSplitProposalSlotItem] = {
            if !day.slots.isEmpty { return day.slots }
            return day.exercises.compactMap { ex in
                let n = ex.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !n.isEmpty else { return nil }
                let sets = min(max(1, ex.sets), 10)
                let repsRaw = ex.reps.trimmingCharacters(in: .whitespacesAndNewlines)
                let reps = repsRaw.isEmpty ? "8-12" : repsRaw
                return WorkoutSplitProposalSlotItem(
                    label: n,
                    targetMuscleNames: [],
                    sets: sets,
                    reps: reps,
                    suggestedExerciseName: n,
                    suggestedExerciseOverrideId: ex.libraryExerciseOverrideId
                )
            }
        }()
        guard !slotSources.isEmpty else { return nil }

        let templateSlots: [TemplateSlot] = slotSources.map { s in
            let parsedMuscles = ExerciseNameResolution.resolveMuscleGroups(from: s.targetMuscleNames)
            let matchedExercise: Exercise? = {
                if let oid = s.suggestedExerciseOverrideId,
                   let ex = globalExercises.first(where: { $0.id == oid }) {
                    return ex
                }
                guard let raw = s.suggestedExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
                    return nil
                }
                let musclesForNew = parsedMuscles.isEmpty ? [MuscleGroup.other] : parsedMuscles
                return resolveOrCreateExercise(
                    planName: raw,
                    overrideId: nil,
                    musclesIfCreatingCustom: musclesForNew
                )
            }()
            let targetedMuscles: [MuscleGroup]
            if !parsedMuscles.isEmpty {
                targetedMuscles = parsedMuscles
            } else if let ex = matchedExercise, !ex.targetedMuscles.isEmpty {
                targetedMuscles = ex.targetedMuscles
            } else {
                targetedMuscles = [MuscleGroup.other]
            }
            let repsRaw = s.reps.trimmingCharacters(in: .whitespacesAndNewlines)
            let repsFinal = repsRaw.isEmpty ? "8-12" : repsRaw
            return TemplateSlot(
                label: s.label,
                targetedMuscles: targetedMuscles,
                exerciseRole: matchedExercise?.exerciseRole,
                movementPattern: matchedExercise?.movementPattern,
                defaultExerciseId: matchedExercise?.id,
                recommendedSets: min(max(1, s.sets), 10),
                recommendedReps: repsFinal
            )
        }
        return templateSlots
    }

    /// Creates one flexible-slot library workout from a proposal day. Returns nil when there is nothing to materialize.
    @discardableResult
    private func createFlexWorkoutFromProposalDay(
        _ day: WorkoutSplitProposalDay,
        createdByPlanKey: inout [String: Exercise]
    ) -> UUID? {
        guard let templateSlots = buildTemplateSlots(for: day, createdByPlanKey: &createdByPlanKey) else { return nil }
        let name = uniqueFlexWorkoutName(day.name)
        return createWorkoutWithFlexibleSlots(name: name, slots: templateSlots)
    }

    /// Creates library workouts for every `BlockWeeklyTemplate` in `program` (all blocks), keyed by template id.
    func materializeDynamicProgramWorkouts(for program: DynamicProgram) -> [UUID: UUID] {
        var createdByPlanKey: [String: Exercise] = [:]
        var map: [UUID: UUID] = [:]
        var orderedLibraryIds: [UUID] = []
        let isMultiBlock = program.blocks.count > 1
        for block in program.blocks {
            for template in block.weeklyTemplates {
                guard let wid = createFlexWorkoutFromBlockTemplate(
                    template,
                    blockName: block.name,
                    isMultiBlock: isMultiBlock,
                    createdByPlanKey: &createdByPlanKey
                ) else { continue }
                map[template.id] = wid
                orderedLibraryIds.append(wid)
            }
        }
        reorderWorkoutsPlacingIdsFirst(orderedLibraryIds)
        saveWorkouts()
        return map
    }

    @discardableResult
    private func createFlexWorkoutFromBlockTemplate(
        _ template: BlockWeeklyTemplate,
        blockName: String = "",
        isMultiBlock: Bool = false,
        createdByPlanKey: inout [String: Exercise]
    ) -> UUID? {
        guard !template.slots.isEmpty else { return nil }
        let templateSlots: [TemplateSlot] = template.slots.compactMap { slot in
            templateSlot(from: slot, createdByPlanKey: &createdByPlanKey)
        }
        guard !templateSlots.isEmpty else { return nil }
        let baseName = ProgramBlockNaming.materializedWorkoutName(
            dayName: template.dayName,
            blockName: blockName,
            isMultiBlock: isMultiBlock
        )
        let name = uniqueFlexWorkoutName(baseName)
        return createWorkoutWithFlexibleSlots(name: name, slots: templateSlots)
    }

    private func templateSlot(
        from slot: SplitBuilderEditableSlot,
        createdByPlanKey: inout [String: Exercise]
    ) -> TemplateSlot {
        let parsedMuscles = ExerciseNameResolution.resolveMuscleGroups(from: slot.targetMuscleNames)
        let matchedExercise: Exercise? = {
            if let oid = slot.suggestedExerciseOverrideId,
               let ex = globalExercises.first(where: { $0.id == oid }) {
                return ex
            }
            guard let raw = slot.suggestedExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
                return nil
            }
            guard let result = ExerciseNameResolution.resolve(planName: raw, library: globalExercises) else {
                return nil
            }
            switch result {
            case .linked(let ex):
                return ex
            case .createCustom(let displayName):
                let key = ExerciseNameResolution.dedupeKey(forPlanName: displayName)
                if let cached = createdByPlanKey[key] { return cached }
                let musclesForNew = parsedMuscles.isEmpty ? [MuscleGroup.other] : parsedMuscles
                let new = addNewExercise(name: displayName, description: "", muscles: musclesForNew)
                createdByPlanKey[key] = new
                return new
            }
        }()
        let targetedMuscles: [MuscleGroup]
        if !parsedMuscles.isEmpty {
            targetedMuscles = parsedMuscles
        } else if let ex = matchedExercise, !ex.targetedMuscles.isEmpty {
            targetedMuscles = ex.targetedMuscles
        } else {
            targetedMuscles = [.other]
        }
        let repsRaw = slot.reps.trimmingCharacters(in: .whitespacesAndNewlines)
        let repsFinal = repsRaw.isEmpty ? (slot.modality == .cardio ? "—" : "8-12") : repsRaw
        return TemplateSlot(
            label: slot.label,
            targetedMuscles: targetedMuscles,
            exerciseRole: matchedExercise?.exerciseRole,
            movementPattern: matchedExercise?.movementPattern,
            defaultExerciseId: matchedExercise?.id,
            defaultRestTime: slot.restSeconds ?? 90,
            recommendedSets: min(max(1, slot.sets), 10),
            recommendedReps: repsFinal,
            cardioPrescription: slot.cardioPrescription
        )
    }

    /// Materializes templates, persists `DynamicProgramState`, and syncs the active block’s rotation into `trainingProgram`.
    @discardableResult
    func applyDynamicProgram(_ program: DynamicProgram, anchorDate: Date = Date()) -> Bool {
        let cal = Calendar.current
        let anchorStart = cal.startOfDay(for: anchorDate)
        let workoutsBeforeApply = userWorkouts
        // Ensure phase goals are present for older builders / templates that skipped normalization.
        let programWithGoals = program.blocks.contains(where: { $0.phaseGoal == nil })
            ? ProgramPhaseGoalFactory.attachingAutoGoals(to: program)
            : program
        let map = materializeDynamicProgramWorkouts(for: programWithGoals)
        let templateIds = programWithGoals.blocks.flatMap(\.weeklyTemplates).map(\.id)
        guard !templateIds.isEmpty, templateIds.allSatisfy({ map[$0] != nil }) else {
            userWorkouts = workoutsBeforeApply
            _ = saveWorkouts()
            return false
        }
        let state = DynamicProgramState(
            program: programWithGoals,
            anchorDate: anchorStart,
            materializedTemplateWorkoutIds: map
        )
        setDynamicProgramState(state)
        return true
    }

    func uniqueFlexWorkoutName(_ base: String) -> String {
        uniqueWorkoutName(base.isEmpty ? "Workout" : base)
    }

    func updateWorkout(_ workout: Workout) {
        guard let idx = userWorkouts.firstIndex(where: { $0.id == workout.id }) else { return }
        userWorkouts[idx] = workout
        saveWorkouts()
    }

    /// Copy for an in-progress session: new ids when the library workout has flexible rows.
    func sessionInstance(from library: Workout, applyBlockProgression: Bool = true) -> Workout {
        let instance = workoutStore.sessionInstance(from: library, globalExercises: globalExercises)
        guard applyBlockProgression else { return instance }
        return CardioPeriodization.applyProgression(to: instance, blockContext: activeBlockContext())
    }

    func planLabel(for ref: WorkoutPlanRef) -> String {
        userWorkouts.first(where: { $0.id == ref.libraryWorkoutId })?.name ?? "Missing workout"
    }

    /// Plan assignment shown on the calendar for `date`: frozen history before today (after rotation changes), else live engine resolution.
    /// Past days without a snapshot are unscheduled so the engine does not invent a split backward before you have any training history.
    func resolvedScheduleDay(for date: Date, calendar: Calendar = .current) -> ResolvedScheduleDay {
        let cal = calendar
        let todayStart = cal.startOfDay(for: Date())
        let dateStart = cal.startOfDay(for: date)
        if dateStart < todayStart {
            let key = TrainingProgramState.dayKey(for: date, calendar: cal)
            if let overridden = trainingProgram.resolvedPastDayOverride(dayKey: key) {
                return overridden
            }
            if let frozen = trainingProgram.frozenCalendarDays[key] {
                return frozen.asResolved()
            }
            return .unscheduled
        }

        let engine = TrainingScheduleEngine(calendar: cal)
        if let overridden = engine.resolveOverriddenDay(date: date, program: trainingProgram) {
            return overridden
        }

        if let dyn = dynamicProgramState {
            let pe = PeriodizationEngine(calendar: cal)
            let rd = pe.resolvedTemplateDay(on: date, state: dyn)
            if cal.isDate(dateStart, inSameDayAs: todayStart) {
                postDynamicProgramBlockTransitionIfNeeded(engine: pe, state: dyn, calendar: cal)
            }
            switch rd {
            case .rest:
                return .rest
            case .unscheduled:
                return .unscheduled
            case .training(let template), .flex(let template):
                if let wid = dyn.materializedTemplateWorkoutIds[template.id] {
                    return .workout(.workout(wid))
                }
                return .unscheduled
            }
        }

        return engine.defaultPlan(for: date, program: trainingProgram)
    }

    /// Block metadata for the given calendar day when a dynamic program is active (training day only).
    func activeBlockContext(on date: Date = Date(), calendar: Calendar = .current) -> BlockContext? {
        guard let state = dynamicProgramState else { return nil }
        return PeriodizationEngine(calendar: calendar).blockContext(on: date, state: state)
    }

    /// Completed vs planned **training sessions** in the active block through today (for Home progress UI).
    func dynamicProgramBlockSessionProgress(calendar: Calendar = .current) -> (completed: Int, planned: Int)? {
        guard let state = dynamicProgramState else { return nil }
        let cal = calendar
        let engine = PeriodizationEngine(calendar: cal)
        let today = cal.startOfDay(for: Date())
        guard let placement = engine.blockPlacement(on: today, state: state) else { return nil }
        let blockStart = engine.blockStartDate(blockIndex: placement.index, state: state)
        let blockEnd = min(engine.blockEndDate(blockIndex: placement.index, state: state), today)
        var completed = 0
        var planned = 0
        var walk = blockStart
        while walk <= blockEnd {
            let resolved = engine.resolvedTemplateDay(on: walk, state: state)
            switch resolved {
            case .training, .flex:
                planned += 1
                if primaryCompletedSession(on: walk, calendar: cal) != nil {
                    completed += 1
                }
            case .rest, .unscheduled:
                break
            }
            guard let nx = cal.date(byAdding: .day, value: 1, to: walk) else { break }
            walk = nx
        }
        return (completed, max(1, planned))
    }

    /// Calendar-week process-goal scorecard for the active dynamic program.
    func programGoalScorecard(
        forWeekContaining date: Date = Date(),
        calendar: Calendar = .current
    ) -> WeekGoalScorecard? {
        guard let state = dynamicProgramStateWithGoalsIfNeeded() else { return nil }
        return ProgramGoalProgressEngine(calendar: calendar).scorecard(
            forWeekContaining: date,
            state: state,
            completedSessions: completedSessions
        )
    }

    /// Phase rollup for the block owning today (or a specific block).
    func currentPhaseGoalProgress(calendar: Calendar = .current) -> PhaseGoalProgress? {
        guard let state = dynamicProgramStateWithGoalsIfNeeded() else { return nil }
        let engine = PeriodizationEngine(calendar: calendar)
        let today = calendar.startOfDay(for: Date())
        guard let placement = engine.blockPlacement(on: today, state: state) else { return nil }
        return ProgramGoalProgressEngine(calendar: calendar).phaseProgress(
            for: placement.block.id,
            state: state,
            completedSessions: completedSessions
        )
    }

    /// Planned sessions this calendar week for the active dynamic program (busy-adjusted).
    func dynamicProgramPlannedSessionsThisWeek(
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> Int? {
        guard let card = programGoalScorecard(forWeekContaining: referenceDate, calendar: calendar) else {
            return nil
        }
        guard let sessions = card.metrics.first(where: { $0.kind == .sessionsPerWeek }) else { return nil }
        let planned = Int(sessions.planned.rounded())
        return planned > 0 ? planned : nil
    }

    /// Ensures legacy programs without `phaseGoal` still score with synthesized targets (read-path only).
    /// Does not persist — callers that display the program graph should use this for UI consistency.
    func dynamicProgramStateWithGoalsIfNeeded() -> DynamicProgramState? {
        guard var state = dynamicProgramState else { return nil }
        if state.program.blocks.contains(where: { $0.phaseGoal == nil }) {
            state.program = ProgramPhaseGoalFactory.attachingAutoGoals(to: state.program)
        }
        return state
    }

    /// Most recent completed session whose end (or start) falls on this local calendar day.
    func primaryCompletedSession(on date: Date, calendar: Calendar = .current) -> WorkoutSession? {
        let cal = calendar
        let key = TrainingProgramState.dayKey(for: date, calendar: cal)
        return completedSessions
            .filter(\.isCompleted)
            .filter { sessionDayKey($0, calendar: cal) == key }
            .max(by: { ($0.endTime ?? $0.startTime) < ($1.endTime ?? $1.startTime) })
    }

    private func sessionDayKey(_ session: WorkoutSession, calendar: Calendar) -> String {
        let t = session.endTime ?? session.startTime
        return TrainingProgramState.dayKey(for: t, calendar: calendar)
    }

    /// For each local day strictly before today, records the current full resolution (including overrides) if not already frozen — so later split changes do not rewrite that day.
    /// Only days on or after the first completed workout are filled (or just yesterday when there are no logs) so we do not snapshot a fake cycle before you trained.
    private func mergeFrozenPastDays(from oldProgram: TrainingProgramState, into frozen: inout [String: FrozenPlanDay], calendar: Calendar = .current) {
        let engine = TrainingScheduleEngine(calendar: calendar)
        let todayStart = calendar.startOfDay(for: Date())
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart) else { return }

        let walkFrom: Date
        if let oldestLog = completedSessions.filter(\.isCompleted).map({ calendar.startOfDay(for: $0.endTime ?? $0.startTime) }).min() {
            walkFrom = oldestLog
        } else {
            walkFrom = yesterday
        }

        var walk = walkFrom
        if let cap = calendar.date(byAdding: .year, value: -3, to: todayStart) {
            let capStart = calendar.startOfDay(for: cap)
            if walk < capStart { walk = capStart }
        }
        if walk > yesterday { return }

        while walk <= yesterday {
            let key = TrainingProgramState.dayKey(for: walk, calendar: calendar)
            if frozen[key] == nil {
                let r = engine.resolve(date: walk, program: oldProgram)
                frozen[key] = FrozenPlanDay(resolved: r)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: walk) else { break }
            walk = next
        }
    }

    /// Drops frozen snapshots that predate any training evidence (or, with no logs, anything before yesterday) so older app versions cannot leave years of invented plan cells.
    private func pruneStaleFrozenCalendarDays(calendar: Calendar = .current) {
        let cal = calendar
        let todayStart = cal.startOfDay(for: Date())
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: todayStart) else { return }

        var p = trainingProgram
        let floorKey: String
        if let oldest = completedSessions.filter(\.isCompleted).map({ cal.startOfDay(for: $0.endTime ?? $0.startTime) }).min() {
            floorKey = TrainingProgramState.dayKey(for: oldest, calendar: cal)
        } else {
            floorKey = TrainingProgramState.dayKey(for: yesterday, calendar: cal)
        }

        let filtered = p.frozenCalendarDays.filter { $0.key >= floorKey }
        guard filtered.count != p.frozenCalendarDays.count else { return }
        p.frozenCalendarDays = filtered
        trainingProgram = p
        saveTrainingProgram()
    }

    private func applyTrainingProgramAfterFreezingPast(_ newProgram: TrainingProgramState) {
        var merged = newProgram
        mergeFrozenPastDays(from: trainingProgram, into: &merged.frozenCalendarDays, calendar: .current)
        trainingProgram = merged
        saveTrainingProgram()
    }

    /// Snapshots the previous local calendar day's plan (if not already frozen) using the current program. Call after the calendar day advances or on launch so "today" from yesterday does not remap when the split changes overnight.
    func freezeYesterdayPlanAssignmentIfNeeded(calendar: Calendar = .current) {
        guard completedSessions.contains(where: \.isCompleted) else { return }
        let cal = calendar
        let todayStart = cal.startOfDay(for: Date())
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: todayStart) else { return }
        let key = TrainingProgramState.dayKey(for: yesterday, calendar: cal)
        var p = trainingProgram
        guard p.frozenCalendarDays[key] == nil else { return }
        let r = TrainingScheduleEngine(calendar: cal).resolve(date: yesterday, program: p)
        p.frozenCalendarDays[key] = FrozenPlanDay(resolved: r)
        trainingProgram = p
        saveTrainingProgram()
    }

    // MARK: - Global exercises

    @discardableResult
    func addNewExercise(name: String, description: String, muscles: [MuscleGroup]) -> Exercise {
        exerciseLibraryService.addNewExercise(
            name: name,
            description: description,
            muscles: muscles,
            into: &globalExercises
        )
    }

    @discardableResult
    func addNewCardioExercise(
        name: String,
        description: String,
        modality: ExerciseModality,
        metadata: CardioExerciseMetadata
    ) -> Exercise {
        exerciseLibraryService.addNewCardioExercise(
            name: name,
            description: description,
            modality: modality,
            metadata: metadata,
            into: &globalExercises
        )
    }

    func updateExercise(_ exercise: Exercise) {
        guard exerciseLibraryService.updateExercise(exercise, in: &globalExercises) else { return }
        let snap = ExerciseSnapshot(from: exercise)
        for i in userWorkouts.indices {
            for j in userWorkouts[i].exercises.indices {
                guard userWorkouts[i].exercises[j].exerciseId == exercise.id else { continue }
                switch userWorkouts[i].exercises[j].resolution {
                case .concrete:
                    userWorkouts[i].exercises[j].resolution = .concrete(snap)
                case .flexible(var b):
                    b.defaultExerciseId = exercise.id
                    if b.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        b.label = exercise.name
                    }
                    b.targetedMuscles = exercise.targetedMuscles
                    b.exerciseRole = exercise.exerciseRole
                    b.movementPattern = exercise.movementPattern
                    userWorkouts[i].exercises[j].resolution = .flexible(b)
                }
            }
        }
        saveExercises()
        saveWorkouts()
    }

    func deleteGlobalExercise(_ exercise: Exercise) {
        clearLocalExerciseDisplayName(for: exercise.id)
        exerciseLibraryService.removeGlobalExercise(exercise, from: &globalExercises)
        for i in userWorkouts.indices {
            var removedRowIds: [UUID] = []
            var newList: [WorkoutExercise] = []
            for var we in userWorkouts[i].exercises {
                if case .concrete(let s) = we.resolution, s.exerciseId == exercise.id {
                    removedRowIds.append(we.id)
                    continue
                }
                if case .flexible(var b) = we.resolution, b.defaultExerciseId == exercise.id {
                    b.defaultExerciseId = nil
                    we.resolution = .flexible(b)
                }
                newList.append(we)
            }
            userWorkouts[i].exercises = newList
            for rid in removedRowIds {
                userWorkouts[i].templateSlotIdByWorkoutExerciseId.removeValue(forKey: rid)
            }
        }
        saveExercises()
        saveWorkouts()
    }

    @discardableResult
    func saveExercises() -> Bool {
        exerciseLibraryService.saveExercises(globalExercises)
    }

    // MARK: - Local exercise display names

    func resolvedDisplayName(for exercise: Exercise) -> String {
        exerciseLibraryService.resolvedDisplayName(
            for: exercise,
            globalExercises: globalExercises,
            localNames: exerciseLocalDisplayNames
        )
    }

    func displayName(for snapshot: ExerciseSnapshot) -> String {
        exerciseLibraryService.displayName(
            for: snapshot,
            globalExercises: globalExercises,
            localNames: exerciseLocalDisplayNames
        )
    }

    func resolveExercise(for snapshot: ExerciseSnapshot) -> Exercise? {
        exerciseLibraryService.resolveExercise(for: snapshot, in: globalExercises)
    }

    func displayName(for we: WorkoutExercise) -> String {
        exerciseLibraryService.displayName(
            for: we,
            globalExercises: globalExercises,
            localNames: exerciseLocalDisplayNames
        )
    }

    func hasLocalDisplayName(for exerciseId: UUID) -> Bool {
        exerciseLibraryService.hasLocalDisplayName(for: exerciseId, in: exerciseLocalDisplayNames)
    }

    func setLocalExerciseDisplayName(for exerciseId: UUID, customName: String?) {
        exerciseLibraryService.setLocalExerciseDisplayName(
            for: exerciseId,
            customName: customName,
            globalExercises: globalExercises,
            localNames: &exerciseLocalDisplayNames
        )
    }

    func clearLocalExerciseDisplayName(for exerciseId: UUID) {
        exerciseLibraryService.clearLocalExerciseDisplayName(
            for: exerciseId,
            localNames: &exerciseLocalDisplayNames
        )
    }

    private func saveExerciseLocalDisplayNames() {
        exerciseLibraryService.saveDisplayNames(exerciseLocalDisplayNames)
    }

    // MARK: - Exercise library seeding

    private func migrateLegacyCustomExercises() {
        exerciseLibraryService.migrateLegacyCustomExercises(in: &globalExercises)
    }

    /// One-time backfill of default setup options (grip, attachment, foot position) onto
    /// bundled machines. Only fills empty option lists, so user edits survive.
    func seedExerciseSetupOptionsIfNeeded() {
        exerciseLibraryService.seedExerciseSetupOptionsIfNeeded(in: &globalExercises)
    }

    /// Idempotent merge of bundled cardio catalog by stable seed UUIDs.
    func preloadCardioExerciseLibraryIfNeeded() {
        exerciseLibraryService.preloadCardioExerciseLibraryIfNeeded(in: &globalExercises)
    }

    private func preloadFullExerciseLibrary() {
        exerciseLibraryService.preloadFullExerciseLibrary(into: &globalExercises)
    }

    /// Adds newly bundled strength rows for existing libraries without touching custom exercises.
    private func mergeBuiltInStrengthExerciseLibraryIfNeeded() {
        exerciseLibraryService.mergeBuiltInStrengthExerciseLibraryIfNeeded(in: &globalExercises)
    }

    private func backfillStrengthExerciseMetadataIfNeeded() {
        exerciseLibraryService.backfillStrengthExerciseMetadataIfNeeded(in: &globalExercises)
    }

    // MARK: - Sessions

    func refreshCompletedSessions() {
        completedSessions = sessionStore.loadSessions()
        reconcileSkippedCycleTrainingDays()
    }

    func appendCompletedSession(_ session: WorkoutSession) {
        var session = session
        if session.endTime != nil {
            session.clearRepeatPrefillTemplates()
        }
        if let existingIndex = completedSessions.firstIndex(where: { $0.id == session.id }) {
            completedSessions[existingIndex] = session
        } else {
            completedSessions.append(session)
        }
        if !sessionStore.upsertSession(session) {
            persistenceFailureReporter.report("Could not save workout history. This session may be missing after you quit the app.")
        }
        reconcileSkippedCycleTrainingDays()
    }

    /// Template for a new live session from a **completed** session (library + flexible slots when possible).
    func workoutForNewSession(fromCompleted session: WorkoutSession) -> Workout {
        if let library = userWorkouts.first(where: { $0.id == session.workout.id }) {
            return library.hasFlexibleSlots ? sessionInstance(from: library) : library
        }
        return session.workout
    }

    /// Most recent completed session today for this library workout (plan ref or legacy same workout id).
    func mostRecentCompletedSessionToday(forLibraryWorkoutId libraryWorkoutId: UUID, referenceDate: Date = Date(), calendar: Calendar = .current) -> WorkoutSession? {
        let planRef = WorkoutPlanRef.workout(libraryWorkoutId)
        let candidates = completedSessions.filter { session in
            guard let end = session.endTime, calendar.isDate(end, inSameDayAs: referenceDate) else { return false }
            if session.sessionPlanOrigin == planRef { return true }
            if session.sessionPlanOrigin == nil, session.workout.id == libraryWorkoutId { return true }
            return false
        }
        return candidates.max(by: { ($0.endTime ?? $0.startTime) < ($1.endTime ?? $1.startTime) })
    }

    /// Removes a completed session from history and persists. Returns false if save failed (state rolled back).
    @discardableResult
    func deleteCompletedSession(id: UUID) -> Bool {
        let previous = completedSessions
        completedSessions.removeAll { $0.id == id }
        guard sessionStore.saveSessions(completedSessions) else {
            completedSessions = previous
            return false
        }
        reconcileSkippedCycleTrainingDays()
        return true
    }

    /// Re-inserts a session removed by `deleteCompletedSession` (e.g. Undo).
    @discardableResult
    func restoreCompletedSession(_ session: WorkoutSession) -> Bool {
        guard !completedSessions.contains(where: { $0.id == session.id }) else { return true }
        var next = completedSessions
        next.append(session)
        next.sort { ($0.endTime ?? .distantPast) > ($1.endTime ?? .distantPast) }
        let previous = completedSessions
        completedSessions = next
        guard sessionStore.saveSessions(completedSessions) else {
            completedSessions = previous
            return false
        }
        reconcileSkippedCycleTrainingDays()
        return true
    }

    @discardableResult
    func saveSessions() -> Bool {
        let ok = sessionStore.saveSessions(completedSessions)
        if ok {
            reconcileSkippedCycleTrainingDays()
        } else {
            persistenceFailureReporter.report("Could not save workout history.")
        }
        return ok
    }

    func syncSessionToHealthIfEnabled(_ session: WorkoutSession) {
        Task {
            await healthSyncService.writeWorkoutIfAuthorized(session: session, exercises: globalExercises)
            await MainActor.run {
                healthSyncStatusMessage = healthSyncService.statusMessage
            }
        }
    }

    // MARK: - Week summary / analytics

    typealias WeekAtAGlance = WorkoutAnalyticsCalculator.WeekAtAGlance
    typealias WeeklyRecapSummary = WorkoutAnalyticsCalculator.WeeklyRecapSummary

    var workoutsThisWeek: Int {
        WorkoutAnalyticsCalculator.workoutsThisWeek(completedSessions: completedSessions)
    }

    /// Hard sets in the last 72 hours and a typical 72h baseline for readiness scoring.
    /// Uses `LoggedSet.countsTowardVolumeTotals` (working / drop / failure / AMRAP with reps; excludes warm-up, timed holds, and cardio).
    func trainingLoadMetrics(now: Date = Date()) -> (recentHardSets: Int, typicalHardSets72h: Double) {
        WorkoutAnalyticsCalculator.trainingLoadMetrics(completedSessions: completedSessions, now: now)
    }

    /// Morning readiness training load: completed sessions that ended before `dayStart`.
    /// Today's finished work feeds tomorrow's score. Cold-start history blends toward an 18-set 72h prior.
    func trainingLoadMetrics(
        forMorningOf day: Date = Date(),
        calendar: Calendar = .current
    ) -> (recentHardSets: Int, typicalHardSets72h: Double) {
        WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: completedSessions,
            forMorningOf: day,
            calendar: calendar
        )
    }

    /// Earliest `startTime` of today's completed sessions, plus the in-progress session when present.
    /// Only starts in `[dayStart, now)` are considered.
    func firstWorkoutStart(
        on day: Date,
        calendar: Calendar = .current,
        now: Date = Date(),
        activeSessionStart: Date? = nil
    ) -> Date? {
        WorkoutAnalyticsCalculator.firstWorkoutStart(
            completedSessions: completedSessions,
            on: day,
            calendar: calendar,
            now: now,
            activeSessionStart: activeSessionStart,
            persistedActiveSessionStart: sessionStore.loadActiveSession()?.startTime
        )
    }

    func weekAtAGlance(referenceDate: Date = Date(), calendar: Calendar = .current) -> WeekAtAGlance {
        WorkoutAnalyticsCalculator.weekAtAGlance(
            completedSessions: completedSessions,
            weeklyGoal: resolvedWeeklySessionGoal(referenceDate: referenceDate, calendar: calendar),
            creditedSessionsThisWeek: dynamicProgramCompletedSessionsThisWeek(
                referenceDate: referenceDate,
                calendar: calendar
            ),
            referenceDate: referenceDate,
            calendar: calendar
        )
    }

    /// Session goal for the week strip / recap.
    /// Prefer the active dynamic program’s busy-adjusted planned sessions; fall back to the legacy cycle
    /// only when no dynamic program is active. A fully busy week (0 planned) must not resurrect the
    /// nominal `sessionsPerWeek` target.
    private func resolvedWeeklySessionGoal(referenceDate: Date, calendar: Calendar) -> Int? {
        WorkoutAnalyticsCalculator.resolvedWeeklySessionGoal(
            scorecard: programGoalScorecard(forWeekContaining: referenceDate, calendar: calendar),
            trainingProgram: trainingProgram
        )
    }

    /// Completed sessions credited toward this week’s dynamic-program session goal, if any.
    private func dynamicProgramCompletedSessionsThisWeek(
        referenceDate: Date,
        calendar: Calendar
    ) -> Int? {
        WorkoutAnalyticsCalculator.dynamicProgramCompletedSessionsThisWeek(
            scorecard: programGoalScorecard(forWeekContaining: referenceDate, calendar: calendar)
        )
    }

    /// Most recent completion date for sessions tied to a library workout id.
    func lastCompletedDate(forLibraryWorkoutId libraryId: UUID) -> Date? {
        WorkoutAnalyticsCalculator.lastCompletedDate(
            completedSessions: completedSessions,
            forLibraryWorkoutId: libraryId
        )
    }

    /// Unique library workout ids from recent completed sessions, most recent first.
    func recentCompletedLibraryWorkoutIds(limit: Int = 4) -> [UUID] {
        WorkoutAnalyticsCalculator.recentCompletedLibraryWorkoutIds(
            completedSessions: completedSessions,
            limit: limit
        )
    }

    func weeklyRecapSummary(referenceDate: Date = Date(), calendar: Calendar = .current) -> WeeklyRecapSummary? {
        WorkoutAnalyticsCalculator.weeklyRecapSummary(
            completedSessions: completedSessions,
            weeklyGoal: resolvedWeeklySessionGoal(referenceDate: referenceDate, calendar: calendar),
            creditedSessionsThisWeek: dynamicProgramCompletedSessionsThisWeek(
                referenceDate: referenceDate,
                calendar: calendar
            ),
            referenceDate: referenceDate,
            calendar: calendar
        )
    }

    // MARK: - Exercise CRUD on workouts

    /// Removes a row and returns a snapshot for Undo. Returns `nil` if nothing was removed.
    @discardableResult
    func deleteExerciseReturningSnapshot(from workout: Workout, exerciseId: UUID) -> WorkoutExerciseDeletionSnapshot? {
        var workouts = userWorkouts
        let snapshot = workoutLibraryService.deleteExerciseReturningSnapshot(
            from: workout,
            exerciseId: exerciseId,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
        return snapshot
    }

    func restoreWorkoutExercise(_ snapshot: WorkoutExerciseDeletionSnapshot) {
        var workouts = userWorkouts
        workoutLibraryService.restoreWorkoutExercise(
            snapshot,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    func deleteExercise(from workout: Workout, exerciseId: UUID) {
        var workouts = userWorkouts
        workoutLibraryService.deleteExercise(
            from: workout,
            exerciseId: exerciseId,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    @discardableResult
    func moveExercise(in workout: Workout, from source: IndexSet, to destination: Int) -> Bool {
        var workouts = userWorkouts
        let didMove = workoutLibraryService.moveExercise(
            in: workout,
            from: source,
            to: destination,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
        return didMove
    }

    @discardableResult
    func addExercise(
        to workout: Workout,
        exercise: Exercise,
        recommendedSets: Int,
        recommendedReps: String,
        configurationFields: [String],
        recommendedConfigBySet: [[String: String]]
    ) -> WorkoutExercise? {
        var workouts = userWorkouts
        let added = workoutLibraryService.addExercise(
            to: workout,
            exercise: exercise,
            recommendedSets: recommendedSets,
            recommendedReps: recommendedReps,
            configurationFields: configurationFields,
            recommendedConfigBySet: recommendedConfigBySet,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
        return added
    }

    @discardableResult
    func addCardioExercise(
        to workout: Workout,
        exercise: Exercise,
        prescription: CardioPrescription
    ) -> WorkoutExercise? {
        var workouts = userWorkouts
        let added = workoutLibraryService.addCardioExercise(
            to: workout,
            exercise: exercise,
            prescription: prescription,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
        return added
    }

    func updateCardioPrescription(
        workoutId: UUID,
        workoutExerciseId: UUID,
        prescription: CardioPrescription
    ) {
        var workouts = userWorkouts
        workoutLibraryService.updateCardioPrescription(
            workoutId: workoutId,
            workoutExerciseId: workoutExerciseId,
            prescription: prescription,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
        userWorkouts = workouts
    }

    // MARK: - Training program

    func saveTrainingProgram() {
        trainingProgramService.saveTrainingProgram(trainingProgram)
    }

    /// Persists `dynamicProgramState` and syncs schedule + cycle (when materialized) into `trainingProgram`.
    func saveDynamicProgramState() {
        var program = trainingProgram
        trainingProgramService.saveDynamicProgramState(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    /// Replaces the active dynamic program (or clears when `nil`).
    func setDynamicProgramState(_ state: DynamicProgramState?) {
        lastNotifiedDynamicProgramId = nil
        lastNotifiedDynamicBlockId = nil
        var program = trainingProgram
        var dynamic = dynamicProgramState
        trainingProgramService.setDynamicProgramState(
            state,
            dynamicProgramState: &dynamic,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        dynamicProgramState = dynamic
        trainingProgram = program
    }

    /// Marks a calendar day as busy for the active dynamic program (compress / shift / flex policies).
    func setDynamicProgramBusyDay(dayKey: String, isBusy: Bool, calendar: Calendar = .current) {
        var program = trainingProgram
        var dynamic = dynamicProgramState
        trainingProgramService.setDynamicProgramBusyDay(
            dayKey: dayKey,
            isBusy: isBusy,
            calendar: calendar,
            dynamicProgramState: &dynamic,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        dynamicProgramState = dynamic
        trainingProgram = program
    }

    /// Updates the active dynamic program’s display name and persists.
    func updateDynamicProgramName(_ name: String) {
        var program = trainingProgram
        var dynamic = dynamicProgramState
        trainingProgramService.updateDynamicProgramName(
            name,
            dynamicProgramState: &dynamic,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        dynamicProgramState = dynamic
        trainingProgram = program
    }

    /// Updates sessions per week and preferred weekdays on the embedded `DynamicProgram`.
    func updateDynamicProgramSchedule(sessionsPerWeek: Int, preferredWeekdays: [Int]) {
        var program = trainingProgram
        var dynamic = dynamicProgramState
        trainingProgramService.updateDynamicProgramSchedule(
            sessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: preferredWeekdays,
            dynamicProgramState: &dynamic,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        dynamicProgramState = dynamic
        trainingProgram = program
    }

    /// Updates busy-day policy on the active dynamic program.
    func updateDynamicProgramBusyDayPolicy(_ policy: BusyDayPolicy) {
        var program = trainingProgram
        var dynamic = dynamicProgramState
        trainingProgramService.updateDynamicProgramBusyDayPolicy(
            policy,
            dynamicProgramState: &dynamic,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        dynamicProgramState = dynamic
        trainingProgram = program
    }

    /// Updates the program timeline anchor (start of program in calendar terms).
    func updateDynamicProgramAnchorDate(_ date: Date, calendar: Calendar = .current) {
        var program = trainingProgram
        var dynamic = dynamicProgramState
        trainingProgramService.updateDynamicProgramAnchorDate(
            date,
            calendar: calendar,
            dynamicProgramState: &dynamic,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        dynamicProgramState = dynamic
        trainingProgram = program
    }

    /// Copies `DynamicProgram` schedule and optional materialized cycle into `trainingProgram`.
    private func syncTrainingProgramFromDynamicProgram(calendar: Calendar = .current) {
        var program = trainingProgram
        trainingProgramService.syncTrainingProgramFromDynamicProgram(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &program,
            calendar: calendar,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    /// One line for AI split builder / Coach prefill from the current training program.
    func planCycleContextLineForCoach() -> String {
        trainingProgramService.planCycleContextLineForCoach(
            trainingProgram: trainingProgram,
            planLabel: { self.planLabel(for: $0) }
        )
    }

    func applyTrainingProgramSuggestion(
        cycleWorkoutIds: [UUID],
        sessionsPerWeek: Int,
        preferredWeekdays: [Int],
        anchorDate: Date = Date()
    ) {
        var program = trainingProgram
        trainingProgramService.applyTrainingProgramSuggestion(
            cycleWorkoutIds: cycleWorkoutIds,
            sessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: preferredWeekdays,
            anchorDate: anchorDate,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    func applyTrainingProgramSuggestion(
        cycleEntries: [WorkoutPlanRef],
        sessionsPerWeek: Int,
        preferredWeekdays: [Int],
        anchorDate: Date = Date()
    ) {
        var program = trainingProgram
        trainingProgramService.applyTrainingProgramSuggestion(
            cycleEntries: cycleEntries,
            sessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: preferredWeekdays,
            anchorDate: anchorDate,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    func setTrainingCycleWorkoutIds(_ ids: [UUID]) {
        var program = trainingProgram
        trainingProgramService.setTrainingCycleWorkoutIds(
            ids,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    func setTrainingCycleEntries(_ entries: [WorkoutPlanRef]) {
        var program = trainingProgram
        trainingProgramService.setTrainingCycleEntries(
            entries,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    func setTrainingSessionsPerWeek(_ n: Int) {
        var program = trainingProgram
        trainingProgramService.setTrainingSessionsPerWeek(
            n,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    func setTrainingPreferredWeekdays(_ days: [Int]) {
        var program = trainingProgram
        trainingProgramService.setTrainingPreferredWeekdays(
            days,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    func setTrainingAnchorDate(_ date: Date) {
        var program = trainingProgram
        trainingProgramService.setTrainingAnchorDate(
            date,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    /// The workout that would land on `date` after skipping the current planned one.
    /// Nil when today is pinned by a day or week override, the rotation has a single workout, or nothing is planned.
    func rotationSkipPreview(on date: Date = Date(), calendar: Calendar = .current) -> (currentName: String, nextName: String)? {
        trainingProgramService.rotationSkipPreview(
            on: date,
            calendar: calendar,
            trainingProgram: trainingProgram,
            dynamicProgramState: dynamicProgramState,
            planLabel: { self.planLabel(for: $0) },
            resolvedScheduleDay: { self.resolvedScheduleDay(for: $0, calendar: $1) }
        )
    }

    /// Skips the planned workout on `date` by advancing the rotation one step and clearing a same-day override.
    func skipPlannedWorkoutAndAdvanceRotation(on date: Date = Date(), calendar: Calendar = .current) {
        var program = trainingProgram
        var dynamic = dynamicProgramState
        trainingProgramService.skipPlannedWorkoutAndAdvanceRotation(
            on: date,
            calendar: calendar,
            trainingProgram: &program,
            dynamicProgramState: &dynamic,
            planLabel: { self.planLabel(for: $0) },
            resolvedScheduleDay: { self.resolvedScheduleDay(for: $0, calendar: $1) },
            applyAfterFreezingPast: freezePastAndApply
        )
        dynamicProgramState = dynamic
        trainingProgram = program
    }

    /// Sets the rotation anchor to this calendar day and phase so the chosen workout is “day 1” of the cycle for future default assignments.
    func realignTrainingCycleAnchor(to date: Date, for ref: WorkoutPlanRef, calendar: Calendar = .current) {
        var program = trainingProgram
        trainingProgramService.realignTrainingCycleAnchor(
            to: date,
            for: ref,
            calendar: calendar,
            trainingProgram: &program,
            applyAfterFreezingPast: freezePastAndApply
        )
        trainingProgram = program
    }

    /// Planned workouts the user missed that have not yet been credited (including via off-day makeup).
    func outstandingMissedMakeups(calendar: Calendar = .current, limit: Int = .max) -> [OutstandingMissedMakeup] {
        trainingProgramService.outstandingMissedMakeups(
            calendar: calendar,
            limit: limit,
            dynamicProgramState: dynamicProgramState,
            userWorkouts: userWorkouts
        )
    }

    /// Marks past days where a workout was planned but nothing was logged so the rotation does not stay stuck on missed sessions.
    func reconcileSkippedCycleTrainingDays(calendar: Calendar = .current) {
        var program = trainingProgram
        var dynamic = dynamicProgramState
        trainingProgramService.reconcileSkippedCycleTrainingDays(
            calendar: calendar,
            trainingProgram: &program,
            dynamicProgramState: &dynamic,
            completedSessions: completedSessions,
            resolvedScheduleDay: { self.resolvedScheduleDay(for: $0, calendar: $1) },
            primaryCompletedSession: { self.primaryCompletedSession(on: $0, calendar: $1) },
            applyAfterFreezingPast: freezePastAndApply,
            postBlockTransitionIfNeeded: { engine, state, cal in
                self.postDynamicProgramBlockTransitionIfNeeded(engine: engine, state: state, calendar: cal)
            }
        )
        dynamicProgramState = dynamic
        trainingProgram = program
    }

    func clearTrainingDayOverride(dayKey: String) {
        var program = trainingProgram
        trainingProgramService.clearTrainingDayOverride(dayKey: dayKey, trainingProgram: &program)
        trainingProgram = program
    }

    func setTrainingDayOverride(dayKey: String, intent: ScheduleDayIntent, planRef: WorkoutPlanRef? = nil) {
        var program = trainingProgram
        trainingProgramService.setTrainingDayOverride(
            dayKey: dayKey,
            intent: intent,
            planRef: planRef,
            trainingProgram: &program
        )
        trainingProgram = program
    }

    func replaceTrainingDayOverrides(_ overrides: [String: ScheduleDayOverride]) {
        var program = trainingProgram
        trainingProgramService.replaceTrainingDayOverrides(overrides, trainingProgram: &program)
        trainingProgram = program
    }

    /// Today's stored readiness, used so Plan and Home evaluate recovery the same way.
    func storedReadinessScore(dayKey: String) -> ReadinessScore? {
        readinessStore.load(dayKey: dayKey)
    }

    func clearWeekOverride(weekKey: String) {
        var program = trainingProgram
        trainingProgramService.clearWeekOverride(weekKey: weekKey, trainingProgram: &program)
        trainingProgram = program
    }

    func setWeekDayOverride(weekKey: String, weekday: Int, intent: ScheduleDayIntent, planRef: WorkoutPlanRef? = nil) {
        var program = trainingProgram
        trainingProgramService.setWeekDayOverride(
            weekKey: weekKey,
            weekday: weekday,
            intent: intent,
            planRef: planRef,
            trainingProgram: &program
        )
        trainingProgram = program
    }

    func workoutDisplayName(forWorkoutId id: UUID) -> String {
        trainingProgramService.workoutDisplayName(forWorkoutId: id, userWorkouts: userWorkouts)
    }

    /// Freezes past plan assignments, then returns the stored program so service copies stay in sync.
    private func freezePastAndApply(
        _ newProgram: TrainingProgramState,
        current: TrainingProgramState
    ) -> TrainingProgramState {
        trainingProgram = current
        applyTrainingProgramAfterFreezingPast(newProgram)
        return trainingProgram
    }

    // MARK: - Integrations / data transfer

    @MainActor
    func setHealthSyncEnabled(_ enabled: Bool) {
        Task { @MainActor in
            let granted = await healthSyncService.setSyncEnabled(enabled)
            healthSyncEnabled = granted
            healthSyncStatusMessage = healthSyncService.statusMessage
            if enabled && !granted {
                ReviewPromptSuppressionRecorder.recordUserVisibleError()
            }
        }
    }

    func backupSnapshot() -> BackupSnapshot {
        BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: globalExercises,
            workouts: userWorkouts,
            sessions: completedSessions,
            program: trainingProgram,
            displayNames: exerciseLocalDisplayNames,
            dynamicProgram: dynamicProgramState,
            splitPresets: MigrationSnapshotExtras.splitPresets(from: splitPresetStore.loadPresets()),
            personalRecords: prStore.loadAllForBackup(),
            trainingLimitations: limitationStore.loadEnvelope(),
            consistencyLock: UserDefaultsConsistencyLockStore().loadEnvelope()
        )
    }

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

    func overwriteWithImportedSnapshot(_ snapshot: BackupSnapshot) {
        // `saveSessions` rewrites every session row, including the in-progress workout.
        let activeSession = sessionStore.loadActiveSession()
        let liveExercises = globalExercises
        let liveWorkouts = userWorkouts
        let liveDisplayNames = exerciseLocalDisplayNames
        globalExercises = snapshot.exercises
        userWorkouts = snapshot.workouts
        completedSessions = snapshot.sessions
        trainingProgram = snapshot.program
        exerciseLocalDisplayNames = Dictionary(
            uniqueKeysWithValues: snapshot.displayNames.compactMap { key, value in
                guard let id = UUID(uuidString: key) else { return nil }
                return (id, value)
            }
        )

        if let dyn = snapshot.dynamicProgram {
            dynamicProgramState = dyn
            dynamicProgramStore.saveActiveState(dyn)
            syncTrainingProgramFromDynamicProgram()
        } else {
            dynamicProgramState = nil
            dynamicProgramStore.clearActiveState()
        }

        saveExercises()
        saveWorkouts()
        saveSessions()
        if let activeSession {
            _ = sessionStore.upsertActiveSession(activeSession)
        }
        saveTrainingProgram()
        saveExerciseLocalDisplayNames()
        splitPresetStore.replaceAllFromBackup(snapshot.splitPresets)
        prStore.replaceAllFromBackup(snapshot.personalRecords)
        if let activeSession {
            reattachPreservedActiveSession(
                activeSession,
                liveExercises: liveExercises,
                liveWorkouts: liveWorkouts,
                liveDisplayNames: liveDisplayNames
            )
        }
        restoreTrainingLimitations(from: snapshot)
        restoreConsistencyLock(from: snapshot)
        reconcileSkippedCycleTrainingDays()
        publishIntentExerciseLibrary()
    }

    /// Keeps the live workout, its library rows, and PRs consistent after a snapshot overwrite.
    private func reattachPreservedActiveSession(
        _ session: WorkoutSession,
        liveExercises: [Exercise],
        liveWorkouts: [Workout],
        liveDisplayNames: [UUID: String]
    ) {
        let liveExercisesByID = Dictionary(uniqueKeysWithValues: liveExercises.map { ($0.id, $0) })
        var existingExerciseIDs = Set(globalExercises.map(\.id))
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
                globalExercises.append(live)
            } else {
                let name = session.exerciseLogs
                    .first { $0.workoutExercise.exerciseId == exerciseID }?
                    .workoutExercise.snapshot?.nameAtTimeOfLog
                    ?? workoutToKeep.exercises.first { $0.exerciseId == exerciseID }?.slotLabel
                    ?? "Exercise"
                globalExercises.append(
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
                exerciseLocalDisplayNames[exerciseID] = displayName
            }
            addedExercise = true
        }
        if addedExercise {
            _ = saveExercises()
            saveExerciseLocalDisplayNames()
        }

        if let liveWorkout = liveWorkouts.first(where: { $0.id == session.workout.id }) {
            if let index = userWorkouts.firstIndex(where: { $0.id == liveWorkout.id }) {
                userWorkouts[index] = liveWorkout
            } else {
                userWorkouts.append(liveWorkout)
            }
            _ = saveWorkouts()
        } else if let index = userWorkouts.firstIndex(where: { $0.id == session.workout.id }) {
            userWorkouts[index] = session.workout
            _ = saveWorkouts()
        } else {
            userWorkouts.append(session.workout)
            _ = saveWorkouts()
        }

        var exerciseIDsWithLiveSets = Set<UUID>()
        for log in session.exerciseLogs where !log.loggedSets.isEmpty {
            if let exerciseID = log.workoutExercise.exerciseId {
                exerciseIDsWithLiveSets.insert(exerciseID)
            }
        }
        for exerciseID in exerciseIDsWithLiveSets {
            reconcilePersonalRecords(forExerciseId: exerciseID, activeSession: session)
        }
    }

    /// Appends Hevy/Strong sessions without replacing the library, history, or programs.
    /// Re-importing the same file is a no-op for sessions already stored under the same start time and workout name.
    /// A rotating backup is written before any mutation. Program state is left untouched (no schedule reconcile).
    func mergeImportedSessions(_ sessions: [WorkoutSession]) {
        rotateBackup()

        var existingExerciseIDs = Set(globalExercises.map(\.id))
        var exercisesToAdd: [Exercise] = []
        var seenWorkoutNames = Set(userWorkouts.map { ExerciseNameResolution.normalizationKey($0.name) })
        var workoutsToAdd: [Workout] = []
        var existingSessionKeys = Set(
            completedSessions.map {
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
            globalExercises.append(contentsOf: exercisesToAdd)
            _ = saveExercises()
            publishIntentExerciseLibrary()
        }
        if !workoutsToAdd.isEmpty {
            userWorkouts.append(contentsOf: workoutsToAdd)
            _ = saveWorkouts()
        }
        if !sessionsToAdd.isEmpty {
            // `saveSessions` rewrites every session row, including the in-progress workout.
            let activeSession = sessionStore.loadActiveSession()
            completedSessions.append(contentsOf: sessionsToAdd)
            if !sessionStore.saveSessions(completedSessions) {
                persistenceFailureReporter.report("Could not save workout history.")
            }
            if let activeSession {
                _ = sessionStore.upsertActiveSession(activeSession)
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
                reconcilePersonalRecords(forExerciseId: exerciseID, activeSession: activeSession)
            }
        }
    }

    /// Publishes exercise names for App Intents / Shortcuts entity queries.
    func publishIntentExerciseLibrary() {
        let entries = globalExercises.map {
            FitLogIntentBridge.ExerciseSnapshotEntry(id: $0.id, name: resolvedDisplayName(for: $0))
        }
        FitLogIntentBridge.publishExerciseLibrary(entries)
    }

    /// Recomputes PR rows for one exercise after set delete/edit in an active or completed session.
    func reconcilePersonalRecords(forExerciseId exerciseId: UUID, activeSession: WorkoutSession?) {
        var tuples: [(set: LoggedSet, sessionId: UUID)] = []
        for session in completedSessions {
            for log in session.exerciseLogs where log.workoutExercise.exerciseId == exerciseId {
                for set in log.loggedSets {
                    tuples.append((set, session.id))
                }
            }
        }
        if let activeSession {
            for log in activeSession.exerciseLogs where log.workoutExercise.exerciseId == exerciseId {
                for set in log.loggedSets {
                    tuples.append((set, activeSession.id))
                }
            }
        }
        let name = globalExercises.first(where: { $0.id == exerciseId })?.name ?? "Exercise"
        prStore.reconcileBests(forExerciseId: exerciseId, fromSets: tuples, exerciseName: name)
    }

    @discardableResult
    func saveSplitPreset(
        name: String,
        days: [SplitBuilderEditableDay],
        sessionsPerWeek: Int,
        preferredWeekdays: [Int],
        notes: String = ""
    ) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !days.isEmpty else { return false }
        _ = splitPresetStore.savePreset(
            name: trimmed,
            notes: notes,
            sessionsPerWeek: min(max(1, sessionsPerWeek), 7),
            preferredWeekdays: preferredWeekdays.filter { (1...7).contains($0) }.sorted(),
            days: days
        )
        return true
    }

    func loadSplitPresets() -> [SDSplitPresetV2] {
        splitPresetStore.loadPresets()
    }

    func splitPresetDomain(_ preset: SDSplitPresetV2) -> (name: String, days: [SplitBuilderEditableDay], sessionsPerWeek: Int, preferredWeekdays: [Int]) {
        splitPresetStore.toDomain(preset)
    }

    @discardableResult
    func deleteSplitPreset(id: UUID) -> Bool {
        guard let preset = splitPresetStore.preset(byId: id) else { return false }
        splitPresetStore.deletePreset(preset)
        return true
    }

    /// Deletes all locally stored user data while keeping the app usable (seeded exercise library remains).
    /// Does not remove workouts previously written to Apple Health — users manage those in the Health app.
    /// - Parameter createSafetyBackup: When true (Erase all app data), writes a rotating `backup_*.json` first so accidental erase can be recovered. Account deletion must pass `false`.
    func eraseAllAppData(createSafetyBackup: Bool = true) {
        if createSafetyBackup {
            rotateBackup()
        }
        globalExercises = []
        userWorkouts = []
        completedSessions = []
        exerciseLocalDisplayNames = [:]
        trainingProgram = TrainingProgramState.empty(anchorDayKey: TrainingProgramState.dayKey(for: Date()))
        dynamicProgramState = nil
        bodyMetricEntries = []
        progressPhotoRecords = []
        lastNotifiedDynamicProgramId = nil
        lastNotifiedDynamicBlockId = nil

        _ = exerciseStore.saveExercises([])
        _ = workoutStore.saveWorkouts([])
        _ = sessionStore.saveSessions([])
        _ = programStore.saveProgram(trainingProgram)
        dynamicProgramStore.clearActiveState()
        splitPresetStore.replaceAllFromBackup([])
        prStore.replaceAllFromBackup([])
        sessionStore.clearActiveSession()
        coachChatStore.deleteAllConversations()
        try? readinessStore.deleteAllSnapshots()
        bodyMetricsStore.eraseAll()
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
        UserDefaultsEaseBackInRampStore().clear()
        UserDefaultsExerciseSkipReasonStore().clear()
        Task {
            await WeeklyRecapNotificationScheduler.cancel()
        }

        preloadFullExerciseLibrary()
        preloadCardioExerciseLibraryIfNeeded()
        publishIntentExerciseLibrary()
        NotificationCenter.default.post(name: .fitlogDidEraseUserData, object: nil)
    }

    /// Deletes rotating `backup_*.json` snapshots of user data. Migration safety files (`pre_v*`, unified-slots, etc.) are kept.
    func purgeRotatingUserBackups() {
        let dir = URL.applicationSupportDirectory.appending(path: "Backups", directoryHint: .isDirectory)
        Self.pruneRotatingBackups(in: dir, keepingNewest: 0)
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
        defaults.removeObject(forKey: UserDefaultsEaseBackInRampStore.storageKey)
        defaults.removeObject(forKey: UserDefaultsExerciseSkipReasonStore.storageKey)
        CloudAIUsageQuota.resetAll(defaults: defaults)
        FunnelAnalyticsStore.resetAll(defaults: defaults)
    }

    private func postDynamicProgramBlockTransitionIfNeeded(
        engine: PeriodizationEngine,
        state: DynamicProgramState,
        calendar: Calendar
    ) {
        guard state.program.blocks.count > 1 else { return }
        let todayStart = calendar.startOfDay(for: Date())
        guard let placement = engine.blockPlacement(on: todayStart, state: state) else { return }
        if lastNotifiedDynamicProgramId != state.program.id {
            lastNotifiedDynamicProgramId = state.program.id
            lastNotifiedDynamicBlockId = placement.block.id
            return
        }
        if let prev = lastNotifiedDynamicBlockId, prev != placement.block.id {
            lastNotifiedDynamicBlockId = placement.block.id
            NotificationCenter.default.post(
                name: .fitlogDynamicProgramBlockChanged,
                object: nil,
                userInfo: [
                    "newBlockName": placement.block.name,
                    "newBlockIndex": placement.index + 1,
                    "blockCount": state.program.blocks.count,
                ]
            )
        } else if lastNotifiedDynamicBlockId == nil {
            lastNotifiedDynamicBlockId = placement.block.id
        }
    }

    // MARK: - Body metrics & progress photos

    private func reloadBodyAndPhotosFromDisk() {
        bodyMetricEntries = bodyMetricsStore.loadMetrics()
        progressPhotoRecords = bodyMetricsStore.loadPhotoRecords()
    }

    func upsertBodyMetric(_ entry: BodyMetricEntry) {
        var list = bodyMetricEntries.filter { $0.id != entry.id }
        list.append(entry)
        bodyMetricEntries = list.sorted { $0.date > $1.date }
        bodyMetricsStore.saveMetrics(bodyMetricEntries)
    }

    func deleteBodyMetric(id: UUID) {
        bodyMetricEntries.removeAll { $0.id == id }
        bodyMetricsStore.saveMetrics(bodyMetricEntries)
    }

    func addProgressPhoto(imageData: Data, capturedAt: Date) throws {
        let id = UUID()
        let fileName = try bodyMetricsStore.savePhotoFile(id: id, imageData: imageData)
        var rec = progressPhotoRecords
        rec.append(ProgressPhotoRecord(id: id, capturedAt: capturedAt, fileName: fileName))
        progressPhotoRecords = rec.sorted { $0.capturedAt > $1.capturedAt }
        bodyMetricsStore.savePhotoRecords(progressPhotoRecords)
    }

    func deleteProgressPhoto(id: UUID) {
        guard let idx = progressPhotoRecords.firstIndex(where: { $0.id == id }) else { return }
        bodyMetricsStore.deletePhotoFile(fileName: progressPhotoRecords[idx].fileName)
        progressPhotoRecords.remove(at: idx)
        bodyMetricsStore.savePhotoRecords(progressPhotoRecords)
    }

    func progressPhotoImageData(fileName: String) -> Data? {
        try? Data(contentsOf: bodyMetricsStore.photoFileURL(fileName: fileName))
    }
}
