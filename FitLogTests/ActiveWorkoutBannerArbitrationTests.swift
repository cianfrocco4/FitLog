//
//  ActiveWorkoutBannerArbitrationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutBannerArbitrationTests {
    @Test func unresolvedSlotsWinOverRestCompleteAndCoaching() {
        let banner = ActiveWorkoutBannerArbitration.visibleBanner(
            unresolvedCount: 2,
            restCompleteMessage: "Rest over — time for your next set.",
            restTimerActive: false,
            sessionLoggedSetCount: 0,
            hasPrimaryExercise: true
        )
        #expect(banner == .unresolvedSlots(count: 2))
        #expect(ActiveWorkoutBannerArbitration.unresolvedSlotsCopy(count: 1) == "1 exercise still needs choosing")
        #expect(ActiveWorkoutBannerArbitration.unresolvedSlotsCopy(count: 2) == "2 exercises still need choosing")
    }

    @Test func restCompleteWinsOverFirstSetAndNextExercise() {
        let banner = ActiveWorkoutBannerArbitration.visibleBanner(
            unresolvedCount: 0,
            restCompleteMessage: "Rest over — Next up: Bench Press",
            restTimerActive: false,
            sessionLoggedSetCount: 3,
            hasPrimaryExercise: true
        )
        #expect(banner == .restComplete(message: "Rest over — Next up: Bench Press"))
    }

    @Test func restTimerHidesCoachingBanners() {
        let first = ActiveWorkoutBannerArbitration.visibleBanner(
            unresolvedCount: 0,
            restCompleteMessage: nil,
            restTimerActive: true,
            sessionLoggedSetCount: 0,
            hasPrimaryExercise: true
        )
        #expect(first == nil)

        let next = ActiveWorkoutBannerArbitration.visibleBanner(
            unresolvedCount: 0,
            restCompleteMessage: "   ",
            restTimerActive: true,
            sessionLoggedSetCount: 4,
            hasPrimaryExercise: true
        )
        #expect(next == nil)
    }

    @Test func firstSetThenNextExerciseWhenIdle() {
        #expect(
            ActiveWorkoutBannerArbitration.visibleBanner(
                unresolvedCount: 0,
                restCompleteMessage: nil,
                restTimerActive: false,
                sessionLoggedSetCount: 0,
                hasPrimaryExercise: false
            ) == .firstSet
        )
        #expect(
            ActiveWorkoutBannerArbitration.visibleBanner(
                unresolvedCount: 0,
                restCompleteMessage: nil,
                restTimerActive: false,
                sessionLoggedSetCount: 2,
                hasPrimaryExercise: true
            ) == .nextExercise
        )
        #expect(
            ActiveWorkoutBannerArbitration.visibleBanner(
                unresolvedCount: 0,
                restCompleteMessage: nil,
                restTimerActive: false,
                sessionLoggedSetCount: 2,
                hasPrimaryExercise: false
            ) == nil
        )
    }
}
