//
//  InlineTimeSetTimer.swift
//  FitLog
//
//  Hold-timer state for Timed sets. Elapsed time comes from a Date delta
//  plus accumulated seconds so backgrounding stays accurate and the Active
//  Workout sheet never ticks once per second.
//

import Foundation

enum InlineTimeSetTimerFormatting {
    /// Compact hold display: `00:00`, `00:42`, `12:34`, `1:02:05`.
    static func formatHoldDuration(seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}

struct InlineTimeSetTimerState: Equatable, Sendable {
    var logId: UUID?
    var accumulatedSeconds: TimeInterval = 0
    var runningSince: Date?
    var isManualEditing = false

    var isRunning: Bool { runningSince != nil }

    var timelineAnchor: Date { runningSince ?? Date(timeIntervalSince1970: 0) }

    func elapsedSeconds(at now: Date) -> Int {
        let live = runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0
        return min(InlineSetStepperMath.maxTimedSeconds, max(0, Int(accumulatedSeconds + live)))
    }

    func formattedElapsed(at now: Date) -> String {
        InlineTimeSetTimerFormatting.formatHoldDuration(seconds: elapsedSeconds(at: now))
    }

    func snapshot() -> InlineTimeSetTimerSnapshot {
        InlineTimeSetTimerSnapshot(
            accumulatedSeconds: accumulatedSeconds,
            runningSince: runningSince
        )
    }

    mutating func start(at now: Date, logId: UUID) {
        if self.logId != logId {
            reset()
            self.logId = logId
        }
        guard runningSince == nil else { return }
        isManualEditing = false
        runningSince = now
    }

    mutating func pause(at now: Date) {
        guard let runningSince else { return }
        accumulatedSeconds += max(0, now.timeIntervalSince(runningSince))
        self.runningSince = nil
    }

    mutating func toggle(at now: Date, logId: UUID) {
        if isRunning {
            pause(at: now)
        } else {
            start(at: now, logId: logId)
        }
    }

    mutating func resume(at now: Date, logId: UUID) {
        start(at: now, logId: logId)
    }

    mutating func beginManualEditing(at now: Date) {
        pause(at: now)
        isManualEditing = true
    }

    mutating func applyManualSeconds(_ seconds: Int, logId: UUID) {
        self.logId = logId
        runningSince = nil
        accumulatedSeconds = TimeInterval(min(InlineSetStepperMath.maxTimedSeconds, max(0, seconds)))
        isManualEditing = true
    }

    /// Stepper edits pause the hold and become the displayed / logged seconds.
    mutating func applyStepperSeconds(_ seconds: Int, logId: UUID) {
        self.logId = logId
        runningSince = nil
        accumulatedSeconds = TimeInterval(min(InlineSetStepperMath.maxTimedSeconds, max(0, seconds)))
    }

    func owns(_ logId: UUID) -> Bool {
        self.logId == logId
    }

    mutating func reset() {
        logId = nil
        accumulatedSeconds = 0
        runningSince = nil
        isManualEditing = false
    }

    mutating func resetIfSwitching(to logId: UUID?) {
        guard self.logId != logId else { return }
        reset()
    }

    /// Seconds to write into the Timed set. Timer elapsed wins when the hold ran.
    func loggedSeconds(at now: Date, manualDraftSeconds: Int) -> Int {
        let elapsed = elapsedSeconds(at: now)
        let raw = elapsed > 0 ? elapsed : max(0, manualDraftSeconds)
        return min(raw, InlineSetStepperMath.maxTimedSeconds)
    }

    /// Manual editor seed. Matches `loggedSeconds` when this timer owns `logId`.
    func manualEditSeconds(at now: Date, logId: UUID, draftSeconds: Int) -> Int {
        if owns(logId) {
            return loggedSeconds(at: now, manualDraftSeconds: draftSeconds)
        }
        return min(max(0, draftSeconds), InlineSetStepperMath.maxTimedSeconds)
    }

    func hasHoldProgress(at now: Date) -> Bool {
        isRunning || elapsedSeconds(at: now) > 0
    }
}

struct InlineTimeSetTimerSnapshot: Equatable, Sendable {
    var accumulatedSeconds: TimeInterval
    var runningSince: Date?

    var isRunning: Bool { runningSince != nil }

    var timelineAnchor: Date { runningSince ?? Date(timeIntervalSince1970: 0) }

    func elapsedSeconds(at now: Date) -> Int {
        let live = runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0
        return min(InlineSetStepperMath.maxTimedSeconds, max(0, Int(accumulatedSeconds + live)))
    }

    func formattedElapsed(at now: Date) -> String {
        InlineTimeSetTimerFormatting.formatHoldDuration(seconds: elapsedSeconds(at: now))
    }
}
