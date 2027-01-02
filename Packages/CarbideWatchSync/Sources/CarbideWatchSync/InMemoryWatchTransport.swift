import Foundation

/// In-memory phone/Watch pair for unit tests. Frozen public API for Carbide 1.7 Watch MVP.
public final class InMemoryWatchTransport: WatchTransport, @unchecked Sendable {
    public var onReceiveCommand: ((WatchLogSetCommand, @escaping @Sendable () -> Void) -> Void)?
    public var onReceiveAck: ((WatchCommandAck) -> Void)?
    public var onReceiveSnapshot: ((WatchWorkoutSnapshot) -> Void)?
    public var onReachabilityChange: ((Bool) -> Void)?
    public var onSnapshotRequested: (() -> Void)?

    private let lock = NSLock()
    private weak var peer: InMemoryWatchTransport?
    private var reachable: Bool
    private var queuedCommands: [WatchLogSetCommand] = []
    private var queuedAcks: [WatchCommandAck] = []
    private var latestSnapshot: WatchWorkoutSnapshot?
    /// When true, the next ack send is dropped so tests can simulate a lost ack.
    public var dropNextAck = false
    public private(set) var sentCommands: [WatchLogSetCommand] = []
    public private(set) var sentAcks: [WatchCommandAck] = []

    public var isReachable: Bool {
        lock.lock()
        defer { lock.unlock() }
        return reachable
    }

    public init(reachable: Bool = true) {
        self.reachable = reachable
    }

    public static func makePair(reachable: Bool = true) -> (phone: InMemoryWatchTransport, watch: InMemoryWatchTransport) {
        let phone = InMemoryWatchTransport(reachable: reachable)
        let watch = InMemoryWatchTransport(reachable: reachable)
        phone.peer = watch
        watch.peer = phone
        return (phone, watch)
    }

    public func activate() {}

    public func setReachable(_ isReachable: Bool) {
        lock.lock()
        reachable = isReachable
        peer?.lock.lock()
        peer?.reachable = isReachable
        peer?.lock.unlock()
        let snapshot = latestSnapshot
        lock.unlock()

        onReachabilityChange?(isReachable)
        peer?.onReachabilityChange?(isReachable)

        if isReachable {
            flushQueue()
            peer?.flushQueue()
            if let snapshot {
                peer?.onReceiveSnapshot?(snapshot)
            } else if let peerSnapshot = peer?.latestSnapshot {
                onReceiveSnapshot?(peerSnapshot)
            }
        }
    }

    public func sendCommand(_ command: WatchLogSetCommand) async throws {
        deliverCommand(command)
    }

    public func sendAck(_ ack: WatchCommandAck) async throws {
        deliverAck(ack)
    }

    private func deliverCommand(_ command: WatchLogSetCommand) {
        lock.lock()
        sentCommands.append(command)
        let isReachableNow = reachable
        if !isReachableNow {
            queuedCommands.append(command)
            lock.unlock()
            return
        }
        let peer = self.peer
        lock.unlock()
        if let handler = peer?.onReceiveCommand {
            handler(command) {}
        }
    }

    private func deliverAck(_ ack: WatchCommandAck) {
        lock.lock()
        sentAcks.append(ack)
        if dropNextAck {
            dropNextAck = false
            lock.unlock()
            return
        }
        let isReachableNow = reachable
        if !isReachableNow {
            queuedAcks.append(ack)
            lock.unlock()
            return
        }
        let peer = self.peer
        lock.unlock()
        peer?.onReceiveAck?(ack)
    }

    public func updateSnapshot(_ snapshot: WatchWorkoutSnapshot) throws {
        lock.lock()
        latestSnapshot = snapshot
        let isReachableNow = reachable
        let peer = self.peer
        lock.unlock()
        if isReachableNow {
            peer?.onReceiveSnapshot?(snapshot)
        }
    }

    public func requestSnapshot() {
        lock.lock()
        let peer = self.peer
        let isReachableNow = reachable
        let localSnapshot = latestSnapshot
        lock.unlock()
        if isReachableNow {
            peer?.onSnapshotRequested?()
            if let peerSnapshot = peer?.latestSnapshotValue() {
                onReceiveSnapshot?(peerSnapshot)
            }
        } else if let localSnapshot {
            onReceiveSnapshot?(localSnapshot)
        }
    }

    fileprivate func latestSnapshotValue() -> WatchWorkoutSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return latestSnapshot
    }

    private func flushQueue() {
        lock.lock()
        let commands = queuedCommands
        let acks = queuedAcks
        queuedCommands.removeAll()
        queuedAcks.removeAll()
        let peer = self.peer
        lock.unlock()
        for command in commands {
            if let handler = peer?.onReceiveCommand {
                handler(command) {}
            }
        }
        for ack in acks {
            peer?.onReceiveAck?(ack)
        }
    }
}
