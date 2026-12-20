//
//  StoreContainer.swift
//  FitLog
//
//  Owns the SwiftData container, shared ModelContext, failure reporter,
//  and every persistence store used by the app façade.
//

import SwiftData

@MainActor
final class StoreContainer {
    let modelContainer: ModelContainer
    let modelContext: ModelContext
    let persistenceFailureReporter: PersistenceFailureReporter

    let workoutStore: WorkoutStore
    let sessionStore: SessionStore
    let exerciseStore: ExerciseStore
    let programStore: TrainingProgramStore
    let dynamicProgramStore: DynamicProgramStore
    let splitPresetStore: SplitPresetStore
    let prStore: PersonalRecordStore
    let coachChatStore: CoachChatStore
    let readinessStore: ReadinessStore
    let bodyMetricsStore: BodyMetricsStore

    init(
        modelContainer: ModelContainer,
        persistenceFailureReporter: PersistenceFailureReporter? = nil,
        bodyMetricsStore: BodyMetricsStore = BodyMetricsStore()
    ) {
        // Default arguments are evaluated at the call site, which may be nonisolated.
        // Create the MainActor reporter inside this initializer instead.
        let reporter = persistenceFailureReporter ?? PersistenceFailureReporter()
        let ctx = ModelContext(modelContainer)
        self.modelContainer = modelContainer
        self.modelContext = ctx
        self.persistenceFailureReporter = reporter
        self.bodyMetricsStore = bodyMetricsStore

        workoutStore = WorkoutStore(modelContext: ctx)
        sessionStore = SessionStore(modelContext: ctx)
        exerciseStore = ExerciseStore(modelContext: ctx)
        programStore = TrainingProgramStore(modelContext: ctx)
        dynamicProgramStore = DynamicProgramStore(modelContext: ctx)
        splitPresetStore = SplitPresetStore(modelContext: ctx)
        prStore = PersonalRecordStore(modelContext: ctx)
        coachChatStore = CoachChatStore(modelContext: ctx, failureReporter: reporter)
        readinessStore = ReadinessStore(modelContext: ctx)
    }
}
