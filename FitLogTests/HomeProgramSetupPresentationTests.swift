//
//  HomeProgramSetupPresentationTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct HomeProgramSetupPresentationTests {
    @Test func firstRunHome_hidesSetupPrompts() {
        #expect(
            HomeProgramSetupPresentation.prompt(
                isFirstRunHome: true,
                hasLibraryWorkouts: false,
                hasScheduledWeek: false,
                hasDynamicProgram: false,
                assignmentBannerDismissed: false
            ) == .none
        )
    }

    @Test func unscheduledLibrary_showsOnlyAssignWeek() {
        #expect(
            HomeProgramSetupPresentation.prompt(
                isFirstRunHome: false,
                hasLibraryWorkouts: true,
                hasScheduledWeek: false,
                hasDynamicProgram: false,
                assignmentBannerDismissed: false
            ) == .assignWeek
        )
    }

    @Test func dismissedAssignBanner_fallsBackToBuildProgram() {
        #expect(
            HomeProgramSetupPresentation.prompt(
                isFirstRunHome: false,
                hasLibraryWorkouts: true,
                hasScheduledWeek: false,
                hasDynamicProgram: false,
                assignmentBannerDismissed: true
            ) == .buildProgram
        )
    }

    @Test func scheduledCycleWithoutDynamicProgram_showsOnlyBuildProgram() {
        #expect(
            HomeProgramSetupPresentation.prompt(
                isFirstRunHome: false,
                hasLibraryWorkouts: true,
                hasScheduledWeek: true,
                hasDynamicProgram: false,
                assignmentBannerDismissed: false
            ) == .buildProgram
        )
    }

    @Test func activeDynamicProgram_hidesSetupPrompts() {
        #expect(
            HomeProgramSetupPresentation.prompt(
                isFirstRunHome: false,
                hasLibraryWorkouts: true,
                hasScheduledWeek: true,
                hasDynamicProgram: true,
                assignmentBannerDismissed: false
            ) == .none
        )
    }
}
