import Foundation

extension WatchLogSetCommand {
    /// Builds a log command from the Watch UI state. The command always carries
    /// the unit `weight` is expressed in, which must match the Crown edit unit.
    public static func fromWatchSession(
        snapshot: WatchWorkoutSnapshot,
        weight: Double,
        reps: Int,
        weightUnit: WatchWeightUnit
    ) -> WatchLogSetCommand {
        WatchLogSetCommand(
            workoutId: snapshot.workoutId,
            exerciseId: snapshot.exerciseId,
            setIndex: snapshot.setIndex,
            weight: weight,
            weightUnit: weightUnit,
            reps: reps
        )
    }
}
