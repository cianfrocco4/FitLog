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
            exerciseId: fixture.exerciseId,
            setIndex: 1,
            weight: 135,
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

    private struct Fixture {
        let vm: CurrentWorkoutSessionViewModel
        let session: WorkoutSession
        let exerciseId: UUID
    }

    private func makeFixture() throws -> Fixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        let exerciseId = UUID()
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
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [])],
            activeExerciseIds: [exerciseId]
        )
        return Fixture(vm: vm, session: session, exerciseId: exerciseId)
    }
}
