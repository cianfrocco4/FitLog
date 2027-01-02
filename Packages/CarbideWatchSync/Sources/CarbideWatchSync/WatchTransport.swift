import Foundation

/// Phone/Watch transport. WCSession and the in-memory fake both conform.
/// Frozen public API for Carbide 1.7 Watch MVP.
public protocol WatchTransport: AnyObject {
    var isReachable: Bool { get }

    /// Invoke `reply` after the command has been applied on the main actor (WCSession reply must complete within its timeout).
    var onReceiveCommand: ((WatchLogSetCommand, @escaping @Sendable () -> Void) -> Void)? { get set }
    var onReceiveAck: ((WatchCommandAck) -> Void)? { get set }
    var onReceiveSnapshot: ((WatchWorkoutSnapshot) -> Void)? { get set }
    var onReachabilityChange: ((Bool) -> Void)? { get set }
    var onSnapshotRequested: (() -> Void)? { get set }

    func activate()
    func sendCommand(_ command: WatchLogSetCommand) async throws
    func sendAck(_ ack: WatchCommandAck) async throws
    func updateSnapshot(_ snapshot: WatchWorkoutSnapshot) throws
    /// Re-delivers the latest iPhone snapshot when the Watch needs to resync.
    func requestSnapshot()
}

public extension WatchTransport {
    func requestSnapshot() {}
    var onSnapshotRequested: (() -> Void)? {
        get { nil }
        set { _ = newValue }
    }
}

public enum WatchTransportError: Error, Equatable {
    case notActivated
    case encodingFailed
    case sessionUnavailable
}
