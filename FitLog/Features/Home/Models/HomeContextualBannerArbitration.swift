//
//  HomeContextualBannerArbitration.swift
//  FitLog
//
//  Home shows at most one contextual banner. Highest priority wins.
//  Promotional teasers never enter this slot.
//

import Foundation

enum HomeContextualBanner: String, Equatable, Sendable, CaseIterable, Comparable {
    case missedDayUndo
    case consistencyLockPrompt
    case missedDayReschedule
    case consistencyLock
    case recoveryNotice
    case limitationCheckIn
    case healthConnect
    case programAssignment
    case cardioGetStarted
    case weeklyRecap
    case blockTransition

    /// Lower raw rank wins. Keep this list exhaustive and deterministic.
    var priorityRank: Int {
        switch self {
        case .missedDayUndo: return 0
        case .consistencyLockPrompt: return 1
        case .missedDayReschedule: return 2
        case .consistencyLock: return 3
        case .recoveryNotice: return 4
        case .limitationCheckIn: return 5
        case .healthConnect: return 6
        case .programAssignment: return 7
        case .cardioGetStarted: return 8
        case .weeklyRecap: return 9
        case .blockTransition: return 10
        }
    }

    static func < (lhs: HomeContextualBanner, rhs: HomeContextualBanner) -> Bool {
        lhs.priorityRank < rhs.priorityRank
    }
}

struct HomeContextualBannerCandidates: Equatable, Sendable {
    var missedDayUndo: Bool = false
    var consistencyLockPrompt: Bool = false
    var missedDayReschedule: Bool = false
    var consistencyLock: Bool = false
    var recoveryNotice: Bool = false
    var limitationCheckIn: Bool = false
    var healthConnect: Bool = false
    var programAssignment: Bool = false
    var cardioGetStarted: Bool = false
    var weeklyRecap: Bool = false
    var blockTransition: Bool = false
    /// Promo teasers are tracked only so tests can prove they never win the slot.
    var premiumTeaser: Bool = false

    func isEligible(_ banner: HomeContextualBanner) -> Bool {
        switch banner {
        case .missedDayUndo: return missedDayUndo
        case .consistencyLockPrompt: return consistencyLockPrompt
        case .missedDayReschedule: return missedDayReschedule
        case .consistencyLock: return consistencyLock
        case .recoveryNotice: return recoveryNotice
        case .limitationCheckIn: return limitationCheckIn
        case .healthConnect: return healthConnect
        case .programAssignment: return programAssignment
        case .cardioGetStarted: return cardioGetStarted
        case .weeklyRecap: return weeklyRecap
        case .blockTransition: return blockTransition
        }
    }
}

enum HomeContextualBannerArbitration {
    static let maxVisibleBanners = 1

    /// Promotional Home cards stay off the calm scroll. Premium remains on the header.
    static let excludedPromoBanners: Set<String> = [
        "premiumTeaser",
        "homePromoBannerSection"
    ]

    static func visibleBanner(
        isFirstRunHome: Bool,
        candidates: HomeContextualBannerCandidates
    ) -> HomeContextualBanner? {
        if isFirstRunHome {
            // Empty Home still needs Consistency Lock resume/manage controls.
            return candidates.consistencyLock ? .consistencyLock : nil
        }
        return HomeContextualBanner.allCases
            .filter { candidates.isEligible($0) }
            .min()
    }

    /// The block-transition toast may expire only after it is the visible banner.
    static func shouldStartBlockTransitionDismissTimer(
        visibleBanner: HomeContextualBanner?,
        isFirstPaintSkeleton: Bool
    ) -> Bool {
        !isFirstPaintSkeleton && visibleBanner == .blockTransition
    }

    /// A dismiss task may clear the toast only if it is still the latest timer
    /// for the current toast and that toast is visible again.
    static func shouldDismissBlockTransitionToast(
        scheduledDismissSerial: Int,
        currentDismissSerial: Int,
        scheduledToastSerial: Int,
        currentToastSerial: Int,
        visibleBanner: HomeContextualBanner?
    ) -> Bool {
        scheduledDismissSerial == currentDismissSerial
            && scheduledToastSerial == currentToastSerial
            && visibleBanner == .blockTransition
    }

    static func visibleBannerCount(
        isFirstRunHome: Bool,
        candidates: HomeContextualBannerCandidates
    ) -> Int {
        visibleBanner(isFirstRunHome: isFirstRunHome, candidates: candidates) == nil ? 0 : 1
    }
}
