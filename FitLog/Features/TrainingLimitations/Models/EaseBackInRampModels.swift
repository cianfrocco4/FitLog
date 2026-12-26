//
//  EaseBackInRampModels.swift
//  FitLog
//
//  Optional return-to-lifting ramp after a training limitation is resolved.
//  UserDefaults JSON only — not SwiftData — so Schema V6 stays unchanged.
//

import Foundation

enum EaseBackInCopy {
    static let offerTitle = "Ease back in"
    static let offerBody =
        "For the next few sessions, Carbide can recommend holding or easing load on previously flagged exercises. This is optional, recommend-only, and never changes logged sets on its own."
    static let startThree = "Ease back in for 3 sessions"
    static let startTwo = "Ease back in for 2 sessions"
    static let notNow = "Not now"
    static let endRamp = "End ramp"
    static let activeBannerTitle = "Ease back in"
    static let disclaimer = LimitationCopy.preferencesFooter
    static let clinicianNotice = LimitationCopy.clinicianNotice
    static let whyPrefix = "Ease back in after a resolved"
    static let recommendOnlyHint = "Shows a recommend-only hold or eased load. Logged sets stay as you entered them."

    static func whyLine(regionTitle: String, remainingSessions: Int) -> String {
        let sessionWord = remainingSessions == 1 ? "session" : "sessions"
        return "\(whyPrefix) \(regionTitle) limitation · \(remainingSessions) \(sessionWord) left"
    }

    static func headline(regionTitle: String) -> String {
        "Ease back in (\(regionTitle)) — hold or ease load, RPE 7 or lower."
    }

    static func activeBannerDetail(remainingSessions: Int) -> String {
        let sessionWord = remainingSessions == 1 ? "session" : "sessions"
        return "Recommend-only guidance for \(remainingSessions) more \(sessionWord). General fitness guidance — not medical advice."
    }
}

/// Snapshot of a resolved limitation used to match previously flagged exercises.
struct EaseBackInLimitationSnapshot: Codable, Equatable, Sendable {
    var limitationID: UUID
    var region: LimitationBodyRegion
    var side: LimitationSide
    var movementPatterns: [MovementPattern]
    var excludedExerciseIDs: [UUID]
    var excludedExerciseNames: [String]
    var allowedExerciseIDs: [UUID]
    var originalMode: LimitationMode

    init(limitation: TrainingLimitation) {
        limitationID = limitation.id
        region = limitation.region
        side = limitation.side
        movementPatterns = limitation.movementPatterns
        excludedExerciseIDs = limitation.excludedExerciseIDs
        excludedExerciseNames = limitation.excludedExerciseNames
        allowedExerciseIDs = limitation.allowedExerciseIDs
        originalMode = limitation.mode
    }

    /// Synthetic active limitation so matching reuses `LimitationExerciseMatcher`.
    /// Ramp guidance is always modify / cap load, even if the original mode was Avoid.
    func matchingLimitation() -> TrainingLimitation {
        TrainingLimitation(
            id: limitationID,
            region: region,
            side: side,
            movementPatterns: movementPatterns,
            mode: .modifyCapLoad,
            excludedExerciseIDs: excludedExerciseIDs,
            excludedExerciseNames: excludedExerciseNames,
            allowedExerciseIDs: allowedExerciseIDs,
            status: .active
        )
    }

    var regionTitle: String {
        LimitationCopy.displayTitle(region: region, side: side)
    }
}

struct EaseBackInOffer: Codable, Equatable, Sendable, Identifiable {
    var id: UUID { snapshot.limitationID }
    var snapshot: EaseBackInLimitationSnapshot
    var offeredAt: Date
}

struct EaseBackInRamp: Codable, Equatable, Sendable, Identifiable {
    static let defaultSessionCount = 3
    static let allowedSessionCounts = [2, 3]

    var id: UUID
    var snapshot: EaseBackInLimitationSnapshot
    var plannedSessions: Int
    var remainingSessions: Int
    var startedAt: Date
    var endedAt: Date?
    var countedSessionIDs: [UUID]

    var isActive: Bool {
        endedAt == nil && remainingSessions > 0
    }

    init(
        id: UUID = UUID(),
        snapshot: EaseBackInLimitationSnapshot,
        plannedSessions: Int = defaultSessionCount,
        remainingSessions: Int? = nil,
        startedAt: Date = Date(),
        endedAt: Date? = nil,
        countedSessionIDs: [UUID] = []
    ) {
        let clamped = Self.clampedSessionCount(plannedSessions)
        self.id = id
        self.snapshot = snapshot
        self.plannedSessions = clamped
        self.remainingSessions = remainingSessions ?? clamped
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.countedSessionIDs = countedSessionIDs
    }

    static func clampedSessionCount(_ value: Int) -> Int {
        if allowedSessionCounts.contains(value) { return value }
        return defaultSessionCount
    }
}

struct EaseBackInRampEnvelopeV1: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var pendingOffer: EaseBackInOffer?
    var ramps: [EaseBackInRamp]

    static let empty = EaseBackInRampEnvelopeV1(
        schemaVersion: currentSchemaVersion,
        pendingOffer: nil,
        ramps: []
    )

    init(
        schemaVersion: Int = currentSchemaVersion,
        pendingOffer: EaseBackInOffer?,
        ramps: [EaseBackInRamp]
    ) {
        self.schemaVersion = schemaVersion
        self.pendingOffer = pendingOffer
        self.ramps = ramps
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decode(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion
        pendingOffer = try? container.decodeIfPresent(EaseBackInOffer.self, forKey: .pendingOffer)
        ramps = (try? container.decode([EaseBackInRamp].self, forKey: .ramps)) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, pendingOffer, ramps
    }
}
