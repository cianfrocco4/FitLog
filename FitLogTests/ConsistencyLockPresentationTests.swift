//
//  ConsistencyLockPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct ConsistencyLockPresentationTests {
    @Test func moreRowAndHomeCopyStayReadable() {
        #expect(MoreTabPresentation.consistencyLock == "Consistency Lock")
        #expect(ConsistencyLockCopy.moreRowHint.localizedCaseInsensitiveContains("pause"))
        let window = ConsistencyLockWindow(
            startDate: Date(timeIntervalSince1970: 1_780_000_000),
            plannedEndDate: Date(timeIntervalSince1970: 1_780_400_000),
            reason: .travel
        )
        #expect(ConsistencyLockPresentation.moreRowValue(active: window) == "Travel")
        #expect(ConsistencyLockPresentation.moreRowValue(active: nil) == nil)
        let label = ConsistencyLockPresentation.homeAccessibilityLabel(window: window)
        #expect(label.localizedCaseInsensitiveContains("Travel"))
        #expect(label.localizedCaseInsensitiveContains("streak frozen"))
        #expect(ConsistencyLockCopy.homeHeadline(reason: .injuryRecovery).contains("Injury recovery"))
    }

    @Test func backupDecodeWithoutConsistencyLockKeyStaysCompatible() throws {
        let json = """
        {
          "schemaVersion": 6,
          "exercises": [],
          "workouts": [],
          "sessions": [],
          "program": {
            "anchorDayKey": "2026-06-10",
            "cycleEntries": [],
            "dayOverrides": {}
          },
          "displayNames": {}
        }
        """.data(using: .utf8)!
        let snapshot = try JSONDecoder().decode(BackupSnapshot.self, from: json)
        #expect(snapshot.consistencyLock == nil)
        #expect(snapshot.trainingLimitations == nil)
    }
}
