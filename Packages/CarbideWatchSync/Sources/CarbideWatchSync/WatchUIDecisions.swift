import Foundation

/// Crown stepping and display helpers for the Watch workout UI (additive 1.7 API).
public enum WatchCrownMath {
    public static func weightStep(for unit: WatchWeightUnit) -> Double {
        switch unit {
        case .lb: return 5
        case .kg: return 2.5
        }
    }

    public static func applyWeightDelta(
        _ value: Double,
        delta: Double,
        unit: WatchWeightUnit
    ) -> Double {
        let step = weightStep(for: unit)
        let steps = delta >= 0 ? ceil(delta / step) : floor(delta / step)
        let next = value + steps * step
        return max(0, next)
    }

    public static func applyRepsDelta(_ value: Int, delta: Double) -> Int {
        let steps = delta >= 0 ? Int(ceil(delta)) : Int(floor(delta))
        return max(0, value + steps)
    }

    public static func formatWeight(_ value: Double) -> String {
        if value == floor(value) {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }
}

public enum WatchRestCountdownFormat {
    public static func label(secondsRemaining: Int) -> String {
        let clamped = max(0, secondsRemaining)
        let minutes = clamped / 60
        let seconds = clamped % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

/// Pure haptic trigger decisions for rest countdown (watchOS plays the actual haptics).
public struct WatchRestHapticPolicy: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        case warningAtThreeSeconds
        case completedAtZero
    }

    public private(set) var firedWarning = false
    public private(set) var firedCompletion = false

    public init() {}

    public mutating func reset() {
        firedWarning = false
        firedCompletion = false
    }

    /// Returns events that should fire when `secondsRemaining` updates.
    public mutating func events(whenSecondsRemaining seconds: Int) -> [Event] {
        var events: [Event] = []
        if seconds <= 3, seconds > 0, !firedWarning {
            firedWarning = true
            events.append(.warningAtThreeSeconds)
        }
        if seconds <= 0, !firedCompletion {
            firedCompletion = true
            events.append(.completedAtZero)
        }
        return events
    }
}

public enum WatchWorkoutDisplayPhase: Equatable, Sendable {
    case idleNoWorkout
    case activeSet(showsUnreachableBanner: Bool)
    case restCountdown(showsUnreachableBanner: Bool)
    case logConfirmation
    case waitingForPhone(reason: String)
}

public enum WatchActiveSetPresentation: Equatable, Sendable {
    case strengthLogging
    case cardioOnPhone
}

/// When Log Set is disabled and what copy to show on the Watch set screen.
public enum WatchSetLoggingUI {
    public static func activeSetPresentation(for snapshot: WatchWorkoutSnapshot) -> WatchActiveSetPresentation {
        guard snapshot.isActive else { return .strengthLogging }
        if WatchWorkoutScreenSelector.isCardioCompanionSnapshot(snapshot) {
            return .cardioOnPhone
        }
        return .strengthLogging
    }

    public static func logSetDisabledReason(
        snapshot: WatchWorkoutSnapshot,
        editableReps: Int,
        isLogging: Bool,
        hasPendingCommandForCurrentSet: Bool = false,
        logAckUIState: WatchLogAckUIState = .idle,
        isReachable: Bool = true
    ) -> String? {
        switch activeSetPresentation(for: snapshot) {
        case .cardioOnPhone:
            return nil
        case .strengthLogging:
            if canLogSet(
                snapshot: snapshot,
                editableReps: editableReps,
                isLogging: isLogging,
                hasPendingCommandForCurrentSet: hasPendingCommandForCurrentSet
            ) {
                return nil
            }
            if hasPendingCommandForCurrentSet {
                return WatchLogAckUI.statusMessage(for: logAckUIState)
                    ?? WatchLogAckUI.pendingStatusMessage(isReachable: isReachable)
            }
            if isLogging {
                return WatchLogAckUI.pendingStatusMessage(isReachable: isReachable)
            }
            if !snapshot.isActive {
                return "Waiting for iPhone…"
            }
            if snapshot.setIndex < 1 {
                return "Start logging on iPhone"
            }
            if editableReps <= 0 {
                return "Turn the Crown to set reps"
            }
            return "Can't log this set"
        }
    }

    public static func canLogSet(
        snapshot: WatchWorkoutSnapshot,
        editableReps: Int,
        isLogging: Bool,
        hasPendingCommandForCurrentSet: Bool = false
    ) -> Bool {
        guard snapshot.isActive, !isLogging, !hasPendingCommandForCurrentSet else { return false }
        guard activeSetPresentation(for: snapshot) == .strengthLogging else { return false }
        guard snapshot.setIndex >= 1, editableReps > 0 else { return false }
        return true
    }

    public static func hasPendingCommand(
        for snapshot: WatchWorkoutSnapshot,
        in pending: [WatchLogSetCommand]
    ) -> Bool {
        pending.contains { command in
            command.workoutId == snapshot.workoutId
                && command.exerciseId == snapshot.exerciseId
                && command.setIndex == snapshot.setIndex
        }
    }
}

/// Weight × reps captured when the user taps Log Set (confirmation copy after ack).
public struct WatchLoggedSetSummary: Equatable, Sendable {
    public var weight: Double
    public var reps: Int
    public var weightUnit: WatchWeightUnit

    public init(weight: Double, reps: Int, weightUnit: WatchWeightUnit) {
        self.weight = weight
        self.reps = reps
        self.weightUnit = weightUnit
    }

    public var confirmationLine: String {
        let formatted = WatchCrownMath.formatWeight(weight)
        return "\(formatted) \(weightUnit.rawValue) × \(reps)"
    }
}

/// Outcome UI after Log Set until the next log attempt (pure decisions).
public enum WatchLogAckUIState: Equatable, Sendable {
    case idle
    case awaitingAckReachable
    case queuedOnWatch
    case confirmed(WatchLoggedSetSummary)
}

public enum WatchLogAckUI {
    public static func showsLogConfirmationScreen(for state: WatchLogAckUIState) -> Bool {
        if case .confirmed = state { return true }
        return false
    }

    public static let ackTimeoutSeconds: TimeInterval = 5

    public static func pendingStatusMessage(isReachable: Bool) -> String {
        isReachable ? "Sending…" : "Saved — syncs to iPhone"
    }

    public static func statusMessage(for state: WatchLogAckUIState) -> String? {
        switch state {
        case .awaitingAckReachable:
            return pendingStatusMessage(isReachable: true)
        case .queuedOnWatch:
            return pendingStatusMessage(isReachable: false)
        case .idle, .confirmed:
            return nil
        }
    }

    public static func afterEnqueue(isReachable: Bool) -> WatchLogAckUIState {
        isReachable ? .awaitingAckReachable : .queuedOnWatch
    }

    /// Rebuilds ack UI after Watch relaunch from the persisted outbox.
    public static func restoredState(pendingCount: Int, isReachable: Bool) -> WatchLogAckUIState {
        guard pendingCount > 0 else { return .idle }
        return afterEnqueue(isReachable: isReachable)
    }

    public static func afterAckTimeout(current: WatchLogAckUIState) -> WatchLogAckUIState {
        switch current {
        case .awaitingAckReachable:
            return .queuedOnWatch
        case .idle, .queuedOnWatch, .confirmed:
            return current
        }
    }

    public static func afterReachabilityChange(
        current: WatchLogAckUIState,
        isReachable: Bool,
        pendingCount: Int
    ) -> WatchLogAckUIState {
        guard pendingCount > 0 else {
            switch current {
            case .confirmed:
                return current
            case .idle, .awaitingAckReachable, .queuedOnWatch:
                return .idle
            }
        }
        switch current {
        case .confirmed:
            return current
        case .idle, .awaitingAckReachable, .queuedOnWatch:
            return afterEnqueue(isReachable: isReachable)
        }
    }

    public static func shouldRequestSnapshotAfterRejection(_ ack: WatchCommandAck) -> Bool {
        guard case .rejected(let reason) = ack.result else { return false }
        switch reason {
        case "unexpectedSetIndex", "setAlreadyLogged", "unknownExercise", "workoutEnded":
            return true
        default:
            return false
        }
    }

    public static func afterAck(
        _ ack: WatchCommandAck,
        summary: WatchLoggedSetSummary,
        currentState: WatchLogAckUIState
    ) -> WatchLogAckUIState {
        switch ack.result {
        case .applied, .duplicate:
            return .confirmed(summary)
        case .rejected:
            return currentState == .idle ? .idle : .idle
        }
    }

    public static func rejectionMessage(for ack: WatchCommandAck) -> String? {
        guard case .rejected(let reason) = ack.result else { return nil }
        return WatchCommandRejectionMessage.userMessage(for: reason)
    }
}

/// iPhone snapshots are the only source of exercise, set index, prefill, and cardio vs strength.
public enum WatchPhoneSnapshotPolicy {
    public static func shouldKeepCrownEdits(
        current: WatchWorkoutSnapshot,
        incoming: WatchWorkoutSnapshot,
        hasInProgressCrownEdits: Bool,
        crownEditWeightUnit: WatchWeightUnit? = nil
    ) -> Bool {
        guard hasInProgressCrownEdits else { return false }
        let editUnit = crownEditWeightUnit ?? current.weightUnit
        return current.workoutId == incoming.workoutId
            && current.exerciseId == incoming.exerciseId
            && current.setIndex == incoming.setIndex
            && editUnit == incoming.weightUnit
    }

    /// Incoming snapshots always replace Watch workout state. Crown values may be kept separately.
    public static func appliedSnapshot(incoming: WatchWorkoutSnapshot) -> WatchWorkoutSnapshot {
        incoming
    }
}

public enum WatchRestCompletion {
    public static let waitingReason = "Waiting for iPhone…"
    public static let unreachableWaitingReason = "Waiting for iPhone… iPhone unreachable"

    /// Rest ending never synthesizes set index, exercise, or prefill.
    public static func snapshotAfterRest(from phoneSnapshot: WatchWorkoutSnapshot) -> WatchWorkoutSnapshot {
        phoneSnapshot
    }

    public static func shouldShowWaitingForPhone(
        snapshot: WatchWorkoutSnapshot,
        isReachable: Bool,
        restCompleted: Bool
    ) -> Bool {
        guard restCompleted else { return false }
        return !snapshot.isActive || !isReachable
    }

    /// After rest, keep the last phone snapshot on screen when it is still active so offline logging remains possible.
    public static func showsLastSnapshotAlongsideWaiting(
        snapshot: WatchWorkoutSnapshot,
        restCompleted: Bool
    ) -> Bool {
        restCompleted && snapshot.isActive
    }

    public static func waitingReason(isReachable: Bool) -> String {
        isReachable ? waitingReason : unreachableWaitingReason
    }
}

public enum WatchCommandRejectionMessage {
    public static func userMessage(for reason: String) -> String {
        switch reason {
        case "invalidReps":
            return "Couldn't log: reps must be at least 1"
        case "unsupportedVersion":
            return "Couldn't log: update Carbide on iPhone"
        case "missingWeightUnit":
            return "Couldn't log: missing weight unit"
        case "undecodable":
            return "Couldn't log: command unreadable"
        case "workoutEnded":
            return "Couldn't log: workout ended on iPhone"
        case "unknownExercise":
            return "Couldn't log: exercise not found"
        case "setAlreadyLogged":
            return "Couldn't log: set already logged"
        case "unexpectedSetIndex":
            return "Couldn't log: wrong set number"
        case "logFailed":
            return "Couldn't log: use iPhone for this exercise"
        default:
            return "Couldn't log set"
        }
    }
}

public enum WatchWorkoutScreenSelector {
    /// Cardio rows publish an active snapshot with no upcoming strength set.
    public static func isCardioCompanionSnapshot(_ snapshot: WatchWorkoutSnapshot) -> Bool {
        snapshot.isActive && snapshot.setIndex < 1 && snapshot.totalSets < 1
    }
    public static func displayPhase(
        snapshot: WatchWorkoutSnapshot,
        isReachable: Bool,
        pendingSyncCount: Int,
        logAckUIState: WatchLogAckUIState,
        now: Date,
        restDismissed: Bool = false
    ) -> WatchWorkoutDisplayPhase {
        if WatchLogAckUI.showsLogConfirmationScreen(for: logAckUIState) {
            return .logConfirmation
        }
        let restStillActive: Bool = {
            guard !restDismissed, let endsAt = snapshot.restEndsAt else { return false }
            return endsAt > now
        }()
        let restCompleted = restDismissed || (snapshot.restEndsAt.map { $0 <= now } ?? false)
        if restCompleted, !isReachable {
            return .waitingForPhone(reason: WatchRestCompletion.waitingReason(isReachable: false))
        }
        guard snapshot.isActive else {
            return .idleNoWorkout
        }
        let offlineBanner = !isReachable && pendingSyncCount > 0
        if restStillActive {
            return .restCountdown(showsUnreachableBanner: offlineBanner)
        }
        return .activeSet(showsUnreachableBanner: offlineBanner)
    }

    public static func idleUnreachablePendingCount(
        snapshot: WatchWorkoutSnapshot,
        isReachable: Bool,
        pendingSyncCount: Int
    ) -> Int? {
        guard snapshot.isActive, !isReachable, pendingSyncCount > 0 else { return nil }
        return pendingSyncCount
    }
}