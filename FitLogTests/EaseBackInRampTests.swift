//
//  EaseBackInRampTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct EaseBackInRampTests {
    @Test func resolvingLimitationOffersOptionalRampWithoutStartingIt() {
        let store = InMemoryEaseBackInRampStore()
        let rampModel = EaseBackInRampModel(store: store)
        let limitations = TrainingLimitationsModel(store: InMemoryLimitationStore())
        let limitation = TrainingLimitation(region: .shoulder, mode: .modifyCapLoad)
        limitations.upsert(limitation)

        limitations.resolve(id: limitation.id)
        let resolved = limitations.limitations.first { $0.id == limitation.id }
        #expect(resolved?.status == .resolved)

        rampModel.offerAfterResolving(resolved!)
        #expect(rampModel.pendingOffer?.snapshot.limitationID == limitation.id)
        #expect(rampModel.activeRamps.isEmpty)
        #expect(store.loadEnvelope().ramps.isEmpty)
    }

    @Test func decliningOfferLeavesNoActiveRamp() {
        let rampModel = EaseBackInRampModel(store: InMemoryEaseBackInRampStore())
        let limitation = resolvedShoulderLimitation()
        rampModel.offerAfterResolving(limitation)
        rampModel.declinePendingOffer()

        #expect(rampModel.pendingOffer == nil)
        #expect(rampModel.activeRamps.isEmpty)
    }

    @Test func optInStartsTwoOrThreeSessionWindow() {
        let rampModel = EaseBackInRampModel(store: InMemoryEaseBackInRampStore())
        rampModel.offerAfterResolving(resolvedShoulderLimitation())
        rampModel.startPendingOffer(sessionCount: 2)

        #expect(rampModel.pendingOffer == nil)
        #expect(rampModel.activeRamps.count == 1)
        #expect(rampModel.activeRamps.first?.plannedSessions == 2)
        #expect(rampModel.activeRamps.first?.remainingSessions == 2)
    }

    @Test func defaultWindowIsThreeSessionsAndDecrementsWhenFlaggedExerciseIsTouched() {
        let rampModel = EaseBackInRampModel(store: InMemoryEaseBackInRampStore())
        rampModel.offerAfterResolving(resolvedShoulderLimitation())
        rampModel.startPendingOffer()

        let press = shoulderPress()
        rampModel.recordCompletedSession(completedSession(exercise: press, weight: 95), library: [press])
        #expect(rampModel.activeRamps.first?.remainingSessions == 2)

        rampModel.recordCompletedSession(completedSession(exercise: press, weight: 95), library: [press])
        #expect(rampModel.activeRamps.first?.remainingSessions == 1)
    }

    @Test func unrelatedSessionDoesNotDecrementRamp() {
        let rampModel = EaseBackInRampModel(store: InMemoryEaseBackInRampStore())
        rampModel.offerAfterResolving(resolvedShoulderLimitation())
        rampModel.startPendingOffer(sessionCount: 3)

        let curl = Exercise(
            id: UUID(),
            name: "Dumbbell Curl",
            description: "Biceps curl",
            targetedMuscles: [.biceps],
            exerciseRole: .isolation,
            movementPattern: nil
        )
        rampModel.recordCompletedSession(completedSession(exercise: curl, weight: 30), library: [curl])
        #expect(rampModel.activeRamps.first?.remainingSessions == 3)
    }

    @Test func rampExpiresCleanlyAfterWindow() {
        let rampModel = EaseBackInRampModel(store: InMemoryEaseBackInRampStore())
        rampModel.offerAfterResolving(resolvedShoulderLimitation())
        rampModel.startPendingOffer(sessionCount: 2)
        let press = shoulderPress()

        rampModel.recordCompletedSession(completedSession(exercise: press, weight: 95), library: [press])
        rampModel.recordCompletedSession(completedSession(exercise: press, weight: 95), library: [press])

        #expect(rampModel.activeRamps.isEmpty)
        #expect(rampModel.ramps.first?.remainingSessions == 0)
        #expect(rampModel.ramps.first?.endedAt != nil)
        #expect(rampModel.matchingRamp(exercise: press) == nil)
    }

    @Test func sameSessionDoesNotDecrementTwice() {
        let rampModel = EaseBackInRampModel(store: InMemoryEaseBackInRampStore())
        rampModel.offerAfterResolving(resolvedShoulderLimitation())
        rampModel.startPendingOffer(sessionCount: 3)
        let press = shoulderPress()
        let session = completedSession(exercise: press, weight: 95)

        rampModel.recordCompletedSession(session, library: [press])
        rampModel.recordCompletedSession(session, library: [press])
        #expect(rampModel.activeRamps.first?.remainingSessions == 2)
    }

    @Test func manualDismissalEndsRampEarly() {
        let rampModel = EaseBackInRampModel(store: InMemoryEaseBackInRampStore())
        rampModel.offerAfterResolving(resolvedShoulderLimitation())
        rampModel.startPendingOffer(sessionCount: 3)
        let id = rampModel.activeRamps[0].id

        rampModel.dismissRamp(id: id)
        #expect(rampModel.activeRamps.isEmpty)
        #expect(rampModel.ramps.first?.endedAt != nil)
        #expect(rampModel.matchingRamp(exercise: shoulderPress()) == nil)
    }

    @Test func recommendOnlyHoldOrReduceKeepsRPEAtMostSevenAndNeverAutoApplies() {
        let ramp = EaseBackInRamp(
            snapshot: EaseBackInLimitationSnapshot(limitation: resolvedShoulderLimitation()),
            plannedSessions: 3
        )
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .increaseLoad,
            targetWeightLb: 145,
            targetReps: 8,
            targetSets: 3,
            targetRPE: 8.0,
            headline: "Ready to add load and reset reps.",
            factors: [AdaptiveFactor(source: .performance, summary: "Hit top of rep range")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let logged = [
            LoggedSet(id: UUID(), weight: 135, reps: 10, restTime: 90, timestamp: Date(), setType: .working)
        ]
        let before = logged

        let outcome = EaseBackInOverloadAdjuster.apply(
            recommendation: recommendation,
            ramp: ramp,
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds,
            exercise: shoulderPress()
        )

        #expect(outcome.didAutoApply == false)
        #expect(outcome.recommendation.kind == .maintain)
        #expect(outcome.recommendation.targetWeightLb == 135)
        #expect(outcome.recommendation.targetRPE <= 7.0)
        #expect(outcome.recommendation.targetWeightLb <= 135)
        #expect(outcome.suppressBeatPrevious)
        #expect(outcome.suppressIncreaseSuggestions)
        #expect(outcome.notice?.whyLine.localizedCaseInsensitiveContains("resolved") == true)
        #expect(outcome.notice?.whyLine.localizedCaseInsensitiveContains("Shoulder") == true)
        #expect(outcome.notice?.detail.localizedCaseInsensitiveContains("not medical advice") == true)
        #expect(logged == before)
        #expect(outcome.recommendation.headline.localizedCaseInsensitiveContains("Ease back in"))
        assertNonMedical(outcome.recommendation.headline)
        assertNonMedical(outcome.notice?.whyLine ?? "")
        assertNonMedical(EaseBackInCopy.offerBody)
    }

    @Test func conservativeReductionSnapsToEquipmentIncrements() {
        let dumbbell = Exercise(
            id: UUID(),
            name: "Dumbbell Shoulder Press",
            description: "Seated dumbbell press",
            targetedMuscles: [.frontDelts, .sideDelts],
            exerciseRole: .compound,
            movementPattern: .verticalPush
        )
        let ramp = EaseBackInRamp(
            snapshot: EaseBackInLimitationSnapshot(limitation: resolvedShoulderLimitation()),
            plannedSessions: 3
        )
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .holdOrReduce,
            targetWeightLb: 42.5,
            targetReps: 8,
            targetSets: 3,
            targetRPE: 7.5,
            headline: "Hold or slightly reduce.",
            factors: [],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let outcome = EaseBackInOverloadAdjuster.apply(
            recommendation: recommendation,
            ramp: ramp,
            lastTopWeightLb: 50,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds,
            exercise: dumbbell
        )

        #expect(outcome.didAutoApply == false)
        #expect(outcome.recommendation.targetWeightLb <= 50)
        #expect(outcome.recommendation.targetRPE <= 7.0)
        let snapped = EquipmentLoadIncrementResolver.snapStoredPounds(
            outcome.recommendation.targetWeightLb,
            exercise: dumbbell,
            unit: .pounds,
            configuration: .default,
            mode: .nearest,
            currentWeightLb: 50,
            increaseEarned: false
        )
        #expect(abs(outcome.recommendation.targetWeightLb - snapped) < 0.001)
    }

    @Test func inactiveRampLeavesRecommendationUnchanged() {
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .increaseLoad,
            targetWeightLb: 145,
            targetReps: 8,
            targetSets: 3,
            targetRPE: 8.0,
            headline: "Ready to add load and reset reps.",
            factors: [],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let outcome = EaseBackInOverloadAdjuster.apply(
            recommendation: recommendation,
            ramp: nil,
            lastTopWeightLb: 135,
            lastReps: 10,
            displayUnit: .pounds
        )
        #expect(outcome.recommendation == recommendation)
        #expect(outcome.notice == nil)
        #expect(outcome.didAutoApply == false)
    }

    @Test func storeRoundTripAndCorruptPayloadReturnsEmpty() throws {
        let suite = "fitlog.tests.easeBackIn.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsEaseBackInRampStore(defaults: defaults)
        let ramp = EaseBackInRamp(
            snapshot: EaseBackInLimitationSnapshot(limitation: resolvedShoulderLimitation()),
            plannedSessions: 3
        )
        try store.saveEnvelope(
            EaseBackInRampEnvelopeV1(pendingOffer: nil, ramps: [ramp])
        )
        #expect(store.loadEnvelope().ramps.count == 1)
        #expect(store.loadEnvelope().ramps.first?.remainingSessions == 3)

        defaults.set(Data("not-json".utf8), forKey: UserDefaultsEaseBackInRampStore.storageKey)
        #expect(store.loadEnvelope() == .empty)
    }

    @Test func eraseAllAppDataClearsRampStore() throws {
        let defaults = UserDefaults.standard
        let payload = try JSONEncoder().encode(
            EaseBackInRampEnvelopeV1(
                pendingOffer: nil,
                ramps: [
                    EaseBackInRamp(
                        snapshot: EaseBackInLimitationSnapshot(limitation: resolvedShoulderLimitation())
                    )
                ]
            )
        )
        defaults.set(payload, forKey: UserDefaultsEaseBackInRampStore.storageKey)
        #expect(defaults.data(forKey: UserDefaultsEaseBackInRampStore.storageKey) != nil)

        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        dm.eraseAllAppData(createSafetyBackup: false)

        #expect(defaults.data(forKey: UserDefaultsEaseBackInRampStore.storageKey) == nil)
    }

    private func resolvedShoulderLimitation() -> TrainingLimitation {
        TrainingLimitation(
            region: .shoulder,
            mode: .modifyCapLoad,
            status: .resolved,
            resolvedAt: Date()
        )
    }

    private func shoulderPress() -> Exercise {
        Exercise(
            id: UUID(),
            name: "Overhead Press",
            description: "Standing barbell overhead press",
            targetedMuscles: [.frontDelts, .sideDelts],
            exerciseRole: .compound,
            movementPattern: .verticalPush
        )
    }

    private func completedSession(exercise: Exercise, weight: Double) -> WorkoutSession {
        let start = Date()
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise, recommendedReps: "8-12")
        let set = LoggedSet(
            id: UUID(),
            weight: weight,
            reps: 8,
            restTime: 90,
            timestamp: start,
            setType: .working
        )
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [set, set, set])
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(1_800),
            exerciseLogs: [log]
        )
    }

    private func assertNonMedical(_ text: String) {
        let lowered = text.lowercased()
        #expect(!lowered.contains("diagnos"))
        #expect(!lowered.contains("treatment"))
        #expect(!lowered.contains("rehab protocol"))
        #expect(!lowered.contains("physical therapy"))
        #expect(!lowered.contains("prescription"))
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: schema,
            migrationPlan: FitLogMigrationPlan.self,
            configurations: config
        )
    }
}
