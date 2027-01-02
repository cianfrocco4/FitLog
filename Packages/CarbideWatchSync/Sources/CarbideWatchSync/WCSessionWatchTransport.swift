import Foundation

#if canImport(WatchConnectivity)
import WatchConnectivity

/// WatchConnectivity transport.
/// Uses `sendMessage` when reachable, `transferUserInfo` otherwise, and
/// `updateApplicationContext` for snapshots.
/// Frozen public API for Carbide 1.7 Watch MVP.
public final class WCSessionWatchTransport: NSObject, WatchTransport, WCSessionDelegate, @unchecked Sendable {
    public var onReceiveCommand: ((WatchLogSetCommand, @escaping @Sendable () -> Void) -> Void)?
    public var onReceiveAck: ((WatchCommandAck) -> Void)?
    public var onReceiveSnapshot: ((WatchWorkoutSnapshot) -> Void)?
    public var onReachabilityChange: ((Bool) -> Void)?
    public var onSnapshotRequested: (() -> Void)?

    private let session: WCSession?
    private let lock = NSLock()
    private var activated = false
    private var pendingSnapshot: WatchWorkoutSnapshot?

    public var isReachable: Bool {
        session?.isReachable ?? false
    }

    public override init() {
        if WCSession.isSupported() {
            self.session = WCSession.default
        } else {
            self.session = nil
        }
        super.init()
    }

    public func activate() {
        guard let session else { return }
        lock.lock()
        let already = activated
        activated = true
        lock.unlock()
        session.delegate = self
        if !already || session.activationState != .activated {
            session.activate()
        }
        if session.activationState == .activated {
            deliverApplicationContext(session.receivedApplicationContext)
            flushPendingSnapshotIfNeeded()
        }
    }

    public func sendCommand(_ command: WatchLogSetCommand) async throws {
        let dictionary = try WatchSyncCodec.dictionary(forCommand: command)
        try await sendLiveOrQueued(dictionary)
    }

    public func sendAck(_ ack: WatchCommandAck) async throws {
        let dictionary = try WatchSyncCodec.dictionary(forAck: ack)
        try await sendLiveOrQueued(dictionary)
    }

    public func updateSnapshot(_ snapshot: WatchWorkoutSnapshot) throws {
        guard let session, WCSession.isSupported() else { return }
        if session.activationState != .activated {
            lock.lock()
            pendingSnapshot = snapshot
            lock.unlock()
            session.activate()
            return
        }
        try publishActivatedSnapshot(snapshot, on: session)
    }

    private func publishActivatedSnapshot(_ snapshot: WatchWorkoutSnapshot, on session: WCSession) throws {
        let dictionary = try WatchSyncCodec.dictionary(forSnapshot: snapshot)
        try session.updateApplicationContext(dictionary)
        if session.isReachable {
            session.sendMessage(dictionary, replyHandler: nil, errorHandler: nil)
        }
    }

    private func flushPendingSnapshotIfNeeded() {
        guard let session, session.activationState == .activated else { return }
        lock.lock()
        let snapshot = pendingSnapshot
        pendingSnapshot = nil
        lock.unlock()
        guard let snapshot else { return }
        try? publishActivatedSnapshot(snapshot, on: session)
    }

    public func requestSnapshot() {
        guard let session, session.activationState == .activated else { return }
        deliverApplicationContext(session.receivedApplicationContext)
        if session.isReachable {
            session.sendMessage(
                [WatchSyncCodec.kindKey: "snapshotRequest"],
                replyHandler: { [weak self] reply in
                    self?.handleIncoming(reply)
                },
                errorHandler: nil
            )
        }
    }

    private func sendLiveOrQueued(_ dictionary: [String: Any]) async throws {
        guard let session, WCSession.isSupported() else {
            throw WatchTransportError.sessionUnavailable
        }
        if session.activationState != .activated {
            session.activate()
        }
        if session.isReachable {
            do {
                try await sendMessage(dictionary, on: session)
                return
            } catch {
                session.transferUserInfo(dictionary)
                return
            }
        }
        session.transferUserInfo(dictionary)
    }

    private func sendMessage(_ dictionary: [String: Any], on session: WCSession) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            session.sendMessage(dictionary, replyHandler: { _ in
                continuation.resume()
            }, errorHandler: { error in
                continuation.resume(throwing: error)
            })
        }
    }

    private func handleIncoming(_ dictionary: [String: Any], replyHandler: (([String: Any]) -> Void)? = nil) {
        if dictionary[WatchSyncCodec.kindKey] as? String == "snapshotRequest" {
            onSnapshotRequested?()
            replyHandler?([:])
            return
        }
        switch WatchSyncCodec.interpretInbound(dictionary) {
        case .snapshot(let snapshot):
            onReceiveSnapshot?(snapshot)
            replyHandler?([:])
        case .command(let command):
            if let onReceiveCommand {
                onReceiveCommand(command) {
                    replyHandler?([:])
                }
            } else {
                replyHandler?([:])
            }
        case .ack(let ack):
            onReceiveAck?(ack)
            replyHandler?([:])
        case .rejectedCommand(let ack):
            Task {
                try? await sendAck(ack)
            }
            replyHandler?([:])
        case .ignoredSnapshot, .ignored:
            replyHandler?([:])
        }
    }

    private func deliverApplicationContext(_ dictionary: [String: Any]) {
        guard !dictionary.isEmpty else { return }
        handleIncoming(dictionary)
    }

    public func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        if activationState == .activated {
            deliverApplicationContext(session.receivedApplicationContext)
            flushPendingSnapshotIfNeeded()
            onReachabilityChange?(session.isReachable)
        }
    }

    public func sessionReachabilityDidChange(_ session: WCSession) {
        onReachabilityChange?(session.isReachable)
    }

    public func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleIncoming(message)
    }

    public func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        handleIncoming(message, replyHandler: replyHandler)
    }

    public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handleIncoming(userInfo)
    }

    public func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        deliverApplicationContext(applicationContext)
    }

    #if os(iOS)
    public func sessionDidBecomeInactive(_ session: WCSession) {}

    public func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
    #endif
}
#endif
