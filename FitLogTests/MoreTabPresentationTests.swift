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
                "Progress",
                "Training",
                "Account & Premium",
                "Data",
                "Legal"
            ]
        )
    }

    @Test func progressAndAccountRows_useSentenceCase() {
        #expect(MoreTabPresentation.rowTitles(in: .progress) == [
            "Personal records",
            "Body measurements",
            "Progress photos"
        ])
        #expect(MoreTabPresentation.rowTitles(in: .accountAndPremium) == [
            "Account",
            "Subscription"
        ])
        #expect(MoreTabPresentation.exerciseLibrary == "Exercise library")
        #expect(MoreTabPresentation.dataAndIntegrations == "Data & integrations")
    }

    @Test func accountHints_distinguishSignedInAndLocalOnly() {
        #expect(MoreTabPresentation.accountHintSignedIn.localizedCaseInsensitiveContains("delete account"))
        #expect(MoreTabPresentation.accountHintLocalOnly.localizedCaseInsensitiveContains("erase"))
        #expect(!MoreTabPresentation.accountHintSignedIn.localizedCaseInsensitiveContains("erase all"))
    }
}
