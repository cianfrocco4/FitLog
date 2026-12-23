//
//  HomeDashboardLayoutPolicyTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct HomeDashboardLayoutPolicyTests {
    @Test func returningHome_capsToFourCalmZonesWithHeroFirst() {
        let zones = HomeDashboardLayoutPolicy.orderedCalmZones(
            isFirstRunHome: false,
            hasContextualBanner: true
        )

        #expect(HomeDashboardLayoutPolicy.maxCalmZones == 4)
        #expect(zones == [.todayHero, .weeklyRhythm, .yourWorkouts, .contextualBanner])
        #expect(zones.count <= HomeDashboardLayoutPolicy.maxCalmZones)
        #expect(zones.first == .todayHero)
        #expect(HomeDashboardLayoutPolicy.todayHeroIsFirstProminentElement(
            isFirstRunHome: false,
            isWorkoutInProgress: false
        ))
    }

    @Test func returningHome_omitsBannerZoneWhenNothingWins() {
        let zones = HomeDashboardLayoutPolicy.orderedCalmZones(
            isFirstRunHome: false,
            hasContextualBanner: false
        )

        #expect(zones == [.todayHero, .weeklyRhythm, .yourWorkouts])
        #expect(!zones.contains(.contextualBanner))
        #expect(HomeDashboardLayoutPolicy.calmZoneCount(
            isFirstRunHome: false,
            hasContextualBanner: false
        ) == 3)
    }

    @Test func weeklyRhythmSlot_isReservedWithoutRenderingTheStrip() {
        #expect(HomeDashboardLayoutPolicy.showsWeeklyRhythmSlot(isFirstRunHome: false))
        #expect(HomeDashboardLayoutPolicy.weeklyRhythmStripEnabled == false)
        #expect(HomeDashboardLayoutPolicy.rendersWeeklyRhythmStrip(isFirstRunHome: false) == false)
        #expect(HomeDashboardLayoutPolicy.rendersWeeklyRhythmStrip(isFirstRunHome: true) == false)
    }

    @Test func activeSession_isTheOnlyChromeAllowedAboveTodayHero() {
        #expect(HomeDashboardLayoutPolicy.showsActiveSessionAboveHero(isWorkoutInProgress: true))
        #expect(HomeDashboardLayoutPolicy.showsActiveSessionAboveHero(isWorkoutInProgress: false) == false)
        #expect(HomeDashboardLayoutPolicy.todayHeroIsFirstProminentElement(
            isFirstRunHome: false,
            isWorkoutInProgress: true
        ))
    }

    @Test func firstRunHome_hidesCalmZonesAndReservedSlots() {
        #expect(
            HomeDashboardLayoutPolicy.orderedCalmZones(
                isFirstRunHome: true,
                hasContextualBanner: true
            ).isEmpty
        )
        #expect(HomeDashboardLayoutPolicy.showsWeeklyRhythmSlot(isFirstRunHome: true) == false)
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: true,
                candidates: HomeContextualBannerCandidates(
                    missedDayReschedule: true,
                    consistencyLock: true,
                    healthConnect: true,
                    premiumTeaser: true
                )
            ) == .consistencyLock
        )
        #expect(
            HomeContextualBannerArbitration.visibleBanner(
                isFirstRunHome: true,
                candidates: HomeContextualBannerCandidates(
                    missedDayReschedule: true,
                    healthConnect: true,
                    premiumTeaser: true
                )
            ) == nil
        )
    }

    @Test func compactRowCopy_staysSingleLineFriendly() {
        #expect(
            HomeDashboardLayoutPolicy.progressRowTitle(strengthScore: 72, weeklyPRCount: 1, dayStreak: 4)
                == "Progress · 72 · 1 PR · 4d streak"
        )
        #expect(
            HomeDashboardLayoutPolicy.programRowTitle(programName: "Upper / Lower", detail: "Week 2 of 4")
                == "Upper / Lower · Week 2 of 4"
        )
        #expect(HomeDashboardLayoutPolicy.limitationCheckInTitle(dueCount: 1) == "Training check-in")
        #expect(HomeDashboardLayoutPolicy.limitationCheckInTitle(dueCount: 3) == "Training check-ins · 3")
    }

    @Test func queuedFollowUp_waitsUntilSheetDismisses() {
        #expect(HomeDashboardLayoutPolicy.shouldRunQueuedFollowUp(sheetStillPresented: true) == false)
        #expect(HomeDashboardLayoutPolicy.shouldRunQueuedFollowUp(sheetStillPresented: false))
    }

    @Test func homePolish_movesSearchIntoLibraryAndDropsFloatingStartCTA() {
        #expect(HomeDashboardLayoutPolicy.workoutSearchPlacement == .workoutsLibrarySection)
        #expect(HomeDashboardLayoutPolicy.showsFloatingStartWorkoutCTA == false)
        #expect(HomeWorkoutsLibraryPresentation.searchPlacement == .workoutsLibrarySection)
        #expect(HomeWorkoutsLibraryPresentation.showsSearchControl(workoutCount: 3))
        #expect(HomeWorkoutsLibraryPresentation.showsSearchControl(workoutCount: 0) == false)
    }
}
