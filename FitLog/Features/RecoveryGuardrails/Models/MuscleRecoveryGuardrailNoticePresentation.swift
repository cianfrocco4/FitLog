//
//  MuscleRecoveryGuardrailNoticePresentation.swift
//  FitLog
//
//  Compact advisory notice mapping. Hidden on `.clear`; never blocks logging.
//

import Foundation

struct MuscleRecoveryGuardrailNoticePresentation: Equatable, Sendable {
    var isVisible: Bool
    var severity: MuscleRecoveryGuardrailSeverity
    var severityLabel: String
    var headline: String
    var why: String
    var swapTitle: String?
    var swapWorkoutId: UUID?
    var swapWorkoutName: String?
    var isBlocking: Bool
    var accessibilityLabel: String
    var accessibilityHint: String

    var showsSwapAction: Bool {
        swapWorkoutId != nil && !(swapTitle ?? "").isEmpty
    }

    static let hidden = MuscleRecoveryGuardrailNoticePresentation(
        isVisible: false,
        severity: .clear,
        severityLabel: "",
        headline: "",
        why: "",
        swapTitle: nil,
        swapWorkoutId: nil,
        swapWorkoutName: nil,
        isBlocking: false,
        accessibilityLabel: "",
        accessibilityHint: ""
    )

    static func make(report: MuscleRecoveryGuardrailReport?) -> MuscleRecoveryGuardrailNoticePresentation {
        guard let report, report.hasRecoveryWarning else {
            return .hidden
        }

        let swapName = report.suggestedAlternative?.workoutName
        let swapTitle = swapName.map { "Swap to \($0)" }
        let labelParts = [severityLabel(for: report.severity), report.headline, report.why]
        var accessibility = labelParts.filter { !$0.isEmpty }.joined(separator: ". ")
        if let swapTitle {
            accessibility += ". \(swapTitle) is optional."
        }

        return MuscleRecoveryGuardrailNoticePresentation(
            isVisible: true,
            severity: report.severity,
            severityLabel: severityLabel(for: report.severity),
            headline: report.headline,
            why: report.why,
            swapTitle: swapTitle,
            swapWorkoutId: report.suggestedAlternative?.workoutId,
            swapWorkoutName: swapName,
            isBlocking: false,
            accessibilityLabel: accessibility,
            accessibilityHint: "Advisory only. You can still start this workout."
        )
    }

    static func severityLabel(for severity: MuscleRecoveryGuardrailSeverity) -> String {
        switch severity {
        case .clear:
            return ""
        case .caution:
            return "Recovery caution"
        case .highFatigue:
            return "High fatigue"
        case .recoveryConflict:
            return "Recovery conflict"
        }
    }

    static func workoutsById(_ workouts: [Workout]) -> [UUID: Workout] {
        Dictionary(uniqueKeysWithValues: workouts.map { ($0.id, $0) })
    }

    static func exercisesById(_ exercises: [Exercise]) -> [UUID: Exercise] {
        Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
    }

    /// In-program strength templates the engine may suggest as a same-day swap.
    static func inProgramCandidates(
        program: TrainingProgramState,
        workouts: [Workout],
        dynamicTemplateWorkoutIds: [UUID] = []
    ) -> [Workout] {
        var ids = Set(program.cycleEntries.map(\.libraryWorkoutId))
        ids.formUnion(dynamicTemplateWorkoutIds)
        let byId = workoutsById(workouts)
        return ids.compactMap { byId[$0] }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func evaluateNotice(
        workout: Workout?,
        targetDate: Date,
        isCompleted: Bool,
        sessions: [WorkoutSession],
        exercises: [Exercise],
        candidates: [Workout],
        readiness: ReadinessScore?,
        now: Date,
        calendar: Calendar
    ) -> MuscleRecoveryGuardrailNoticePresentation {
        guard let workout, !isCompleted else { return .hidden }
        let report = MuscleRecoveryGuardrailEngine.evaluate(
            workout: workout,
            targetDate: targetDate,
            sessions: sessions,
            exercisesById: exercisesById(exercises),
            candidateWorkouts: candidates,
            readiness: readiness,
            now: now,
            calendar: calendar
        )
        return make(report: report)
    }
}
