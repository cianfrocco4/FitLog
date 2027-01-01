import Foundation

/// Watch → iPhone request to log one set. `commandId` is the idempotency key.
/// Frozen public API for Carbide 1.7 Watch MVP.
public struct WatchLogSetCommand: Codable, Sendable, Equatable {
    public var commandId: UUID
    public var workoutId: UUID
    public var exerciseId: UUID
    /// 1-based set index this command intends to log.
    public var setIndex: Int
    /// Load in the snapshot's display unit (`lb` or `kg`).
    public var weight: Double
    public var reps: Int
    public var createdAt: Date

    public init(
        commandId: UUID = UUID(),
        workoutId: UUID,
        exerciseId: UUID,
        setIndex: Int,
        weight: Double,
        reps: Int,
        createdAt: Date = Date()
    ) {
        self.commandId = commandId
        self.workoutId = workoutId
        self.exerciseId = exerciseId
        self.setIndex = setIndex
        self.weight = weight
        self.reps = reps
        self.createdAt = createdAt
    }
}
