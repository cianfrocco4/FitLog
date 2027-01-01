import Foundation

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
    }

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
        try decoder.decode(WatchWorkoutSnapshot.self, from: data)
    }

    public static func encodeCommand(_ command: WatchLogSetCommand) throws -> Data {
        try encoder.encode(command)
    }

    public static func decodeCommand(_ data: Data) throws -> WatchLogSetCommand {
        try decoder.decode(WatchLogSetCommand.self, from: data)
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
}
