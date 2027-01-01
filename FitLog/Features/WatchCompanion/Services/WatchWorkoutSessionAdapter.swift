import CarbideWatchSync
import Foundation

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
