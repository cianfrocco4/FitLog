//
//  AthleteStatusPresentationTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite
struct AthleteStatusPresentationTests {
    @Test func hiddenWhenNoLimitationsAndNoLock() {
        let presentation = AthleteStatusPresentation.make(
            activeLimitationCount: 0,
            lockReason: nil
        )
        #expect(presentation.isVisible == false)
        #expect(presentation.title.isEmpty)
    }

    @Test func summarizesActiveLimitations() {
        let one = AthleteStatusPresentation.make(activeLimitationCount: 1, lockReason: nil)
        #expect(one.isVisible)
        #expect(one.title == "1 limitation")
        #expect(one.destination == .trainingLimitations)
        #expect(one.accessibilityLabel.contains("Athlete status"))

        let many = AthleteStatusPresentation.make(activeLimitationCount: 3, lockReason: nil)
        #expect(many.title == "3 limitations")
        #expect(many.destination == .trainingLimitations)
    }

    @Test func summarizesActiveConsistencyLock() {
        let presentation = AthleteStatusPresentation.make(
            activeLimitationCount: 0,
            lockReason: .travel
        )
        #expect(presentation.isVisible)
        #expect(presentation.title == "Paused · Travel")
        #expect(presentation.destination == .consistencyLock)
        #expect(presentation.accessibilityHint.localizedCaseInsensitiveContains("Consistency Lock"))
    }

    @Test func combinesLockAndLimitationsWithoutDroppingEitherSignal() {
        let presentation = AthleteStatusPresentation.make(
            activeLimitationCount: 2,
            lockReason: .injuryRecovery
        )
        #expect(presentation.isVisible)
        #expect(presentation.title == "Paused · 2 limits")
        #expect(presentation.destination == .consistencyLock)
    }
}
