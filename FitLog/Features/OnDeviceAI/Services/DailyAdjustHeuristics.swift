//
//  DailyAdjustHeuristics.swift
//  FitLog
//
//  Deterministic fallback when on-device and cloud AI are unavailable.
//

import Foundation

enum DailyAdjustHeuristics {
    static func proposal(for context: DailyAdjustContextPack) -> DailyAdjustmentProposal {
        let score = usableReadinessScore(in: context)
        let note = context.userNote.lowercased()
        let sore = note.contains("sore") || note.contains("pain") || note.contains("ache")
        let poorSleep = note.contains("sleep") || note.contains("tired") || note.contains("fatigue")

        if let score, score < 45 || (sore && score < 60) {
            return lowReadinessProposal(context: context, score: score, sore: sore)
        }

        if poorSleep || (score.map { $0 < 55 } ?? false) {
            return moderatedProposal(context: context, score: score, poorSleep: poorSleep)
        }

        if let score {
            return DailyAdjustmentProposal(
                summary: "You're good to train as planned.",
                changes: [
                    DailyAdjustmentChange(kind: .keepAsPlanned, detail: "Run \(context.plannedWorkoutName) as scheduled.")
                ],
                rationale: "Readiness looks solid (\(score)/100). Stick to the plan unless something feels off mid-session.",
                disclaimerAck: true,
                routeUsed: .heuristic
            )
        }

        return DailyAdjustmentProposal(
            summary: "You're good to train as planned.",
            changes: [
                DailyAdjustmentChange(kind: .keepAsPlanned, detail: "Run \(context.plannedWorkoutName) as scheduled.")
            ],
            rationale: "There's no readiness score yet. Stick to the plan unless something feels off mid-session.",
            disclaimerAck: true,
            routeUsed: .heuristic
        )
    }

    /// Placeholder (`0` with no components) and a missing score are "no score". Never invent 55 or 0.
    private static func usableReadinessScore(in context: DailyAdjustContextPack) -> Int? {
        guard let score = context.readinessScore else { return nil }
        if score == 0, context.readinessComponentCount == 0 { return nil }
        return score
    }

    private static func lowReadinessProposal(
        context: DailyAdjustContextPack,
        score: Int,
        sore: Bool
    ) -> DailyAdjustmentProposal {
        if context.hasDynamicProgram {
            let detail = lighterDetail(policy: context.busyDayPolicy)
            return DailyAdjustmentProposal(
                summary: "Make today lighter to match recovery.",
                changes: [
                    DailyAdjustmentChange(kind: .makeLighter, detail: detail)
                ],
                rationale: "Readiness is \(score)/100\(sore ? " and you noted soreness" : ""). A lighter session protects progress better than pushing through.",
                disclaimerAck: true,
                routeUsed: .heuristic
            )
        }
        return DailyAdjustmentProposal(
            summary: "Consider resting or swapping to a lighter day.",
            changes: [
                DailyAdjustmentChange(
                    kind: .markRest,
                    detail: "Mark today as rest in your plan (you can undo in Plan)."
                )
            ],
            rationale: "Without a dynamic program flex day, rest is the safest recovery option when readiness is low.",
            disclaimerAck: true,
            routeUsed: .heuristic
        )
    }

    private static func moderatedProposal(
        context: DailyAdjustContextPack,
        score: Int?,
        poorSleep: Bool
    ) -> DailyAdjustmentProposal {
        let lighterDetail: String = {
            guard context.hasDynamicProgram else {
                return "Keep the scheduled workout with moderated effort."
            }
            if context.busyDayPolicy == .flexDay {
                return "Optional: enable busy/flex day if the session still feels heavy."
            }
            return "Optional: use lighter targets today if the session still feels heavy. Your scheduled workout stays on the plan."
        }()
        let rationale: String = {
            if let score {
                return "Moderate readiness (\(score)/100)\(poorSleep ? " and sleep notes" : "") suggest training, but with brakes on volume and intensity."
            }
            return "Your note about sleep or fatigue suggests training, but with brakes on volume and intensity."
        }()
        return DailyAdjustmentProposal(
            summary: "Keep the plan but reduce intensity cues.",
            changes: [
                DailyAdjustmentChange(
                    kind: .swapFocusNote,
                    detail: "Cap effort ~1–2 RPE below usual; skip grinders and extras."
                ),
                DailyAdjustmentChange(
                    kind: context.hasDynamicProgram ? .makeLighter : .keepAsPlanned,
                    detail: lighterDetail
                )
            ],
            rationale: rationale,
            disclaimerAck: true,
            routeUsed: .heuristic
        )
    }

    /// `.flexDay` can substitute a lighter template. `.skip` (and the other policies) must not drop today's workout.
    private static func lighterDetail(policy: BusyDayPolicy?) -> String {
        if policy == .flexDay {
            return "Mark today as a flex day so volume is reduced (~50% sets)."
        }
        return "Reduce today's working sets by about half. Your scheduled workout stays on the plan."
    }
}
