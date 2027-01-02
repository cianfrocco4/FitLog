import Foundation

/// iPhone → Watch acknowledgement for a `WatchLogSetCommand`.
/// Frozen public API for Carbide 1.7 Watch MVP.
public struct WatchCommandAck: Codable, Sendable, Equatable {
    public var commandId: UUID
    public var result: WatchCommandAckResult

    public init(commandId: UUID, result: WatchCommandAckResult) {
        self.commandId = commandId
        self.result = result
    }
}

public enum WatchCommandAckResult: Codable, Sendable, Equatable {
    case applied
    case duplicate
    case rejected(reason: String)

    private enum CodingKeys: String, CodingKey {
        case kind
        case reason
    }

    private enum Kind: String, Codable {
        case applied
        case duplicate
        case rejected
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(Kind.self, forKey: .kind)
        switch kind {
        case .applied:
            self = .applied
        case .duplicate:
            self = .duplicate
        case .rejected:
            self = .rejected(reason: try container.decode(String.self, forKey: .reason))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .applied:
            try container.encode(Kind.applied, forKey: .kind)
        case .duplicate:
            try container.encode(Kind.duplicate, forKey: .kind)
        case .rejected(let reason):
            try container.encode(Kind.rejected, forKey: .kind)
            try container.encode(reason, forKey: .reason)
        }
    }
}
