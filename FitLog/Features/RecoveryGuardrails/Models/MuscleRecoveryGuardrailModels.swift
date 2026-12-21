//
//  MuscleRecoveryGuardrailModels.swift
//  FitLog
//
//  Advisory-only recovery guardrail outputs. Computed live from
//  MuscleVolumeRecoveryEngine; never persisted.
//

import Foundation

/// Advisory severity for a planned workout. Nothing in this scale blocks logging.
enum MuscleRecoveryGuardrailSeverity: String, Equatable, Sendable, CaseIterable {
    case clear
    case caution
    case highFatigue
    case recoveryConflict
}

enum MuscleRecoveryGuardrailRole: String, Equatable, Sendable {
    case primary
    case secondary
}

struct MuscleRecoveryGuardrailMuscle: Equatable, Sendable {
    var group: CanonicalMuscleGroup
    var role: MuscleRecoveryGuardrailRole
    var recoveryPercent: Double
    var remainingHours: Int
    var hoursSinceLastTrained: Double?
    var state: MuscleRecoveryState
}

struct MuscleRecoveryGuardrailAlternative: Equatable, Sendable {
    var workoutId: UUID
    var workoutName: String
    var freshnessScore: Double
    var severity: MuscleRecoveryGuardrailSeverity
}

/// Live advisory for one planned workout on one calendar day.
struct MuscleRecoveryGuardrailReport: Equatable, Sendable {
    var severity: MuscleRecoveryGuardrailSeverity
    /// Always `false`. Guardrails coach; they never hard-block a session.
    var isBlocking: Bool
    var isAdvisoryOnly: Bool
    var targetDate: Date
    var workoutId: UUID
    var workoutName: String
    var affectedMuscles: [MuscleRecoveryGuardrailMuscle]
    var headline: String
    var why: String
    var options: [String]
    var suggestedAlternative: MuscleRecoveryGuardrailAlternative?

    var hasRecoveryWarning: Bool {
        severity != .clear
    }
}
