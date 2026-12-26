//
//  BYOAIAnalysisExporter.swift
//  FitLog
//
//  Pure, on-device Markdown / JSON export of recent training for external AI apps.
//  Callers pass plain values. This type stays local and never uses the network.
//

import Foundation

struct BYOAIAnalysisExporter: Sendable {
    static let schemaVersion = 1
    static let previewSnippetLimit = 280

    var calendar: Calendar
    var timeZone: TimeZone

    init(
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) {
        var calendar = calendar
        calendar.timeZone = timeZone
        self.calendar = calendar
        self.timeZone = timeZone
    }

    func export(
        sessions: [WorkoutSession],
        exercises: [Exercise],
        displayUnit: WeightDisplayUnit,
        limitations: [TrainingLimitation],
        options: BYOAIAnalysisExportOptions = .default,
        now: Date = Date()
    ) -> BYOAIAnalysisExportResult {
        let snapshot = makeSnapshot(
            sessions: sessions,
            exercises: exercises,
            displayUnit: displayUnit,
            limitations: limitations,
            options: options,
            now: now
        )
        let text: String
        switch options.format {
        case .markdown:
            text = renderMarkdown(snapshot)
        case .json:
            text = renderJSON(snapshot)
        }
        return BYOAIAnalysisExportResult(
            text: text,
            format: options.format,
            window: options.window,
            sessionCount: snapshot.sessions.count,
            setCount: snapshot.summary.sets,
            characterCount: text.count,
            isEmpty: snapshot.sessions.isEmpty,
            previewSnippet: previewSnippet(from: text)
        )
    }

    func decodeJSON(_ text: String) throws -> BYOAIAnalysisExportDocument {
        try JSONDecoder().decode(BYOAIAnalysisExportDocument.self, from: Data(text.utf8))
    }

    // MARK: - Snapshot

    private func makeSnapshot(
        sessions: [WorkoutSession],
        exercises: [Exercise],
        displayUnit: WeightDisplayUnit,
        limitations: [TrainingLimitation],
        options: BYOAIAnalysisExportOptions,
        now: Date
    ) -> Snapshot {
        let exercisesById = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let windowEnd = now
        let windowStart = calendar.date(
            byAdding: .day,
            value: -(options.window.weeks * 7),
            to: calendar.startOfDay(for: now)
        ) ?? now.addingTimeInterval(TimeInterval(-(options.window.weeks * 7 * 24 * 60 * 60)))

        let filtered = sessions
            .filter { $0.isCompleted && $0.startTime >= windowStart && $0.startTime <= windowEnd }
            .sorted { lhs, rhs in
                if lhs.startTime != rhs.startTime { return lhs.startTime < rhs.startTime }
                return lhs.id.uuidString < rhs.id.uuidString
            }

        let sessionSnapshots = filtered.map { sessionSnapshot($0, exercisesById: exercisesById, unit: displayUnit) }
        let summary = makeSummary(sessionSnapshots, windowStart: windowStart, windowEnd: windowEnd, unit: displayUnit)
        let records = makePersonalRecords(sessionSnapshots, unit: displayUnit)
        let limitationRows: [LimitationSnapshot]?
        if options.includeActiveLimitations {
            limitationRows = limitations
                .filter { $0.status == .active }
                .map { limitation in
                    LimitationSnapshot(
                        region: LimitationCopy.displayTitle(region: limitation.region, side: limitation.side),
                        mode: LimitationSummaryFormatter.modePhrase(limitation.mode),
                        note: LimitationNoteSanitizer.clean(limitation.note)
                    )
                }
        } else {
            limitationRows = nil
        }

        return Snapshot(
            exportedAt: now,
            window: options.window,
            windowStart: windowStart,
            windowEnd: windowEnd,
            unit: displayUnit,
            sessions: sessionSnapshots,
            summary: summary,
            personalRecords: records,
            limitations: limitationRows
        )
    }

    private func sessionSnapshot(
        _ session: WorkoutSession,
        exercisesById: [UUID: Exercise],
        unit: WeightDisplayUnit
    ) -> SessionSnapshot {
        let logs = session.exerciseLogs.compactMap { log -> ExerciseSnapshotRow? in
            let sets = log.loggedSets.compactMap { setSnapshot($0, unit: unit) }
            guard !sets.isEmpty else { return nil }
            let exercise = log.workoutExercise.exerciseId.flatMap { exercisesById[$0] }
            return ExerciseSnapshotRow(
                name: resolvedName(for: log, exercise: exercise),
                primaryMuscle: exercise?.targetedMuscles.first,
                sets: sets,
                volumePounds: log.loggedSets.reduce(0) { $0 + $1.totalVolumeLoad },
                workingSetCount: log.loggedSets.filter(\.countsTowardVolumeTotals).count
            )
        }
        return SessionSnapshot(
            date: session.startTime,
            name: session.workout.name,
            exercises: logs
        )
    }

    private func setSnapshot(_ set: LoggedSet, unit: WeightDisplayUnit) -> SetSnapshot? {
        if set.isCardioEntry {
            return SetSnapshot(
                reps: set.reps,
                weightDisplay: 0,
                unitLabel: unit.shortLabel,
                setType: set.setType == .working ? nil : set.setType.logPickerLabel,
                rpe: set.rpe,
                detail: set.cardioDisplaySummary,
                drops: [],
                countsTowardVolume: false,
                countsTowardPR: false,
                storedWeightPounds: 0
            )
        }
        if set.setType == .timed {
            return SetSnapshot(
                reps: set.reps,
                weightDisplay: displayWeight(set.weight, unit: unit),
                unitLabel: unit.shortLabel,
                setType: ExerciseSetType.timed.logPickerLabel,
                rpe: set.rpe,
                detail: timedDetail(set, unit: unit),
                drops: [],
                countsTowardVolume: false,
                countsTowardPR: false,
                storedWeightPounds: set.weight
            )
        }
        guard set.reps > 0 || set.unilateral != nil else { return nil }
        let stored = set.unilateral?.representativeWeight ?? set.weight
        let reps = set.unilateral?.representativeReps ?? set.reps
        let drops = set.dropSegments.compactMap { segment -> DropSnapshot? in
            guard segment.reps > 0 else { return nil }
            return DropSnapshot(
                reps: segment.reps,
                weightDisplay: displayWeight(segment.weight, unit: unit),
                unitLabel: unit.shortLabel
            )
        }
        let setType: String?
        if set.setType == .working, drops.isEmpty {
            setType = nil
        } else if !drops.isEmpty, set.setType == .working {
            setType = ExerciseSetType.dropSet.logPickerLabel
        } else {
            setType = set.setType.logPickerLabel
        }
        return SetSnapshot(
            reps: reps,
            weightDisplay: displayWeight(stored, unit: unit),
            unitLabel: unit.shortLabel,
            setType: setType,
            rpe: set.rpe,
            detail: unilateralDetail(set, unit: unit),
            drops: drops,
            countsTowardVolume: set.countsTowardVolumeTotals,
            countsTowardPR: set.countsTowardLoadPRMetrics,
            storedWeightPounds: stored
        )
    }

    private func makeSummary(
        _ sessions: [SessionSnapshot],
        windowStart: Date,
        windowEnd: Date,
        unit: WeightDisplayUnit
    ) -> SummarySnapshot {
        let sets = sessions.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.sets.count } }
        let volumePounds = sessions.reduce(0.0) { partial, session in
            partial + session.exercises.reduce(0) { $0 + $1.volumePounds }
        }
        var weekly: [WeekSnapshot] = []
        var cursor = startOfWeek(containing: windowStart)
        let lastWeek = startOfWeek(containing: windowEnd)
        while cursor <= lastWeek {
            let next = calendar.date(byAdding: .day, value: 7, to: cursor) ?? cursor.addingTimeInterval(7 * 24 * 60 * 60)
            let weekSessions = sessions.filter { $0.date >= cursor && $0.date < next }
            let weekSets = weekSessions.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.sets.count } }
            let weekVolume = weekSessions.reduce(0.0) { partial, session in
                partial + session.exercises.reduce(0) { $0 + $1.volumePounds }
            }
            weekly.append(
                WeekSnapshot(
                    weekStart: cursor,
                    sessions: weekSessions.count,
                    sets: weekSets,
                    volumeDisplay: displayVolume(weekVolume, unit: unit)
                )
            )
            cursor = next
        }

        var muscleSets: [MuscleGroup: Int] = [:]
        for session in sessions {
            for exercise in session.exercises {
                guard let muscle = exercise.primaryMuscle else { continue }
                muscleSets[muscle, default: 0] += exercise.workingSetCount
            }
        }
        let muscles = MuscleGroup.displayOrder.compactMap { muscle -> MuscleSnapshot? in
            guard let count = muscleSets[muscle], count > 0 else { return nil }
            return MuscleSnapshot(muscle: muscle.rawValue, sets: count)
        }

        return SummarySnapshot(
            sessions: sessions.count,
            sets: sets,
            volumeDisplay: displayVolume(volumePounds, unit: unit),
            volumeUnit: "\(unit.shortLabel)·rep",
            weekly: weekly,
            muscleGroups: muscles
        )
    }

    private func makePersonalRecords(_ sessions: [SessionSnapshot], unit: WeightDisplayUnit) -> [PRSnapshot] {
        var best: [String: PRSnapshot] = [:]
        for session in sessions {
            for exercise in session.exercises {
                for set in exercise.sets where set.countsTowardPR && set.reps > 0 {
                    let candidate = PRSnapshot(
                        exercise: exercise.name,
                        weightDisplay: set.weightDisplay,
                        reps: set.reps,
                        unitLabel: unit.shortLabel,
                        date: session.date
                    )
                    if let existing = best[exercise.name] {
                        if candidate.weightDisplay > existing.weightDisplay + 0.000_1
                            || (abs(candidate.weightDisplay - existing.weightDisplay) < 0.000_1
                                && candidate.reps > existing.reps) {
                            best[exercise.name] = candidate
                        }
                    } else {
                        best[exercise.name] = candidate
                    }
                }
            }
        }
        return best.values.sorted { lhs, rhs in
            if lhs.exercise != rhs.exercise {
                return lhs.exercise.localizedCaseInsensitiveCompare(rhs.exercise) == .orderedAscending
            }
            return lhs.date < rhs.date
        }
    }

    // MARK: - Markdown

    private func renderMarkdown(_ snapshot: Snapshot) -> String {
        var lines: [String] = []
        lines.append("# \(AppBrand.name) training export")
        lines.append("")
        lines.append("- Exported: \(dayString(snapshot.exportedAt))")
        lines.append(
            "- Timeframe: last \(snapshot.window.weeks) weeks (\(dayString(snapshot.windowStart)) to \(dayString(snapshot.windowEnd)))"
        )
        lines.append("- Units: \(snapshot.unit.shortLabel)")
        lines.append("- Context: \(BYOAIAnalysisExportPresentation.fitnessDisclaimer)")
        lines.append("")

        if snapshot.sessions.isEmpty {
            lines.append(BYOAIAnalysisExportPresentation.emptyExportMessage(weeks: snapshot.window.weeks))
            lines.append("")
        }

        lines.append("## Block summary")
        lines.append("- Sessions: \(snapshot.summary.sessions)")
        lines.append("- Sets: \(snapshot.summary.sets)")
        lines.append(
            "- Volume: \(formatNumber(snapshot.summary.volumeDisplay)) \(snapshot.summary.volumeUnit)"
        )
        lines.append("")
        lines.append("### Weekly volume")
        if snapshot.summary.weekly.isEmpty {
            lines.append("- None")
        } else {
            for week in snapshot.summary.weekly {
                lines.append(
                    "- Week of \(dayString(week.weekStart)): \(week.sessions) sessions, \(week.sets) sets, \(formatNumber(week.volumeDisplay)) \(snapshot.summary.volumeUnit)"
                )
            }
        }
        if !snapshot.summary.muscleGroups.isEmpty {
            lines.append("")
            lines.append("### Muscle group distribution")
            for muscle in snapshot.summary.muscleGroups {
                lines.append("- \(muscle.muscle): \(muscle.sets) sets")
            }
        }
        lines.append("")
        lines.append("## Recent PRs / top sets")
        if snapshot.personalRecords.isEmpty {
            lines.append("- None in this window")
        } else {
            for record in snapshot.personalRecords {
                lines.append(
                    "- \(record.exercise): \(formatNumber(record.weightDisplay)) \(record.unitLabel) × \(record.reps) (\(dayString(record.date)))"
                )
            }
        }

        if let limitations = snapshot.limitations {
            lines.append("")
            lines.append("## Active training limitations")
            lines.append("General fitness preferences — not medical advice.")
            if limitations.isEmpty {
                lines.append("- No active training limitations")
            } else {
                for limitation in limitations {
                    var line = "- \(limitation.region): \(limitation.mode)"
                    if let note = limitation.note {
                        line += " — \(note)"
                    }
                    lines.append(line)
                }
            }
        }

        lines.append("")
        lines.append("## Sessions")
        if snapshot.sessions.isEmpty {
            lines.append("- None")
        } else {
            for session in snapshot.sessions {
                lines.append("")
                lines.append("### \(dayString(session.date)) — \(session.name)")
                if session.exercises.isEmpty {
                    lines.append("- No logged sets")
                    continue
                }
                for exercise in session.exercises {
                    let sets = exercise.sets.map(markdownSet).joined(separator: "; ")
                    lines.append("- \(exercise.name): \(sets)")
                }
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private func markdownSet(_ set: SetSnapshot) -> String {
        let usesDetailOnly = set.detail != nil && (set.reps == 0 || set.setType == ExerciseSetType.timed.logPickerLabel || (!set.countsTowardVolume && set.weightDisplay == 0))
        if usesDetailOnly, let detail = set.detail {
            var text = detail
            if let setType = set.setType { text += " (\(setType))" }
            if let rpe = set.rpe { text += " @ RPE \(formatNumber(rpe))" }
            return text
        }
        var text = "\(set.reps) × \(formatNumber(set.weightDisplay)) \(set.unitLabel)"
        if let detail = set.detail, !detail.isEmpty {
            text += " [\(detail)]"
        }
        for drop in set.drops {
            text += " → \(drop.reps) × \(formatNumber(drop.weightDisplay)) \(drop.unitLabel)"
        }
        if let setType = set.setType {
            text += " (\(setType))"
        }
        if let rpe = set.rpe {
            text += " @ RPE \(formatNumber(rpe))"
        }
        return text
    }

    // MARK: - JSON

    private func renderJSON(_ snapshot: Snapshot) -> String {
        let document = BYOAIAnalysisExportDocument(
            schemaVersion: Self.schemaVersion,
            app: AppBrand.name,
            exportedAt: isoString(snapshot.exportedAt),
            timeframe: BYOAIAnalysisTimeframeDocument(
                weeks: snapshot.window.weeks,
                start: dayString(snapshot.windowStart),
                end: dayString(snapshot.windowEnd)
            ),
            unit: snapshot.unit.shortLabel,
            disclaimer: BYOAIAnalysisExportPresentation.fitnessDisclaimer,
            emptyState: snapshot.sessions.isEmpty
                ? BYOAIAnalysisExportPresentation.emptyExportMessage(weeks: snapshot.window.weeks)
                : nil,
            summary: BYOAIAnalysisSummaryDocument(
                sessions: snapshot.summary.sessions,
                sets: snapshot.summary.sets,
                volume: rounded(snapshot.summary.volumeDisplay),
                volumeUnit: snapshot.summary.volumeUnit,
                weekly: snapshot.summary.weekly.map {
                    BYOAIAnalysisWeekDocument(
                        weekStart: dayString($0.weekStart),
                        sessions: $0.sessions,
                        sets: $0.sets,
                        volume: rounded($0.volumeDisplay)
                    )
                },
                muscleGroups: snapshot.summary.muscleGroups.map {
                    BYOAIAnalysisMuscleDocument(muscle: $0.muscle, sets: $0.sets)
                }
            ),
            personalRecords: snapshot.personalRecords.map {
                BYOAIAnalysisPRDocument(
                    exercise: $0.exercise,
                    weight: rounded($0.weightDisplay),
                    reps: $0.reps,
                    unit: $0.unitLabel,
                    date: dayString($0.date)
                )
            },
            sessions: snapshot.sessions.map { session in
                BYOAIAnalysisSessionDocument(
                    date: dayString(session.date),
                    name: session.name,
                    exercises: session.exercises.map { exercise in
                        BYOAIAnalysisExerciseDocument(
                            name: exercise.name,
                            sets: exercise.sets.map { set in
                                BYOAIAnalysisSetDocument(
                                    reps: set.reps,
                                    weight: rounded(set.weightDisplay),
                                    unit: set.unitLabel,
                                    setType: set.setType,
                                    rpe: set.rpe,
                                    detail: set.detail,
                                    drops: set.drops.isEmpty ? nil : set.drops.map {
                                        BYOAIAnalysisDropDocument(
                                            reps: $0.reps,
                                            weight: rounded($0.weightDisplay),
                                            unit: $0.unitLabel
                                        )
                                    }
                                )
                            }
                        )
                    }
                )
            },
            activeLimitations: snapshot.limitations?.map {
                BYOAIAnalysisLimitationDocument(region: $0.region, mode: $0.mode, note: $0.note)
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(document),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    // MARK: - Formatting helpers

    private func resolvedName(for log: ExerciseLog, exercise: Exercise?) -> String {
        if let name = exercise?.name, !name.isEmpty { return name }
        if let snapshot = log.workoutExercise.snapshot?.nameAtTimeOfLog, !snapshot.isEmpty {
            return snapshot
        }
        let slot = log.workoutExercise.slotLabel
        return slot.isEmpty ? "Unknown Exercise" : slot
    }

    private func displayWeight(_ storedPounds: Double, unit: WeightDisplayUnit) -> Double {
        WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
    }

    private func displayVolume(_ volumePounds: Double, unit: WeightDisplayUnit) -> Double {
        WeightStoreConversion.volumeDisplayValue(lbRep: volumePounds, unit: unit)
    }

    private func formatNumber(_ value: Double) -> String {
        WeightStoreConversion.formatPlateDisplay(value)
    }

    private func rounded(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    private func dayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    private func startOfWeek(containing date: Date) -> Date {
        let start = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: start)
        let first = calendar.firstWeekday
        let delta = (weekday - first + 7) % 7
        return calendar.date(byAdding: .day, value: -delta, to: start) ?? start
    }

    private func previewSnippet(from text: String) -> String {
        if text.count <= Self.previewSnippetLimit { return text }
        let end = text.index(text.startIndex, offsetBy: Self.previewSnippetLimit)
        return String(text[..<end]) + "…"
    }

    private func timedDetail(_ set: LoggedSet, unit: WeightDisplayUnit) -> String {
        let seconds = max(0, set.reps)
        let minutes = seconds / 60
        let remainder = seconds % 60
        let time = minutes > 0 ? String(format: "%d:%02d hold", minutes, remainder) : "\(seconds)s hold"
        let load = formatNumber(displayWeight(set.weight, unit: unit))
        if load == "0" { return time }
        return "\(load) \(unit.shortLabel) · \(time)"
    }

    private func unilateralDetail(_ set: LoggedSet, unit: WeightDisplayUnit) -> String? {
        guard let entry = set.unilateral else { return nil }
        let left = formatNumber(displayWeight(entry.leftWeight, unit: unit))
        let right = formatNumber(displayWeight(entry.rightWeight, unit: unit))
        return "L \(entry.leftReps) × \(left) \(unit.shortLabel); R \(entry.rightReps) × \(right) \(unit.shortLabel)"
    }

    // MARK: - Internal snapshots

    private struct Snapshot {
        var exportedAt: Date
        var window: BYOAIAnalysisLookbackWindow
        var windowStart: Date
        var windowEnd: Date
        var unit: WeightDisplayUnit
        var sessions: [SessionSnapshot]
        var summary: SummarySnapshot
        var personalRecords: [PRSnapshot]
        var limitations: [LimitationSnapshot]?
    }

    private struct SessionSnapshot {
        var date: Date
        var name: String
        var exercises: [ExerciseSnapshotRow]
    }

    private struct ExerciseSnapshotRow {
        var name: String
        var primaryMuscle: MuscleGroup?
        var sets: [SetSnapshot]
        var volumePounds: Double
        var workingSetCount: Int
    }

    private struct SetSnapshot {
        var reps: Int
        var weightDisplay: Double
        var unitLabel: String
        var setType: String?
        var rpe: Double?
        var detail: String?
        var drops: [DropSnapshot]
        var countsTowardVolume: Bool
        var countsTowardPR: Bool
        var storedWeightPounds: Double
    }

    private struct DropSnapshot {
        var reps: Int
        var weightDisplay: Double
        var unitLabel: String
    }

    private struct SummarySnapshot {
        var sessions: Int
        var sets: Int
        var volumeDisplay: Double
        var volumeUnit: String
        var weekly: [WeekSnapshot]
        var muscleGroups: [MuscleSnapshot]
    }

    private struct WeekSnapshot {
        var weekStart: Date
        var sessions: Int
        var sets: Int
        var volumeDisplay: Double
    }

    private struct MuscleSnapshot {
        var muscle: String
        var sets: Int
    }

    private struct PRSnapshot {
        var exercise: String
        var weightDisplay: Double
        var reps: Int
        var unitLabel: String
        var date: Date
    }

    private struct LimitationSnapshot {
        var region: String
        var mode: String
        var note: String?
    }
}
