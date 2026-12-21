//
//  MuscleRecoveryGuardrailNoticePresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct MuscleRecoveryGuardrailNoticePresentationTests {
    @Test func hiddenWhenReportIsNilOrClear() {
        #expect(MuscleRecoveryGuardrailNoticePresentation.make(report: nil).isVisible == false)
        let clear = MuscleRecoveryGuardrailNoticePresentation.make(report: report(severity: .clear))
        #expect(clear.isVisible == false)
        #expect(clear.showsSwapAction == false)
        #expect(clear.isBlocking == false)
    }

    @Test func shownOnCautionHighFatigueAndRecoveryConflict() {
        for severity in [MuscleRecoveryGuardrailSeverity.caution, .highFatigue, .recoveryConflict] {
            let presentation = MuscleRecoveryGuardrailNoticePresentation.make(report: report(severity: severity))
            #expect(presentation.isVisible == true)
            #expect(presentation.severity == severity)
            #expect(presentation.isBlocking == false)
            #expect(!presentation.headline.isEmpty)
            #expect(presentation.severityLabel == MuscleRecoveryGuardrailNoticePresentation.severityLabel(for: severity))
        }
    }

    @Test func swapActionAvailableOnlyWhenEngineSuggestsAlternative() {
        let withoutSwap = MuscleRecoveryGuardrailNoticePresentation.make(
            report: report(severity: .highFatigue, alternative: nil)
        )
        #expect(withoutSwap.isVisible == true)
        #expect(withoutSwap.showsSwapAction == false)
        #expect(withoutSwap.swapTitle == nil)

        let legsId = UUID()
        let withSwap = MuscleRecoveryGuardrailNoticePresentation.make(
            report: report(
                severity: .caution,
                alternative: MuscleRecoveryGuardrailAlternative(
                    workoutId: legsId,
                    workoutName: "Legs Day",
                    freshnessScore: 92,
                    severity: .clear
                )
            )
        )
        #expect(withSwap.showsSwapAction == true)
        #expect(withSwap.swapWorkoutId == legsId)
        #expect(withSwap.swapTitle == "Swap to Legs Day")
        #expect(withSwap.isBlocking == false)
    }

    @Test func evaluateNoticeHidesCompletedOrMissingWorkouts() {
        let hiddenMissing = MuscleRecoveryGuardrailNoticePresentation.evaluateNotice(
            workout: nil,
            targetDate: Date(),
            isCompleted: false,
            sessions: [],
            exercises: [],
            candidates: [],
            readiness: nil,
            now: Date(),
            calendar: .current
        )
        #expect(hiddenMissing.isVisible == false)

        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps]
        )
        let push = Workout(
            id: UUID(),
            name: "Push Day",
            exercises: [WorkoutExercise(id: UUID(), exercise: bench)]
        )
        let hiddenCompleted = MuscleRecoveryGuardrailNoticePresentation.evaluateNotice(
            workout: push,
            targetDate: Date(),
            isCompleted: true,
            sessions: [],
            exercises: [bench],
            candidates: [],
            readiness: nil,
            now: Date(),
            calendar: .current
        )
        #expect(hiddenCompleted.isVisible == false)
    }

    @Test func inProgramCandidatesStayInsideTheCycle() {
        let push = Workout(id: UUID(), name: "Push Day", exercises: [])
        let legs = Workout(id: UUID(), name: "Legs Day", exercises: [])
        let extra = Workout(id: UUID(), name: "Arms", exercises: [])
        let program = TrainingProgramState(
            cycleEntries: [.workout(push.id), .workout(legs.id)],
            sessionsPerWeek: 2,
            preferredWeekdays: [2, 5],
            anchorDayKey: "2026-12-14",
            cyclePhaseOffset: 0,
            skippedCycleTrainingDayKeys: [],
            dayOverrides: [:],
            weekOverrides: [:],
            frozenCalendarDays: [:]
        )
        let candidates = MuscleRecoveryGuardrailNoticePresentation.inProgramCandidates(
            program: program,
            workouts: [push, legs, extra]
        )
        #expect(Set(candidates.map(\.id)) == Set([push.id, legs.id]))
    }

    private func report(
        severity: MuscleRecoveryGuardrailSeverity,
        alternative: MuscleRecoveryGuardrailAlternative? = nil
    ) -> MuscleRecoveryGuardrailReport {
        MuscleRecoveryGuardrailReport(
            severity: severity,
            isBlocking: false,
            isAdvisoryOnly: true,
            targetDate: Date(),
            workoutId: UUID(),
            workoutName: "Push Day",
            affectedMuscles: [],
            headline: "Push Day advisory",
            why: "Chest is still recovering.",
            options: ["Proceed anyway if you feel good."],
            suggestedAlternative: alternative
        )
    }
}
