//
//  InSessionCoachPromptChipGenerator.swift
//  FitLog
//
//  Three concise in-session Coach chips anchored to the focused exercise.
//

import Foundation

enum InSessionCoachPromptChipGenerator {
    static func chips(for context: InSessionCoachLiveContext) -> [CoachPromptChip] {
        let name = context.exerciseName
        return [
            CoachPromptChip(
                id: "in-session-swap",
                title: "Equipment taken — swap",
                prompt: "The equipment for \(name) is taken. Recommend a valid catalog swap for this exercise and keep the remaining sets."
            ),
            CoachPromptChip(
                id: "in-session-push",
                title: "Push next set?",
                prompt: "Should I push the next remaining set of \(name)? If yes, recommend a target weight and reps for the upcoming sets."
            ),
            CoachPromptChip(
                id: "in-session-warmup",
                title: "Add warm-up sets",
                prompt: "Add sensible warm-up sets for \(name) before the remaining working sets."
            )
        ]
    }
}
