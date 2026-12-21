//
//  CoachPlanPreviewPresentation.swift
//  FitLog
//
//  Copy and value mapping for the Guided Coach “Your program plan” summary.
//

import Foundation

enum CoachPlanPreviewPresentation {
    static let screenTitle = "Your program plan"
    static let customizeTitle = "Customize details"
    static let discussTitle = "Discuss with Coach"
    static let buildTitle = "Build My Program"
    static let buildingTitle = "Building your program…"
    static let scheduleTitle = "Schedule"
    static let programNameTitle = "Program name"
    static let trainingStyleTitle = "Training style"
    static let timelineTitle = "Timeline"
    static let notesTitle = "Notes"
    static let finalNotesTitle = "Final notes (optional)"

    /// Primary summary rows shown above the fold. Schedule is handled separately.
    static let primaryTopics: [CoachRecommendationTopic] = [
        .split, .programLength, .cardio, .periodization,
    ]

    static let trainingStyleTopics: [CoachRecommendationTopic] = [
        .intensity, .progression, .deload,
    ]

    static let discussTopics: [CoachRecommendationTopic] = CoachRecommendationTopic.allCases

    static func scheduleSummary(
        sessions: Int,
        weekdays: Set<Int>,
        calendar: Calendar = .current
    ) -> String {
        let clamped = CoachScheduleSync.clampSessions(sessions, to: weekdays)
        let dayWord = clamped == 1 ? "day" : "days"
        guard !weekdays.isEmpty else {
            return "\(clamped) \(dayWord)/week"
        }
        let symbols = CoachScheduleSync.orderedWeekdayNumbers(calendar: calendar)
            .filter { weekdays.contains($0) }
            .map { String(CoachScheduleSync.shortSymbol(for: $0, calendar: calendar).prefix(1)) }
        return "\(clamped) \(dayWord) · \(symbols.joined(separator: " "))"
    }

    static func cardioCurrent(for blueprint: CoachBlueprint) -> String {
        if let pick = CoachCardioPick.allCases.first(where: { $0.preference == blueprint.cardioConfiguration.preference }) {
            return pick.rawValue
        }
        return blueprint.recommendation(for: .cardio)?.finalValue
            ?? blueprint.cardioConfiguration.preference.rawValue
    }

    static func periodizationCurrent(for blueprint: CoachBlueprint) -> String {
        if let final = blueprint.recommendation(for: .periodization)?.finalValue {
            if final.lowercased().contains("three") {
                return "Three phases — build, peak, recover"
            }
            if final.lowercased().contains("two") {
                return "Two phases — build, then peak"
            }
            if final.lowercased().contains("one") || final.lowercased().contains("continuous") {
                return "One continuous phase"
            }
            return final
        }
        return blueprint.isPeriodized
            ? (blueprint.blockSpecs.count >= 3
                ? "Three phases — build, peak, recover"
                : "Two phases — build, then peak")
            : "One continuous phase"
    }

    static func currentValue(for topic: CoachRecommendationTopic, blueprint: CoachBlueprint) -> String {
        switch topic {
        case .programName:
            return blueprint.programName
        case .split:
            return blueprint.splitPreference
        case .programLength:
            return "\(blueprint.totalWeeks) weeks"
        case .cardio:
            return cardioCurrent(for: blueprint)
        case .periodization:
            return periodizationCurrent(for: blueprint)
        case .intensity:
            return blueprint.intensityStyle
        case .progression:
            return blueprint.progressionStyle
        case .deload:
            return blueprint.deloadPreference
        }
    }

    static func options(for topic: CoachRecommendationTopic, current: String) -> [String] {
        let base: [String]
        switch topic {
        case .programName:
            return []
        case .split:
            base = CoachSplitPick.allCases.map(\.rawValue)
        case .programLength:
            base = CoachProgramLengthPick.allCases.map(\.label)
        case .cardio:
            base = CoachCardioPick.allCases.map(\.rawValue)
        case .periodization:
            base = [
                "One continuous phase",
                "Two phases — build, then peak",
                "Three phases — build, peak, recover",
            ]
        case .intensity:
            base = CoachIntensityPick.allCases.map(\.rawValue)
        case .progression:
            base = CoachProgressionPick.allCases.map(\.rawValue)
        case .deload:
            base = CoachDeloadPick.allCases.map(\.rawValue)
        }
        return uniqueOptions(base, including: current)
    }

    static func uniqueOptions(_ base: [String], including current: String) -> [String] {
        var opts = base
        if !current.isEmpty, !opts.contains(current) {
            opts.insert(current, at: 0)
        }
        return opts
    }

    static func rationale(for topic: CoachRecommendationTopic, blueprint: CoachBlueprint) -> String {
        (blueprint.recommendation(for: topic)?.rationale ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
