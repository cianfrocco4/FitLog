//
//  HomeDashboardLayoutPolicy.swift
//  FitLog
//
//  Home calm-down: four zones — today hero, reserved weekly rhythm, workouts, one banner.
//

import Foundation

enum HomeCalmZone: String, Equatable, Sendable, CaseIterable {
    case todayHero
    case weeklyRhythm
    case yourWorkouts
    case contextualBanner
}

enum HomeWorkoutSearchPlacement: String, Equatable, Sendable {
    case topOfHome
    case workoutsLibrarySection
}

enum HomeDashboardLayoutPolicy {
    static let maxCalmZones = 4
    static let maxVisibleContextualBanners = HomeContextualBannerArbitration.maxVisibleBanners
    /// Search belongs with the workout library it filters, not above Today's Workout.
    static let workoutSearchPlacement: HomeWorkoutSearchPlacement = .workoutsLibrarySection
    /// Home uses the today hero Start CTA and library row start actions.
    static let showsFloatingStartWorkoutCTA = false
    /// Weekly Rhythm strip ships in W2-5. Keep the zone reserved and visually empty until then.
    static let weeklyRhythmStripEnabled = false

    /// Active-session resume is the only chrome allowed above Today's Workout.
    static func showsActiveSessionAboveHero(isWorkoutInProgress: Bool) -> Bool {
        isWorkoutInProgress
    }

    static func todayHeroIsFirstProminentElement(
        isFirstRunHome: Bool,
        isWorkoutInProgress: Bool
    ) -> Bool {
        if isFirstRunHome { return false }
        return !isWorkoutInProgress || showsActiveSessionAboveHero(isWorkoutInProgress: true)
    }

    static func showsWeeklyRhythmSlot(isFirstRunHome: Bool) -> Bool {
        !isFirstRunHome
    }

    static func rendersWeeklyRhythmStrip(isFirstRunHome: Bool) -> Bool {
        showsWeeklyRhythmSlot(isFirstRunHome: isFirstRunHome) && weeklyRhythmStripEnabled
    }

    /// Returning Home is capped to four calm zones. First-run keeps the empty-state hero.
    static func orderedCalmZones(
        isFirstRunHome: Bool,
        hasContextualBanner: Bool
    ) -> [HomeCalmZone] {
        if isFirstRunHome { return [] }
        var zones: [HomeCalmZone] = [.todayHero]
        if showsWeeklyRhythmSlot(isFirstRunHome: isFirstRunHome) {
            zones.append(.weeklyRhythm)
        }
        zones.append(.yourWorkouts)
        if hasContextualBanner {
            zones.append(.contextualBanner)
        }
        return zones
    }

    static func calmZoneCount(
        isFirstRunHome: Bool,
        hasContextualBanner: Bool
    ) -> Int {
        orderedCalmZones(
            isFirstRunHome: isFirstRunHome,
            hasContextualBanner: hasContextualBanner
        ).count
    }

    static func progressRowTitle(strengthScore: Int, weeklyPRCount: Int, dayStreak: Int) -> String {
        "Progress · \(strengthScore) · \(weeklyPRCount) PR\(weeklyPRCount == 1 ? "" : "s") · \(dayStreak)d streak"
    }

    static func programRowTitle(programName: String, detail: String?) -> String {
        if let detail, !detail.isEmpty {
            return "\(programName) · \(detail)"
        }
        return programName
    }

    static func limitationCheckInTitle(dueCount: Int) -> String {
        dueCount == 1 ? "Training check-in" : "Training check-ins · \(dueCount)"
    }

    /// Follow-up sheets, alerts, and tab switches must wait until the current
    /// Home sheet has finished dismissing.
    static func shouldRunQueuedFollowUp(sheetStillPresented: Bool) -> Bool {
        !sheetStillPresented
    }
}
