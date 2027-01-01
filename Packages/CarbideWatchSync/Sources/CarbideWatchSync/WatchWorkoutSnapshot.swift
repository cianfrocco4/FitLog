import Foundation

/// Latest active-workout state published from iPhone to Watch.
/// Frozen public API for Carbide 1.7 Watch MVP (schemaVersion 1).
public struct WatchWorkoutSnapshot: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var workoutId: UUID
    /// Workout exercise **row instance** id (`ExerciseLog.id`), not the library exercise definition id.
    public var exerciseId: UUID
    public var exerciseName: String
    /// 1-based index of the upcoming set.
    public var setIndex: Int
    public var totalSets: Int
    /// Prefill load in `weightUnit` (display units, not stored pounds).
    public var prefillWeight: Double
    public var prefillReps: Int
    public var weightUnit: WatchWeightUnit
    public var restEndsAt: Date?
    public var isActive: Bool

    public init(
        schemaVersion: Int = WatchWorkoutSnapshot.currentSchemaVersion,
        workoutId: UUID,
        exerciseId: UUID,
        exerciseName: String,
        setIndex: Int,
        totalSets: Int,
        prefillWeight: Double,
        prefillReps: Int,
        weightUnit: WatchWeightUnit,
        restEndsAt: Date?,
        isActive: Bool
    ) {
        self.schemaVersion = schemaVersion
        self.workoutId = workoutId
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.setIndex = setIndex
        self.totalSets = totalSets
        self.prefillWeight = prefillWeight
        self.prefillReps = prefillReps
        self.weightUnit = weightUnit
        self.restEndsAt = restEndsAt
        self.isActive = isActive
    }

    public static let inactive = WatchWorkoutSnapshot(
        workoutId: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        exerciseId: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        exerciseName: "",
        setIndex: 0,
        totalSets: 0,
        prefillWeight: 0,
        prefillReps: 0,
        weightUnit: .lb,
        restEndsAt: nil,
        isActive: false
    )
}
