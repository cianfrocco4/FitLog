import CarbideWatchSync
import Foundation

/// History and display-name lookup for Watch prefill. The pull-up sheet reads the
/// same completed sessions through its existing environment object.
@MainActor
protocol WatchPrefillHistorySource: AnyObject {
    var completedSessions: [WorkoutSession] { get }
    var globalExercises: [Exercise] { get }
    func workout(id: UUID) -> Workout?
    func displayName(for we: WorkoutExercise) -> String
}

/// Narrow session surface used by `WatchSessionBridge`.
/// `CurrentWorkoutSessionViewModel` is the production adapter.
@MainActor
protocol WatchWorkoutSessionAdapter: AnyObject {
    var isInProgress: Bool { get }
    var currentSession: WorkoutSession? { get }
    var restEndsAt: Date? { get }

    func makeWatchWorkoutSnapshot(weightUnit: WatchWeightUnit) -> WatchWorkoutSnapshot
    func applyWatchLogSet(
        exerciseIndex: Int,
        weight: Double,
        reps: Int,
        restTime: Int
    ) -> Bool
    func watchExerciseIndex(for exerciseId: UUID) -> Int?
    func watchDefaultRestSeconds(exerciseIndex: Int) -> Int
    func watchStoredPounds(displayWeight: Double, unit: WatchWeightUnit) -> Double
}
