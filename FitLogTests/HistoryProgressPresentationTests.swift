//
//  HistoryProgressPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct HistoryProgressPresentationTests {
    @Test func overview_listsRecordsAndBodyDestinations() {
        #expect(
            HistoryProgressPresentation.overviewRowTitles == [
                "Personal records",
                "Body measurements",
                "Progress photos"
            ]
        )
        #expect(HistoryProgressPresentation.sectionTitle == "Records & body")
        #expect(HistoryProgressDestination.personalRecords.systemImage == "trophy.fill")
        #expect(HistoryProgressDestination.bodyMeasurements.systemImage == "figure.stand")
        #expect(HistoryProgressDestination.progressPhotos.systemImage == "photo.on.rectangle.angled")
    }

    @Test func destinations_stayFreeAndCarryHistoryIdentifiers() {
        for destination in HistoryProgressDestination.allCases {
            #expect(HistoryProgressPresentation.isReachableWithoutPremium(destination))
            #expect(!destination.requiresPremium)
            #expect(destination.accessibilityIdentifier.hasPrefix("fitlog.history.progress."))
            #expect(!destination.accessibilityHint.isEmpty)
        }
        #expect(
            HistoryProgressDestination.personalRecords.accessibilityIdentifier
                == "fitlog.history.progress.personalRecords"
        )
        #expect(
            HistoryProgressDestination.bodyMeasurements.accessibilityIdentifier
                == "fitlog.history.progress.bodyMeasurements"
        )
        #expect(
            HistoryProgressDestination.progressPhotos.accessibilityIdentifier
                == "fitlog.history.progress.progressPhotos"
        )
    }

    @Test func moreTab_doesNotDuplicateHistoryProgressDestinations() {
        #expect(!HistoryProgressPresentation.moreTabDuplicatesProgressDestinations)
        for destination in HistoryProgressDestination.allCases {
            #expect(!HistoryProgressPresentation.moreTabShouldList(destination))
        }
        #expect(!MoreTabPresentation.sectionTitles().contains("Progress"))
        #expect(!MoreTabSection.allCases.map(\.rawValue).contains("progress"))
    }

    @Test func overviewHeroChart_staysVisibleOnFreeTier() {
        #expect(HistoryOverviewPresentation.showsHeroChartSection(hasAdvancedAnalytics: false))
        #expect(HistoryOverviewPresentation.defaultRange == .d30)
        #expect(HistoryOverviewPresentation.pillRanges.map(\.pillLabel) == ["30D", "3M", "1Y", "All"])
    }
}
