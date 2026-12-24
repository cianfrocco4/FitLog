//
//  CoachPromptChip.swift
//  FitLog
//
//  Live Coach launch chips and the training snapshot they are built from.
//

import Foundation

struct CoachPromptChip: Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var prompt: String
}

/// Primitive training snapshot for prompt-chip generation. No store types.
struct CoachPromptChipState: Equatable, Sendable {
    var lastSessionName: String?
    var lastSessionDaysAgo: Int?
    var readinessScore: Int?
    var readinessBandTitle: String?
    var upcomingWorkoutName: String?
    var isRestDay: Bool
    var limitationSummary: String?
    var sessionsThisWeek: Int
    var hasCompletedSessions: Bool

    static let empty = CoachPromptChipState(
        lastSessionName: nil,
        lastSessionDaysAgo: nil,
        readinessScore: nil,
        readinessBandTitle: nil,
        upcomingWorkoutName: nil,
        isRestDay: false,
        limitationSummary: nil,
        sessionsThisWeek: 0,
        hasCompletedSessions: false
    )
}
