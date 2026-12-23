//
//  HomeDashboardLayoutPolicyTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct HomeDashboardLayoutPolicyTests {
    @Test func returningHome_putsTodayWorkoutFirstWhenIdle() {
        let sections = HomeDashboardLayoutPolicy.orderedSections(
            isFirstRunHome: false,
            isWorkoutInProgress: false,
            hasConsistencyLock: true,
            hasLimitationCheckIn: true,
            showsProgramRow: true,
            showsProgressRow: true,
            showsWeekInReview: true,
            showsQuickStart: true,
            visiblePromoBanner: .premiumTeaser
        )

        #expect(sections.first == .todayWorkout)
        #expect(!sections.contains(.activeSession))
        #expect(!sections.contains(.firstRunHero))
        #expect(HomeDashboardLayoutPolicy.todayHeroIsFirstProminentElement(
            isFirstRunHome: false,
            isWorkoutInProgress: false
        ))
    }

    @Test func activeSession_isTheOnlyChromeAllowedAboveTodayHero() {
        let sections = HomeDashboardLayoutPolicy.orderedSections(
            isFirstRunHome: false,
            isWorkoutInProgress: true,
            hasConsistencyLock: true,
            hasLimitationCheckIn: true,
            showsProgramRow: true,
            showsProgressRow: true,
            showsWeekInReview: true,
            showsQuickStart: true,
            visiblePromoBanner: .cardioGetStarted
        )

        #expect(sections.first == .activeSession)
        #expect(sections.dropFirst().first == .todayWorkout)
        #expect(HomeDashboardLayoutPolicy.showsActiveSessionAboveHero(isWorkoutInProgress: true))
        #expect(sections.firstIndex(of: .promoBanner)! > sections.firstIndex(of: .todayWorkout)!)
    }

    @Test func firstRunHome_usesEmptyHeroAndHidesPromoBanners() {
        let sections = HomeDashboardLayoutPolicy.orderedSections(
            isFirstRunHome: true,
            isWorkoutInProgress: false,
            hasConsistencyLock: false,
            hasLimitationCheckIn: false,
            showsProgramRow: false,
            showsProgressRow: false,
            showsWeekInReview: false,
            showsQuickStart: false,
            visiblePromoBanner: HomeDashboardLayoutPolicy.visiblePromoBanner(
                isFirstRunHome: true,
                showsProgramAssignment: true,
                showsCardioGetStarted: true,
                showsPremiumTeaser: true
            )
        )

        #expect(sections == [.firstRunHero])
        #expect(
            HomeDashboardLayoutPolicy.visiblePromoBannerCount(
                isFirstRunHome: true,
                showsProgramAssignment: true,
                showsCardioGetStarted: true,
                showsPremiumTeaser: true
            ) == 0
        )
    }

    @Test func promoBannerCap_isAtMostOneAndPrefersProgramSetup() {
        #expect(HomeDashboardLayoutPolicy.maxVisiblePromoBanners == 1)
        #expect(
            HomeDashboardLayoutPolicy.visiblePromoBanner(
                isFirstRunHome: false,
                showsProgramAssignment: true,
                showsCardioGetStarted: true,
                showsPremiumTeaser: true
            ) == .programAssignment
        )
        #expect(
            HomeDashboardLayoutPolicy.visiblePromoBannerCount(
                isFirstRunHome: false,
                showsProgramAssignment: true,
                showsCardioGetStarted: true,
                showsPremiumTeaser: true
            ) == 1
        )
        #expect(
            HomeDashboardLayoutPolicy.visiblePromoBanner(
                isFirstRunHome: false,
                showsProgramAssignment: false,
                showsCardioGetStarted: true,
                showsPremiumTeaser: true
            ) == .cardioGetStarted
        )
        #expect(
            HomeDashboardLayoutPolicy.visiblePromoBanner(
                isFirstRunHome: false,
                showsProgramAssignment: false,
                showsCardioGetStarted: false,
                showsPremiumTeaser: true
            ) == .premiumTeaser
        )
        #expect(
            HomeDashboardLayoutPolicy.visiblePromoBanner(
                isFirstRunHome: false,
                showsProgramAssignment: false,
                showsCardioGetStarted: false,
                showsPremiumTeaser: false
            ) == nil
        )
    }

    @Test func hiddenPromos_remainReachableAsCompactRows() {
        #expect(
            HomeDashboardLayoutPolicy.showsCompactRowInsteadOfBanner(
                banner: .cardioGetStarted,
                visibleBanner: .programAssignment
            )
        )
        #expect(
            HomeDashboardLayoutPolicy.showsCompactRowInsteadOfBanner(
                banner: .premiumTeaser,
                visibleBanner: .premiumTeaser
            ) == false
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
