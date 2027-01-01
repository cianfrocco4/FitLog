import Foundation
import OSLog

/// Watch-side persisted FIFO of unacked log commands.
/// Frozen public API for Carbide 1.7 Watch MVP.
public final class WatchCommandOutbox: @unchecked Sendable {
    public static let defaultFileName = "carbide-watch-command-outbox.json"

    private static let logger = Logger(subsystem: "com.acianfrocco.FitLog", category: "CarbideWatchSync")

    private let fileURL: URL
    private let lock = NSLock()
    private var commands: [WatchLogSetCommand]

    public init(fileURL: URL) {
        self.fileURL = fileURL
        self.commands = Self.load(from: fileURL)
    }

    public convenience init(directory: URL) {
        self.init(fileURL: directory.appendingPathComponent(Self.defaultFileName))
    }

    public func pendingCommands() -> [WatchLogSetCommand] {
        lock.lock()
        defer { lock.unlock() }
        return commands
    }

    public func enqueue(_ command: WatchLogSetCommand) throws {
        lock.lock()
        defer { lock.unlock() }
        if commands.contains(where: { $0.commandId == command.commandId }) {
            return
        }
        commands.append(command)
        try persistLocked()
    }

    public func acknowledge(_ ack: WatchCommandAck) throws {
        lock.lock()
        defer { lock.unlock() }
        commands.removeAll { $0.commandId == ack.commandId }
        try persistLocked()
    }

    /// Sends every pending command in FIFO order. Commands stay queued until an ack arrives.
    public func replay(using transport: WatchTransport) async throws {
        let snapshot = pendingCommands()
        for command in snapshot {
            try await transport.sendCommand(command)
        }
    }

    private func persistLocked() throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try WatchSyncCodec.encodeOutbox(commands)
        try data.write(to: fileURL, options: .atomic)
    }

    private static func load(from fileURL: URL) -> [WatchLogSetCommand] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        do {
            let data = try Data(contentsOf: fileURL)
            return try WatchSyncCodec.decodeOutbox(data)
        } catch {
            logger.error("Failed to load Watch command outbox at \(fileURL.path, privacy: .public): \(String(describing: error), privacy: .public)")
            return []
        }
    }
}

extension WatchSyncCodec {
    static func encodeOutbox(_ commands: [WatchLogSetCommand]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(commands)
    }

    static func decodeOutbox(_ data: Data) throws -> [WatchLogSetCommand] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([WatchLogSetCommand].self, from: data)
    }
}
