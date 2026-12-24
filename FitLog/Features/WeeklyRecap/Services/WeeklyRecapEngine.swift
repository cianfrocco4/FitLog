//
//  WeeklyRecapEngine.swift
//  FitLog
//
//  Pure, deterministic Sunday recap. Callers supply sessions, plan completeness,
//  muscles, streak, and Consistency Lock windows.
//

import Foundation

enum WeeklyRecapEngine {
    static let topMuscleLimit = 3

    static func recap(for input: WeeklyRecapInput) -> WeeklyRecap {
        let iso = WeeklyRecapAvailability.isoCalendar(from: input.calendar)
        let weekKey = WeeklyRecapAvailability.weekKey(for: input.weekContaining, calendar: input.calendar)
        let interval = iso.dateInterval(of: .weekOfYear, for: input.weekContaining)
        let weekStart = interval?.start ?? iso.startOfDay(for: input.weekContaining)
        let weekEnd = interval?.end ?? weekStart
        let priorStart = iso.date(byAdding: .weekOfYear, value: -1, to: weekStart) ?? weekStart

        let completed = input.completedSessions.filter(\.isCompleted)
        let history = input.historySessions.filter(\.isCompleted)
        let weekSessions = sessions(completed, in: weekStart..<weekEnd)
        let priorSessions = sessions(completed, in: priorStart..<weekStart)

        let weekVolume = Self.volume(weekSessions)
        let priorVolume = Self.volume(priorSessions)
        let delta = volumeDelta(current: weekVolume, prior: priorVolume)
        let planned = citedPlannedCount(
            plannedSessions: input.plannedSessions,
            plannedHistoryComplete: input.plannedHistoryComplete
        )
        let pr = personalRecords(in: weekSessions, history: history, weightUnit: input.weightUnit)
        let muscles = topMuscles(in: weekSessions, musclesByExerciseID: input.musclesByExerciseID)
        let lock = lockStatus(
            windows: input.consistencyLockWindows,
            weekStart: weekStart,
            weekEnd: weekEnd,
            now: input.now,
            calendar: iso
        )
        let empty = weekSessions.isEmpty
        let copy = makeCopy(
            sessionsCompleted: weekSessions.count,
            sessionsPlanned: planned,
            volume: weekVolume,
            priorVolume: priorVolume,
            delta: delta,
            prCount: pr.count,
            prHighlight: pr.highlight,
            muscles: muscles,
            dayStreak: input.dayStreak,
            lockActive: lock.active,
            lockReason: lock.reasonTitle,
            empty: empty,
            unit: input.weightUnit
        )

        return WeeklyRecap(
            weekKey: weekKey,
            weekStart: weekStart,
            weekEndExclusive: weekEnd,
            sessionsCompleted: weekSessions.count,
            sessionsPlanned: planned,
            volumeLbRep: weekVolume,
            volumePriorWeekLbRep: priorVolume,
            volumeDeltaFraction: delta,
            prCount: pr.count,
            prHighlight: pr.highlight,
            topMuscles: muscles,
            dayStreak: input.dayStreak,
            consistencyLockActive: lock.active,
            consistencyLockReasonTitle: lock.reasonTitle,
            isEmptyWeek: empty,
            headline: copy.headline,
            sessionsLine: copy.sessionsLine,
            volumeLine: copy.volumeLine,
            prLine: copy.prLine,
            musclesLine: copy.musclesLine,
            streakLine: copy.streakLine,
            consistencyLine: copy.consistencyLine
        )
    }

    static func citedPlannedCount(
        plannedSessions: Int?,
        plannedHistoryComplete: Bool
    ) -> Int? {
        guard plannedHistoryComplete, let plannedSessions, plannedSessions >= 0 else {
            return nil
        }
        return plannedSessions
    }

    static func sessions(
        _ sessions: [WorkoutSession],
        in range: Range<Date>
    ) -> [WorkoutSession] {
        sessions.filter { session in
            guard let end = session.endTime else { return false }
            return end >= range.lowerBound && end < range.upperBound
        }
    }

    static func volume(_ sessions: [WorkoutSession]) -> Double {
        sessions.reduce(0) { partial, session in
            partial + session.exerciseLogs.flatMap(\.loggedSets).reduce(0) { $0 + $1.totalVolumeLoad }
        }
    }

    static func volumeDelta(current: Double, prior: Double) -> Double? {
        guard prior > 1 else { return nil }
        return (current - prior) / prior
    }

    static func personalRecords(
        in weekSessions: [WorkoutSession],
        history: [WorkoutSession],
        weightUnit: WeightDisplayUnit
    ) -> (count: Int, highlight: String?) {
        let weekIds = Set(weekSessions.map(\.id))
        let ordered = history.sorted { ($0.endTime ?? $0.startTime) < ($1.endTime ?? $1.startTime) }
        var maxWeight: [UUID: Double] = [:]
        var count = 0
        var highlight: String?

        for session in ordered {
            let inWeek = weekIds.contains(session.id)
            for log in session.exerciseLogs {
                guard let exerciseId = log.workoutExercise.exerciseId else { continue }
                let working = log.loggedSets.filter(\.countsTowardLoadPRMetrics)
                guard let top = working.map(\.weight).max(), top > 0 else { continue }
                let previous = maxWeight[exerciseId] ?? 0
                if previous > 0, top > previous + 0.01, inWeek {
                    count += 1
                    if highlight == nil {
                        let name = log.workoutExercise.snapshot?.nameAtTimeOfLog ?? "a lift"
                        let display = WeightStoreConversion.displayValue(storedPounds: top, unit: weightUnit)
                        highlight = "\(name) \(WorkoutShareFormatting.grouped(display)) \(weightUnit.shortLabel)"
                    }
                }
                maxWeight[exerciseId] = max(previous, top)
            }
        }
        return (count, highlight)
    }

    static func topMuscles(
        in sessions: [WorkoutSession],
        musclesByExerciseID: [UUID: [String]],
        limit: Int = topMuscleLimit
    ) -> [WeeklyRecapMuscleShare] {
        var byGroup: [String: Double] = [:]
        for session in sessions {
            for log in session.exerciseLogs {
                let volume = log.loggedSets.reduce(0) { $0 + $1.totalVolumeLoad }
                guard volume > 0 else { continue }
                let muscles: [String]
                if let exerciseId = log.workoutExercise.exerciseId,
                   let mapped = musclesByExerciseID[exerciseId],
                   !mapped.isEmpty {
                    muscles = mapped
                } else {
                    muscles = [MuscleGroup.other.rawValue]
                }
                for muscle in muscles {
                    byGroup[muscle, default: 0] += volume
                }
            }
        }
        return byGroup
            .map { WeeklyRecapMuscleShare(name: $0.key, volumeLbRep: $0.value) }
            .sorted {
                if $0.volumeLbRep != $1.volumeLbRep { return $0.volumeLbRep > $1.volumeLbRep }
                return $0.name < $1.name
            }
            .prefix(max(0, limit))
            .map { $0 }
    }

    static func lockStatus(
        windows: [ConsistencyLockWindow],
        weekStart: Date,
        weekEnd: Date,
        now: Date,
        calendar: Calendar
    ) -> (active: Bool, reasonTitle: String?) {
        let paused = ConsistencyLockCalendar.pausedDays(
            windows: windows,
            asOf: now,
            calendar: calendar
        )
        var cursor = weekStart
        var overlap = false
        while cursor < weekEnd {
            if paused.contains(calendar.startOfDay(for: cursor)) {
                overlap = true
                break
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        guard overlap else { return (false, nil) }
        let reason = windows.first(where: { window in
            ConsistencyLockCalendar.isPaused(
                weekStart,
                windows: [window],
                asOf: now,
                calendar: calendar
            ) || pausedDaysOverlap(window: window, weekStart: weekStart, weekEnd: weekEnd, now: now, calendar: calendar)
        })?.reason.displayTitle
        return (true, reason)
    }

    private static func pausedDaysOverlap(
        window: ConsistencyLockWindow,
        weekStart: Date,
        weekEnd: Date,
        now: Date,
        calendar: Calendar
    ) -> Bool {
        let paused = ConsistencyLockCalendar.pausedDays(
            windows: [window],
            asOf: now,
            calendar: calendar
        )
        var cursor = weekStart
        while cursor < weekEnd {
            if paused.contains(calendar.startOfDay(for: cursor)) {
                return true
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return false
    }

    private static func makeCopy(
        sessionsCompleted: Int,
        sessionsPlanned: Int?,
        volume: Double,
        priorVolume: Double,
        delta: Double?,
        prCount: Int,
        prHighlight: String?,
        muscles: [WeeklyRecapMuscleShare],
        dayStreak: Int,
        lockActive: Bool,
        lockReason: String?,
        empty: Bool,
        unit: WeightDisplayUnit
    ) -> (
        headline: String,
        sessionsLine: String,
        volumeLine: String,
        prLine: String,
        musclesLine: String,
        streakLine: String,
        consistencyLine: String?
    ) {
        let headline: String
        if lockActive {
            headline = "Weekly recap · planned pause"
        } else if empty {
            headline = "Weekly recap · quiet week"
        } else {
            headline = "Weekly recap"
        }

        let sessionsLine: String
        if lockActive {
            if sessionsCompleted == 0 {
                sessionsLine = "Training stayed paused this week. Consistency Lock kept the streak intact."
            } else if sessionsCompleted == 1 {
                sessionsLine = "1 session logged during a planned pause. The streak stayed protected."
            } else {
                sessionsLine = "\(sessionsCompleted) sessions logged during a planned pause. The streak stayed protected."
            }
        } else if let planned = sessionsPlanned {
            sessionsLine = "\(sessionsCompleted) of \(planned) planned sessions."
        } else if sessionsCompleted == 1 {
            sessionsLine = "1 session logged this week."
        } else {
            sessionsLine = "\(sessionsCompleted) sessions logged this week."
        }

        let volumeText = WeightStoreConversion.formatVolumeLbRep(volume, unit: unit)
        let volumeLine: String
        if let delta {
            let pct = Int((delta * 100).rounded())
            if pct > 0 {
                volumeLine = "Volume \(volumeText), up \(pct)% vs last week."
            } else if pct < 0 {
                volumeLine = "Volume \(volumeText), down \(abs(pct))% vs last week."
            } else {
                volumeLine = "Volume \(volumeText), even with last week."
            }
        } else if priorVolume <= 1, volume > 0 {
            volumeLine = "Volume \(volumeText)."
        } else {
            volumeLine = empty ? "No volume logged this week." : "Volume \(volumeText)."
        }

        let prLine: String
        if prCount == 0 {
            prLine = lockActive ? "No new PRs this pause week." : "No new PRs this week."
        } else if prCount == 1 {
            prLine = prHighlight.map { "1 PR · \($0)" } ?? "1 PR this week."
        } else {
            prLine = prHighlight.map { "\(prCount) PRs · \($0)" } ?? "\(prCount) PRs this week."
        }

        let musclesLine: String
        if muscles.isEmpty {
            musclesLine = "No muscle groups logged this week."
        } else {
            musclesLine = "Top muscles: \(muscles.map(\.name).joined(separator: ", "))."
        }

        let streakLine: String
        if lockActive {
            streakLine = dayStreak > 0
                ? "Streak held at \(dayStreak) day\(dayStreak == 1 ? "" : "s") through Consistency Lock."
                : "Consistency Lock kept the streak frozen."
        } else if dayStreak > 0 {
            streakLine = "\(dayStreak)-day streak."
        } else {
            streakLine = "Streak starts with the next logged session."
        }

        let consistencyLine: String?
        if lockActive {
            if let lockReason, !lockReason.isEmpty {
                consistencyLine = "Consistency Lock · \(lockReason). Planned pause, no missed-session pressure."
            } else {
                consistencyLine = "Consistency Lock is on. Planned pause, no missed-session pressure."
            }
        } else {
            consistencyLine = nil
        }

        return (headline, sessionsLine, volumeLine, prLine, musclesLine, streakLine, consistencyLine)
    }
}
