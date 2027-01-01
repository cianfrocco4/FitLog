import CarbideWatchSync
import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct WatchSessionBridgeTests {
    @Test func duplicateWatchCommand_includingDisconnectReconnect_logsExactlyOneSet() async throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        let pair = InMemoryWatchTransport.makePair(reachable: true)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let bridge = WatchSessionBridge(
            session: fixture.vm,
            transport: pair.phone,
            ledger: AppliedCommandLedger(directory: directory),
            weightUnit: .lb
        )
        bridge.activateIfSupported()

        let command = WatchLogSetCommand(
            workoutId: fixture.session.id,
            exerciseId: fixture.logId,
            setIndex: 1,
            weight: 135,
            weightUnit: .lb,
            reps: 8
        )

        bridge.handle(command)
        pair.phone.setReachable(false)
        bridge.handle(command)
        pair.phone.setReachable(true)
        try await pair.watch.sendCommand(command)
        try await Task.sleep(nanoseconds: 80_000_000)
        bridge.handle(command)

        let logged = fixture.vm.currentSession?.exerciseLogs[0].loggedSets ?? []
        #expect(logged.count == 1)
        #expect(logged[0].weight == 135)
        #expect(logged[0].reps == 8)
        #expect(fixture.vm.restEndsAt != nil)
    }

    @Test func snapshotPrefill_matchesPhoneWhenPreviousSessionExistsAndNoTemplate() throws {
        let fixture = try makeFixture()
        let previousSet = LoggedSet(
            id: UUID(),
            weight: 185,
            reps: 5,
            restTime: 90,
            timestamp: Date().addingTimeInterval(-86_400),
            setType: .working
        )
        let previousLog = ExerciseLog(
            id: UUID(),
            workoutExercise: fixture.session.exerciseLogs[0].workoutExercise,
            loggedSets: [previousSet]
        )
        let previousSession = WorkoutSession(
            id: UUID(),
            workout: fixture.session.workout,
            startTime: Date().addingTimeInterval(-90_000),
            endTime: Date().addingTimeInterval(-86_400),
            exerciseLogs: [previousLog]
        )
        fixture.dataManager.completedSessions = [previousSession]
        fixture.vm.watchPrefillHistory = fixture.dataManager
        fixture.vm.currentSession = fixture.session

        let log = fixture.session.exerciseLogs[0]
        #expect(log.prefilledSetForUpcomingLog() == nil)

        let priorSets = PreviousSessionPrefillLookup.sets(
            for: log,
            exerciseIndex: 0,
            session: fixture.session,
            libraryWorkout: PreviousSessionPrefillLookup.libraryWorkout(for: fixture.session) {
                fixture.dataManager.workout(id: $0)
            },
            completedSessions: fixture.dataManager.completedSessions
        )
        let phonePrefill = UpcomingSetPrefill.weightAndReps(for: log, priorSessionSets: priorSets)
        let phoneDisplayWeight = WeightStoreConversion.displayValue(
            storedPounds: phonePrefill.storedPounds,
            unit: .pounds
        )

        let snapshot = fixture.vm.makeWatchWorkoutSnapshot(weightUnit: .lb)
        #expect(phonePrefill.storedPounds == 185)
        #expect(phonePrefill.reps == 5)
        #expect(snapshot.prefillWeight == phoneDisplayWeight)
        #expect(snapshot.prefillReps == phonePrefill.reps)
        #expect(snapshot.prefillWeight != 0)
        #expect(snapshot.exerciseId == fixture.logId)
    }

    @Test func kgCommand_appliedWhilePhoneUnitIsLbDefault_storesCanonicalPounds() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let bridge = WatchSessionBridge(
            session: fixture.vm,
            transport: InMemoryWatchTransport(),
            ledger: AppliedCommandLedger(directory: directory),
            weightUnit: .lb
        )

        let command = WatchLogSetCommand(
            workoutId: fixture.session.id,
            exerciseId: fixture.logId,
            setIndex: 1,
            weight: 60,
            weightUnit: .kg,
            reps: 8
        )
        let ack = bridge.handle(command)
        #expect(ack.result == .applied)

        let logged = fixture.vm.currentSession?.exerciseLogs[0].loggedSets ?? []
        #expect(logged.count == 1)
        let expected = WeightStoreConversion.storedPounds(displayValue: 60, unit: .kilograms)
        #expect(abs(logged[0].weight - expected) < 0.0001)
        #expect(logged[0].reps == 8)
    }

    @Test func lbCommand_storesCanonicalPounds() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let bridge = WatchSessionBridge(
            session: fixture.vm,
            transport: InMemoryWatchTransport(),
            ledger: AppliedCommandLedger(directory: directory),
            weightUnit: .kg
        )

        let command = WatchLogSetCommand(
            workoutId: fixture.session.id,
            exerciseId: fixture.logId,
            setIndex: 1,
            weight: 135,
            weightUnit: .lb,
            reps: 6
        )
        let ack = bridge.handle(command)
        #expect(ack.result == .applied)

        let logged = fixture.vm.currentSession?.exerciseLogs[0].loggedSets ?? []
        #expect(logged.count == 1)
        #expect(logged[0].weight == 135)
        #expect(logged[0].reps == 6)
    }

    @Test func zeroRepsCommand_isRejectedWithoutLogging() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let bridge = WatchSessionBridge(
            session: fixture.vm,
            transport: InMemoryWatchTransport(),
            ledger: AppliedCommandLedger(directory: directory),
            weightUnit: .lb
        )
        let command = WatchLogSetCommand(
            workoutId: fixture.session.id,
            exerciseId: fixture.logId,
            setIndex: 1,
            weight: 135,
            weightUnit: .lb,
            reps: 0
        )
        let ack = bridge.handle(command)
        guard case .rejected(let reason) = ack.result else {
            Issue.record("Expected invalidReps rejection")
            return
        }
        #expect(reason == "invalidReps")
        #expect(fixture.vm.currentSession?.exerciseLogs[0].loggedSets.isEmpty == true)
    }

    @Test func bodyweightZeroWeightCommand_appliesSet() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let bridge = WatchSessionBridge(
            session: fixture.vm,
            transport: InMemoryWatchTransport(),
            ledger: AppliedCommandLedger(directory: directory),
            weightUnit: .lb
        )
        let command = WatchLogSetCommand(
            workoutId: fixture.session.id,
            exerciseId: fixture.logId,
            setIndex: 1,
            weight: 0,
            weightUnit: .lb,
            reps: 12
        )
        let ack = bridge.handle(command)
        #expect(ack.result == .applied)
        let logged = fixture.vm.currentSession?.exerciseLogs[0].loggedSets ?? []
        #expect(logged.count == 1)
        #expect(logged[0].weight == 0)
        #expect(logged[0].reps == 12)
    }

    @Test func cardioExerciseSnapshot_hasNoStrengthSetIndex() throws {
        let fixture = try makeCardioFixture()
        fixture.vm.currentSession = fixture.session
        let snapshot = fixture.vm.makeWatchWorkoutSnapshot(weightUnit: .lb)
        #expect(WatchWorkoutScreenSelector.isCardioCompanionSnapshot(snapshot))
        #expect(snapshot.exerciseName == "Treadmill Run")

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let bridge = WatchSessionBridge(
            session: fixture.vm,
            transport: InMemoryWatchTransport(),
            ledger: AppliedCommandLedger(directory: directory),
            weightUnit: .lb
        )
        let command = WatchLogSetCommand(
            workoutId: fixture.session.id,
            exerciseId: fixture.logId,
            setIndex: 1,
            weight: 0,
            weightUnit: .lb,
            reps: 1
        )
        let ack = bridge.handle(command)
        guard case .rejected(let reason) = ack.result else {
            Issue.record("Expected cardio log rejection")
            return
        }
        #expect(reason == "logFailed")
    }

    @Test func watchDefaultRestSeconds_usesLatestHistoricalRest() throws {
        let fixture = try makeFixture()
        let previousSet = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 8,
            restTime: 150,
            timestamp: Date().addingTimeInterval(-86_400),
            setType: .working
        )
        let previousLog = ExerciseLog(
            id: UUID(),
            workoutExercise: fixture.session.exerciseLogs[0].workoutExercise,
            loggedSets: [previousSet]
        )
        let previousSession = WorkoutSession(
            id: UUID(),
            workout: fixture.session.workout,
            startTime: Date().addingTimeInterval(-90_000),
            endTime: Date().addingTimeInterval(-86_400),
            exerciseLogs: [previousLog]
        )
        fixture.dataManager.completedSessions = [previousSession]
        fixture.vm.watchPrefillHistory = fixture.dataManager
        fixture.vm.currentSession = fixture.session

        let rest = fixture.vm.watchDefaultRestSeconds(exerciseIndex: 0)
        #expect(rest == 150)
    }

    @Test func duplicateExerciseRows_watchLogTargetsTheSpecifiedRowInstance() throws {
        let fixture = try makeDuplicateRowFixture()
        fixture.vm.currentSession = fixture.session
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let snapshot = fixture.vm.makeWatchWorkoutSnapshot(weightUnit: .lb)
        #expect(snapshot.exerciseId == fixture.firstLogId)
        #expect(snapshot.exerciseId != fixture.exerciseDefinitionId)

        let bridge = WatchSessionBridge(
            session: fixture.vm,
            transport: InMemoryWatchTransport(),
            ledger: AppliedCommandLedger(directory: directory),
            weightUnit: .lb
        )
        let command = WatchLogSetCommand(
            workoutId: fixture.session.id,
            exerciseId: fixture.secondLogId,
            setIndex: 1,
            weight: 95,
            weightUnit: .lb,
            reps: 10
        )
        let ack = bridge.handle(command)
        #expect(ack.result == .applied)

        let logs = fixture.vm.currentSession?.exerciseLogs ?? []
        #expect(logs[0].loggedSets.isEmpty)
        #expect(logs[1].loggedSets.count == 1)
        #expect(logs[1].loggedSets[0].weight == 95)
        #expect(logs[1].loggedSets[0].reps == 10)
    }

    private struct Fixture {
        let vm: CurrentWorkoutSessionViewModel
        let dataManager: DataManager
        let session: WorkoutSession
        let exerciseId: UUID
        let logId: UUID
    }

    private struct CardioFixture {
        let vm: CurrentWorkoutSessionViewModel
        let dataManager: DataManager
        let session: WorkoutSession
        let logId: UUID
    }

    private struct DuplicateRowFixture {
        let vm: CurrentWorkoutSessionViewModel
        let session: WorkoutSession
        let exerciseDefinitionId: UUID
        let firstLogId: UUID
        let secondLogId: UUID
    }

    private func makeFixture() throws -> Fixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        vm.watchPrefillHistory = dm
        let exerciseId = UUID()
        let logId = UUID()
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: "Bench Press")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: Date(),
            exerciseLogs: [ExerciseLog(id: logId, workoutExercise: workoutExercise, loggedSets: [])],
            activeExerciseIds: [exerciseId]
        )
        return Fixture(vm: vm, dataManager: dm, session: session, exerciseId: exerciseId, logId: logId)
    }

    private func makeCardioFixture() throws -> CardioFixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dm = DataManager(modelContainer: container)
        let cardioExerciseId = UUID()
        let cardioExercise = Exercise(
            id: cardioExerciseId,
            name: "Treadmill Run",
            description: "",
            targetedMuscles: [],
            modality: .cardio
        )
        dm.globalExercises = [cardioExercise]
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        vm.watchPrefillHistory = dm
        let logId = UUID()
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: cardioExerciseId, nameAtTimeOfLog: "Treadmill Run")),
            recommendedSets: 1,
            recommendedReps: "1"
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Cardio", exercises: [workoutExercise]),
            startTime: Date(),
            exerciseLogs: [ExerciseLog(id: logId, workoutExercise: workoutExercise, loggedSets: [])],
            activeExerciseIds: [cardioExerciseId]
        )
        return CardioFixture(vm: vm, dataManager: dm, session: session, logId: logId)
    }

    private func makeDuplicateRowFixture() throws -> DuplicateRowFixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        vm.watchPrefillHistory = dm
        let exerciseDefinitionId = UUID()
        let snapshot = ExerciseSnapshot(exerciseId: exerciseDefinitionId, nameAtTimeOfLog: "Bench Press")
        let firstRow = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(snapshot),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let secondRow = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(snapshot),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let firstLogId = UUID()
        let secondLogId = UUID()
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [firstRow, secondRow]),
            startTime: Date(),
            exerciseLogs: [
                ExerciseLog(id: firstLogId, workoutExercise: firstRow, loggedSets: []),
                ExerciseLog(id: secondLogId, workoutExercise: secondRow, loggedSets: []),
            ],
            activeExerciseIds: [exerciseDefinitionId]
        )
        return DuplicateRowFixture(
            vm: vm,
            session: session,
            exerciseDefinitionId: exerciseDefinitionId,
            firstLogId: firstLogId,
            secondLogId: secondLogId
        )
    }
}
