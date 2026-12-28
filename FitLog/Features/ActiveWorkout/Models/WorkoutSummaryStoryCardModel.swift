//
//  WorkoutSummaryStoryCardModel.swift
//  FitLog
//
//  Pure story-card copy for the Workout Complete share sheet.
//  Rendering stays on device; these types lock units, duration, overflow, and privacy.
//

import Foundation
import SwiftUI

enum WorkoutSummaryStoryTemplate: String, CaseIterable, Identifiable, Sendable {
    case totals
    case exerciseList

    var id: String { rawValue }

    var chipTitle: String {
        switch self {
        case .totals: return "Totals"
        case .exerciseList: return "Exercises"
        }
    }

    var chipHint: String {
        switch self {
        case .totals: return "Shows volume, duration, sets, and personal records"
        case .exerciseList: return "Shows each exercise with set counts and a top-set summary"
        }
    }

    var accessibilityName: String {
        switch self {
        case .totals: return "Totals story card"
        case .exerciseList: return "Exercise list story card"
        }
    }
}

enum WorkoutSummaryStoryTheme: String, CaseIterable, Identifiable, Sendable {
    case dark
    case light

    var id: String { rawValue }

    var chipTitle: String {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        }
    }

    var colorScheme: ColorScheme {
        switch self {
        case .dark: return .dark
        case .light: return .light
        }
    }

    /// Current appearance, falling back to Carbide's dark-first default.
    static func preferred(for colorScheme: ColorScheme?) -> WorkoutSummaryStoryTheme {
        switch colorScheme {
        case .light: return .light
        case .dark: return .dark
        case .none: return .dark
        @unknown default: return .dark
        }
    }
}

struct WorkoutSummaryStoryExerciseRow: Equatable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let setCountLabel: String
    let topSetSummary: String
    let isPersonalRecord: Bool
}

struct WorkoutSummaryStoryCardModel: Equatable, Sendable {
    /// Story 9:16 keeps the footer and `+N more` on-card. Eight two-line rows clip.
    static let exerciseRowLimit = 6
    static let prHighlightLimit = 2
    static let exportPointSize = ShareCardFormat.story9x16.pointSize
    static let exportPixelSize = ShareCardFormat.story9x16.exportPixelSize

    let workoutName: String
    let dateLine: String?
    let durationLine: String
    let volumeTitle: String
    let volumeLine: String
    let setsLine: String
    let prCountLine: String?
    let prHighlights: [String]
    let morePRsLine: String?
    let exerciseRows: [WorkoutSummaryStoryExerciseRow]
    let moreExercisesLine: String?
    let footerBrand: String

    var visibleExerciseCount: Int { exerciseRows.count }

    static func make(
        from summary: WorkoutCompletionSummary,
        unit: WeightDisplayUnit
    ) -> WorkoutSummaryStoryCardModel {
        let rows = summary.exerciseBreakdown.map { line in
            WorkoutSummaryStoryExerciseRow(
                id: line.id,
                name: line.exerciseName,
                setCountLabel: setCountLabel(for: line),
                topSetSummary: topSetSummary(for: line, unit: unit),
                isPersonalRecord: line.newPRSetCount > 0
            )
        }
        let visible = Array(rows.prefix(exerciseRowLimit))
        let hiddenExercises = max(0, rows.count - visible.count)
        let highlights = Array(summary.personalRecordHighlights.prefix(prHighlightLimit))
        let hiddenPRs = max(0, summary.personalRecordHighlights.count - highlights.count)
        let cardioOnly = isCardioOnly(summary)

        return WorkoutSummaryStoryCardModel(
            workoutName: summary.workoutName,
            dateLine: summary.completedAt.map(WorkoutShareFormatting.sessionDate),
            durationLine: duration(summary.durationSeconds),
            volumeTitle: cardioOnly ? "Cardio" : "Volume",
            volumeLine: cardioOnly
                ? cardioResultLine(summary)
                : volume(storedPounds: summary.totalVolumePounds, totalSets: summary.totalSets, unit: unit),
            setsLine: setsLine(publishedSetCount(summary)),
            prCountLine: prCountLine(summary.personalRecordCount),
            prHighlights: highlights,
            morePRsLine: hiddenPRs > 0 ? WorkoutShareFormatting.morePRsPhrase(hiddenCount: hiddenPRs) : nil,
            exerciseRows: visible,
            moreExercisesLine: hiddenExercises > 0 ? moreExercisesPhrase(hiddenExercises) : nil,
            footerBrand: AppBrand.wordmark
        )
    }

    /// `MM:SS` under an hour, `H:MM:SS` at an hour or longer.
    static func duration(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let remainder = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainder)
        }
        return String(format: "%02d:%02d", minutes, remainder)
    }

    static func volume(storedPounds: Double, totalSets: Int, unit: WeightDisplayUnit) -> String {
        if storedPounds <= 0 {
            return totalSets > 0 ? "Bodyweight" : "0 \(unit.shortLabel)"
        }
        return WorkoutShareFormatting.volume(storedPounds: storedPounds, unit: unit)
    }

    static func setsLine(_ count: Int) -> String {
        count == 1 ? "1 set" : "\(count) sets"
    }

    /// Cardio-only sessions have cardio segments and no working, timed, or other non-cardio work.
    /// Warm-up-only rows stay ignored because they contribute neither volume nor completed sets.
    static func isCardioOnly(_ summary: WorkoutCompletionSummary) -> Bool {
        summary.totalSets == 0
            && summary.cardioSegmentCount > 0
            && !hasNonCardioCompletedWork(summary)
    }

    /// Caption that matches the story card's published set count and cardio headline.
    static func shareCaption(
        from summary: WorkoutCompletionSummary,
        unit: WeightDisplayUnit
    ) -> String {
        var detail: String
        if isCardioOnly(summary) {
            detail = cardioResultLine(summary)
        } else {
            let count = publishedSetCount(summary)
            let volumeText = volume(
                storedPounds: summary.totalVolumePounds,
                totalSets: summary.totalSets,
                unit: unit
            )
            detail = "\(count) \(count == 1 ? "set" : "sets") · \(volumeText)"
        }
        if let prs = WorkoutShareFormatting.prPhrase(summary.personalRecordCount) {
            detail += " · \(prs)"
        }
        return "\(summary.workoutName) done: \(detail)\n\(AppBrand.storeCreditLine(campaign: AppBrand.imageShareCampaign))"
    }

    static func cardioResultLine(_ summary: WorkoutCompletionSummary) -> String {
        var parts = [CardioMetricsCalculator.formatDuration(seconds: summary.totalCardioDurationSeconds)]
        if summary.totalCardioDistanceMeters > 0 {
            parts.append(CardioMetricsCalculator.formatDistance(meters: summary.totalCardioDistanceMeters))
        }
        return parts.joined(separator: " · ")
    }

    /// Header and Totals counts follow the same completed/timed/cardio rows the exercise list prints.
    static func publishedSetCount(_ summary: WorkoutCompletionSummary) -> Int {
        let rowSets = summary.exerciseBreakdown.reduce(0) { partial, line in
            partial + max(line.completedSetCount, line.workingSetCount)
        }
        let counted = max(summary.totalSets, rowSets)
        if counted > 0 { return counted }
        return max(0, summary.cardioSegmentCount)
    }

    /// Nil hides the PR row so a 0-PR workout stays quiet.
    static func prCountLine(_ count: Int) -> String? {
        WorkoutShareFormatting.prPhrase(count)
    }

    static func moreExercisesPhrase(_ hiddenCount: Int) -> String {
        "+\(hiddenCount) more"
    }

    static func setCountLabel(for line: WorkoutCompletionExerciseLine) -> String {
        let count = max(line.completedSetCount, line.workingSetCount)
        return count == 1 ? "1 set" : "\(count) sets"
    }

    static func topSetSummary(for line: WorkoutCompletionExerciseLine, unit: WeightDisplayUnit) -> String {
        if let cardio = line.cardioSummary?.trimmingCharacters(in: .whitespacesAndNewlines), !cardio.isEmpty {
            return cardio
        }
        if let timed = line.topSetDurationSeconds, timed > 0 {
            return timedHold(seconds: timed, weightPounds: line.topSetWeightPounds, unit: unit)
        }
        if let reps = line.topSetReps, reps > 0 {
            let weight = line.topSetWeightPounds ?? 0
            if weight <= 0 {
                return reps == 1 ? "1 rep" : "\(reps) reps"
            }
            let display = WeightStoreConversion.displayValue(storedPounds: weight, unit: unit)
            return "\(WorkoutShareFormatting.grouped(display)) \(unit.shortLabel) × \(reps)"
        }
        if line.volumePounds <= 0 {
            if line.workingSetCount > 0 || line.completedSetCount > 0 {
                return "Bodyweight"
            }
            return "Warm-up"
        }
        return WorkoutShareFormatting.volume(storedPounds: line.volumePounds, unit: unit)
    }

    /// Strings that can appear on a shared card. Used to lock privacy in tests.
    var publishedCopy: [String] {
        var parts = [
            workoutName,
            durationLine,
            volumeTitle,
            volumeLine,
            setsLine,
            footerBrand,
            AppBrand.name
        ]
        if let dateLine { parts.append(dateLine) }
        if let prCountLine { parts.append(prCountLine) }
        parts.append(contentsOf: prHighlights)
        if let morePRsLine { parts.append(morePRsLine) }
        for row in exerciseRows {
            parts.append(row.name)
            parts.append(row.setCountLabel)
            parts.append(row.topSetSummary)
        }
        if let moreExercisesLine { parts.append(moreExercisesLine) }
        return parts
    }

    /// Timed holds and other completed non-cardio rows are not volume-counting, but they are still work.
    private static func hasNonCardioCompletedWork(_ summary: WorkoutCompletionSummary) -> Bool {
        summary.exerciseBreakdown.contains { line in
            guard line.cardioSummary == nil else { return false }
            if line.completedSetCount > 0 || line.workingSetCount > 0 { return true }
            return (line.topSetDurationSeconds ?? 0) > 0
        }
    }

    private static func timedHold(seconds: Int, weightPounds: Double?, unit: WeightDisplayUnit) -> String {
        let minutes = seconds / 60
        let remainder = seconds % 60
        let time = minutes > 0 ? String(format: "%d:%02d hold", minutes, remainder) : "\(seconds)s hold"
        guard let weightPounds, weightPounds > 0 else { return time }
        let display = WeightStoreConversion.displayValue(storedPounds: weightPounds, unit: unit)
        return "\(WorkoutShareFormatting.grouped(display)) \(unit.shortLabel) · \(time)"
    }
}

enum WorkoutSummaryStoryTopSet {
    /// Heaviest working set, then most reps. Timed holds use the longest duration.
    static func capture(from sets: [LoggedSet]) -> (
        weightPounds: Double?,
        reps: Int?,
        durationSeconds: Int?,
        completedSetCount: Int
    ) {
        let completed = sets.filter { $0.setType != .warmup && $0.setType != .intervalRest }
        let working = completed.filter(\.countsTowardVolumeTotals)
        if let best = working.max(by: { lhs, rhs in
            if lhs.weight != rhs.weight { return lhs.weight < rhs.weight }
            return lhs.reps < rhs.reps
        }) {
            return (best.weight, best.reps, nil, completed.count)
        }
        let timed = completed.filter { $0.setType == .timed && $0.cardioMetrics == nil }
        if let best = timed.max(by: { $0.reps < $1.reps }) {
            let load = best.weight > 0 ? best.weight : nil
            return (load, nil, max(0, best.reps), completed.count)
        }
        return (nil, nil, nil, completed.count)
    }
}
