import Foundation
import os

/// JSON codec and WatchConnectivity dictionary envelope.
/// Frozen public API for Carbide 1.7 Watch MVP.
public enum WatchSyncCodec {
    public static let envelopeKey = "carbideWatchSync"
    public static let kindKey = "kind"

    public enum Kind: String, Codable, Sendable {
        case snapshot
        case command
        case ack
    }

    public enum CodecError: Error, Equatable {
        case missingPayload
        case unknownKind
        case invalidJSON
        case missingWeightUnit
        case unsupportedSchemaVersion
    }

    public enum InboundMessage: Equatable {
        case snapshot(WatchWorkoutSnapshot)
        case command(WatchLogSetCommand)
        case ack(WatchCommandAck)
        /// Command could not be applied; phone should ack `rejected`.
        case rejectedCommand(WatchCommandAck)
        /// Snapshot used an unsupported schema; already logged, ignore.
        case ignoredSnapshot
        case ignored
    }

    private static let logger = Logger(
        subsystem: "com.acianfrocco.FitLog",
        category: "CarbideWatchSync"
    )

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    public static func encodeSnapshot(_ snapshot: WatchWorkoutSnapshot) throws -> Data {
        try encoder.encode(snapshot)
    }

    public static func decodeSnapshot(_ data: Data) throws -> WatchWorkoutSnapshot {
        let snapshot: WatchWorkoutSnapshot
        do {
            snapshot = try decoder.decode(WatchWorkoutSnapshot.self, from: data)
        } catch {
            throw CodecError.invalidJSON
        }
        guard snapshot.schemaVersion == WatchWorkoutSnapshot.currentSchemaVersion else {
            throw CodecError.unsupportedSchemaVersion
        }
        return snapshot
    }

    public static func encodeCommand(_ command: WatchLogSetCommand) throws -> Data {
        try encoder.encode(command)
    }

    public static func decodeCommand(_ data: Data) throws -> WatchLogSetCommand {
        if payloadIsMissingWeightUnit(data) {
            throw CodecError.missingWeightUnit
        }
        let command: WatchLogSetCommand
        do {
            command = try decoder.decode(WatchLogSetCommand.self, from: data)
        } catch {
            throw CodecError.invalidJSON
        }
        guard command.schemaVersion == WatchLogSetCommand.currentSchemaVersion else {
            throw CodecError.unsupportedSchemaVersion
        }
        return command
    }

    public static func encodeAck(_ ack: WatchCommandAck) throws -> Data {
        try encoder.encode(ack)
    }

    public static func decodeAck(_ data: Data) throws -> WatchCommandAck {
        try decoder.decode(WatchCommandAck.self, from: data)
    }

    public static func dictionary(forSnapshot snapshot: WatchWorkoutSnapshot) throws -> [String: Any] {
        try envelope(kind: .snapshot, payload: encodeSnapshot(snapshot))
    }

    public static func dictionary(forCommand command: WatchLogSetCommand) throws -> [String: Any] {
        try envelope(kind: .command, payload: encodeCommand(command))
    }

    public static func dictionary(forAck ack: WatchCommandAck) throws -> [String: Any] {
        try envelope(kind: .ack, payload: encodeAck(ack))
    }

    public static func decodeEnvelope(_ dictionary: [String: Any]) throws -> Envelope {
        guard let kindRaw = dictionary[kindKey] as? String, let kind = Kind(rawValue: kindRaw) else {
            throw CodecError.unknownKind
        }
        guard let payload = dictionary[envelopeKey] as? Data else {
            throw CodecError.missingPayload
        }
        switch kind {
        case .snapshot:
            return .snapshot(try decodeSnapshot(payload))
        case .command:
            return .command(try decodeCommand(payload))
        case .ack:
            return .ack(try decodeAck(payload))
        }
    }

    /// Decodes an inbound WatchConnectivity dictionary, checking schema and required unit.
    /// Unsupported snapshots are logged (no user data) and ignored.
    /// Commands that cannot be decoded with a unit, or that use an unsupported version, become a reject ack.
    public static func interpretInbound(_ dictionary: [String: Any]) -> InboundMessage {
        guard let kindRaw = dictionary[kindKey] as? String, let kind = Kind(rawValue: kindRaw) else {
            return .ignored
        }
        guard let payload = dictionary[envelopeKey] as? Data else {
            return .ignored
        }
        switch kind {
        case .snapshot:
            do {
                return .snapshot(try decodeSnapshot(payload))
            } catch CodecError.unsupportedSchemaVersion {
                logger.error("Ignoring Watch snapshot with unsupported schemaVersion")
                return .ignoredSnapshot
            } catch {
                logger.error("Ignoring Watch snapshot that failed to decode")
                return .ignoredSnapshot
            }
        case .command:
            do {
                return .command(try decodeCommand(payload))
            } catch CodecError.unsupportedSchemaVersion {
                if let commandId = commandId(fromPayload: payload) {
                    return .rejectedCommand(
                        WatchCommandAck(commandId: commandId, result: .rejected(reason: "unsupportedVersion"))
                    )
                }
                return .ignored
            } catch CodecError.missingWeightUnit {
                if let commandId = commandId(fromPayload: payload) {
                    return .rejectedCommand(
                        WatchCommandAck(commandId: commandId, result: .rejected(reason: "missingWeightUnit"))
                    )
                }
                return .ignored
            } catch {
                if let commandId = commandId(fromPayload: payload) {
                    return .rejectedCommand(
                        WatchCommandAck(commandId: commandId, result: .rejected(reason: "undecodable"))
                    )
                }
                return .ignored
            }
        case .ack:
            if let ack = try? decodeAck(payload) {
                return .ack(ack)
            }
            return .ignored
        }
    }

    public static func commandId(fromPayload data: Data) -> UUID? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let raw = object["commandId"] as? String {
            return UUID(uuidString: raw)
        }
        return nil
    }

    public enum Envelope: Equatable {
        case snapshot(WatchWorkoutSnapshot)
        case command(WatchLogSetCommand)
        case ack(WatchCommandAck)
    }

    private static func envelope(kind: Kind, payload: Data) -> [String: Any] {
        [
            kindKey: kind.rawValue,
            envelopeKey: payload,
        ]
    }

    private static func payloadIsMissingWeightUnit(_ data: Data) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        return object["weightUnit"] == nil
    }
}
