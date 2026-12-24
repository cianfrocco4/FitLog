//
//  CoachPromptChipGenerator.swift
//  FitLog
//
//  Pure live-state → 4 prioritized Coach prompt chips, with empty-user fallbacks.
//

import Foundation

enum CoachPromptChipGenerator {
    static let chipCount = 4

    static func chips(for state: CoachPromptChipState) -> [CoachPromptChip] {
        var chips: [CoachPromptChip] = []
        var seenPrompts = Set<String>()
        var seenTitles = Set<String>()

        func append(_ chip: CoachPromptChip) {
            let promptKey = chip.prompt.lowercased()
            let titleKey = chip.title.lowercased()
            guard seenPrompts.insert(promptKey).inserted else { return }
            guard seenTitles.insert(titleKey).inserted else {
                seenPrompts.remove(promptKey)
                return
            }
            chips.append(chip)
        }

        if let lastSession = lastSessionChip(state) {
            append(lastSession)
        }
        if let readiness = readinessChip(state) {
            append(readiness)
        }
        if let upcoming = upcomingChip(state) {
            append(upcoming)
        }
        if let limitation = limitationChip(state) {
            append(limitation)
        }

        for fallback in fallbackChips(for: state) where chips.count < chipCount {
            append(fallback)
        }

        for fallback in guaranteedFallbacks where chips.count < chipCount {
            append(fallback)
        }

        return Array(chips.prefix(chipCount))
    }

    private static func lastSessionChip(_ state: CoachPromptChipState) -> CoachPromptChip? {
        guard state.hasCompletedSessions || !(state.lastSessionName ?? "").isEmpty else { return nil }
        let name = CoachPromptCopySanitizer.trainingLabel(state.lastSessionName, fallback: "last session")
        let when: String
        if let days = state.lastSessionDaysAgo, days > 0 {
            when = days == 1 ? " from yesterday" : " from \(days) days ago"
        } else {
            when = ""
        }
        return CoachPromptChip(
            id: "last-session",
            title: "Review last session",
            prompt: CoachPromptCopySanitizer.prompt(
                "Review my \(name)\(when). What went well, and what should I focus on next time?"
            )
        )
    }

    private static func readinessChip(_ state: CoachPromptChipState) -> CoachPromptChip? {
        guard let score = state.readinessScore, score > 0 else { return nil }
        let band = CoachPromptCopySanitizer.trainingLabel(
            state.readinessBandTitle,
            fallback: "today's readiness"
        )
        return CoachPromptChip(
            id: "readiness",
            title: "Use today's readiness",
            prompt: CoachPromptCopySanitizer.prompt(
                "My readiness is \(score) today (\(band)). How should I approach training as general fitness guidance?"
            )
        )
    }

    private static func upcomingChip(_ state: CoachPromptChipState) -> CoachPromptChip? {
        if let upcoming = state.upcomingWorkoutName, !upcoming.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let name = CoachPromptCopySanitizer.trainingLabel(upcoming, fallback: "today's workout")
            return CoachPromptChip(
                id: "upcoming",
                title: "Plan today's workout",
                prompt: CoachPromptCopySanitizer.prompt(
                    "Help me prepare for today's \(name) workout. What should I prioritize?"
                )
            )
        }
        if state.isRestDay {
            return CoachPromptChip(
                id: "rest-day",
                title: "Plan this rest day",
                prompt: "What should I focus on during today's rest day to stay consistent?"
            )
        }
        return nil
    }

    private static func limitationChip(_ state: CoachPromptChipState) -> CoachPromptChip? {
        guard let summary = CoachPromptCopySanitizer.limitationSummary(state.limitationSummary) else {
            return nil
        }
        return CoachPromptChip(
            id: "limitations",
            title: "Respect limitations",
            prompt: CoachPromptCopySanitizer.prompt(
                "I have these training limitations saved: \(summary). Suggest exercise swaps that respect them. This is general fitness guidance, not medical advice."
            )
        )
    }

    private static func fallbackChips(for state: CoachPromptChipState) -> [CoachPromptChip] {
        if !state.hasCompletedSessions {
            return [
                CoachPromptChip(
                    id: "first-workout",
                    title: "Plan a first workout",
                    prompt: "Help me plan a first workout I can log today."
                ),
                CoachPromptChip(
                    id: "simple-split",
                    title: "Build a simple split",
                    prompt: "Help me design a simple weekly training split."
                ),
                CoachPromptChip(
                    id: "what-to-log",
                    title: "What should I log?",
                    prompt: "What should I log in my first few sessions?"
                ),
                CoachPromptChip(
                    id: "how-to-progress",
                    title: "How do I progress?",
                    prompt: "How should I add weight or reps as I get stronger?"
                )
            ]
        }

        var chips: [CoachPromptChip] = []
        if state.sessionsThisWeek > 0 {
            chips.append(
                CoachPromptChip(
                    id: "week-review",
                    title: "Review this week",
                    prompt: "I'm at \(state.sessionsThisWeek) session\(state.sessionsThisWeek == 1 ? "" : "s") this week. What should I prioritize next?"
                )
            )
        }
        chips.append(
            CoachPromptChip(
                id: "week-focus",
                title: "Focus this week",
                prompt: "What should I focus on this week based on my log?"
            )
        )
        chips.append(
            CoachPromptChip(
                id: "small-recovery",
                title: "Recovery tweak",
                prompt: "Suggest a small training change that supports recovery."
            )
        )
        chips.append(
            CoachPromptChip(
                id: "exercise-swap",
                title: "Swap an exercise",
                prompt: "Any exercises I should swap based on my equipment and recent log?"
            )
        )
        return chips
    }

    private static let guaranteedFallbacks: [CoachPromptChip] = [
        CoachPromptChip(
            id: "fallback-plan",
            title: "Plan today's training",
            prompt: "Help me decide what to train today based on my recent log."
        ),
        CoachPromptChip(
            id: "fallback-balance",
            title: "Check exercise balance",
            prompt: "Review my recent training for exercise balance."
        ),
        CoachPromptChip(
            id: "fallback-consistency",
            title: "Stay consistent",
            prompt: "How can I stay consistent with my training this week?"
        ),
        CoachPromptChip(
            id: "fallback-progress",
            title: "Progression check",
            prompt: "Where should I push progression, and where should I hold?"
        )
    ]
}
