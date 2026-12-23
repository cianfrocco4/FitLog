//
//  LocalDataSnapshotPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LocalDataSnapshotPresentationTests {

    @Test func reasonBadgesMatchRecoveryCopy() {
        #expect(LocalDataSnapshotPresentation.reasonBadge(.preImport(sourceName: "Fitbod")) == "Before Fitbod import")
        #expect(LocalDataSnapshotPresentation.reasonBadge(.preImport(sourceName: "Hevy")) == "Before Hevy import")
        #expect(LocalDataSnapshotPresentation.reasonBadge(.preRestore) == "Before restore")
        #expect(LocalDataSnapshotPresentation.reasonBadge(.manual) == "Manual snapshot")
        #expect(
            LocalDataSnapshotPresentation.reasonBadge(.preDestructiveAction(label: "Erase all app data"))
                == "Before Erase all app data"
        )
    }

    @Test func recoveryRowAndEmptyCopyStayOfflineFirst() {
        #expect(LocalDataSnapshotPresentation.recoveryRowValue(count: 0, latest: nil) == "None yet")
        #expect(LocalDataSnapshotPresentation.snapshotCountLabel(1) == "1 snapshot")
        #expect(LocalDataSnapshotPresentation.snapshotCountLabel(3) == "3 snapshots")
        #expect(LocalDataSnapshotPresentation.emptyMessage.contains("offline"))
        #expect(LocalDataSnapshotPresentation.sectionCaption.contains("offline"))
        #expect(LocalDataSnapshotPresentation.offlineFooter.contains("saves the current data first"))
        #expect(LocalDataSnapshotPresentation.undoLastImportTitle == "Undo last import")
    }

    @Test func undoAndRestoreConfirmationsIncludeTimestampAndWorkoutCount() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let locale = Locale(identifier: "en_US")
        let createdAt = Date(timeIntervalSince1970: 1_766_044_800)
        let metadata = LocalDataSnapshotMetadata(
            id: UUID(),
            createdAt: createdAt,
            reason: .preImport(sourceName: "Strong"),
            workoutCount: 4,
            exerciseCount: 12,
            byteSize: 2048,
            fileName: "snapshot.json"
        )

        let undo = LocalDataSnapshotPresentation.undoConfirmMessage(
            metadata: metadata,
            locale: locale,
            calendar: calendar,
            timeZone: TimeZone(secondsFromGMT: 0)!
        )
        #expect(undo.contains("4 workouts"))
        #expect(undo.contains("safety snapshot"))

        let restore = LocalDataSnapshotPresentation.restoreConfirmMessage(
            metadata: metadata,
            locale: locale,
            calendar: calendar,
            timeZone: TimeZone(secondsFromGMT: 0)!
        )
        #expect(restore.contains("4 workouts"))
        #expect(restore.contains("12 exercises"))
        #expect(restore.contains("safety snapshot"))

        let row = LocalDataSnapshotRowPresentation(
            metadata: metadata,
            locale: locale,
            calendar: calendar,
            timeZone: TimeZone(secondsFromGMT: 0)!
        )
        #expect(row.reasonBadge == "Before Strong import")
        #expect(row.workoutCountLabel == "4 workouts")
        #expect(row.exerciseCountLabel == "12 exercises")
        #expect(!row.fileSizeLabel.isEmpty)
        #expect(row.accessibilityLabel.contains("Before Strong import"))
    }

    @Test func eraseAllConfirmCopyExplainsLocalRecoverySnapshotRetention() {
        let message = LocalDataSnapshotPresentation.eraseAllConfirmMessage
        #expect(LocalDataSnapshotPresentation.eraseAllConfirmTitle == "Erase all app data?")
        #expect(message.localizedCaseInsensitiveContains("local recovery snapshot"))
        #expect(message.localizedCaseInsensitiveContains("Data & Integrations"))
        #expect(message.localizedCaseInsensitiveContains("Local Snapshots & Recovery"))
        #expect(!message.localizedCaseInsensitiveContains("Local Data & Recovery"))
        #expect(LocalDataSnapshotPresentation.eraseAllFooter.localizedCaseInsensitiveContains("Local Snapshots & Recovery"))
        #expect(message.localizedCaseInsensitiveContains("Delete Account"))
        #expect(message.localizedCaseInsensitiveContains("permanently"))
        #expect(!message.localizedCaseInsensitiveContains("This permanently removes workouts"))
        #expect(LocalDataSnapshotPresentation.eraseAllFooter.localizedCaseInsensitiveContains("local recovery snapshot"))
        #expect(LocalDataSnapshotPresentation.eraseAllAccessibilityHint.localizedCaseInsensitiveContains("recovery snapshot"))
        #expect(LocalDataSnapshotPresentation.sectionCaption.contains("never leave the phone"))
    }
}
