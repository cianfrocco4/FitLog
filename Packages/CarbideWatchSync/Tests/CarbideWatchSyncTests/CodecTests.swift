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
            weightUnit: .lb,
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

    @Test func unsupportedSchemaVersion_rejectsCommandAndIgnoresSnapshot() throws {
        let snapshot = WatchWorkoutSnapshot(
            schemaVersion: 99,
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Bench Press",
            setIndex: 1,
            totalSets: 3,
            prefillWeight: 135,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        let snapshotData = try JSONEncoder.watchISO8601.encode(snapshot)
        #expect(throws: WatchSyncCodec.CodecError.unsupportedSchemaVersion) {
            try WatchSyncCodec.decodeSnapshot(snapshotData)
        }
        let snapshotInbound = WatchSyncCodec.interpretInbound([
            WatchSyncCodec.kindKey: WatchSyncCodec.Kind.snapshot.rawValue,
            WatchSyncCodec.envelopeKey: snapshotData,
        ])
        #expect(snapshotInbound == .ignoredSnapshot)

        let commandId = UUID()
        let command = WatchLogSetCommand(
            schemaVersion: 99,
            commandId: commandId,
            workoutId: UUID(),
            exerciseId: UUID(),
            setIndex: 1,
            weight: 135,
            weightUnit: .lb,
            reps: 8
        )
        let commandData = try JSONEncoder.watchISO8601.encode(command)
        #expect(throws: WatchSyncCodec.CodecError.unsupportedSchemaVersion) {
            try WatchSyncCodec.decodeCommand(commandData)
        }
        let commandInbound = WatchSyncCodec.interpretInbound([
            WatchSyncCodec.kindKey: WatchSyncCodec.Kind.command.rawValue,
            WatchSyncCodec.envelopeKey: commandData,
        ])
        #expect(
            commandInbound == .rejectedCommand(
                WatchCommandAck(commandId: commandId, result: .rejected(reason: "unsupportedVersion"))
            )
        )
    }

    @Test func commandMissingWeightUnit_isRejected() throws {
        let commandId = UUID()
        let payload: [String: Any] = [
            "schemaVersion": 1,
            "commandId": commandId.uuidString,
            "workoutId": UUID().uuidString,
            "exerciseId": UUID().uuidString,
            "setIndex": 1,
            "weight": 60.0,
            "reps": 8,
            "createdAt": "2027-01-01T00:00:00Z",
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        #expect(throws: WatchSyncCodec.CodecError.missingWeightUnit) {
            try WatchSyncCodec.decodeCommand(data)
        }
        let inbound = WatchSyncCodec.interpretInbound([
            WatchSyncCodec.kindKey: WatchSyncCodec.Kind.command.rawValue,
            WatchSyncCodec.envelopeKey: data,
        ])
        #expect(
            inbound == .rejectedCommand(
                WatchCommandAck(commandId: commandId, result: .rejected(reason: "missingWeightUnit"))
            )
        )
    }
}

private extension JSONEncoder {
    static let watchISO8601: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
}
