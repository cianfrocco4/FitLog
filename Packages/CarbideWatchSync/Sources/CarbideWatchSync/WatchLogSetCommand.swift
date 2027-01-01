import Foundation

/// Watch → iPhone request to log one set. `commandId` is the idempotency key.
/// Frozen public API for Carbide 1.7 Watch MVP.
public struct WatchLogSetCommand: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var commandId: UUID
    public var workoutId: UUID
    /// Workout exercise **row instance** id (`ExerciseLog.id`), not the library exercise definition id.
    public var exerciseId: UUID
    /// 1-based set index this command intends to log.
    public var setIndex: Int
    /// Load in `weightUnit` (display units copied from the snapshot the Watch showed).
    public var weight: Double
    /// Unit of `weight`. Required so the phone converts independently of its current display unit.
    public var weightUnit: WatchWeightUnit
    public var reps: Int
    public var createdAt: Date

    public init(
        schemaVersion: Int = WatchLogSetCommand.currentSchemaVersion,
        commandId: UUID = UUID(),
        workoutId: UUID,
        exerciseId: UUID,
        setIndex: Int,
        weight: Double,
        weightUnit: WatchWeightUnit,
        reps: Int,
        createdAt: Date = Date()
    ) {
        self.schemaVersion = schemaVersion
        self.commandId = commandId
        self.workoutId = workoutId
        self.exerciseId = exerciseId
        self.setIndex = setIndex
        self.weight = weight
        self.weightUnit = weightUnit
        self.reps = reps
        self.createdAt = createdAt
    }
}
