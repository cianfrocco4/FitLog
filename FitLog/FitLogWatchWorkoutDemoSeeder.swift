import Foundation

/// Seeds a Push A workout with Barbell Bench Press history at 185 lb × 8 and starts the session.
/// Used only with `-fitlog-watch-workout-demo` during UI tests / paired-sim proofs.
@MainActor
enum FitLogWatchWorkoutDemoSeeder {
    static func apply(
        into dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        if currentVM.isInProgress {
            currentVM.cancelWorkout()
        }
        if dataVM.userWorkouts.isEmpty {
            FitLogSimulatedUserSeeder.seedStrengthLibrary(
                into: dataVM,
                templates: [WorkoutQuickStartTemplate.all[0]]
            )
        }
        guard let push = dataVM.userWorkouts.first(where: { $0.name == "Push A" }) else { return }

        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now) {
            let endedAt = calendar.date(bySettingHour: 18, minute: 5, second: 0, of: yesterday) ?? yesterday
            _ = FitLogSimulatedUserSeeder.logCompletedWorkout(
                from: push,
                endedAt: endedAt,
                into: dataVM,
                cardio: false,
                workingWeight: 185
            )
        }

        guard let live = dataVM.workout(id: push.id) else { return }
        let sessionWorkout = live.hasFlexibleSlots
            ? dataVM.sessionInstance(from: live, applyBlockProgression: false)
            : live
        currentVM.startWorkout(sessionWorkout, sessionPlanOrigin: .workout(live.id))
    }
}