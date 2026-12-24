//
//  OnboardingDay1Preview.swift
//  FitLog
//
//  Pure Day-1 preview generation for every first-run starting path.
//  Resolves starter templates against the on-device library and applies
//  saved training limitations without networking or SwiftData schema changes.
//

import Foundation

struct OnboardingDay1ExercisePreview: Equatable, Sendable, Identifiable {
    var exerciseID: UUID
    var name: String
    var sets: Int
    var reps: String

    var id: UUID { exerciseID }
}

struct OnboardingDay1WorkoutDraft: Equatable, Sendable {
    var name: String
    var exercises: [OnboardingDay1ExercisePreview]
}

struct OnboardingDay1Preview: Equatable, Sendable {
    var path: OnboardingStartingPath
    var workoutName: String
    var exercises: [OnboardingDay1ExercisePreview]
    var estimatedDurationMinutes: Int
    var durationSummary: String
    var exerciseCountLabel: String
    var limitationNote: String?
    var cycleWorkouts: [OnboardingDay1WorkoutDraft]

    var exerciseNames: [String] { exercises.map(\.name) }
    var exerciseCount: Int { exercises.count }
}

struct OnboardingDay1HandoffState: Equatable, Sendable {
    var persistReadyWorkout: Bool
    var pinTodayOnHomeHero: Bool
    var startWorkoutImmediately: Bool
    var landsOnHome: Bool
}

enum OnboardingDay1PreviewFactory {
    static func make(
        path: OnboardingStartingPath,
        sessionsPerWeek: Int,
        library: [Exercise],
        limitations: [TrainingLimitation] = [],
        importedWorkoutName: String? = nil,
        importedExerciseNames: [String] = []
    ) -> OnboardingDay1Preview {
        let drafts = cycleDrafts(
            path: path,
            sessionsPerWeek: sessionsPerWeek,
            library: library,
            limitations: limitations,
            importedWorkoutName: importedWorkoutName,
            importedExerciseNames: importedExerciseNames
        )
        let day1 = drafts.first ?? OnboardingDay1WorkoutDraft(name: "Full body", exercises: [])
        let minutes = HomeWorkoutFormatting.estimatedDurationMinutes(exerciseCount: day1.exercises.count)
        let count = day1.exercises.count
        let countLabel = count == 1 ? "1 exercise" : "\(count) exercises"
        return OnboardingDay1Preview(
            path: path,
            workoutName: day1.name,
            exercises: day1.exercises,
            estimatedDurationMinutes: minutes,
            durationSummary: minutes > 0 ? "~\(minutes) min" : "",
            exerciseCountLabel: countLabel,
            limitationNote: limitationNote(from: limitations),
            cycleWorkouts: drafts
        )
    }

    static func handoff(
        path: OnboardingStartingPath,
        finish: OnboardingDay1FinishChoice
    ) -> OnboardingDay1HandoffState {
        let persist = path.persistsReadyDay1Workout
        switch finish {
        case .startNow:
            return OnboardingDay1HandoffState(
                persistReadyWorkout: persist,
                pinTodayOnHomeHero: persist,
                startWorkoutImmediately: persist,
                landsOnHome: true
            )
        case .later:
            return OnboardingDay1HandoffState(
                persistReadyWorkout: persist,
                pinTodayOnHomeHero: persist,
                startWorkoutImmediately: false,
                landsOnHome: true
            )
        }
    }

    /// Empty keeps the app default Mon–Fri pool. Six or seven sessions need weekend days.
    static func preferredWeekdays(for sessionsPerWeek: Int) -> [Int] {
        switch min(max(1, sessionsPerWeek), 7) {
        case 6:
            return [2, 3, 4, 5, 6, 7]
        case 7:
            return [1, 2, 3, 4, 5, 6, 7]
        default:
            return []
        }
    }

    static func cycleDrafts(
        path: OnboardingStartingPath,
        sessionsPerWeek: Int,
        library: [Exercise],
        limitations: [TrainingLimitation] = [],
        importedWorkoutName: String? = nil,
        importedExerciseNames: [String] = []
    ) -> [OnboardingDay1WorkoutDraft] {
        switch path {
        case .planWeek:
            return planWeekTemplates(sessionsPerWeek: sessionsPerWeek).map {
                draft(from: $0, library: library, limitations: limitations)
            }
        case .logWorkout:
            return [draft(from: template(id: "push_a"), library: library, limitations: limitations)]
        case .explore, .skip:
            return [draft(from: template(id: "full_body"), library: library, limitations: limitations)]
        case .csvImport:
            if let imported = importedDraft(
                name: importedWorkoutName,
                exerciseNames: importedExerciseNames,
                library: library,
                limitations: limitations
            ) {
                return [imported]
            }
            return [draft(from: template(id: "full_body"), library: library, limitations: limitations)]
        }
    }

    private static func planWeekTemplates(sessionsPerWeek: Int) -> [WorkoutQuickStartTemplate] {
        let sessions = min(max(1, sessionsPerWeek), 7)
        if sessions <= 2 {
            return [template(id: "full_body")]
        }
        return [template(id: "push_a"), template(id: "pull_a"), template(id: "legs_a")]
    }

    private static func template(id: String) -> WorkoutQuickStartTemplate {
        WorkoutQuickStartTemplate.all.first { $0.id == id } ?? WorkoutQuickStartTemplate.all[0]
    }

    private static func draft(
        from template: WorkoutQuickStartTemplate,
        library: [Exercise],
        limitations: [TrainingLimitation]
    ) -> OnboardingDay1WorkoutDraft {
        let resolved = WorkoutStarterResolution.resolvedTemplate(template, library: library)
        let adjusted = adjustedExercises(resolved, library: library, limitations: limitations)
        return OnboardingDay1WorkoutDraft(name: template.defaultWorkoutName, exercises: adjusted)
    }

    private static func importedDraft(
        name: String?,
        exerciseNames: [String],
        library: [Exercise],
        limitations: [TrainingLimitation]
    ) -> OnboardingDay1WorkoutDraft? {
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedName.isEmpty, !exerciseNames.isEmpty else { return nil }
        let lines = exerciseNames.map { (name: $0, sets: 3, reps: "8-12") }
        var resolved: [(exercise: Exercise, sets: Int, reps: String)] = []
        var seen = Set<UUID>()
        for line in lines {
            guard let result = ExerciseNameResolution.resolve(planName: line.name, library: library),
                  case .linked(let exercise) = result,
                  seen.insert(exercise.id).inserted
            else { continue }
            resolved.append((exercise, line.sets, line.reps))
        }
        guard !resolved.isEmpty else { return nil }
        return OnboardingDay1WorkoutDraft(
            name: trimmedName,
            exercises: adjustedExercises(resolved, library: library, limitations: limitations)
        )
    }

    private static func adjustedExercises(
        _ resolved: [(exercise: Exercise, sets: Int, reps: String)],
        library: [Exercise],
        limitations: [TrainingLimitation]
    ) -> [OnboardingDay1ExercisePreview] {
        let active = limitations.filter { $0.status == .active }
        let plannedIDs = Set(resolved.map(\.exercise.id))
        var used = Set<UUID>()
        var previews: [OnboardingDay1ExercisePreview] = []
        for item in resolved {
            var chosen = item.exercise
            // Modify / cap load keeps the planned movement. Swap only Avoid matches,
            // and never claim a later planned exercise or an already chosen row.
            if case .avoid = LimitationExerciseMatcher.match(exercise: chosen, limitations: active),
               let swap = InjuryLimitationGuardrailEngine.suggestedSubstitution(
                for: chosen,
                library: library,
                trainingLimitations: active
               ),
               swap.id != chosen.id,
               !used.contains(swap.id),
               !plannedIDs.contains(swap.id) {
                chosen = swap
            }
            if used.contains(chosen.id) {
                chosen = item.exercise
            }
            guard used.insert(chosen.id).inserted else { continue }
            previews.append(
                OnboardingDay1ExercisePreview(
                    exerciseID: chosen.id,
                    name: chosen.name,
                    sets: item.sets,
                    reps: item.reps
                )
            )
        }
        return previews
    }

    private static func limitationNote(from limitations: [TrainingLimitation]) -> String? {
        let active = limitations.filter { $0.status == .active }
        guard !active.isEmpty else { return nil }
        let titles = LimitationCopy.joinedFlaggedTitles(from: active)
        return "Keeping \(titles) work conservative. \(LimitationCopy.preferencesFooter)"
    }
}
