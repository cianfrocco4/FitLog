//
//  CoachAskCoachPayloadBuilder.swift
//  FitLog
//
//  Contextual Ask Coach prefills. Training labels only — no PII or medical copy.
//

import Foundation
import SwiftUI

enum CoachAskCoachSource: String, Equatable, Sendable {
    case workoutCompletion
    case exerciseDetail
    case homeOverflow
}

struct CoachAskCoachPayload: Equatable, Sendable {
    var source: CoachAskCoachSource
    var prompt: String
}

enum CoachAskCoachPayloadBuilder {
    static func workoutCompletion(
        workoutName: String,
        personalRecordCount: Int
    ) -> CoachAskCoachPayload {
        let name = CoachPromptCopySanitizer.trainingLabel(workoutName, fallback: "this workout")
        let prClause: String
        if personalRecordCount > 0 {
            prClause = " I logged \(personalRecordCount) PR set\(personalRecordCount == 1 ? "" : "s")."
        } else {
            prClause = ""
        }
        return CoachAskCoachPayload(
            source: .workoutCompletion,
            prompt: CoachPromptCopySanitizer.prompt(
                "Review my just-finished \(name) session.\(prClause) What should I focus on next? This is general fitness guidance."
            )
        )
    }

    static func exerciseDetail(exerciseName: String) -> CoachAskCoachPayload {
        let name = CoachPromptCopySanitizer.trainingLabel(exerciseName, fallback: "this exercise")
        return CoachAskCoachPayload(
            source: .exerciseDetail,
            prompt: CoachPromptCopySanitizer.prompt(
                "How is my \(name) progressing, and what should I try next session? This is general fitness guidance."
            )
        )
    }

    static func homeOverflow(
        todayWorkoutName: String?,
        isRestDay: Bool
    ) -> CoachAskCoachPayload {
        let prompt: String
        if isRestDay {
            prompt = "It's a rest day. What should I focus on to stay consistent? This is general fitness guidance."
        } else if let todayWorkoutName,
                  !todayWorkoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let name = CoachPromptCopySanitizer.trainingLabel(todayWorkoutName, fallback: "today's workout")
            prompt = "Help me approach today's \(name) workout. What should I prioritize? This is general fitness guidance."
        } else {
            prompt = "Help me decide what to train today based on my recent log. This is general fitness guidance."
        }
        return CoachAskCoachPayload(
            source: .homeOverflow,
            prompt: CoachPromptCopySanitizer.prompt(prompt)
        )
    }

    /// Catch-up cards appear on rest or unscheduled days, so the missed session is not today's plan.
    static func homeCatchUp(
        missedWorkoutName: String,
        isRestDay: Bool
    ) -> CoachAskCoachPayload {
        let name = CoachPromptCopySanitizer.trainingLabel(missedWorkoutName, fallback: "the missed workout")
        let dayClause = isRestDay
            ? "keep today as a rest and recovery day"
            : "leave today unscheduled"
        return CoachAskCoachPayload(
            source: .homeOverflow,
            prompt: CoachPromptCopySanitizer.prompt(
                "I missed \(name). Should I run that catch-up session, or \(dayClause)? This is general fitness guidance."
            )
        )
    }
}

enum CoachAskCoachRouting {
    static func open(
        payload: CoachAskCoachPayload,
        tabSelection: Binding<FitlogRootTab>?,
        coachDeepLink: Binding<FitlogCoachDeepLink>
    ) {
        coachDeepLink.wrappedValue = .askCoach(prompt: payload.prompt)
        tabSelection?.wrappedValue = .coach
    }
}
