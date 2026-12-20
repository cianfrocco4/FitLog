//
//  TrainingLimitationBackupSanitizer.swift
//  FitLog
//
//  Re-applies Training Limitation store limits to imported backup payloads so
//  hostile or malformed JSON cannot bypass caps, sanitization, or deduplication.
//

import Foundation

enum TrainingLimitationBackupSanitizer {
    /// Upper bound on resolved rows kept from a backup. Non-resolved rows still
    /// use `TrainingLimitation.maxNonResolved`.
    static let maxResolved = 48

    static func sanitize(_ envelope: TrainingLimitationEnvelopeV1) -> TrainingLimitationEnvelopeV1 {
        var seen = Set<UUID>()
        var cleaned: [TrainingLimitation] = []
        var nonResolvedCount = 0
        var resolvedCount = 0

        let ordered = envelope.limitations.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt < rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }

        for limitation in ordered {
            guard seen.insert(limitation.id).inserted else { continue }
            let sanitized = sanitizedLimitation(limitation)
            guard sanitized.canSave else { continue }

            if sanitized.isNonResolved {
                guard nonResolvedCount < TrainingLimitation.maxNonResolved else { continue }
                nonResolvedCount += 1
            } else {
                guard resolvedCount < maxResolved else { continue }
                resolvedCount += 1
            }
            cleaned.append(sanitized)
        }

        return TrainingLimitationEnvelopeV1(
            schemaVersion: TrainingLimitationEnvelopeV1.currentSchemaVersion,
            limitations: cleaned,
            legacyNotesPromptDismissed: envelope.legacyNotesPromptDismissed
        )
    }

    private static func sanitizedLimitation(_ limitation: TrainingLimitation) -> TrainingLimitation {
        TrainingLimitation(
            id: limitation.id,
            region: limitation.region,
            movementPatterns: limitation.movementPatterns,
            mode: limitation.mode,
            excludedExerciseIDs: limitation.excludedExerciseIDs,
            excludedExerciseNames: limitation.excludedExerciseNames,
            allowedExerciseIDs: limitation.allowedExerciseIDs,
            note: limitation.note,
            status: limitation.status,
            createdAt: limitation.createdAt,
            updatedAt: limitation.updatedAt,
            reviewDate: limitation.reviewDate,
            reviewSnoozedUntil: limitation.reviewSnoozedUntil,
            resolvedAt: limitation.resolvedAt
        )
    }
}
