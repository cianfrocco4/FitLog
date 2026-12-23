//
//  PreviousSetColumnLookup.swift
//  FitLog
//
//  Per-set previous-session lookup, compact Prev-column formatting, and 1-tap fill values.
//

import Foundation

/// Compact previous-session values shown in the active-workout Prev column.
enum PreviousSetColumnLookup {
    static let emptyPlaceholder = "—"

    struct FillValues: Equatable, Sendable {
        /// Stored pounds, matching `LoggedSet.weight`.
        let storedPounds: Double
        /// Reps for working sets; hold seconds when `setType` is `.timed`.
        let reps: Int
        let setType: ExerciseSetType
    }

    /// Matching previous-session set for `setIndex` (0-based).
    ///
    /// Warm-up rows align with previous warm-ups; working / AMRAP / failure / timed / drop
    /// rows align with previous non-warm-up strength sets. Extra current sets with no
    /// matching prior row return `nil`.
    static func matchingPreviousSet(
        setIndex: Int,
        currentSets: [LoggedSet],
        previousSets: [LoggedSet],
        upcomingSetType: ExerciseSetType = .working
    ) -> LoggedSet? {
        guard setIndex >= 0 else { return nil }

        let currentType: ExerciseSetType = {
            if currentSets.indices.contains(setIndex) {
                return currentSets[setIndex].setType
            }
            return upcomingSetType
        }()

        let previousStrength = previousSets.filter { !$0.isCardioEntry }
        guard !previousStrength.isEmpty else { return nil }

        let alignedCurrentCount = alignedPrefixCount(
            setIndex: setIndex,
            currentSets: currentSets,
            matchingWarmup: currentType == .warmup
        )
        let alignedPrevious = previousStrength.filter { set in
            currentType == .warmup ? set.setType == .warmup : set.setType != .warmup
        }

        if alignedPrevious.indices.contains(alignedCurrentCount) {
            return alignedPrevious[alignedCurrentCount]
        }

        // Previous session never used this set type: fall back to chronological index
        // so a first-time warm-up still sees last session's corresponding row.
        let previousHadType = previousStrength.contains { set in
            currentType == .warmup ? set.setType == .warmup : set.setType != .warmup
        }
        if !previousHadType, previousStrength.indices.contains(setIndex) {
            return previousStrength[setIndex]
        }
        return nil
    }

    /// Compact `135×8` / `60×10` / `BW×8` / `45s` label in the user's display unit.
    static func compactLabel(
        for set: LoggedSet?,
        unit: WeightDisplayUnit
    ) -> String {
        guard let set, !set.isCardioEntry else { return emptyPlaceholder }
        if let entry = set.unilateral {
            return UnilateralLogging.compactLabel(for: entry, unit: unit)
        }
        if set.setType == .timed {
            return compactTimedLabel(seconds: set.reps, storedPounds: set.weight, unit: unit)
        }
        guard set.reps > 0 else { return emptyPlaceholder }

        let display = WeightStoreConversion.displayValue(storedPounds: set.weight, unit: unit)
        if abs(display) < 0.05 {
            return "BW×\(set.reps)"
        }
        if display < 0 {
            return "−\(WeightStoreConversion.formatDisplay(-display))×\(set.reps)"
        }
        return "\(WeightStoreConversion.formatDisplay(display))×\(set.reps)"
    }

    static func fillValues(from set: LoggedSet?) -> FillValues? {
        guard let set, !set.isCardioEntry else { return nil }
        if let entry = set.unilateral {
            guard entry.hasAnyWork else { return nil }
            let type: ExerciseSetType = set.setType == .dropSet ? .working : set.setType
            return FillValues(
                storedPounds: entry.representativeWeight,
                reps: max(entry.representativeReps, 1),
                setType: type
            )
        }
        guard set.reps > 0 else { return nil }
        let type: ExerciseSetType = set.setType == .dropSet ? .working : set.setType
        return FillValues(storedPounds: set.weight, reps: set.reps, setType: type)
    }

    /// Keep Drop selected, keep warmup/working class on chronological fallback,
    /// and copy timed only onto a non-warmup, non-drop draft or logged set.
    static func resolvedFillSetType(
        current: ExerciseSetType,
        previous: ExerciseSetType
    ) -> ExerciseSetType {
        if current == .dropSet { return .dropSet }
        if previous == .timed {
            return current == .warmup ? .warmup : .timed
        }
        if current == .warmup {
            return .warmup
        }
        if previous == .warmup {
            return current
        }
        return previous == .dropSet ? .working : previous
    }

    /// Reps column text: hold duration for timed sets, otherwise the rep count.
    static func repsColumnLabel(for set: LoggedSet) -> String {
        if set.setType == .timed {
            return compactTimedDuration(seconds: set.reps)
        }
        return "\(set.reps)"
    }

    static func isFillable(_ set: LoggedSet?) -> Bool {
        fillValues(from: set) != nil
    }

    private static func alignedPrefixCount(
        setIndex: Int,
        currentSets: [LoggedSet],
        matchingWarmup: Bool
    ) -> Int {
        var count = 0
        let loggedPrefix = min(setIndex, currentSets.count)
        for index in 0..<loggedPrefix {
            let type = currentSets[index].setType
            if matchingWarmup {
                if type == .warmup { count += 1 }
            } else if type != .warmup {
                count += 1
            }
        }
        if setIndex >= currentSets.count {
            // Upcoming row: prefix is every logged set of this alignment class.
            return currentSets.filter { set in
                matchingWarmup ? set.setType == .warmup : set.setType != .warmup
            }.count
        }
        return count
    }

    private static func compactTimedLabel(
        seconds: Int,
        storedPounds: Double,
        unit: WeightDisplayUnit
    ) -> String {
        let time = compactTimedDuration(seconds: seconds)
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        if abs(display) < 0.05 {
            return time
        }
        return "\(WeightStoreConversion.formatDisplay(display))×\(time)"
    }

    static func compactTimedDuration(seconds: Int) -> String {
        let sec = max(0, seconds)
        if sec >= 60 {
            return String(format: "%d:%02d", sec / 60, sec % 60)
        }
        return "\(sec)s"
    }
}
