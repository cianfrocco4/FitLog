import Foundation
import Testing
@testable import CarbideWatchSync

@Suite
struct CodecTests {
    @Test func snapshotCommandAndAck_roundTripThroughCodec() throws {
        let workoutId = UUID()
        let exerciseId = UUID()
        let restEndsAt = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: exerciseId,
            exerciseName: "Bench Press",
            setIndex: 2,
            totalSets: 3,
            prefillWeight: 135,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: restEndsAt,
            isActive: true
        )
        let decodedSnapshot = try WatchSyncCodec.decodeSnapshot(WatchSyncCodec.encodeSnapshot(snapshot))
        #expect(decodedSnapshot == snapshot)

        let command = WatchLogSetCommand(
            commandId: UUID(),
            workoutId: workoutId,
            exerciseId: exerciseId,
            setIndex: 2,
            weight: 135,
            reps: 8,
            createdAt: Date(timeIntervalSince1970: 1_800_000_100)
        )
        let decodedCommand = try WatchSyncCodec.decodeCommand(WatchSyncCodec.encodeCommand(command))
        #expect(decodedCommand == command)

        let applied = WatchCommandAck(commandId: command.commandId, result: .applied)
        #expect(try WatchSyncCodec.decodeAck(WatchSyncCodec.encodeAck(applied)) == applied)

        let duplicate = WatchCommandAck(commandId: command.commandId, result: .duplicate)
        #expect(try WatchSyncCodec.decodeAck(WatchSyncCodec.encodeAck(duplicate)) == duplicate)

        let rejected = WatchCommandAck(commandId: command.commandId, result: .rejected(reason: "workoutEnded"))
        #expect(try WatchSyncCodec.decodeAck(WatchSyncCodec.encodeAck(rejected)) == rejected)

        let snapshotEnvelope = try WatchSyncCodec.decodeEnvelope(WatchSyncCodec.dictionary(forSnapshot: snapshot))
        #expect(snapshotEnvelope == .snapshot(snapshot))
        let commandEnvelope = try WatchSyncCodec.decodeEnvelope(WatchSyncCodec.dictionary(forCommand: command))
        #expect(commandEnvelope == .command(command))
        let ackEnvelope = try WatchSyncCodec.decodeEnvelope(WatchSyncCodec.dictionary(forAck: rejected))
        #expect(ackEnvelope == .ack(rejected))
    }
}
