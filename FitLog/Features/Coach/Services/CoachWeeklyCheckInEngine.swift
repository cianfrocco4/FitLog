//
//  CoachWeeklyCheckInEngine.swift
//  FitLog
//
//  Deterministic weekly check-in summary and 1–3 rule-based Before → After proposals.
//  No network, HealthKit, or store access.
//

import Foundation

enum CoachWeeklyCheckInEngine {
    static let maxProposals = 3
    static let lowReadinessAverage = 50.0

    static func shouldOffer(_ input: CoachWeeklyCheckInInput) -> Bool {
        if input.lifetimeCompletedSessions == 0 && !input.hasScheduledPlan {
            return false
        }
        return input.hasRecentTrainingActivity || input.hasScheduledPlan
    }

    static func checkIn(for input: CoachWeeklyCheckInInput) -> CoachWeeklyCheckIn? {
        guard shouldOffer(input) else { return nil }
        let summary = makeSummary(input)
        let proposals = makeProposals(input: input, summary: summary)
        return CoachWeeklyCheckIn(summary: summary, proposals: proposals)
    }

    static func makeSummary(_ input: CoachWeeklyCheckInInput) -> CoachWeeklyCheckInSummary {
        let pauseAware = input.consistencyLockActive
        return CoachWeeklyCheckInSummary(
            weekKey: input.weekKey,
            reviewedWeekKey: input.reviewedWeekKey,
            headline: pauseAware ? "Weekly check-in · training paused" : "Weekly check-in",
            adherenceLine: adherenceLine(input),
            prLine: prLine(input),
            volumeLine: volumeLine(input),
            readinessLine: readinessLine(input),
            limitationLine: limitationLine(input),
            consistencyLockLine: consistencyLockLine(input),
            pauseAware: pauseAware,
            weekRangeLine: CoachWeeklyCheckInWeekWindow.rangeLine(
                weekContaining: CoachWeeklyCheckInWeekWindow.reviewedWeekContaining(
                    now: input.now,
                    calendar: input.calendar
                ),
                calendar: input.calendar
            )
        )
    }

    static func makeProposals(
        input: CoachWeeklyCheckInInput,
        summary: CoachWeeklyCheckInSummary
    ) -> [CoachWeeklyCheckInProposal] {
        var proposals: [CoachWeeklyCheckInProposal] = []

        if let limitation = limitationProposal(input) {
            proposals.append(attachWhy(limitation, summary: summary))
        }

        if input.consistencyLockActive {
            return Array(proposals.prefix(maxProposals))
        }

        if proposals.count < maxProposals, let deload = moderationProposal(input) {
            proposals.append(attachWhy(deload, summary: summary))
        }

        if proposals.count < maxProposals, let progression = progressionProposal(input) {
            proposals.append(attachWhy(progression, summary: summary))
        }

        return Array(proposals.prefix(maxProposals))
    }

    // MARK: - Summary copy

    private static func adherenceLine(_ input: CoachWeeklyCheckInInput) -> String {
        if input.consistencyLockActive {
            return "Consistency Lock is active, so last week's planned sessions stay paused."
        }
        if input.plannedSessionsLastWeekIsComplete, input.plannedSessionsLastWeek > 0 {
            return "Adherence: \(input.completedSessionsLastWeek) of \(input.plannedSessionsLastWeek) planned sessions."
        }
        if input.completedSessionsLastWeek == 1 {
            return "Adherence: 1 session logged last week."
        }
        return "Adherence: \(input.completedSessionsLastWeek) sessions logged last week."
    }

    private static func prLine(_ input: CoachWeeklyCheckInInput) -> String {
        if input.prCountLastWeek <= 0 {
            return "PRs: none logged last week."
        }
        let count = input.prCountLastWeek == 1 ? "1 strength win" : "\(input.prCountLastWeek) strength wins"
        if let highlight = sanitizedHighlight(input.prHighlight) {
            return "PRs: \(count), including \(highlight)."
        }
        return "PRs: \(count)."
    }

    private static func volumeLine(_ input: CoachWeeklyCheckInInput) -> String {
        let volume = formatVolume(input.volumeLastWeekLbRep, unit: input.weightUnit)
        if input.volumePriorWeekLbRep > 1 {
            let delta = input.volumeLastWeekLbRep - input.volumePriorWeekLbRep
            if abs(delta) < 1 {
                return "Volume: \(volume), similar to the week before."
            }
            let direction = delta > 0 ? "up" : "down"
            return "Volume: \(volume), \(direction) from the week before."
        }
        return "Volume: \(volume) last week."
    }

    private static func readinessLine(_ input: CoachWeeklyCheckInInput) -> String? {
        let scores = input.readinessLastWeek.map(\.score).filter { $0 > 0 }
        guard !scores.isEmpty else { return nil }
        let average = Double(scores.reduce(0, +)) / Double(scores.count)
        let rounded = Int(average.rounded())
        if let prior = input.readinessPriorWeekAverage, prior > 0 {
            let delta = average - prior
            if abs(delta) < 3 {
                return "Readiness: averaged \(rounded) last week, steady versus the week before."
            }
            let direction = delta > 0 ? "up" : "down"
            return "Readiness: averaged \(rounded) last week, \(direction) versus the week before."
        }
        return "Readiness: averaged \(rounded) last week."
    }

    private static func limitationLine(_ input: CoachWeeklyCheckInInput) -> String? {
        guard let summary = CoachPromptCopySanitizer.limitationSummary(input.limitationSummary) else {
            return nil
        }
        return summary
    }

    private static func consistencyLockLine(_ input: CoachWeeklyCheckInInput) -> String? {
        guard input.consistencyLockActive else { return nil }
        if let reason = input.consistencyLockReasonTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !reason.isEmpty {
            return "Consistency Lock is active (\(reason)). Streak stays frozen."
        }
        return "Consistency Lock is active. Streak stays frozen."
    }

    // MARK: - Proposals

    private static func limitationProposal(_ input: CoachWeeklyCheckInInput) -> CoachWeeklyCheckInProposal? {
        guard let overlap = input.limitationOverlap else { return nil }
        let scheduled = overlap.scheduled
        let exerciseName = CoachPromptCopySanitizer.trainingLabel(scheduled.exerciseName, fallback: "this exercise")
        let region = CoachPromptCopySanitizer.trainingLabel(overlap.regionTitle, fallback: "saved")

        if overlap.mode == .avoid,
           let toId = overlap.swapToExerciseId,
           let toNameRaw = overlap.swapToExerciseName {
            let toName = CoachPromptCopySanitizer.trainingLabel(toNameRaw, fallback: "an alternative")
            let before = "\(exerciseName) (\(scheduled.sets) × \(scheduled.reps))"
            let after = "\(toName) (\(scheduled.sets) × \(scheduled.reps))"
            let card = ValidatedCoachActionCard(
                id: stableProposalID(weekKey: input.weekKey, kind: .limitationSwap),
                schemaVersion: CoachActionSchemaVersion.current,
                title: "Swap \(exerciseName)",
                detail: "\(exerciseName) overlaps your \(region) limitation. Swap keeps the same sets and reps.",
                payload: .swapExercise(
                    SwapExercisePayload(
                        targetScope: .programDay,
                        fromExerciseId: scheduled.exerciseId,
                        toExerciseId: toId,
                        preservePrescription: true,
                        programDayKey: scheduled.dayKey,
                        applyToTemplate: false
                    )
                ),
                diff: CoachActionDiff(
                    beforeSummary: before,
                    afterSummary: after,
                    compactPill: "\(before) → \(after)"
                ),
                state: programOrSessionState(input),
                applyToTemplate: false
            )
            return CoachWeeklyCheckInProposal(
                id: card.id,
                kind: .limitationSwap,
                card: card,
                whyPrompt: "",
                targetDayKey: scheduled.dayKey
            )
        }

        let nextSets = max(1, scheduled.sets - 1)
        let before = "\(scheduled.dayName): \(exerciseName) \(scheduled.sets) × \(scheduled.reps)"
        let after = "\(scheduled.dayName): \(exerciseName) \(nextSets) × \(scheduled.reps)"
        let card = ValidatedCoachActionCard(
            id: stableProposalID(weekKey: input.weekKey, kind: .limitationVolume),
            schemaVersion: CoachActionSchemaVersion.current,
            title: "Ease \(exerciseName) volume",
            detail: "\(exerciseName) overlaps your \(region) limitation. Drop one working set and keep the load conservative.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: scheduled.exerciseId,
                    targetSets: nextSets,
                    applyToTemplate: false,
                    reason: "Weekly check-in limitation volume"
                )
            ),
            diff: CoachActionDiff(
                beforeSummary: before,
                afterSummary: after,
                compactPill: "\(before) → \(after)"
            ),
            state: programState(input),
            applyToTemplate: false
        )
        return CoachWeeklyCheckInProposal(
            id: card.id,
            kind: .limitationVolume,
            card: card,
            whyPrompt: "",
            targetDayKey: scheduled.dayKey
        )
    }

    private static func moderationProposal(_ input: CoachWeeklyCheckInInput) -> CoachWeeklyCheckInProposal? {
        let lowReadiness = isLowReadiness(input)
        let droppedAdherence = isAdherenceDropped(input)
        guard lowReadiness || droppedAdherence else { return nil }
        guard let dayIndex = input.nextTrainingDayIndex else { return nil }

        let dayName = input.nextTrainingDayName ?? "Next session"
        let focus = input.nextTrainingFocus ?? "Training"
        let before = "\(dayName): \(focus)"
        let after = "\(dayName): \(focus) (-1 sets)"
        let kind: CoachWeeklyCheckInProposalKind = lowReadiness ? .readinessDeload : .adherenceDeload
        let detail: String
        if lowReadiness {
            detail = "Readiness ran low last week, so trim one working set on the next session."
        } else {
            detail = "Adherence dipped last week, so trim one working set and rebuild from a lighter session."
        }
        let card = ValidatedCoachActionCard(
            id: stableProposalID(weekKey: input.weekKey, kind: kind),
            schemaVersion: CoachActionSchemaVersion.current,
            title: lowReadiness ? "Ease next session volume" : "Rebuild with a lighter session",
            detail: detail,
            payload: .editMesocycleDay(
                EditMesocycleDayPayload(
                    dayKey: input.nextTrainingDayKey,
                    dayIndex: dayIndex,
                    operation: .adjustVolume,
                    setDelta: -1,
                    applyToTemplate: false
                )
            ),
            diff: CoachActionDiff(
                beforeSummary: before,
                afterSummary: after,
                compactPill: "\(before) → \(after)"
            ),
            state: programState(input),
            applyToTemplate: false
        )
        return CoachWeeklyCheckInProposal(
            id: card.id,
            kind: kind,
            card: card,
            whyPrompt: "",
            targetDayKey: input.nextTrainingDayKey
        )
    }

    private static func progressionProposal(_ input: CoachWeeklyCheckInInput) -> CoachWeeklyCheckInProposal? {
        guard let candidate = input.progressionCandidate else { return nil }
        guard candidate.dayKey != nil else { return nil }
        guard !isLowReadiness(input) else { return nil }
        guard !isAdherenceDropped(input) else { return nil }
        if input.limitationOverlap?.scheduled.exerciseId == candidate.exerciseId {
            return nil
        }

        let name = CoachPromptCopySanitizer.trainingLabel(candidate.exerciseName, fallback: "this lift")
        let before = prescriptionLine(
            name: name,
            weightLb: candidate.currentWeightLb,
            sets: candidate.currentSets,
            reps: candidate.currentReps,
            unit: input.weightUnit
        )
        let after = prescriptionLine(
            name: name,
            weightLb: candidate.currentWeightLb,
            sets: candidate.currentSets,
            reps: String(candidate.proposedReps),
            unit: input.weightUnit
        )
        let card = ValidatedCoachActionCard(
            id: stableProposalID(weekKey: input.weekKey, kind: .progressionNudge),
            schemaVersion: CoachActionSchemaVersion.current,
            title: "Nudge \(name) target",
            detail: "Last week \(name) moved well. Add one rep to the working target.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: candidate.exerciseId,
                    targetReps: candidate.proposedReps,
                    applyToTemplate: false,
                    reason: "Weekly check-in progression nudge"
                )
            ),
            diff: CoachActionDiff(
                beforeSummary: before,
                afterSummary: after,
                compactPill: "\(before) → \(after)"
            ),
            state: progressionState(input),
            applyToTemplate: false
        )
        return CoachWeeklyCheckInProposal(
            id: card.id,
            kind: .progressionNudge,
            card: card,
            whyPrompt: "",
            targetDayKey: candidate.dayKey
        )
    }

    // MARK: - Helpers

    static func isLowReadiness(_ input: CoachWeeklyCheckInInput) -> Bool {
        let scores = input.readinessLastWeek.map(\.score).filter { $0 > 0 }
        guard !scores.isEmpty else { return false }
        let average = Double(scores.reduce(0, +)) / Double(scores.count)
        return average < lowReadinessAverage
    }

    static func isAdherenceDropped(_ input: CoachWeeklyCheckInInput) -> Bool {
        if input.consistencyLockActive { return false }
        guard input.plannedSessionsLastWeekIsComplete, input.plannedSessionsLastWeek > 0 else {
            return false
        }
        return input.completedSessionsLastWeek < input.plannedSessionsLastWeek
    }

    private static func attachWhy(
        _ proposal: CoachWeeklyCheckInProposal,
        summary: CoachWeeklyCheckInSummary
    ) -> CoachWeeklyCheckInProposal {
        var next = proposal
        next.whyPrompt = CoachWeeklyCheckInPromptBuilder.whyPrompt(summary: summary, proposal: proposal)
        return next
    }

    private static func programState(_ input: CoachWeeklyCheckInInput) -> CoachActionCardState {
        input.hasActiveProgram ? .ready : .disabled(reason: CoachActionValidator.createProgramReason)
    }

    private static func programOrSessionState(_ input: CoachWeeklyCheckInInput) -> CoachActionCardState {
        if input.hasActiveProgram || input.hasActiveSession { return .ready }
        return .disabled(reason: CoachActionValidator.createProgramReason)
    }

    private static func progressionState(_ input: CoachWeeklyCheckInInput) -> CoachActionCardState {
        if input.hasActiveSession || input.hasActiveProgram { return .ready }
        return .disabled(reason: "Save a plan or start a workout to apply")
    }

    private static func prescriptionLine(
        name: String,
        weightLb: Double?,
        sets: Int,
        reps: String,
        unit: WeightDisplayUnit
    ) -> String {
        if let weightLb, weightLb > 0 {
            let load = CoachActionPOSIX.formatWeight(storedPounds: weightLb, unit: unit)
            return "\(name): \(load) × \(reps) (\(sets) sets)"
        }
        return "\(name): \(sets) × \(reps)"
    }

    private static func formatVolume(_ volumeLbRep: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: volumeLbRep, unit: unit)
        let rounded = Int(display.rounded())
        return "\(rounded) \(unit.shortLabel)-reps"
    }

    private static func sanitizedHighlight(_ raw: String?) -> String? {
        let label = CoachPromptCopySanitizer.trainingLabel(raw, fallback: "")
        return label.isEmpty ? nil : label
    }

    /// Stable ids so Skip survives a Coach-tab refresh during the same week.
    static func stableProposalID(weekKey: String, kind: CoachWeeklyCheckInProposalKind) -> UUID {
        let seed = "carbide.weeklyCheckIn.\(weekKey).\(kind.rawValue)"
        var bytes = [UInt8](repeating: 0, count: 16)
        for (index, byte) in seed.utf8.enumerated() {
            bytes[index % 16] ^= byte &+ UInt8(index % 251)
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x40
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}
