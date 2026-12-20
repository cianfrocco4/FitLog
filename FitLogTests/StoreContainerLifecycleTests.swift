//
//  StoreContainerLifecycleTests.swift
//  FitLogTests
//
//  Pins StoreContainer ownership, DataManager forwarding, and restore/reset
//  container rebinding used by FitLogApp.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct StoreContainerLifecycleTests {

    @Test func storeContainer_allStoresShareOneContext_andReporter() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let reporter = PersistenceFailureReporter()
        let storeContainer = StoreContainer(
            modelContainer: container,
            persistenceFailureReporter: reporter
        )

        let saved = storeContainer.splitPresetStore.savePreset(
            name: "Shared Context Split",
            notes: "",
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 4, 6],
            days: DataManagerTestSupport.sampleSplitDays()
        )

        let verifyContext = ModelContext(container)
        let fetched = try verifyContext.fetch(FetchDescriptor<SDSplitPresetV2>())
        #expect(fetched.contains(where: { $0.presetId == saved.presetId && $0.name == "Shared Context Split" }))

        #expect(storeContainer.persistenceFailureReporter === reporter)
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.workoutStore))
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.sessionStore))
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.exerciseStore))
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.programStore))
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.dynamicProgramStore))
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.splitPresetStore))
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.prStore))
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.coachChatStore))
        #expect(storeContainer.modelContext === mirroredContext(storeContainer.readinessStore))

        let coachReporter = Mirror(reflecting: storeContainer.coachChatStore)
            .children
            .first { $0.label == "failureReporter" }?
            .value as? PersistenceFailureReporter
        #expect(coachReporter === reporter)
    }

    @Test func dataManager_forwardsStoresFromStoreContainer() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManager(modelContainer: container)

        #expect(dm.workoutStore === dm.storeContainer.workoutStore)
        #expect(dm.sessionStore === dm.storeContainer.sessionStore)
        #expect(dm.exerciseStore === dm.storeContainer.exerciseStore)
        #expect(dm.programStore === dm.storeContainer.programStore)
        #expect(dm.dynamicProgramStore === dm.storeContainer.dynamicProgramStore)
        #expect(dm.splitPresetStore === dm.storeContainer.splitPresetStore)
        #expect(dm.prStore === dm.storeContainer.prStore)
        #expect(dm.coachChatStore === dm.storeContainer.coachChatStore)
        #expect(dm.readinessStore === dm.storeContainer.readinessStore)
        #expect(dm.persistenceFailureReporter === dm.storeContainer.persistenceFailureReporter)
        #expect(dm.storeContainer.modelContainer === container)
    }

    @Test func restoreSimulation_newContainerNewDataManager_readsRestoredDataAndOldInstanceIsDetached() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        defer { DataManagerTestSupport.resetSharedBodyMetricsDisk() }

        let source = try DataManagerTestSupport.diskContainer()
        defer { DataManagerTestSupport.removeItem(at: source.directory) }
        let restored = try DataManagerTestSupport.diskContainer()
        defer { DataManagerTestSupport.removeItem(at: restored.directory) }

        let oldDM = DataManager(modelContainer: source.container)
        let workoutId = oldDM.createWorkout(name: "Restore Push")
        #expect(oldDM.saveSplitPreset(
            name: "Restore Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 4]
        ))
        let snapshot = oldDM.backupSnapshot()

        let diskCtx = ModelContext(restored.container)
        try V2MigrationDecoder.decode(snapshot: snapshot, into: diskCtx)
        try diskCtx.save()

        let newDM = DataManager(modelContainer: restored.container)
        #expect(newDM.userWorkouts.contains(where: { $0.id == workoutId && $0.name == "Restore Push" }))
        #expect(newDM.loadSplitPresets().contains(where: { $0.name == "Restore Split" }))
        #expect(oldDM.storeContainer !== newDM.storeContainer)
        #expect(oldDM.storeContainer.modelContainer !== newDM.storeContainer.modelContainer)

        _ = oldDM.createWorkout(name: "Only On Old Container")
        #expect(oldDM.userWorkouts.contains(where: { $0.name == "Only On Old Container" }))
        #expect(!newDM.userWorkouts.contains(where: { $0.name == "Only On Old Container" }))

        let reloadedNew = DataManager(modelContainer: restored.container)
        #expect(reloadedNew.userWorkouts.contains(where: { $0.id == workoutId }))
        #expect(!reloadedNew.userWorkouts.contains(where: { $0.name == "Only On Old Container" }))
        #expect(reloadedNew.loadSplitPresets().contains(where: { $0.name == "Restore Split" }))
    }

    @Test func resetSimulation_freshContainer_yieldsSeededEmptyDataManager() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        defer { DataManagerTestSupport.resetSharedBodyMetricsDisk() }

        let original = try DataManagerTestSupport.inMemoryContainer()
        let oldDM = DataManager(modelContainer: original)
        let workoutId = oldDM.createWorkout(name: "Reset Push")
        #expect(oldDM.saveSplitPreset(
            name: "Reset Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [1]
        ))
        oldDM.appendCompletedSession(
            DataManagerTestSupport.completedSession(
                workout: Workout(id: workoutId, name: "Reset Push", exercises: []),
                startTime: Date(timeIntervalSince1970: 1_800_000_000)
            )
        )
        #expect(!oldDM.userWorkouts.isEmpty)
        #expect(!oldDM.loadSplitPresets().isEmpty)

        let freshContainer = try DataManagerTestSupport.inMemoryContainer()
        let freshDM = DataManager(modelContainer: freshContainer)

        #expect(!freshDM.globalExercises.isEmpty)
        #expect(freshDM.userWorkouts.isEmpty)
        #expect(freshDM.completedSessions.isEmpty)
        #expect(freshDM.dynamicProgramState == nil)
        #expect(freshDM.trainingProgram.cycleEntries.isEmpty)
        #expect(freshDM.loadSplitPresets().isEmpty)
        #expect(freshDM.prStore.loadAllForBackup().isEmpty)
        #expect(oldDM.storeContainer !== freshDM.storeContainer)
        #expect(oldDM.userWorkouts.contains(where: { $0.id == workoutId }))
    }

    @Test func initWithStoreContainer_equalsInitWithModelContainer() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()

        let viaModelContainer = DataManager(modelContainer: container)
        let injected = StoreContainer(modelContainer: container)
        let viaStoreContainer = DataManager(storeContainer: injected)

        #expect(viaStoreContainer.storeContainer === injected)
        #expect(viaStoreContainer.workoutStore === injected.workoutStore)
        #expect(viaStoreContainer.splitPresetStore === injected.splitPresetStore)
        #expect(viaStoreContainer.persistenceFailureReporter === injected.persistenceFailureReporter)

        #expect(viaModelContainer.userWorkouts.isEmpty)
        #expect(viaStoreContainer.userWorkouts.isEmpty)
        #expect(viaModelContainer.completedSessions.isEmpty)
        #expect(viaStoreContainer.completedSessions.isEmpty)
        #expect(viaModelContainer.dynamicProgramState == nil)
        #expect(viaStoreContainer.dynamicProgramState == nil)
        #expect(!viaModelContainer.globalExercises.isEmpty)
        #expect(viaModelContainer.globalExercises.count == viaStoreContainer.globalExercises.count)
        #expect(Set(viaModelContainer.globalExercises.map(\.id)) == Set(viaStoreContainer.globalExercises.map(\.id)))
        #expect(viaModelContainer.loadSplitPresets().isEmpty)
        #expect(viaStoreContainer.loadSplitPresets().isEmpty)
        #expect(viaModelContainer.trainingProgram.sessionsPerWeek == viaStoreContainer.trainingProgram.sessionsPerWeek)
    }
}

@MainActor
private func mirroredContext(_ store: Any) -> ModelContext? {
    Mirror(reflecting: store)
        .children
        .first { $0.label == "modelContext" }?
        .value as? ModelContext
}
