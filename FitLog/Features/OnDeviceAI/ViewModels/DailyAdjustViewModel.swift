//
//  DailyAdjustViewModel.swift
//  FitLog
//

import Foundation
import Observation

@Observable @MainActor
final class DailyAdjustViewModel {
    var userNote = ""
    var isLoading = false
    var proposal: DailyAdjustmentProposal?
    var applyResultMessage: String?
    var errorMessage: String?
    var showPaywall = false

    private let router: AIRoutingService

    init(router: AIRoutingService? = nil) {
        // Default args are evaluated in a nonisolated context; resolve `.shared` in the @MainActor body.
        self.router = router ?? .shared
    }

    var availabilityNote: String? {
        router.availabilityBannerText
    }

    func buildContext(
        dataVM: DataManager,
        readinessScore: ReadinessScore?,
        plannedWorkout: Workout?,
        now: Date = Date(),
        calendar: Calendar = .current,
        activeLimitations: [TrainingLimitation] = []
    ) -> DailyAdjustContextPack {
        let dayKey = TrainingProgramState.dayKey(for: now, calendar: calendar)
        let detail: String = {
            guard let plannedWorkout else { return "No workout scheduled" }
            let names = plannedWorkout.exercises.prefix(8).map { dataVM.displayName(for: $0) }.joined(separator: ", ")
            return "\(plannedWorkout.exercises.count) exercises: \(names)"
        }()
        let morningOf = calendar.startOfDay(for: now)
        let load = dataVM.trainingLoadMetrics(forMorningOf: morningOf, calendar: calendar)
        let loadSummary = "72h hard sets before today \(load.recentHardSets); typical 72h \(Int(load.typicalHardSets72h.rounded()))"
        let todaySessions = dataVM.completedSessions.filter {
            guard let end = $0.endTime else { return false }
            return end >= morningOf && end <= now
        }
        let todayHardSets = todaySessions.flatMap(\.exerciseLogs).flatMap(\.loggedSets)
            .filter(\.countsTowardVolumeTotals).count
        let scoreValue: Int? = {
            guard let readinessScore else { return nil }
            if readinessScore.score == 0, readinessScore.components.isEmpty { return nil }
            return readinessScore.score
        }()
        return DailyAdjustContextPack(
            dayKey: dayKey,
            readinessScore: scoreValue,
            readinessSummary: readinessScore?.summary ?? "No readiness score yet",
            plannedWorkoutName: plannedWorkout?.name ?? "Unscheduled",
            plannedWorkoutDetail: detail,
            recentLoadSummary: loadSummary,
            userNote: userNote.trimmingCharacters(in: .whitespacesAndNewlines),
            hasDynamicProgram: dataVM.dynamicProgramState != nil,
            readinessComponentCount: readinessScore?.components.count ?? 0,
            busyDayPolicy: dataVM.dynamicProgramState?.program.busyDayPolicy,
            trainedTodaySessionCount: todaySessions.count,
            trainedTodayHardSets: todayHardSets,
            activeLimitationsSummary: LimitationSummaryFormatter.activeLimitationsSummary(activeLimitations),
            flaggedPlannedExercises: flaggedPlannedExercises(
                plannedWorkout: plannedWorkout,
                limitations: activeLimitations,
                displayName: { dataVM.displayName(for: $0) },
                resolveExercise: { row in
                    if let snapshot = row.snapshot {
                        return dataVM.resolveExercise(for: snapshot)
                    }
                    if let exerciseId = row.exerciseId {
                        return dataVM.globalExercises.first { $0.id == exerciseId }
                    }
                    return nil
                }
            )
        )
    }

    private func flaggedPlannedExercises(
        plannedWorkout: Workout?,
        limitations: [TrainingLimitation],
        displayName: (WorkoutExercise) -> String,
        resolveExercise: (WorkoutExercise) -> Exercise?
    ) -> [FlaggedPlannedExercise] {
        guard let plannedWorkout, !limitations.isEmpty else { return [] }
        var occurrenceByExercise: [UUID: Int] = [:]
        return plannedWorkout.exercises.compactMap { row in
            let name = displayName(row)
            let exercise = resolveExercise(row)
            guard let exercise else { return nil }
            let occurrence = occurrenceByExercise[exercise.id, default: 0]
            occurrenceByExercise[exercise.id] = occurrence + 1
            switch LimitationExerciseMatcher.match(
                exercise: exercise,
                displayName: name,
                limitations: limitations
            ) {
            case .none:
                return nil
            case .avoid(let regions):
                return FlaggedPlannedExercise(
                    name: name,
                    mode: .avoid,
                    regions: regions,
                    exerciseId: exercise.id,
                    occurrenceIndex: occurrence
                )
            case .modifyCapLoad(let regions):
                return FlaggedPlannedExercise(
                    name: name,
                    mode: .modifyCapLoad,
                    regions: regions,
                    exerciseId: exercise.id,
                    occurrenceIndex: occurrence
                )
            }
        }
    }

    func generate(
        dataVM: DataManager,
        aiService: AIService,
        entitlementStore: EntitlementStore,
        readinessScore: ReadinessScore?,
        plannedWorkout: Workout?,
        activeLimitations: [TrainingLimitation] = []
    ) async {
        guard entitlementStore.hasAccess(to: .aiCoach) else {
            showPaywall = true
            AnalyticsService.shared.track(.aiBlockedByPaywall, properties: ["feature": "daily_adjust"])
            return
        }
        isLoading = true
        errorMessage = nil
        applyResultMessage = nil
        defer { isLoading = false }
        let context = buildContext(
            dataVM: dataVM,
            readinessScore: readinessScore,
            plannedWorkout: plannedWorkout,
            activeLimitations: activeLimitations
        )
        proposal = await router.proposeDailyAdjustment(
            context: context,
            isPremium: true,
            aiService: aiService
        )
    }

    func accept(dataVM: DataManager) {
        guard let proposal else { return }
        let dayKey = TrainingProgramState.dayKey(for: Date())
        applyResultMessage = DailyAdjustApplier.apply(proposal, dataVM: dataVM, dayKey: dayKey)
    }
}
