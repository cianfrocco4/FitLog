//
//  LocalBackupFreshnessPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LocalBackupFreshnessPresentationTests {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func emptyStateWhenNoSnapshotsExist() {
        #expect(LocalBackupFreshnessPresentation.label(latest: nil, now: now) == "No local snapshots yet")
        #expect(LocalBackupFreshnessPresentation.accessibilityLabel(latest: nil, now: now) == "No local snapshots yet")
    }

    @Test func justNowCoversTheFirstMinute() {
        #expect(
            LocalBackupFreshnessPresentation.label(latest: now, now: now) == "Last snapshot: Just now"
        )
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(-59),
                now: now
            ) == "Last snapshot: Just now"
        )
    }

    @Test func formatsMinutesHoursAndDaysAgo() {
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(-60),
                now: now
            ) == "Last snapshot: 1 minute ago"
        )
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(-5 * 60),
                now: now
            ) == "Last snapshot: 5 minutes ago"
        )
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(-3_600),
                now: now
            ) == "Last snapshot: 1 hour ago"
        )
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(-3 * 3_600),
                now: now
            ) == "Last snapshot: 3 hours ago"
        )
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(-86_400),
                now: now
            ) == "Last snapshot: 1 day ago"
        )
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(-2 * 86_400),
                now: now
            ) == "Last snapshot: 2 days ago"
        )
    }

    @Test func futureTimestampsFromClockSkewRenderAsJustNow() {
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(30),
                now: now
            ) == "Last snapshot: Just now"
        )
        #expect(
            LocalBackupFreshnessPresentation.label(
                latest: now.addingTimeInterval(3 * 86_400),
                now: now
            ) == "Last snapshot: Just now"
        )
    }
}
