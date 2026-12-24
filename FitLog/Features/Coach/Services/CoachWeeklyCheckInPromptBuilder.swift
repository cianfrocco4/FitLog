//
//  CoachWeeklyCheckInPromptBuilder.swift
//  FitLog
//
//  Non-PII, non-medical Ask Coach enrichment copy for the weekly check-in.
//

import Foundation

enum CoachWeeklyCheckInPromptBuilder {
    static let guidanceClause = "This is general fitness guidance, not medical advice."

    static func whyPrompt(
        summary: CoachWeeklyCheckInSummary,
        proposal: CoachWeeklyCheckInProposal
    ) -> String {
        let title = CoachPromptCopySanitizer.trainingLabel(proposal.card.title, fallback: "this adjustment")
        let before = CoachPromptCopySanitizer.trainingLabel(
            proposal.card.diff?.beforeSummary,
            fallback: "the current plan"
        )
        let after = CoachPromptCopySanitizer.trainingLabel(
            proposal.card.diff?.afterSummary,
            fallback: "the proposed plan"
        )
        var parts: [String] = [
            "Explain why this weekly check-in suggests \(title).",
            "The preview is \(before) to \(after).",
            summary.adherenceLine,
            summary.volumeLine
        ]
        if let readiness = summary.readinessLine {
            parts.append(readiness)
        }
        if summary.pauseAware, let lock = summary.consistencyLockLine {
            parts.append(lock)
        }
        if let limitation = CoachPromptCopySanitizer.limitationSummary(summary.limitationLine) {
            parts.append("Saved training limitations: \(limitation).")
        }
        parts.append(guidanceClause)
        return CoachPromptCopySanitizer.prompt(parts.joined(separator: " "))
    }

    static func weekPrompt(summary: CoachWeeklyCheckInSummary) -> String {
        var parts: [String] = [
            "Review last week's training check-in.",
            summary.adherenceLine,
            summary.prLine,
            summary.volumeLine
        ]
        if let readiness = summary.readinessLine {
            parts.append(readiness)
        }
        if let lock = summary.consistencyLockLine {
            parts.append(lock)
        }
        if let limitation = CoachPromptCopySanitizer.limitationSummary(summary.limitationLine) {
            parts.append("Saved training limitations: \(limitation).")
        }
        parts.append(guidanceClause)
        return CoachPromptCopySanitizer.prompt(parts.joined(separator: " "))
    }
}
