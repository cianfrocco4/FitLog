//
//  PreviousSetColumnAccessibility.swift
//  FitLog
//

import Foundation

enum PreviousSetColumnAccessibility {
    static func identifier(setNumber: Int) -> String {
        "fitlog.workout.prev.set.\(setNumber)"
    }

    static func label(
        setNumber: Int,
        compactValue: String,
        unitLabel: String,
        isFillable: Bool
    ) -> String {
        if !isFillable || compactValue == PreviousSetColumnLookup.emptyPlaceholder {
            return "Previous set \(setNumber), none"
        }
        return "Previous set \(setNumber), \(spokenValue(compactValue, unitLabel: unitLabel))"
    }

    static func hint(isFillable: Bool) -> String {
        isFillable
            ? "Fills this set with the previous weight and reps"
            : "No previous set to copy"
    }

    static let headerLabel = "Previous"
    static let headerHint = "Previous session weight and reps for each set"

    private static func spokenValue(_ compactValue: String, unitLabel: String) -> String {
        if compactValue.hasPrefix("BW×") {
            let reps = compactValue.dropFirst(3)
            return "bodyweight × \(reps)"
        }
        if compactValue.contains("×") {
            let parts = compactValue.split(separator: "×", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                return "\(parts[0]) \(unitLabel) × \(parts[1])"
            }
        }
        return compactValue
    }
}
