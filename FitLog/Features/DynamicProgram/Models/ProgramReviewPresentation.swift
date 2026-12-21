//
//  ProgramReviewPresentation.swift
//  FitLog
//
//  Copy and status policy for the unified Review program screen.
//

import Foundation

enum ProgramReviewStatusKind: Equatable, Sendable {
    case looksGood
    case needsAttention
}

enum ProgramReviewPresentation {
    static let screenTitle = "Review program"
    static let looksGoodTitle = "Looks good"
    static let looksGoodDetail = "Ready to save to Plan."
    static let noticeTitle = "Review notes"
    static let viewFullCalendarTitle = "View full calendar"
    static let weekOneTitle = "Week 1"
    static let startDateTitle = "Start date"
    static let saveToPlanTitle = "Save to Plan"
    static let moreActionsLabel = "More program actions"
    static let workoutsTitle = "Workouts"
    static let phaseGoalsTitle = "Phase goals"
    static let manualToolsTitle = "Manual tools"

    static func headerMetadata(for program: DynamicProgram) -> String {
        let sessions = max(1, program.defaultSessionsPerWeek)
        let weeks = max(1, program.blocks.reduce(0) { $0 + max(1, $1.durationWeeks) })
        let dayWord = sessions == 1 ? "day" : "days"
        let weekWord = weeks == 1 ? "week" : "weeks"
        return "\(sessions) \(dayWord)/week · \(weeks) \(weekWord) · \(cadenceSummary(for: program))"
    }

    /// Uses a shared cadence when every block has the same rotation length.
    static func cadenceSummary(for program: DynamicProgram) -> String {
        let sessions = max(1, program.defaultSessionsPerWeek)
        let counts = Set(program.blocks.map(\.weeklyTemplates.count))
        guard counts.count <= 1 else {
            return "Rotation varies by phase"
        }
        return RotationScheduleLabel.cadencePhrase(
            templateCount: counts.first ?? 0,
            sessionsPerWeek: sessions
        )
    }

    static func statusKind(
        validation: ProgramValidationResult,
        suggestionCount: Int
    ) -> ProgramReviewStatusKind {
        if !validation.canSaveToPlan
            || !validation.blockingIssues.isEmpty
            || !validation.warningIssues.isEmpty
            || suggestionCount > 0 {
            return .needsAttention
        }
        return .looksGood
    }

    static func noticeItems(
        validation: ProgramValidationResult,
        suggestions: [ProgramReviewSuggestion]
    ) -> [String] {
        var items: [String] = []
        items.append(contentsOf: validation.blockingIssues)
        items.append(contentsOf: validation.warningIssues)
        items.append(contentsOf: suggestions.map(\.message))
        return items
    }

    static func noticeSummary(
        validation: ProgramValidationResult,
        suggestionCount: Int
    ) -> String {
        let blocking = validation.blockingIssues.count
        if blocking > 0 {
            return blocking == 1 ? "1 issue to fix" : "\(blocking) issues to fix"
        }
        let notes = validation.warningIssues.count + suggestionCount
        if notes == 1 {
            return "1 note"
        }
        if notes > 1 {
            return "\(notes) notes"
        }
        return looksGoodTitle
    }
}
