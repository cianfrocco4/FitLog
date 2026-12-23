//
//  LimitationSummaryFormatter.swift
//  FitLog
//
//  Non-medical summary strings for Daily Adjust, Coach, and logger surfaces.
//

import Foundation

enum LimitationSummaryFormatter {
    /// `"Shoulder: avoid; Knee: modify/cap load"` plus sanitized notes. Empty when none are active.
    static func activeLimitationsSummary(_ limitations: [TrainingLimitation]) -> String {
        let active = limitations.filter { $0.status == .active }
        guard !active.isEmpty else { return "" }
        return active.map { limitation in
            var line = "\(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)): \(modePhrase(limitation.mode))"
            if let note = LimitationNoteSanitizer.clean(limitation.note) {
                line += " note: '\(note)'"
            }
            return line
        }.joined(separator: "; ")
    }

    /// `"Limitations: Shoulder (avoid), Knee (modify)"`
    static func pillText(_ limitations: [TrainingLimitation]) -> String {
        let active = limitations.filter { $0.status == .active }
        guard !active.isEmpty else { return "" }
        let parts = active.map { limitation in
            "\(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) (\(pillMode(limitation.mode)))"
        }
        return "Limitations: \(parts.joined(separator: ", "))"
    }

    /// `"Bench Press (avoid, Shoulder); Back Squat (modify, Knee)"`
    static func flaggedPlanLine(_ flagged: [FlaggedPlannedExercise]) -> String {
        flagged.map { item in
            let regions = LimitationCopy.joinedRegionTitles(item.regions)
            return "\(item.name) (\(promptMode(item.mode)), \(regions))"
        }.joined(separator: "; ")
    }

    static func modePhrase(_ mode: LimitationMode) -> String {
        switch mode {
        case .avoid: return "avoid"
        case .modifyCapLoad: return "modify/cap load"
        }
    }

    private static func pillMode(_ mode: LimitationMode) -> String {
        switch mode {
        case .avoid: return "avoid"
        case .modifyCapLoad: return "modify"
        }
    }

    private static func promptMode(_ mode: LimitationMode) -> String {
        switch mode {
        case .avoid: return "avoid"
        case .modifyCapLoad: return "modify"
        }
    }
}
