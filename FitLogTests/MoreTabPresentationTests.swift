//
//  MoreTabPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct MoreTabPresentationTests {
    @Test func sections_useRobinhoodGroupOrderAndTitles() {
        #expect(
            MoreTabPresentation.sectionTitles() == [
                "Training",
                "Account & Premium",
                "Data",
                "Legal"
            ]
        )
    }

    @Test func progressDestinations_liveOnHistoryRatherThanMore() {
        #expect(!MoreTabPresentation.sectionTitles().contains("Progress"))
        #expect(
            HistoryProgressPresentation.overviewRowTitles == [
                "Personal records",
                "Body measurements",
                "Progress photos"
            ]
        )
        #expect(MoreTabPresentation.rowTitles(in: .accountAndPremium) == [
            "Account",
            "Subscription"
        ])
        #expect(MoreTabPresentation.injuriesAndLimitations == "Injuries & limitations")
        #expect(MoreTabPresentation.trainingPresets == "Training presets")
        #expect(MoreTabPresentation.consistencyLock == "Consistency Lock")
        #expect(MoreTabPresentation.exerciseLibrary == "Exercise library")
        #expect(MoreTabPresentation.loadIncrements == "Load increments")
        #expect(MoreTabPresentation.restTimerAlerts == "Rest timer alerts")
        #expect(MoreTabPresentation.replayTips == "Replay tips")
        #expect(MoreTabPresentation.rowTitles(in: .training) == [
            "Injuries & limitations",
            "Training presets",
            "Consistency Lock",
            "Exercise library",
            "Load increments",
            "Rest timer alerts",
            "Replay tips"
        ])
        #expect(MoreTabPresentation.dataAndIntegrations == "Data & integrations")
    }

    @Test func accountHints_distinguishSignedInAndLocalOnly() {
        #expect(MoreTabPresentation.accountHintSignedIn.localizedCaseInsensitiveContains("delete account"))
        #expect(MoreTabPresentation.accountHintLocalOnly.localizedCaseInsensitiveContains("erase"))
        #expect(!MoreTabPresentation.accountHintSignedIn.localizedCaseInsensitiveContains("erase all"))
    }
}
