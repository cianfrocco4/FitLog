//
//  MuscleVolumeRecoveryCardPresentation.swift
//  FitLog
//
//  Presentation mapping for the weekly muscle volume and recovery card.
//

import Foundation

struct MuscleVolumeRecoveryRowPresentation: Equatable, Identifiable, Sendable {
    var id: String { group.rawValue }
    var group: CanonicalMuscleGroup
    var name: String
    var setsText: String
    var zoneLabel: String
    var zone: VolumeZone
    var recoveryLabel: String
    var recoveryState: MuscleRecoveryState
    var hoursSinceText: String?
    var landmarksText: String
    var accessibilityLabel: String
}

struct MuscleVolumeRecoveryCardPresentation: Equatable, Sendable {
    var title: String
    var windowLabel: String
    var isEmpty: Bool
    var emptyTitle: String
    var emptyMessage: String
    var rows: [MuscleVolumeRecoveryRowPresentation]
    var disclaimer: String

    static func make(
        report: MuscleVolumeRecoveryReport,
        completedSessions: [WorkoutSession]
    ) -> MuscleVolumeRecoveryCardPresentation {
        let hasRecent = completedSessions.contains { session in
            guard session.isCompleted else { return false }
            let stamp = session.endTime ?? session.startTime
            return stamp >= report.windowStart && stamp <= report.windowEnd
        }
        let rows = report.cards.map(row(from:))
        return MuscleVolumeRecoveryCardPresentation(
            title: "Weekly volume & recovery",
            windowLabel: windowLabel(for: report.window),
            isEmpty: !hasRecent,
            emptyTitle: "No recent sessions",
            emptyMessage: "Finish a workout to see weekly working sets and recovery by muscle group.",
            rows: rows,
            disclaimer: report.disclaimer
        )
    }

    static func row(from card: MuscleVolumeCard) -> MuscleVolumeRecoveryRowPresentation {
        let setsText = formatSets(card.effectiveSets)
        let zoneLabel = zoneLabel(card.zone)
        let hoursText = hoursSinceText(card.recovery.hoursSinceLastTrained)
        let recoveryLabel = card.recovery.summary
        var accessibility = "\(card.group.displayName), \(setsText) working sets, \(zoneLabel), \(recoveryLabel)"
        if let hoursText {
            accessibility += ", \(hoursText)"
        }
        return MuscleVolumeRecoveryRowPresentation(
            group: card.group,
            name: card.group.displayName,
            setsText: setsText,
            zoneLabel: zoneLabel,
            zone: card.zone,
            recoveryLabel: recoveryLabel,
            recoveryState: card.recovery.state,
            hoursSinceText: hoursText,
            landmarksText: landmarksText(card.landmarks),
            accessibilityLabel: accessibility
        )
    }

    static func zoneLabel(_ zone: VolumeZone) -> String {
        switch zone {
        case .belowMEV: return "Below MEV"
        case .productive: return "MAV"
        case .high: return "High"
        case .aboveMRV: return "Above MRV"
        }
    }

    static func formatSets(_ sets: Double) -> String {
        if abs(sets - sets.rounded()) < 0.05 {
            return "\(Int(sets.rounded()))"
        }
        return String(format: "%.1f", sets)
    }

    static func hoursSinceText(_ hours: Double?) -> String? {
        guard let hours else { return nil }
        let rounded = Int(hours.rounded())
        if rounded <= 0 { return "Trained just now" }
        if rounded == 1 { return "1h since last trained" }
        return "\(rounded)h since last trained"
    }

    static func landmarksText(_ landmarks: VolumeLandmarks) -> String {
        "MEV \(formatSets(landmarks.mev)) · MAV \(formatSets(landmarks.mavUpper)) · MRV \(formatSets(landmarks.highUpper))"
    }

    static func windowLabel(for window: VolumeWindowMode) -> String {
        switch window {
        case .rollingSevenDays:
            return "Last 7 days"
        case .calendarWeek:
            return "This week"
        }
    }
}
