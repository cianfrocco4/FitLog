//
//  PostImportCelebrationPresentation.swift
//  FitLog
//
//  Pure post-import summary: session / exercise / set counts and detected PRs
//  versus history that already lived on device before the merge.
//

import Foundation

struct PostImportPRCallout: Equatable, Identifiable, Sendable {
    var id: String
    var exerciseName: String
    var title: String
    var loadDisplay: String?
    var kind: PersonalRecordEvent.Kind

    var displayLine: String {
        if let loadDisplay, !loadDisplay.isEmpty {
            return "\(exerciseName) · \(title) · \(loadDisplay)"
        }
        return "\(exerciseName) · \(title)"
    }

    var accessibilityLabel: String {
        if let loadDisplay, !loadDisplay.isEmpty {
            return "Personal record, \(exerciseName), \(title), \(loadDisplay)"
        }
        return "Personal record, \(exerciseName), \(title)"
    }

    var sessionWinCallout: SessionWinPRCallout {
        SessionWinPRCallout(
            id: id,
            exerciseName: exerciseName,
            title: title,
            side: nil,
            kind: kind
        )
    }
}

struct PostImportCelebrationPresentation: Equatable, Sendable {
    var source: CSVWorkoutLogSource
    var sourceName: String
    var title: String
    var eyebrow: String
    var sessionCount: Int
    var exerciseCount: Int
    var setCount: Int
    var sessionCountLabel: String
    var exerciseCountLabel: String
    var setCountLabel: String
    var heroValue: String
    var heroCaption: String
    var prCallouts: [PostImportPRCallout]
    var skippedRows: Int
    var skippedRowsLabel: String
    var showsSkippedRows: Bool
    var dateRangeText: String?
    var linkedLabel: String
    var customLabel: String
    var mergeCaption: String

    var prCountLabel: String {
        prCallouts.isEmpty ? "—" : "\(prCallouts.count)"
    }

    var hasPersonalRecords: Bool { !prCallouts.isEmpty }

    static func make(
        summary: ThirdPartyCSVImportSummary,
        priorSessions: [WorkoutSession],
        displayUnit: WeightDisplayUnit,
        locale: Locale = .current,
        calendar: Calendar = .current
    ) -> PostImportCelebrationPresentation {
        let imported = newlyImportedSessions(summary.sessions, priorSessions: priorSessions)
        let sessionCount = imported.count
        let exerciseCount = distinctExerciseCount(in: imported)
        let setCount = importedSetCount(in: imported)
        let callouts = detectedPRs(
            importedSessions: imported,
            priorSessions: priorSessions,
            displayUnit: displayUnit
        )
        return PostImportCelebrationPresentation(
            source: summary.source,
            sourceName: DataImportPresentation.sourceDisplayName(summary.source),
            title: DataImportPresentation.summaryTitle(for: summary.source),
            eyebrow: "IMPORT WIN",
            sessionCount: sessionCount,
            exerciseCount: exerciseCount,
            setCount: setCount,
            sessionCountLabel: DataImportPresentation.sessionCountLabel(sessionCount),
            exerciseCountLabel: exerciseCountLabel(exerciseCount),
            setCountLabel: DataImportPresentation.totalSetsLabel(setCount),
            heroValue: "\(sessionCount)",
            heroCaption: sessionCount == 1 ? "session imported" : "sessions imported",
            prCallouts: callouts,
            skippedRows: summary.skippedRows,
            skippedRowsLabel: DataImportPresentation.skippedRowsLabel(summary.skippedRows),
            showsSkippedRows: summary.skippedRows > 0,
            dateRangeText: DataImportPresentation.formattedDateRange(
                dateRange(for: imported),
                locale: locale,
                calendar: calendar
            ),
            linkedLabel: DataImportPresentation.linkedExercisesLabel(summary.linked),
            customLabel: DataImportPresentation.customExercisesLabel(summary.custom),
            mergeCaption:
                "Workout history was merged into \(AppBrand.name). Existing workouts, programs, and settings were left in place."
        )
    }

    static func newlyImportedSessions(
        _ imported: [WorkoutSession],
        priorSessions: [WorkoutSession]
    ) -> [WorkoutSession] {
        var existing = Set(
            priorSessions.map {
                DataTransferService.importedSessionIdentity(start: $0.startTime, workoutName: $0.workout.name)
            }
        )
        var kept: [WorkoutSession] = []
        for session in imported {
            let key = DataTransferService.importedSessionIdentity(
                start: session.startTime,
                workoutName: session.workout.name
            )
            if existing.contains(key) { continue }
            existing.insert(key)
            kept.append(session)
        }
        return kept
    }

    static func distinctExerciseCount(in sessions: [WorkoutSession]) -> Int {
        var ids = Set<UUID>()
        var unnamed = 0
        for session in sessions {
            for log in session.exerciseLogs {
                if let exerciseId = log.workoutExercise.exerciseId {
                    ids.insert(exerciseId)
                } else {
                    unnamed += 1
                }
            }
        }
        return ids.count + unnamed
    }

    static func importedSetCount(in sessions: [WorkoutSession]) -> Int {
        sessions.reduce(0) { $0 + $1.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count } }
    }

    static func detectedPRs(
        importedSessions: [WorkoutSession],
        priorSessions: [WorkoutSession],
        displayUnit: WeightDisplayUnit
    ) -> [PostImportPRCallout] {
        let ordered = importedSessions.sorted { lhs, rhs in
            if lhs.startTime != rhs.startTime { return lhs.startTime < rhs.startTime }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        var history = priorSessions.filter(isImportHistorySession).map(historyReadySession)
        var callouts: [PostImportPRCallout] = []
        var indexByKey: [String: Int] = [:]

        for rawSession in ordered {
            let session = historyReadySession(rawSession)
            let sessionCallouts = uncappedPRCallouts(
                in: session,
                completedSessions: history + [session]
            )
            for callout in sessionCallouts {
                let next = PostImportPRCallout(
                    id: callout.id,
                    exerciseName: callout.exerciseName,
                    title: callout.title,
                    loadDisplay: loadDisplay(
                        for: callout,
                        session: session,
                        displayUnit: displayUnit
                    ),
                    kind: callout.kind
                )
                if let existing = indexByKey[callout.id] {
                    callouts[existing] = next
                } else {
                    indexByKey[callout.id] = callouts.count
                    callouts.append(next)
                }
            }
            history.append(session)
        }
        return callouts
    }

    /// Same detector as Session Win, without the 12-callout display cap.
    static func uncappedPRCallouts(
        in session: WorkoutSession,
        completedSessions: [WorkoutSession]
    ) -> [SessionWinPRCallout] {
        var callouts: [SessionWinPRCallout] = []
        var seen = Set<String>()
        let history = completedSessions.filter { $0.id != session.id && isImportHistorySession($0) }

        for log in session.exerciseLogs {
            guard !log.workoutExercise.isSlotPlaceholder, let exerciseId = log.workoutExercise.exerciseId else {
                continue
            }
            let name = exerciseName(for: log)
            let sortedSets = log.loggedSets.sorted { $0.timestamp < $1.timestamp }
            var priorBilateral = history
                .flatMap(\.exerciseLogs)
                .filter { $0.workoutExercise.exerciseId == exerciseId }
                .flatMap(\.loggedSets)

            for set in sortedSets {
                if set.unilateral != nil, set.countsTowardLoadPRMetrics, let entry = set.unilateral {
                    let priorSessions = UnilateralPersonalRecordDetector.priorSessions(
                        before: set,
                        log: log,
                        session: session,
                        completed: history
                    )
                    for side in ExerciseSide.allCases {
                        let kinds = UnilateralPersonalRecordDetector.kindsBeaten(
                            entry: entry,
                            side: side,
                            exerciseId: exerciseId,
                            priorSessions: priorSessions,
                            excludingSessionId: session.id
                        )
                        for kind in kinds {
                            let key = "\(exerciseId.uuidString)|\(side.rawValue)|\(kind.rawValue)"
                            guard seen.insert(key).inserted else { continue }
                            callouts.append(
                                SessionWinPRCallout(
                                    id: key,
                                    exerciseName: name,
                                    title: title(for: kind),
                                    side: side,
                                    kind: kind
                                )
                            )
                        }
                    }
                } else {
                    let events = PersonalRecordDetector.detect(
                        newSet: set,
                        priorSets: priorBilateral,
                        exerciseId: exerciseId,
                        exerciseName: name,
                        timestamp: set.timestamp
                    )
                    for event in events {
                        let key = "\(exerciseId.uuidString)|bilateral|\(event.kind.rawValue)"
                        guard seen.insert(key).inserted else { continue }
                        callouts.append(
                            SessionWinPRCallout(
                                id: key,
                                exerciseName: name,
                                title: event.title,
                                side: nil,
                                kind: event.kind
                            )
                        )
                    }
                }
                priorBilateral.append(set)
            }
        }
        return callouts
    }

    private static func title(for kind: PersonalRecordEvent.Kind) -> String {
        PersonalRecordEvent(
            exerciseId: UUID(),
            exerciseName: "",
            kind: kind,
            newValue: 0,
            previousValue: nil
        ).title
    }

    static func formatLoad(_ storedPounds: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        return "\(WeightStoreConversion.formatDisplay(display)) \(unit.shortLabel)"
    }

    /// Imported competitor sessions can land without `endTime` (Boostcamp, some Fitbod/JEFIT rows).
    /// They still belong in PR history once they contain logged sets.
    static func isImportHistorySession(_ session: WorkoutSession) -> Bool {
        if session.isCompleted { return true }
        return session.exerciseLogs.contains { !$0.loggedSets.isEmpty }
    }

    /// PR detectors skip sessions without `endTime`. Stamp imported history so later
    /// weaker sessions cannot overwrite a stronger record from the same file.
    static func historyReadySession(_ session: WorkoutSession) -> WorkoutSession {
        guard session.endTime == nil, isImportHistorySession(session) else { return session }
        var stamped = session
        stamped.endTime = session.startTime
        return stamped
    }

    private static func exerciseCountLabel(_ count: Int) -> String {
        count == 1 ? "1 exercise" : "\(count) exercises"
    }

    private static func dateRange(for sessions: [WorkoutSession]) -> ClosedRange<Date>? {
        let starts = sessions.map(\.startTime)
        guard let first = starts.min(), let last = sessions.map({ $0.endTime ?? $0.startTime }).max() else {
            return nil
        }
        return first...max(first, last)
    }

    private static func loadDisplay(
        for callout: SessionWinPRCallout,
        session: WorkoutSession,
        displayUnit: WeightDisplayUnit
    ) -> String? {
        let exerciseId = UUID(uuidString: callout.id.split(separator: "|").first.map(String.init) ?? "")
        let matchingLogs = session.exerciseLogs.filter { log in
            if let exerciseId {
                return log.workoutExercise.exerciseId == exerciseId
            }
            return exerciseName(for: log) == callout.exerciseName
        }
        let sets = matchingLogs.flatMap(\.loggedSets)
        switch callout.kind {
        case .maxWeight:
            guard let best = sets.filter(\.countsTowardLoadPRMetrics).map(\.weight).max() else { return nil }
            return formatLoad(best, unit: displayUnit)
        case .estimatedOneRM:
            let best = sets.filter(\.countsTowardLoadPRMetrics).map {
                PersonalRecordDetector.epley(weight: $0.weight, reps: $0.reps)
            }.max()
            guard let best else { return nil }
            return formatLoad(best, unit: displayUnit)
        case .maxVolumeSet:
            guard let best = sets.filter(\.countsTowardLoadPRMetrics).map(\.totalVolumeLoad).max() else { return nil }
            let display = WeightStoreConversion.displayValue(storedPounds: best, unit: displayUnit)
            return "\(WeightStoreConversion.formatDisplay(display)) \(displayUnit.shortLabel)·rep"
        case .maxDistance, .bestPace, .longestDuration, .maxCalories:
            return nil
        }
    }

    private static func exerciseName(for log: ExerciseLog) -> String {
        let snapshot = log.workoutExercise.snapshot?.nameAtTimeOfLog
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !snapshot.isEmpty { return snapshot }
        return "Exercise"
    }
}
