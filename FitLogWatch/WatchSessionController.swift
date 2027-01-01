import CarbideWatchSync
import Foundation
import Observation

@Observable
@MainActor
final class WatchSessionController {
    var snapshot: WatchWorkoutSnapshot = .inactive
    var lastAck: WatchCommandAck?
    var isLogging = false

    private let transport: WatchTransport
    private let outbox: WatchCommandOutbox

    init(
        transport: WatchTransport = WCSessionWatchTransport(),
        outbox: WatchCommandOutbox? = nil
    ) {
        self.transport = transport
        self.outbox = outbox ?? WatchCommandOutbox(directory: Self.storeDirectory())
        bind()
    }

    func start() {
        transport.activate()
        Task {
            try? await outbox.replay(using: transport)
        }
    }

    func logCurrentSet() {
        guard snapshot.isActive, !isLogging, snapshot.setIndex >= 1, snapshot.prefillReps > 0 else { return }
        isLogging = true
        let command = WatchLogSetCommand(
            workoutId: snapshot.workoutId,
            exerciseId: snapshot.exerciseId,
            setIndex: snapshot.setIndex,
            weight: snapshot.prefillWeight,
            weightUnit: snapshot.weightUnit,
            reps: snapshot.prefillReps
        )
        do {
            try outbox.enqueue(command)
        } catch {
            isLogging = false
            return
        }
        Task {
            try? await transport.sendCommand(command)
            isLogging = false
        }
    }

    private func bind() {
        transport.onReceiveSnapshot = { [weak self] snapshot in
            Task { @MainActor in
                self?.snapshot = snapshot
            }
        }
        transport.onReceiveAck = { [weak self] ack in
            Task { @MainActor in
                try? self?.outbox.acknowledge(ack)
                self?.lastAck = ack
            }
        }
        transport.onReachabilityChange = { [weak self] reachable in
            guard reachable else { return }
            Task { @MainActor in
                try? await self?.outbox.replay(using: self?.transport ?? InMemoryWatchTransport())
            }
        }
    }

    nonisolated private static func storeDirectory() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("CarbideWatchSync", isDirectory: true)
    }
}
