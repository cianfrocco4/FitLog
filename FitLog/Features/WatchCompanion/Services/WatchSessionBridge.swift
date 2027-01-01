import CarbideWatchSync
import Foundation
import Observation
#if canImport(WatchConnectivity)
import WatchConnectivity
#endif

/// iPhone WatchConnectivity bridge. Publishes workout snapshots and applies
/// Watch log commands through the same `logSet` path as the phone checkmark.
@MainActor
final class WatchSessionBridge {
    private var session: WatchWorkoutSessionAdapter
    private let transport: WatchTransport
    private let ledger: AppliedCommandLedger
    private var weightUnit: WatchWeightUnit
    private var lastPublishedSnapshot: WatchWorkoutSnapshot?
    private var isObserving = false
    private weak var observableSession: CurrentWorkoutSessionViewModel?

    init(
        session: WatchWorkoutSessionAdapter,
        transport: WatchTransport,
        ledger: AppliedCommandLedger,
        weightUnit: WatchWeightUnit = .lb
    ) {
        self.session = session
        self.transport = transport
        self.ledger = ledger
        self.weightUnit = weightUnit
        self.observableSession = session as? CurrentWorkoutSessionViewModel
        bindTransport()
    }

    func attach(session: CurrentWorkoutSessionViewModel) {
        self.session = session
        self.observableSession = session
        publishSnapshot()
        observeSession()
    }

    convenience init(session: CurrentWorkoutSessionViewModel) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = support.appendingPathComponent("CarbideWatchSync", isDirectory: true)
        #if canImport(WatchConnectivity)
        let transport: WatchTransport = WCSessionWatchTransport()
        #else
        let transport: WatchTransport = InMemoryWatchTransport()
        #endif
        self.init(
            session: session,
            transport: transport,
            ledger: AppliedCommandLedger(directory: directory),
            weightUnit: Self.storedWeightUnit()
        )
    }

    private static func storedWeightUnit() -> WatchWeightUnit {
        if UserDefaults.standard.string(forKey: "fitlog.weightDisplayUnit")
            == WeightDisplayUnit.kilograms.rawValue {
            return .kg
        }
        return .lb
    }

    func updateWeightUnit(_ unit: WatchWeightUnit) {
        weightUnit = unit
        publishSnapshot()
    }

    func updateWeightUnit(isKilograms: Bool) {
        updateWeightUnit(isKilograms ? .kg : .lb)
    }

    /// Activates WCSession only when WatchConnectivity is supported on this device.
    func activateIfSupported() {
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return }
        #endif
        transport.activate()
        startObservingSession()
        publishSnapshot()
    }

    func publishSnapshot() {
        let snapshot = session.makeWatchWorkoutSnapshot(weightUnit: weightUnit)
        lastPublishedSnapshot = snapshot
        try? transport.updateSnapshot(snapshot)
    }

    /// Applies a Watch command. Duplicate `commandId` values are a no-op.
    @discardableResult
    func handle(_ command: WatchLogSetCommand) -> WatchCommandAck {
        let ack = apply(command)
        Task {
            try? await transport.sendAck(ack)
        }
        publishSnapshot()
        return ack
    }

    private func apply(_ command: WatchLogSetCommand) -> WatchCommandAck {
        if ledger.contains(command.commandId) {
            return WatchCommandAck(commandId: command.commandId, result: .duplicate)
        }

        guard session.isInProgress, let current = session.currentSession, current.id == command.workoutId else {
            return WatchCommandAck(commandId: command.commandId, result: .rejected(reason: "workoutEnded"))
        }

        guard let exerciseIndex = session.watchExerciseIndex(for: command.exerciseId),
              current.exerciseLogs.indices.contains(exerciseIndex)
        else {
            return WatchCommandAck(commandId: command.commandId, result: .rejected(reason: "unknownExercise"))
        }

        let loggedCount = current.exerciseLogs[exerciseIndex].loggedSets.count
        if command.setIndex <= loggedCount {
            ledger.record(command.commandId)
            return WatchCommandAck(commandId: command.commandId, result: .rejected(reason: "setAlreadyLogged"))
        }
        if command.setIndex != loggedCount + 1 {
            return WatchCommandAck(commandId: command.commandId, result: .rejected(reason: "unexpectedSetIndex"))
        }

        if command.schemaVersion != WatchLogSetCommand.currentSchemaVersion {
            return WatchCommandAck(commandId: command.commandId, result: .rejected(reason: "unsupportedVersion"))
        }

        guard command.reps > 0 else {
            return WatchCommandAck(commandId: command.commandId, result: .rejected(reason: "invalidReps"))
        }

        let storedWeight = session.watchStoredPounds(displayWeight: command.weight, unit: command.weightUnit)
        let restTime = session.watchDefaultRestSeconds(exerciseIndex: exerciseIndex)
        let didLog = session.applyWatchLogSet(
            exerciseIndex: exerciseIndex,
            weight: storedWeight,
            reps: command.reps,
            restTime: restTime
        )
        guard didLog else {
            return WatchCommandAck(commandId: command.commandId, result: .rejected(reason: "logFailed"))
        }
        ledger.record(command.commandId)
        return WatchCommandAck(commandId: command.commandId, result: .applied)
    }

    private func bindTransport() {
        transport.onReceiveCommand = { [weak self] command in
            Self.runOnMainActor {
                self?.handle(command)
            }
        }
        transport.onReceiveSnapshot = { _ in }
        transport.onReachabilityChange = { [weak self] reachable in
            guard reachable else { return }
            Task { @MainActor in
                self?.publishSnapshot()
            }
        }
    }

    private func startObservingSession() {
        guard !isObserving else { return }
        isObserving = true
        observeSession()
    }

    private func observeSession() {
        withObservationTracking {
            _ = session.currentSession
            _ = session.restEndsAt
            _ = session.isInProgress
            if let observable = observableSession {
                _ = observable.currentSession?.exerciseLogs.map(\.loggedSets.count)
                _ = observable.currentSession?.activeExerciseIds
            }
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.publishSnapshot()
                self?.observeSession()
            }
        }
    }

    /// Runs WatchConnectivity command handling before the session callback returns.
    /// `WCSession` invokes `didReceiveMessage` on a background queue (not the main queue), so blocking
    /// the main run loop from that queue cannot self-deadlock. On the main thread we apply in-place.
    private static func runOnMainActor(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(work)
        } else {
            DispatchQueue.main.asyncAndWait {
                MainActor.assumeIsolated(work)
            }
        }
    }
}
