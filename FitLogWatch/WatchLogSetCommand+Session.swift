import CarbideWatchSync
import Foundation

extension WatchLogSetCommand {
    /// Builds a log command from the Watch UI state. Uses snapshot `exerciseId` and `weightUnit` as-is.
    static func fromWatchSession(
        snapshot: WatchWorkoutSnapshot,
        weight: Double,
        reps: Int
    ) -> WatchLogSetCommand {
        WatchLogSetCommand(
            workoutId: snapshot.workoutId,
            exerciseId: snapshot.exerciseId,
            setIndex: snapshot.setIndex,
            weight: weight,
            weightUnit: snapshot.weightUnit,
            reps: reps
        )
    }
}