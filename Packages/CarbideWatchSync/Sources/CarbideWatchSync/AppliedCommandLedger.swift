import Foundation

/// iPhone-side bounded ledger of applied Watch command IDs.
/// Persisted as JSON (not SwiftData). Frozen public API for Carbide 1.7 Watch MVP.
public final class AppliedCommandLedger: @unchecked Sendable {
    public static let defaultFileName = "carbide-watch-applied-commands.json"
    public static let defaultCapacity = 256

    private let fileURL: URL?
    private let defaults: UserDefaults?
    private let defaultsKey: String
    private let capacity: Int
    private let lock = NSLock()
    private var orderedIds: [UUID]
    private var idSet: Set<UUID>

    public init(fileURL: URL, capacity: Int = AppliedCommandLedger.defaultCapacity) {
        self.fileURL = fileURL
        self.defaults = nil
        self.defaultsKey = ""
        self.capacity = max(1, capacity)
        let loaded = Self.load(from: fileURL)
        self.orderedIds = loaded
        self.idSet = Set(loaded)
        trimLocked()
    }

    public convenience init(directory: URL, capacity: Int = AppliedCommandLedger.defaultCapacity) {
        self.init(
            fileURL: directory.appendingPathComponent(Self.defaultFileName),
            capacity: capacity
        )
    }

    public init(
        userDefaults: UserDefaults,
        key: String = "carbide.watch.appliedCommandIds",
        capacity: Int = AppliedCommandLedger.defaultCapacity
    ) {
        self.fileURL = nil
        self.defaults = userDefaults
        self.defaultsKey = key
        self.capacity = max(1, capacity)
        let loaded = (userDefaults.array(forKey: key) as? [String] ?? []).compactMap(UUID.init(uuidString:))
        self.orderedIds = loaded
        self.idSet = Set(loaded)
        trimLocked()
    }

    public func contains(_ commandId: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return idSet.contains(commandId)
    }

    /// Records `commandId`. Returns `false` when it was already present (duplicate).
    @discardableResult
    public func record(_ commandId: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if idSet.contains(commandId) {
            return false
        }
        orderedIds.append(commandId)
        idSet.insert(commandId)
        trimLocked()
        persistLocked()
        return true
    }

    private func trimLocked() {
        while orderedIds.count > capacity {
            let removed = orderedIds.removeFirst()
            idSet.remove(removed)
        }
    }

    private func persistLocked() {
        if let fileURL {
            let directory = fileURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let payload = orderedIds.map(\.uuidString)
            if let data = try? JSONEncoder().encode(payload) {
                try? data.write(to: fileURL, options: .atomic)
            }
            return
        }
        defaults?.set(orderedIds.map(\.uuidString), forKey: defaultsKey)
    }

    private static func load(from fileURL: URL) -> [UUID] {
        guard let data = try? Data(contentsOf: fileURL),
              let payload = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return payload.compactMap(UUID.init(uuidString:))
    }
}
