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
        logAckUIState: WatchLogAckUIState = .idle
    ) -> String? {
        switch activeSetPresentation(for: snapshot) {
        case .cardioOnPhone:
            return nil
        case .strengthLogging:
            if hasPendingCommandForCurrentSet, let status = WatchLogAckUI.statusMessage(for: logAckUIState) {
                return status
            }
            if isLogging {
                return "Sending to iPhone…"
            }
            if snapshot.setIndex < 1 {
                return "Start logging on iPhone"
            }
            if editableReps <= 0 {
                return "Turn the Crown to set reps"
            }
            return nil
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

    public static func statusMessage(for state: WatchLogAckUIState) -> String? {
        switch state {
        case .awaitingAckReachable:
            return "Sending to iPhone…"
        case .queuedOnWatch:
            return "Saved on Watch — will sync to iPhone"
        case .idle, .confirmed:
            return nil
        }
    }

    public static func afterEnqueue(isReachable: Bool) -> WatchLogAckUIState {
        isReachable ? .awaitingAckReachable : .queuedOnWatch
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

public enum WatchRestAdvance {
    /// Clears rest and ensures the upcoming set index matches the set after `lastLoggedSetIndex` when known.
    public static func snapshotAfterRest(
        from snapshot: WatchWorkoutSnapshot,
        lastLoggedSetIndex: Int?,
        lastLoggedWeight: Double,
        lastLoggedReps: Int
    ) -> WatchWorkoutSnapshot {
        var next = snapshot
        next.restEndsAt = nil
        let targetIndex: Int
        if let lastLoggedSetIndex {
            targetIndex = max(snapshot.setIndex, lastLoggedSetIndex + 1)
        } else {
            targetIndex = snapshot.setIndex
        }
        next.setIndex = targetIndex
        next.totalSets = max(snapshot.totalSets, targetIndex)
        next.prefillWeight = lastLoggedWeight
        next.prefillReps = lastLoggedReps
        return next
    }

    public static func shouldClearLocalOverride(
        phoneSnapshot: WatchWorkoutSnapshot,
        localOverride: WatchWorkoutSnapshot,
        now: Date
    ) -> Bool {
        guard phoneSnapshot.workoutId == localOverride.workoutId else { return true }
        guard phoneSnapshot.exerciseId == localOverride.exerciseId else { return true }
        if phoneSnapshot.setIndex > localOverride.setIndex { return true }
        if phoneSnapshot.setIndex == localOverride.setIndex {
            if phoneSnapshot.restEndsAt == nil { return true }
            if let endsAt = phoneSnapshot.restEndsAt, endsAt <= now { return true }
        }
        return false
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
        now: Date
    ) -> WatchWorkoutDisplayPhase {
        if WatchLogAckUI.showsLogConfirmationScreen(for: logAckUIState) {
            return .logConfirmation
        }
        guard snapshot.isActive else {
            return .idleNoWorkout
        }
        let offlineBanner = !isReachable && pendingSyncCount > 0
        if let endsAt = snapshot.restEndsAt, endsAt > now {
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