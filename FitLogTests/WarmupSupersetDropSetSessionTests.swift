//
//  WarmupSupersetDropSetSessionTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct WarmupSupersetDropSetSessionTests {

    @Test func insertWarmupSets_insertsAtTopWithoutWorkingRestOrCounts() throws {
        let fixture = try makeFixture(exerciseCount: 1)
        fixture.vm.currentSession = fixture.session

        let generated = WarmupSetCalculator.calculate(
            workingWeightLb: 225,
            equipment: .barbell,
            displayUnit: .pounds
        ).sets
        #expect(!generated.isEmpty)

        fixture.vm.insertWarmupSets(exerciseIndex: 0, sets: generated, replaceExisting: false)

        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(log.loggedSets.count == generated.count)
        #expect(log.loggedSets.allSatisfy { $0.setType == .warmup })
        #expect(log.loggedSets.allSatisfy { $0.restTime == 60 })
        #expect(log.workingSetCount == 0)
        #expect(log.warmupSetCount == generated.count)
        #expect(fixture.vm.remainingRestTime == 0)
        #expect(fixture.vm.recentPersonalRecordEvent == nil)
        #expect(log.loggedSets.allSatisfy { $0.totalVolumeLoad == 0 })
        #expect(log.loggedSets.allSatisfy { $0.countsTowardLoadPRMetrics == false })
    }

    @Test func insertWarmupSets_replaceExistingIsIdempotent() throws {
        let fixture = try makeFixture(exerciseCount: 1)
        fixture.vm.currentSession = fixture.session
        let first = [
            WarmupSetPrescription(weightLb: 45, reps: 10),
            WarmupSetPrescription(weightLb: 135, reps: 5)
        ]
        let second = [
            WarmupSetPrescription(weightLb: 45, reps: 8),
            WarmupSetPrescription(weightLb: 95, reps: 5),
            WarmupSetPrescription(weightLb: 135, reps: 3)
        ]

        fixture.vm.insertWarmupSets(exerciseIndex: 0, sets: first, replaceExisting: false)
        fixture.vm.logSet(exerciseIndex: 0, weight: 185, reps: 5, restTime: 90, setType: .working)
        fixture.vm.insertWarmupSets(exerciseIndex: 0, sets: second, replaceExisting: true)

        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(WarmupWorkingWeightResolver.leadingWarmupCount(in: log) == 3)
        #expect(log.loggedSets.filter { $0.setType == .warmup }.count == 3)
        #expect(log.loggedSets.last?.setType == .working)
        #expect(log.workingSetCount == 1)
        #expect(log.loggedSets.prefix(3).map(\.reps) == [8, 5, 3])
    }

    @Test func warmupWorkingWeightResolver_followsDraftThenSessionThenHistory() {
        let we = concreteExercise(name: "Bench", exerciseId: UUID())
        var log = ExerciseLog(id: UUID(), workoutExercise: we, loggedSets: [])

        let draft = WarmupWorkingWeightResolver.resolve(
            draftDisplayWeight: 185,
            displayUnit: .pounds,
            sessionLog: log,
            lastSessionWorkingWeightLb: 135,
            progressionTargetLb: 140
        )
        #expect(draft.source == .inlineDraft)
        #expect(draft.storedPounds == 185)

        log.loggedSets = [
            LoggedSet(id: UUID(), weight: 45, reps: 10, restTime: 60, timestamp: Date(), setType: .warmup),
            LoggedSet(id: UUID(), weight: 155, reps: 5, restTime: 90, timestamp: Date(), setType: .working)
        ]
        let session = WarmupWorkingWeightResolver.resolve(
            draftDisplayWeight: 0,
            displayUnit: .pounds,
            sessionLog: log,
            lastSessionWorkingWeightLb: 135,
            progressionTargetLb: 140
        )
        #expect(session.source == .sessionWorkingSet)
        #expect(session.storedPounds == 155)

        let empty = ExerciseLog(id: UUID(), workoutExercise: we, loggedSets: [])
        let last = WarmupWorkingWeightResolver.resolve(
            draftDisplayWeight: nil,
            displayUnit: .pounds,
            sessionLog: empty,
            lastSessionWorkingWeightLb: 135,
            progressionTargetLb: 140
        )
        #expect(last.source == .lastSession)
        #expect(last.storedPounds == 135)

        let progression = WarmupWorkingWeightResolver.resolve(
            draftDisplayWeight: nil,
            displayUnit: .pounds,
            sessionLog: empty,
            lastSessionWorkingWeightLb: nil,
            progressionTargetLb: 140
        )
        #expect(progression.source == .progressionTarget)
        #expect(progression.storedPounds == 140)

        let manual = WarmupWorkingWeightResolver.resolve(
            draftDisplayWeight: nil,
            displayUnit: .pounds,
            sessionLog: empty,
            lastSessionWorkingWeightLb: nil,
            progressionTargetLb: nil
        )
        #expect(manual.source == .manual)
        #expect(manual.storedPounds == nil)
    }

    @Test func pairAndUnlink_stampsTagsWithoutOrphanMember() throws {
        let fixture = try makeFixture(exerciseCount: 3)
        fixture.vm.currentSession = fixture.session

        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)
        var logs = try #require(fixture.vm.currentSession?.exerciseLogs)
        #expect(logs[0].supersetTag != nil)
        #expect(logs[1].supersetTag != nil)
        #expect(logs[0].supersetTag?.groupId == logs[1].supersetTag?.groupId)
        #expect(logs[0].supersetTag?.orderInGroup == 0)
        #expect(logs[1].supersetTag?.orderInGroup == 1)
        #expect(SupersetPairing.letter(orderInGroup: 0) == "A")
        #expect(SupersetPairing.letter(orderInGroup: 1) == "B")
        #expect((fixture.vm.currentSession?.activeExerciseIds.count ?? 0) >= 2)

        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 2)
        logs = try #require(fixture.vm.currentSession?.exerciseLogs)
        #expect(logs[2].supersetTag?.orderInGroup == 2)
        #expect(logs[2].supersetTag?.kind == "circuit")
        #expect(SupersetPairing.letter(orderInGroup: 2) == "C")
        #expect(Set(logs.compactMap(\.supersetTag?.groupId)).count == 1)

        fixture.vm.unlinkSuperset(exerciseIndex: 2)
        logs = try #require(fixture.vm.currentSession?.exerciseLogs)
        #expect(logs[2].supersetTag == nil)
        #expect(logs[0].supersetTag != nil)
        #expect(logs[1].supersetTag != nil)

        fixture.vm.unlinkSuperset(exerciseIndex: 1)
        logs = try #require(fixture.vm.currentSession?.exerciseLogs)
        #expect(logs[0].supersetTag == nil)
        #expect(logs[1].supersetTag == nil)
        #expect(logs[2].supersetTag == nil)
    }

    @Test func supersetTags_persistWhenWorkoutCompletes() throws {
        let fixture = try makeFixture(exerciseCount: 2)
        fixture.vm.currentSession = fixture.session
        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)
        fixture.vm.logSet(exerciseIndex: 0, weight: 135, reps: 8, restTime: 90)
        fixture.vm.stopWorkout()

        let saved = try #require(fixture.dm.completedSessions.first { $0.id == fixture.session.id })
        #expect(saved.exerciseLogs[0].supersetTag != nil)
        #expect(saved.exerciseLogs[1].supersetTag != nil)
        #expect(saved.exerciseLogs[0].supersetTag?.groupId == saved.exerciseLogs[1].supersetTag?.groupId)
    }

    @Test func supersetAdvance_midRoundSkipsRestAndEndOfRoundStartsRest() throws {
        let fixture = try makeFixture(exerciseCount: 2)
        fixture.vm.currentSession = fixture.session
        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)

        fixture.vm.logSet(exerciseIndex: 0, weight: 135, reps: 8, restTime: 90, setType: .working)
        #expect(fixture.vm.remainingRestTime == 0)
        #expect(fixture.vm.supersetAdvanceNotice?.isEndOfRound == false)
        #expect(fixture.vm.currentSession?.activeExerciseIds.first == fixture.exerciseIds[1])
        #expect(fixture.vm.supersetAdvanceNotice?.message.contains("A→B") == true)

        fixture.vm.logSet(exerciseIndex: 1, weight: 95, reps: 8, restTime: 90, setType: .working)
        #expect(fixture.vm.remainingRestTime == 90)
        #expect(fixture.vm.supersetAdvanceNotice?.isEndOfRound == true)
        #expect(fixture.vm.currentSession?.activeExerciseIds.first == fixture.exerciseIds[0])
        #expect(fixture.vm.supersetAdvanceNotice?.message.contains("B→A") == true)
    }

    @Test func warmupLog_doesNotAdvanceSupersetOrStartWorkingRest() throws {
        let fixture = try makeFixture(exerciseCount: 2)
        fixture.vm.currentSession = fixture.session
        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)

        fixture.vm.logSet(exerciseIndex: 0, weight: 45, reps: 10, restTime: 60, setType: .warmup)
        #expect(fixture.vm.remainingRestTime == 0)
        #expect(fixture.vm.supersetAdvanceNotice == nil)
        #expect(fixture.vm.currentSession?.exerciseLogs[0].workingSetCount == 0)
        #expect(fixture.vm.recentPersonalRecordEvent == nil)
    }

    @Test func setTypeCycle_walksWorkingWarmupDropFailure() {
        #expect(WorkoutSetTypeCycle.next(after: .working, dropSetEnabled: true) == .warmup)
        #expect(WorkoutSetTypeCycle.next(after: .warmup, dropSetEnabled: true) == .dropSet)
        #expect(WorkoutSetTypeCycle.next(after: .dropSet, dropSetEnabled: true) == .failure)
        #expect(WorkoutSetTypeCycle.next(after: .failure, dropSetEnabled: true) == .amrap)
        #expect(WorkoutSetTypeCycle.next(after: .amrap, dropSetEnabled: true) == .timed)
        #expect(WorkoutSetTypeCycle.next(after: .timed, dropSetEnabled: true) == .working)
        #expect(WorkoutSetTypeCycle.next(after: .warmup, dropSetEnabled: false) == .failure)
        #expect(WorkoutSetTypeCycle.compactBadge(for: .warmup) == "W")
        #expect(WorkoutSetTypeCycle.compactBadge(for: .dropSet) == "D")
        #expect(WorkoutSetTypeCycle.compactBadge(for: .failure) == "F")
    }

    @Test func dropSetWeight_reducesTwentyPercentOnPlateSteps() {
        let pounds = DropSetWeightCalculator.droppedStoredPounds(from: 185, displayUnit: .pounds)
        #expect(pounds == 147.5)

        let kgParent = WeightStoreConversion.storedPounds(displayValue: 80, unit: .kilograms)
        let kgDropped = DropSetWeightCalculator.droppedStoredPounds(
            from: kgParent,
            displayUnit: .kilograms
        )
        let display = WeightStoreConversion.displayValue(storedPounds: kgDropped, unit: .kilograms)
        #expect(abs(display - 63.75) < 0.001)
    }

    @Test func appendDropSegment_marksDropSetAndRestartsRest() throws {
        let fixture = try makeFixture(exerciseCount: 1)
        fixture.vm.currentSession = fixture.session
        fixture.vm.logSet(exerciseIndex: 0, weight: 185, reps: 6, restTime: 90, setType: .working)
        fixture.vm.cancelRestTimer()
        #expect(fixture.vm.remainingRestTime == 0)

        let dropped = DropSetWeightCalculator.droppedStoredPounds(from: 185, displayUnit: .pounds)
        let didAppend = fixture.vm.appendDropSegment(
            exerciseIndex: 0,
            setIndex: 0,
            weight: dropped,
            reps: 6
        )
        #expect(didAppend)
        let set = try #require(fixture.vm.currentSession?.exerciseLogs[0].loggedSets[0])
        #expect(set.setType == .dropSet)
        #expect(set.dropSegments.count == 1)
        #expect(set.dropSegments[0].weight == dropped)
        #expect(set.dropSegments[0].reps == 6)
        #expect(fixture.vm.remainingRestTime == 90)
    }

    @Test func endOfRoundRest_startsEvenIfCallerPassesZero() throws {
        let fixture = try makeFixture(exerciseCount: 2)
        fixture.vm.currentSession = fixture.session
        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)

        fixture.vm.logSet(exerciseIndex: 0, weight: 135, reps: 8, restTime: 90, setType: .working)
        #expect(fixture.vm.remainingRestTime == 0)

        fixture.vm.logSet(exerciseIndex: 1, weight: 95, reps: 8, restTime: 0, setType: .working)
        #expect(fixture.vm.remainingRestTime == 90)
        #expect(fixture.vm.supersetAdvanceNotice?.isEndOfRound == true)
    }

    @Test func insertWarmupSets_doesNotGrowActiveExerciseIds() throws {
        let fixture = try makeFixture(exerciseCount: 2)
        fixture.vm.currentSession = fixture.session
        fixture.vm.insertWarmupSets(
            exerciseIndex: 1,
            sets: [WarmupSetPrescription(weightLb: 45, reps: 8)],
            replaceExisting: false
        )
        #expect(fixture.vm.currentSession?.activeExerciseIds == [fixture.exerciseIds[0]])
    }

    @Test func endSupersetRound_clearsEveryTaggedGroup() throws {
        let fixture = try makeFixture(exerciseCount: 3)
        fixture.vm.currentSession = fixture.session
        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)
        var session = try #require(fixture.vm.currentSession)
        session.exerciseLogs[2].supersetTag = ExerciseSupersetTag(groupId: UUID(), orderInGroup: 0)
        fixture.vm.currentSession = session
        fixture.vm.setPrimaryExercise(exerciseId: fixture.exerciseIds[2])

        fixture.vm.endSupersetRound()
        let logs = try #require(fixture.vm.currentSession?.exerciseLogs)
        #expect(logs.allSatisfy { $0.supersetTag == nil })
    }

    @Test func toggleSuperset_addOnInactiveTaggedExerciseDoesNotUnlink() throws {
        let fixture = try makeFixture(exerciseCount: 2)
        fixture.vm.currentSession = fixture.session
        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)
        var session = try #require(fixture.vm.currentSession)
        session.activeExerciseIds = [fixture.exerciseIds[0]]
        fixture.vm.currentSession = session

        fixture.vm.toggleSupersetExercise(exerciseId: fixture.exerciseIds[1])
        let logs = try #require(fixture.vm.currentSession?.exerciseLogs)
        #expect(logs[0].supersetTag != nil)
        #expect(logs[1].supersetTag != nil)
        #expect((fixture.vm.currentSession?.activeExerciseIds.count ?? 0) >= 2)
    }

    @Test func dropSegment_midSupersetDoesNotRestartRest() throws {
        let fixture = try makeFixture(exerciseCount: 2)
        fixture.vm.currentSession = fixture.session
        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)
        fixture.vm.logSet(exerciseIndex: 0, weight: 135, reps: 8, restTime: 90, setType: .working)
        #expect(fixture.vm.remainingRestTime == 0)

        let dropped = DropSetWeightCalculator.droppedStoredPounds(from: 135, displayUnit: .pounds)
        #expect(fixture.vm.appendDropSegment(exerciseIndex: 0, setIndex: 0, weight: dropped, reps: 8))
        #expect(fixture.vm.remainingRestTime == 0)
    }

    @Test func reorder_restampsSupersetLettersByLogOrder() throws {
        let fixture = try makeFixture(exerciseCount: 2)
        fixture.vm.currentSession = fixture.session
        fixture.vm.pairSuperset(sourceIndex: 0, partnerIndex: 1)
        fixture.vm.moveExerciseLogs(fromOffsets: IndexSet(integer: 0), toOffset: 2)

        let logs = try #require(fixture.vm.currentSession?.exerciseLogs)
        #expect(logs[0].workoutExercise.exerciseId == fixture.exerciseIds[1])
        #expect(logs[0].supersetTag?.orderInGroup == 0)
        #expect(logs[1].supersetTag?.orderInGroup == 1)
    }

    @Test func loggingOutsideLegacyRound_doesNotStampThatRound() throws {
        let fixture = try makeFixture(exerciseCount: 3)
        var session = fixture.session
        session.activeExerciseIds = [fixture.exerciseIds[0], fixture.exerciseIds[1]]
        fixture.vm.currentSession = session

        fixture.vm.logSet(exerciseIndex: 2, weight: 40, reps: 10, restTime: 60, setType: .working)

        let logs = try #require(fixture.vm.currentSession?.exerciseLogs)
        #expect(logs[0].supersetTag == nil)
        #expect(logs[1].supersetTag == nil)
        #expect(logs[2].supersetTag == nil)
    }

    @Test func legacyMembers_keepOneRowPerActiveExerciseId() {
        let sharedId = UUID()
        let otherId = UUID()
        let we1 = concreteExercise(name: "Bench Press", exerciseId: sharedId)
        let we2 = concreteExercise(name: "Bench Press", exerciseId: sharedId)
        let we3 = concreteExercise(name: "Barbell Row", exerciseId: otherId)
        let logs = [
            ExerciseLog(id: UUID(), workoutExercise: we1, loggedSets: []),
            ExerciseLog(id: UUID(), workoutExercise: we2, loggedSets: []),
            ExerciseLog(id: UUID(), workoutExercise: we3, loggedSets: [])
        ]
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [we1, we2, we3]),
            startTime: Date(),
            exerciseLogs: logs,
            activeExerciseIds: [sharedId, otherId]
        )
        let members = SupersetPairing.legacyMembers(containing: logs[0], in: session)
        #expect(members.map(\.id) == [logs[0].id, logs[2].id])
        #expect(SupersetPairing.isLastMember(logs[1], in: session))
        #expect(SupersetPairing.members(containing: logs[1], in: session).contains(where: { $0.id == logs[1].id }) == false)
    }

    @Test func stampLegacy_skipsWhenDuplicateRowAlreadyTagged() {
        let sharedId = UUID()
        let otherId = UUID()
        let we1 = concreteExercise(name: "Bench Press", exerciseId: sharedId)
        let we2 = concreteExercise(name: "Bench Press copy", exerciseId: sharedId)
        let we3 = concreteExercise(name: "Barbell Row", exerciseId: otherId)
        var logs = [
            ExerciseLog(id: UUID(), workoutExercise: we1, loggedSets: []),
            ExerciseLog(id: UUID(), workoutExercise: we2, loggedSets: []),
            ExerciseLog(id: UUID(), workoutExercise: we3, loggedSets: [])
        ]
        let group = UUID()
        logs[1].supersetTag = ExerciseSupersetTag(groupId: group, orderInGroup: 0)
        logs[2].supersetTag = ExerciseSupersetTag(groupId: group, orderInGroup: 1)
        var session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [we1, we2, we3]),
            startTime: Date(),
            exerciseLogs: logs,
            activeExerciseIds: [sharedId, otherId]
        )
        SupersetPairing.stampLegacyActiveRoundIfNeeded(in: &session, loggedExerciseId: sharedId)
        #expect(session.exerciseLogs[0].supersetTag == nil)
        #expect(session.exerciseLogs[1].supersetTag?.groupId == group)
        #expect(session.exerciseLogs[2].supersetTag?.groupId == group)
    }

    @Test func formatPlateDisplay_keepsQuarterKiloPrecision() {
        #expect(WeightStoreConversion.formatPlateDisplay(63.75) == "63.75")
        #expect(WeightStoreConversion.formatPlateDisplay(62.5) == "62.5")
        #expect(WeightStoreConversion.formatPlateDisplay(60) == "60")
    }

    // MARK: - Fixtures

    private struct Fixture {
        let dm: DataManager
        let vm: CurrentWorkoutSessionViewModel
        let session: WorkoutSession
        let exerciseIds: [UUID]
    }

    private func makeFixture(exerciseCount: Int) throws -> Fixture {
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        let names = ["Bench Press", "Barbell Row", "Curl"]
        var exerciseIds: [UUID] = []
        var workoutExercises: [WorkoutExercise] = []
        var logs: [ExerciseLog] = []
        for index in 0..<exerciseCount {
            let exerciseId = UUID()
            exerciseIds.append(exerciseId)
            let we = concreteExercise(name: names[index], exerciseId: exerciseId)
            workoutExercises.append(we)
            logs.append(ExerciseLog(id: UUID(), workoutExercise: we, loggedSets: []))
        }
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: workoutExercises),
            startTime: Date(),
            exerciseLogs: logs,
            activeExerciseIds: [exerciseIds[0]]
        )
        return Fixture(dm: dm, vm: vm, session: session, exerciseIds: exerciseIds)
    }

    private func concreteExercise(name: String, exerciseId: UUID) -> WorkoutExercise {
        WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: name)),
            recommendedSets: 3,
            recommendedReps: "8"
        )
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
