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

public enum WatchWorkoutScreenSelector {
    public static func displayPhase(
        snapshot: WatchWorkoutSnapshot,
        isReachable: Bool,
        pendingSyncCount: Int,
        showingLogConfirmation: Bool,
        now: Date
    ) -> WatchWorkoutDisplayPhase {
        if showingLogConfirmation {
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