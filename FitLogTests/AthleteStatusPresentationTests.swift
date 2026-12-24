//
//  AthleteStatusPresentationTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite
struct AthleteStatusPresentationTests {
    @Test func healthyStateKeepsHomePillHiddenAndMoreSummaryClear() {
        let presentation = AthleteStatusPresentation.make(
            activeLimitationCount: 0,
            lockReason: nil
        )
        #expect(presentation.isVisible == false)
        #expect(presentation.isHealthy)
        #expect(presentation.title == "Clear")
        #expect(presentation.moreRowTitle == "Athlete Status")
        #expect(presentation.moreRowValue == "Clear")
        #expect(presentation.summaryDetail == AthleteStatusPresentation.healthyDetail)
        #expect(presentation.destination == .athleteStatus)
        #expect(presentation.accessibilityLabel.localizedCaseInsensitiveContains("clear"))
        #expect(presentation.sheetAccessibilitySummary.localizedCaseInsensitiveContains("Athlete status"))
        #expect(AthleteStatusPresentation.hidden.isHealthy)
        #expect(AthleteStatusPresentation.hidden.isVisible == false)
    }

    @Test func summarizesActiveLimitations() {
        let one = AthleteStatusPresentation.make(activeLimitationCount: 1, lockReason: nil)
        #expect(one.isVisible)
        #expect(one.isHealthy == false)
        #expect(one.title == "1 limitation")
        #expect(one.activeLimitationCount == 1)
        #expect(one.hasActiveLock == false)
        #expect(one.destination == .athleteStatus)
        #expect(one.accessibilityLabel.contains("Athlete status"))
        #expect(one.accessibilityHint.localizedCaseInsensitiveContains("Athlete Status"))
        #expect(one.summaryDetail.contains("1 active limitation"))

        let many = AthleteStatusPresentation.make(activeLimitationCount: 3, lockReason: nil)
        #expect(many.title == "3 limitations")
        #expect(many.activeLimitationCount == 3)
        #expect(many.destination == .athleteStatus)
        #expect(many.moreRowValue == "3 limitations")
    }

    @Test func summarizesActiveConsistencyLock() {
        let presentation = AthleteStatusPresentation.make(
            activeLimitationCount: 0,
            lockReason: .travel
        )
        #expect(presentation.isVisible)
        #expect(presentation.title == "Paused · Travel")
        #expect(presentation.hasActiveLock)
        #expect(presentation.lockReasonTitle == "Travel")
        #expect(presentation.destination == .athleteStatus)
        #expect(presentation.accessibilityHint.localizedCaseInsensitiveContains("Athlete Status"))
        #expect(presentation.summaryDetail.localizedCaseInsensitiveContains("Consistency Lock"))
    }

    @Test func combinesLockAndLimitationsWithoutDroppingEitherSignal() {
        let presentation = AthleteStatusPresentation.make(
            activeLimitationCount: 2,
            lockReason: .injuryRecovery
        )
        #expect(presentation.isVisible)
        #expect(presentation.title == "Paused · 2 limits")
        #expect(presentation.activeLimitationCount == 2)
        #expect(presentation.hasActiveLock)
        #expect(presentation.lockReasonTitle == "Injury recovery")
        #expect(presentation.destination == .athleteStatus)
        #expect(presentation.summaryDetail.contains("2 active limitations"))
        #expect(presentation.sheetAccessibilitySummary.contains("Paused · 2 limits"))
    }

    @Test func negativeLimitationCountsClampToHealthyZero() {
        let presentation = AthleteStatusPresentation.make(
            activeLimitationCount: -4,
            lockReason: nil
        )
        #expect(presentation.activeLimitationCount == 0)
        #expect(presentation.isHealthy)
        #expect(presentation.isVisible == false)
    }

    @Test func disclaimerStaysNonMedical() {
        #expect(AthleteStatusPresentation.disclaimer.localizedCaseInsensitiveContains("not medical advice"))
        #expect(!AthleteStatusPresentation.healthyDetail.localizedCaseInsensitiveContains("diagnos"))
        #expect(!AthleteStatusPresentation.sheetTitle.localizedCaseInsensitiveContains("treat"))
    }
}
