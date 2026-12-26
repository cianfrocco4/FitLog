//
//  HomeTodayHeroPresentation.swift
//  FitLog
//
//  Robinhood-style Home today hero: one eyebrow, one bold title, one metadata line.
//

import Foundation

enum HomeTodayHeroPlanKind: Equatable, Sendable {
    case workout(name: String, isCompleted: Bool, isActive: Bool)
    case rest
    case unscheduled(hasCatchUpMakeup: Bool)
    case missingWorkout
}

struct HomeTodayHeroOverflowActions: Equatable, Sendable {
    var previewTitle: String
    var swapTitle: String?
    var adjustTitle: String?
}

/// Where Home keeps Ask Coach after the hero drops standalone overflow rows.
enum HomeAskCoachPlacement: Equatable, Sendable {
    case workoutOverflow
    case catchUpOverflow
    case catchUpOverflowAndAddMenu
    case addMenu
}

/// Hero layout flags for the today block. Overflow never occupies its own row.
struct HomeTodayHeroChrome: Equatable, Sendable {
    var showsStandaloneOverflowRow: Bool
    var showsCatchUpCard: Bool
    var askCoachPlacement: HomeAskCoachPlacement
}

struct HomeTodayHeroPresentation: Equatable, Sendable {
    let eyebrow: String
    let title: String
    let metadataLine: String
    /// Workout facts only. Readiness stays on `readinessLine` so the hero can
    /// keep plan copy non-interactive.
    let workoutMetadataLine: String
    let readinessLine: String?
    let primaryActionTitle: String?
    let overflow: HomeTodayHeroOverflowActions?

    var duplicatedHeadingCandidates: [String] {
        ["Today's Workout", "TODAY'S WORKOUT", "Today"]
    }

    static func eyebrow(
        for date: Date,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEE, MMM d"
        return "TODAY · \(formatter.string(from: date).uppercased(with: locale))"
    }

    static func make(
        date: Date,
        plan: HomeTodayHeroPlanKind,
        workoutDetail: String?,
        durationSummary: String?,
        readinessLine: String?,
        nextWorkoutName: String?,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> HomeTodayHeroPresentation {
        let eyebrow = eyebrow(for: date, calendar: calendar, locale: locale)
        let trimmedReadiness = trimmed(readinessLine)
        switch plan {
        case .workout(let name, let isCompleted, let isActive):
            let title = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Workout" : name
            let workoutMetadata = metadataLine(
                parts: [
                    workoutDetail,
                    durationSummary,
                    completedOrActiveLabel(isCompleted: isCompleted, isActive: isActive)
                ]
            )
            let metadata = metadataLine(parts: [workoutMetadata, trimmedReadiness])
            let primary: String
            if isActive {
                primary = "Open workout"
            } else if isCompleted {
                primary = "Continue session"
            } else {
                primary = startTitle(for: title)
            }
            let overflow: HomeTodayHeroOverflowActions? = HomeTodayHeroOverflowActions(
                previewTitle: "Preview exercises",
                swapTitle: swapTitle(nextWorkoutName: nextWorkoutName, isCompleted: isCompleted, isActive: isActive),
                adjustTitle: (isCompleted || isActive) ? nil : "Adjust today's plan"
            )
            return HomeTodayHeroPresentation(
                eyebrow: eyebrow,
                title: title,
                metadataLine: metadata,
                workoutMetadataLine: workoutMetadata,
                readinessLine: trimmedReadiness,
                primaryActionTitle: primary,
                overflow: overflow
            )
        case .rest:
            let workoutMetadata = "Recovery is part of the program."
            return HomeTodayHeroPresentation(
                eyebrow: eyebrow,
                title: "Rest day",
                metadataLine: metadataLine(parts: [workoutMetadata, trimmedReadiness]),
                workoutMetadataLine: workoutMetadata,
                readinessLine: trimmedReadiness,
                primaryActionTitle: nil,
                overflow: nil
            )
        case .unscheduled(let hasCatchUpMakeup):
            let detail = hasCatchUpMakeup
                ? "Catch up on a missed workout below."
                : "Set your split in Plan, or start a workout from Your workouts."
            return HomeTodayHeroPresentation(
                eyebrow: eyebrow,
                title: "Nothing scheduled",
                metadataLine: metadataLine(parts: [detail, trimmedReadiness]),
                workoutMetadataLine: detail,
                readinessLine: trimmedReadiness,
                primaryActionTitle: nil,
                overflow: nil
            )
        case .missingWorkout:
            let detail = "Your plan references a workout that isn’t in your library. Update the split in Plan."
            return HomeTodayHeroPresentation(
                eyebrow: eyebrow,
                title: "Missing workout",
                metadataLine: detail,
                workoutMetadataLine: detail,
                readinessLine: nil,
                primaryActionTitle: nil,
                overflow: nil
            )
        }
    }

    /// Rest, unscheduled, and missing-workout heroes never render a lone `•••` row.
    static func showsStandaloneHeroOverflow(for plan: HomeTodayHeroPlanKind) -> Bool {
        switch plan {
        case .workout, .rest, .unscheduled, .missingWorkout:
            return false
        }
    }

    static func chrome(
        plan: HomeTodayHeroPlanKind,
        hasCatchUpMakeup: Bool
    ) -> HomeTodayHeroChrome {
        HomeTodayHeroChrome(
            showsStandaloneOverflowRow: showsStandaloneHeroOverflow(for: plan),
            showsCatchUpCard: hasCatchUpMakeup && allowsCatchUpCard(for: plan),
            askCoachPlacement: askCoachPlacement(plan: plan, hasCatchUpMakeup: hasCatchUpMakeup)
        )
    }

    static func askCoachPlacement(
        plan: HomeTodayHeroPlanKind,
        hasCatchUpMakeup: Bool
    ) -> HomeAskCoachPlacement {
        switch plan {
        case .workout:
            return .workoutOverflow
        case .rest, .unscheduled, .missingWorkout:
            if hasCatchUpMakeup {
                return .catchUpOverflowAndAddMenu
            }
            return .addMenu
        }
    }

    static func showsAskCoachInAddMenu(
        plan: HomeTodayHeroPlanKind,
        hasCatchUpMakeup: Bool
    ) -> Bool {
        switch askCoachPlacement(plan: plan, hasCatchUpMakeup: hasCatchUpMakeup) {
        case .addMenu, .catchUpOverflowAndAddMenu:
            return true
        case .workoutOverflow, .catchUpOverflow:
            return false
        }
    }

    private static func allowsCatchUpCard(for plan: HomeTodayHeroPlanKind) -> Bool {
        switch plan {
        case .rest, .unscheduled:
            return true
        case .workout, .missingWorkout:
            return false
        }
    }

    static func startTitle(for workoutName: String?) -> String {
        let trimmed = workoutName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty { return "Start workout" }
        return "Start \(trimmed)"
    }

    static func swapTitle(nextWorkoutName: String?, isCompleted: Bool, isActive: Bool) -> String? {
        guard !isCompleted, !isActive else { return nil }
        let trimmed = nextWorkoutName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return nil }
        return "Swap to \(trimmed)"
    }

    static func readinessMetadata(
        score: ReadinessScore?,
        isLoading: Bool,
        healthConnectState: ReadinessHealthConnectState
    ) -> String? {
        let strip = HomeReadinessStripPresentation.make(
            score: score,
            isLoading: isLoading,
            healthConnectState: healthConnectState
        )
        switch strip.kind {
        case .connectHealth:
            return "Readiness needs Apple Health"
        case .noRecoveryData:
            return "No recovery data yet"
        case .loading:
            return "Updating readiness"
        case .measured(_, let status):
            return status
        case .unavailable:
            return nil
        }
    }

    private static func completedOrActiveLabel(isCompleted: Bool, isActive: Bool) -> String? {
        if isActive { return "In progress" }
        if isCompleted { return "Done today" }
        return nil
    }

    private static func metadataLine(parts: [String?]) -> String {
        parts
            .compactMap { trimmed($0) }
            .joined(separator: " · ")
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
