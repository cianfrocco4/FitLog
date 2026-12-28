//
//  ActiveWorkoutTimerIsolation.swift
//  FitLog
//
//  Elapsed and rest formatting from stable reference dates. Leaf timer
//  views tick locally; parent sheets never observe a 1-second counter.
//

import Foundation

enum ActiveWorkoutTimerIsolation {
    static let tickInterval: TimeInterval = 1

    /// Elapsed workout seconds from the session start, excluding paused time.
    static func elapsedSeconds(
        now: Date,
        startTime: Date,
        totalPausedDuration: TimeInterval,
        pausedAt: Date?
    ) -> Int {
        let end = pausedAt ?? now
        return max(0, Int(end.timeIntervalSince(startTime) - totalPausedDuration))
    }

    /// Rest remaining seconds derived from the countdown end date.
    static func remainingRestSeconds(now: Date, endsAt: Date?) -> Int {
        guard let endsAt else { return 0 }
        return max(0, Int(ceil(endsAt.timeIntervalSince(now))))
    }

    static func formatElapsed(seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    static func restPillText(remainingSeconds: Int) -> String? {
        guard remainingSeconds > 0 else { return nil }
        if remainingSeconds >= 60 {
            let minutes = remainingSeconds / 60
            let seconds = remainingSeconds % 60
            return String(format: "Rest %d:%02d", minutes, seconds)
        }
        return "Rest \(remainingSeconds)s"
    }
}

struct ActiveWorkoutElapsedTimerSnapshot: Equatable, Sendable {
    let startTime: Date
    let totalPausedDuration: TimeInterval
    let pausedAt: Date?

    func elapsedSeconds(at now: Date) -> Int {
        ActiveWorkoutTimerIsolation.elapsedSeconds(
            now: now,
            startTime: startTime,
            totalPausedDuration: totalPausedDuration,
            pausedAt: pausedAt
        )
    }

    func formattedElapsed(at now: Date) -> String {
        ActiveWorkoutTimerIsolation.formatElapsed(seconds: elapsedSeconds(at: now))
    }
}

struct ActiveWorkoutRestTimerSnapshot: Equatable, Sendable {
    let endsAt: Date?
    let totalSeconds: Int

    var isActive: Bool { endsAt != nil }

    func remainingSeconds(at now: Date) -> Int {
        ActiveWorkoutTimerIsolation.remainingRestSeconds(now: now, endsAt: endsAt)
    }
}
