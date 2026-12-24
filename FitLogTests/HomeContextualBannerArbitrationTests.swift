//
//  HomeContextualBannerArbitrationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HomeContextualBannerArbitrationTests {
    @Test func onlyOneBannerWins_andHighestPriorityIsSelected() {
        let winner = HomeContextualBannerArbitration.visibleBanner(
            isFirstRunHome: false,
            candidates: HomeContextualBannerCandidates(
                missedDayUndo: true,
                consistencyLockPrompt: true,
                missedDayReschedule: true,
                consistencyLock: true,
                recoveryNotice: true,
                limitationCheckIn: true,
                healthConnect: true,
                programAssignment: true,
                cardioGetStarted: true,
                weeklyRecap: true,
                blockTransition: true,
                premiumTeaser: true
            )
        )

        #expect(HomeContextualBannerArbitration.maxVisibleBanners == 1)
        #expect(winner == .missedDayUndo)
        #expect(
            HomeContextualBannerArbitration.visibleBannerCount(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    missedDayReschedule: true,
                    consistencyLock: true,
                    healthConnect: true
                )
            ) == 1
        )
    }

    @Test func consistencyLockPrompt_beatsMissedDayRescheduleAndActiveLock() {
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    consistencyLockPrompt: true,
                    missedDayReschedule: true,
                    consistencyLock: true,
                    healthConnect: true
                )
            ) == .consistencyLockPrompt
        )
    }

    @Test func missedDayReschedule_beatsConsistencyLockAndHealthConnect() {
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    missedDayReschedule: true,
                    consistencyLock: true,
                    healthConnect: true
                )
            ) == .missedDayReschedule
        )
    }

    @Test func consistencyLock_beatsRecoveryAndLimitationCheckIn() {
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    consistencyLock: true,
                    recoveryNotice: true,
                    limitationCheckIn: true
                )
            ) == .consistencyLock
        )
    }

    @Test func recoveryNotice_beatsHealthConnectAndSetupPrompts() {
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    recoveryNotice: true,
                    healthConnect: true,
                    programAssignment: true,
                    cardioGetStarted: true
                )
            ) == .recoveryNotice
        )
    }

    @Test func premiumTeaser_neverWinsTheContextualSlot() {
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(premiumTeaser: true)
            ) == nil
        )
        #expect(HomeContextualBannerArbitration.excludedPromoBanners.contains("premiumTeaser"))
        #expect(HomeContextualBannerArbitration.excludedPromoBanners.contains("homePromoBannerSection"))
        #expect(
            HomeContextualBannerArbitration.visibleBannerCount(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    cardioGetStarted: true,
                    premiumTeaser: true
                )
            ) == 1
        )
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    cardioGetStarted: true,
                    premiumTeaser: true
                )
            ) == .cardioGetStarted
        )
    }

    @Test func firstRunHome_stillShowsConsistencyLock() {
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: true,
                candidates: HomeContextualBannerCandidates(
                    consistencyLock: true,
                    healthConnect: true,
                    premiumTeaser: true
                )
            ) == .consistencyLock
        )
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: true,
                candidates: HomeContextualBannerCandidates(healthConnect: true)
            ) == nil
        )
    }

    @Test func blockTransitionToast_dismissTimerWaitsUntilVisible() {
        #expect(
            HomeContextualBannerArbitration.shouldStartBlockTransitionDismissTimer(
                visibleBanner: .blockTransition,
                isFirstPaintSkeleton: true
            ) == false
        )
        #expect(
            HomeContextualBannerArbitration.shouldStartBlockTransitionDismissTimer(
                visibleBanner: .consistencyLock,
                isFirstPaintSkeleton: false
            ) == false
        )
        #expect(
            HomeContextualBannerArbitration.shouldStartBlockTransitionDismissTimer(
                visibleBanner: .blockTransition,
                isFirstPaintSkeleton: false
            )
        )
        #expect(
            HomeContextualBannerArbitration.shouldDismissBlockTransitionToast(
                scheduledDismissSerial: 1,
                currentDismissSerial: 2,
                scheduledToastSerial: 4,
                currentToastSerial: 4,
                visibleBanner: .blockTransition
            ) == false
        )
        #expect(
            HomeContextualBannerArbitration.shouldDismissBlockTransitionToast(
                scheduledDismissSerial: 3,
                currentDismissSerial: 3,
                scheduledToastSerial: 4,
                currentToastSerial: 4,
                visibleBanner: .blockTransition
            )
        )
    }

    @Test func emptyCandidates_showNoBanner() {
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates()
            ) == nil
        )
    }

    @Test func priorityRanks_areUniqueAndDeterministic() {
        let ranks = HomeContextualBanner.allCases.map(\.priorityRank)
        #expect(Set(ranks).count == ranks.count)
        #expect(HomeContextualBanner.missedDayUndo < HomeContextualBanner.consistencyLockPrompt)
        #expect(HomeContextualBanner.consistencyLockPrompt < HomeContextualBanner.missedDayReschedule)
        #expect(HomeContextualBanner.missedDayUndo < HomeContextualBanner.missedDayReschedule)
        #expect(HomeContextualBanner.healthConnect < HomeContextualBanner.cardioGetStarted)
        #expect(HomeContextualBanner.cardioGetStarted < HomeContextualBanner.weeklyRecap)
        #expect(HomeContextualBanner.weeklyRecap < HomeContextualBanner.blockTransition)
        #expect(HomeContextualBanner.blockTransition.priorityRank == HomeContextualBanner.allCases.count - 1)
    }

    @Test func weeklyRecap_losesToHigherPriorityBannersAndWinsWhenAlone() {
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    missedDayReschedule: true,
                    weeklyRecap: true
                )
            ) == .missedDayReschedule
        )
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(weeklyRecap: true)
            ) == .weeklyRecap
        )
        #expect(
            HomeContextualBannerArbitration.visibleBannerCount(
                isFirstRunHome: false,
                candidates: HomeContextualBannerCandidates(
                    recoveryNotice: true,
                    weeklyRecap: true
                )
            ) == 1
        )
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: true,
                candidates: HomeContextualBannerCandidates(weeklyRecap: true)
            ) == nil
        )
    }
}
