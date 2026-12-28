//
//  ActiveWorkoutToastArbitrationTests.swift
//  FitLogTests
//
//  Active Workout shows at most one bottom toast. Set-logged Undo and PR
//  celebrations coalesce instead of stacking two competing banners.
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutToastArbitrationTests {
    @Test func loggedSetAndWeightPR_coalesceIntoOneBottomBannerWithUndo() {
        var slot = ActiveWorkoutToastSlot()
        slot.presentUndo(title: "Set logged")
        slot.presentPersonalRecord(title: "New weight PR")

        let resolved = slot.resolved
        #expect(ActiveWorkoutToastArbitration.maxVisibleBanners == 1)
        #expect(slot.visibleBannerCount == 1)
        #expect(resolved?.title == "Set logged · New weight PR")
        #expect(resolved?.showsUndo == true)
        #expect(resolved?.includesPersonalRecord == true)
        #expect(resolved?.undoTitle == "Set logged")
        #expect(resolved?.personalRecordTitle == "New weight PR")
        #expect(!(resolved?.title.contains("\n") ?? true))
    }

    @Test func undoOnlyAndPROnly_eachOccupyTheSingleSlot() {
        var undoOnly = ActiveWorkoutToastSlot()
        undoOnly.presentUndo(title: "Set removed")
        #expect(undoOnly.visibleBannerCount == 1)
        #expect(undoOnly.resolved?.title == "Set removed")
        #expect(undoOnly.resolved?.showsUndo == true)
        #expect(undoOnly.resolved?.includesPersonalRecord == false)

        var prOnly = ActiveWorkoutToastSlot()
        prOnly.presentPersonalRecord(title: "New weight PR")
        #expect(prOnly.visibleBannerCount == 1)
        #expect(prOnly.resolved?.title == "New weight PR")
        #expect(prOnly.resolved?.showsUndo == false)
        #expect(prOnly.resolved?.includesPersonalRecord == true)
    }

    @Test func dismissingOrClearing_leavesAtMostOneBannerAndPreservesUndo() {
        var slot = ActiveWorkoutToastSlot()
        slot.presentUndo(title: "Set logged")
        slot.presentPersonalRecord(title: "New weight PR")

        slot.dismissPersonalRecord()
        #expect(slot.visibleBannerCount == 1)
        #expect(slot.resolved?.title == "Set logged")
        #expect(slot.resolved?.showsUndo == true)
        #expect(slot.resolved?.includesPersonalRecord == false)

        slot.presentPersonalRecord(title: "New weight PR")
        slot.dismissUndo()
        #expect(slot.visibleBannerCount == 1)
        #expect(slot.resolved?.title == "New weight PR")
        #expect(slot.resolved?.showsUndo == false)

        slot.clear()
        #expect(slot.visibleBannerCount == 0)
        #expect(slot.resolved == nil)
    }

    @Test func resolveHelper_neverReturnsTwoVisibleBanners() {
        #expect(
            ActiveWorkoutToastArbitration.visibleBannerCount(
                undoTitle: "Set logged",
                personalRecordTitle: "New weight PR"
            ) == 1
        )
        #expect(
            ActiveWorkoutToastArbitration.resolve(
                undoTitle: "Set logged",
                personalRecordTitle: "New weight PR"
            )?.title == "Set logged · New weight PR"
        )
        #expect(
            ActiveWorkoutToastArbitration.visibleBannerCount(
                undoTitle: nil,
                personalRecordTitle: nil
            ) == 0
        )
        #expect(
            ActiveWorkoutToastArbitration.resolve(
                undoTitle: "  ",
                personalRecordTitle: nil
            ) == nil
        )
    }

    @Test func bottomToastChrome_meetsContrastFloorAndAnchorsInTheSheet() throws {
        #expect(ActiveWorkoutToastArbitration.minimumContrastRatio == 4.5)
        #expect(CarbideHitTarget.minimum == 44)

        let darkCard = RGB(21, 27, 35)
        let titanium = RGB(243, 246, 250)
        let lightCard = RGB(255, 255, 255)
        let obsidian = RGB(11, 15, 20)
        #expect(contrastRatio(titanium, darkCard) >= ActiveWorkoutToastArbitration.minimumContrastRatio)
        #expect(contrastRatio(obsidian, lightCard) >= ActiveWorkoutToastArbitration.minimumContrastRatio)

        guard let sheet = try sourceFile("FitLog/CurrentWorkoutPullUpSheet.swift") else { return }
        guard let toastBar = try sourceFile("FitLog/Features/ActiveWorkout/Views/ActiveWorkoutBottomToastBar.swift") else {
            return
        }

        #expect(sheet.contains("ActiveWorkoutBottomToastBar"))
        #expect(sheet.contains("ActiveWorkoutToastArbitration") || sheet.contains("resolvedBottomToast"))
        #expect(!sheet.contains("PRCelebrationOverlay("))
        #expect(toastBar.contains("FitlogPalette.primaryText"))
        #expect(toastBar.contains(".carbideCardChrome("))
        #expect(toastBar.contains(".carbideTapTarget()"))
        #expect(toastBar.contains("CarbideSpacing"))
        #expect(toastBar.contains("CarbideRadius"))
    }

    @Test func undoClearsPRCelebration_onlyWhenItReversesTheCelebratedSet() {
        let prSetId = UUID()
        let laterSetId = UUID()
        #expect(
            ActiveWorkoutPRUndoPolicy.shouldClearCelebration(
                undoSetId: prSetId,
                celebratedSetId: prSetId
            )
        )
        #expect(
            !ActiveWorkoutPRUndoPolicy.shouldClearCelebration(
                undoSetId: laterSetId,
                celebratedSetId: prSetId
            )
        )
        #expect(
            !ActiveWorkoutPRUndoPolicy.shouldClearCelebration(
                undoSetId: prSetId,
                celebratedSetId: nil
            )
        )
    }

    private func sourceFile(_ relativePath: String) throws -> String? {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }
}

private struct RGB {
    let r: Double
    let g: Double
    let b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r / 255
        self.g = g / 255
        self.b = b / 255
    }
}

private func linearized(_ channel: Double) -> Double {
    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
}

private func relativeLuminance(_ color: RGB) -> Double {
    0.2126 * linearized(color.r) + 0.7152 * linearized(color.g) + 0.0722 * linearized(color.b)
}

private func contrastRatio(_ first: RGB, _ second: RGB) -> Double {
    let lighter = max(relativeLuminance(first), relativeLuminance(second))
    let darker = min(relativeLuminance(first), relativeLuminance(second))
    return (lighter + 0.05) / (darker + 0.05)
}
