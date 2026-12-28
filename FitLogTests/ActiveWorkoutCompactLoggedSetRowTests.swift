//
//  ActiveWorkoutCompactLoggedSetRowTests.swift
//  FitLogTests
//
//  Logged set rows stay compact single-line table rows, and drop sets stay
//  on the Work badge menu instead of duplicate Add drop / + Drop triggers.
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutCompactLoggedSetRowTests {
    @Test func loggedSetRows_omitRepeatedRestSubtitlesAndDuplicateDropTriggers() throws {
        guard let sheet = try sourceFile("FitLog/CurrentWorkoutPullUpSheet.swift") else { return }

        #expect(!sheet.contains("Rest: \\(set.restTime)s"))
        #expect(!sheet.contains("loggedSetMetadataRow"))
        #expect(!sheet.contains("Label(\"Add drop\""))
        #expect(!sheet.contains("dropPromptLogId"))
        #expect(!sheet.contains("InlineDropSetQuickAddButton"))
        #expect(!sheet.contains("LoggedSetDropFooter"))
        #expect(!sheet.contains("shouldShowDropQuickAdd"))
        #expect(sheet.contains("CarbideHitTarget.minimum"))
        #expect(sheet.contains("InlineSetTypeBadge"))
        #expect(sheet.contains("dropSetEnabled: !log.loggedSets.isEmpty"))
        #expect(sheet.contains("LoggedSetRestCopy.compact(seconds: set.restTime)"))
        #expect(sheet.contains("ActiveWorkoutSetTableHeader(trailing: .rest)"))
    }

    @Test func dropQuickAddPill_isRemovedWhileNestedDropRowsRemain() throws {
        guard let dropViews = try sourceFile("FitLog/Features/ActiveWorkout/Views/InlineDropSetQuickAdd.swift") else {
            return
        }
        #expect(!dropViews.contains("Text(\"+ Drop\")"))
        #expect(!dropViews.contains("struct InlineDropSetQuickAddButton"))
        #expect(dropViews.contains("struct NestedDropSetSubRow"))
    }

    private func sourceFile(_ relativePath: String) throws -> String? {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }
}
