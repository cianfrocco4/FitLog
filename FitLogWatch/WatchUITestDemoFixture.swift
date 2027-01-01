import CarbideWatchSync
import Foundation

enum WatchUITestDemoFixture {
    static let workoutId = UUID(uuidString: "A1000001-0000-4000-8000-000000000001")!
    static let exerciseId = UUID(uuidString: "A1000002-0000-4000-8000-000000000002")!

    static func cardioSnapshot() -> WatchWorkoutSnapshot {
        WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: exerciseId,
            exerciseName: "Treadmill",
            setIndex: 0,
            totalSets: 0,
            prefillWeight: 0,
            prefillReps: 0,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
    }

    static func benchPressSnapshot(
        prefillWeight: Double = 185,
        prefillReps: Int = 8,
        setIndex: Int = 1,
        totalSets: Int = 4,
        restEndsAt: Date? = nil
    ) -> WatchWorkoutSnapshot {
        WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: exerciseId,
            exerciseName: "Barbell Bench Press",
            setIndex: setIndex,
            totalSets: totalSets,
            prefillWeight: prefillWeight,
            prefillReps: prefillReps,
            weightUnit: .lb,
            restEndsAt: restEndsAt,
            isActive: true
        )
    }
}