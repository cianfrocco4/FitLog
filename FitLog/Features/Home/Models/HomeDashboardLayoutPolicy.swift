//
//  HomeDashboardLayoutPolicy.swift
//  FitLog
//
//  Home pass 2: Today's Workout stays first; at most one promo banner.
//

import Foundation

enum HomePromoBanner: String, Equatable, Sendable, CaseIterable {
    case programAssignment
    case cardioGetStarted
    case premiumTeaser
}

enum HomeDashboardSection: String, Equatable, Sendable, CaseIterable {
    case activeSession
    case firstRunHero
    case todayWorkout
    case consistencyLock
    case limitationCheckIn
    case readiness
    case program
    case workoutsLibrary
    case progress
    case weekInReview
    case quickStart
    case promoBanner
}

enum HomeWorkoutSearchPlacement: String, Equatable, Sendable {
    case topOfHome
    case workoutsLibrarySection
}

enum HomeDashboardLayoutPolicy {
    static let maxVisiblePromoBanners = 1
    /// Search belongs with the workout library it filters, not above Today's Workout.
    static let workoutSearchPlacement: HomeWorkoutSearchPlacement = .workoutsLibrarySection
    /// Home uses the today hero Start CTA and library row start actions.
    static let showsFloatingStartWorkoutCTA = false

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

    /// Picks the single promotional banner Home may show by default.
    /// Program setup wins, then first-cardio onboarding, then the Premium teaser.
    static func visiblePromoBanner(
        isFirstRunHome: Bool,
        showsProgramAssignment: Bool,
        showsCardioGetStarted: Bool,
        showsPremiumTeaser: Bool
    ) -> HomePromoBanner? {
        guard !isFirstRunHome else { return nil }
        if showsProgramAssignment { return .programAssignment }
        if showsCardioGetStarted { return .cardioGetStarted }
        if showsPremiumTeaser { return .premiumTeaser }
        return nil
    }

    static func visiblePromoBannerCount(
        isFirstRunHome: Bool,
        showsProgramAssignment: Bool,
        showsCardioGetStarted: Bool,
        showsPremiumTeaser: Bool
    ) -> Int {
        visiblePromoBanner(
            isFirstRunHome: isFirstRunHome,
            showsProgramAssignment: showsProgramAssignment,
            showsCardioGetStarted: showsCardioGetStarted,
            showsPremiumTeaser: showsPremiumTeaser
        ) == nil ? 0 : 1
    }

    static func showsCompactRowInsteadOfBanner(
        banner: HomePromoBanner,
        visibleBanner: HomePromoBanner?
    ) -> Bool {
        visibleBanner != banner
    }

    /// Default Home section order for a returning user. First-run replaces the
    /// today hero with the empty-state hero and hides secondary dashboard rows.
    static func orderedSections(
        isFirstRunHome: Bool,
        isWorkoutInProgress: Bool,
        hasConsistencyLock: Bool,
        hasLimitationCheckIn: Bool,
        showsProgramRow: Bool,
        showsProgressRow: Bool,
        showsWeekInReview: Bool,
        showsQuickStart: Bool,
        visiblePromoBanner: HomePromoBanner?
    ) -> [HomeDashboardSection] {
        var sections: [HomeDashboardSection] = []
        if isWorkoutInProgress {
            sections.append(.activeSession)
        }
        if isFirstRunHome {
            sections.append(.firstRunHero)
            return sections
        }
        sections.append(.todayWorkout)
        if hasConsistencyLock {
            sections.append(.consistencyLock)
        }
        if hasLimitationCheckIn {
            sections.append(.limitationCheckIn)
        }
        sections.append(.readiness)
        if showsProgramRow {
            sections.append(.program)
        }
        sections.append(.workoutsLibrary)
        if showsProgressRow {
            sections.append(.progress)
        }
        if showsWeekInReview {
            sections.append(.weekInReview)
        }
        if showsQuickStart {
            sections.append(.quickStart)
        }
        if visiblePromoBanner != nil {
            sections.append(.promoBanner)
        }
        return sections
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
