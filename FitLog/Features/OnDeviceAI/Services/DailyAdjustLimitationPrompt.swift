//
//  DailyAdjustLimitationPrompt.swift
//  FitLog
//
//  Optional Daily Adjust prompt lines. Empty limitations omit every line so
//  prompts stay identical to builds without this feature.
//

import Foundation

enum DailyAdjustLimitationPrompt {
    static func extraLines(for context: DailyAdjustContextPack) -> [String] {
        let summary = context.activeLimitationsSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !summary.isEmpty, summary.lowercased() != "none" else { return [] }

        var lines = ["Active training limitations: \(summary)"]
        if !context.flaggedPlannedExercises.isEmpty {
            lines.append(
                "Flagged exercises in today's plan: \(LimitationSummaryFormatter.flaggedPlanLine(context.flaggedPlannedExercises))"
            )
        }
        lines.append(LimitationPromptBlock.guardrailInstruction)
        return lines
    }

    static func appended(to prompt: String, context: DailyAdjustContextPack) -> String {
        let extra = extraLines(for: context)
        guard !extra.isEmpty else { return prompt }
        return prompt + "\n" + extra.joined(separator: "\n")
    }
}
