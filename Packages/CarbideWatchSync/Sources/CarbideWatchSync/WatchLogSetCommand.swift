import Foundation

/// Watch → iPhone request to log one set. `commandId` is the idempotency key.
/// Frozen public API for Carbide 1.7 Watch MVP.
public struct WatchLogSetCommand: Codable, Sendable, Equatable {
    public var commandId: UUID
    public var workoutId: UUID
    public var exerciseId: UUID
    /// 1-based set index this command intends to log.
    public var setIndex: Int
    /// Load in `weightUnit` (display units, not stored pounds).
    public var weight: Double
    public var reps: Int
    /// Display unit that produced `weight`.
    public var weightUnit: WatchWeightUnit
    public var createdAt: Date

    public init(
        commandId: UUID = UUID(),
        workoutId: UUID,
        exerciseId: UUID,
        setIndex: Int,
        weight: Double,
        reps: Int,
        weightUnit: WatchWeightUnit = .lb,
        createdAt: Date = Date()
    ) {
        self.commandId = commandId
        self.workoutId = workoutId
        self.exerciseId = exerciseId
        self.setIndex = setIndex
        self.weight = weight
        self.reps = reps
        self.weightUnit = weightUnit
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case commandId, workoutId, exerciseId, setIndex, weight, reps, weightUnit, createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        commandId = try container.decode(UUID.self, forKey: .commandId)
        workoutId = try container.decode(UUID.self, forKey: .workoutId)
        exerciseId = try container.decode(UUID.self, forKey: .exerciseId)
        setIndex = try container.decode(Int.self, forKey: .setIndex)
        weight = try container.decode(Double.self, forKey: .weight)
        reps = try container.decode(Int.self, forKey: .reps)
        weightUnit = try container.decodeIfPresent(WatchWeightUnit.self, forKey: .weightUnit) ?? .lb
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(commandId, forKey: .commandId)
        try container.encode(workoutId, forKey: .workoutId)
        try container.encode(exerciseId, forKey: .exerciseId)
        try container.encode(setIndex, forKey: .setIndex)
        try container.encode(weight, forKey: .weight)
        try container.encode(reps, forKey: .reps)
        try container.encode(weightUnit, forKey: .weightUnit)
        try container.encode(createdAt, forKey: .createdAt)
    }
}
