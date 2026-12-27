//
//  CarbideToolbarContrastTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct CarbideToolbarContrastTests {
    @Test func enabledToolbarText_usesPrimaryForegroundAndMeetsContrastFloor() {
        #expect(CarbideToolbarContrast.minimumContrastRatio == 4.5)
        #expect(CarbideToolbarContrast.enabledForegroundToken == "primaryText")
        #expect(CarbideToolbarContrast.disabledForegroundToken == "secondaryText")

        let darkCanvas = RGB(11, 15, 20)
        let titanium = RGB(243, 246, 250)
        let steel = RGB(142, 155, 174)
        let lightCanvas = RGB(241, 244, 247)
        let obsidian = RGB(11, 15, 20)
        let lightSecondary = RGB(71, 84, 102)

        #expect(contrastRatio(titanium, darkCanvas) >= CarbideToolbarContrast.minimumContrastRatio)
        #expect(contrastRatio(steel, darkCanvas) >= CarbideToolbarContrast.minimumContrastRatio)
        #expect(contrastRatio(obsidian, lightCanvas) >= CarbideToolbarContrast.minimumContrastRatio)
        #expect(contrastRatio(lightSecondary, lightCanvas) >= CarbideToolbarContrast.minimumContrastRatio)
    }

    @Test func homeSource_usesHighContrastEditAndNoStandaloneHeroOverflow() throws {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let homeURL = root.appending(path: "FitLog/HomeView.swift")
        guard FileManager.default.fileExists(atPath: homeURL.path) else { return }

        let home = try String(contentsOf: homeURL, encoding: .utf8)
        #expect(!home.contains("homeEditButtonEnabled"))
        #expect(!home.contains("ToolbarItem(placement: .topBarLeading)"))
        #expect(home.contains("CarbideToolbarEditButton(isEnabled: searchTrimmed.isEmpty)"))
        #expect(home.contains("HomeWorkoutLibraryView()"))
        #expect(home.contains("showWorkoutLibrary = true"))
        #expect(home.contains(".onMove"))
        #expect(home.contains("carbideOwnedEditMode()"))
        #expect(home.contains("carbideInactiveEditMode()"))
        #expect(!home.contains("NavigationStack {\n            homeStackWithPresentation\n        }\n        .carbideOwnedEditMode()"))
        #expect(!home.contains("EditButton()"))
        #expect(!home.contains("homeAskCoachOverflowButton"))
        #expect(home.contains("HomeAddMenuPresentation.accessibilityHint"))
        #expect(!home.contains("homeShowsAskCoachInAddMenu"))
        #expect(!home.contains("New workout, program, exercise, or Ask Coach"))
    }

    @Test func chromeSource_usesExplicitEditLabelAndHonorsDisabledState() throws {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let chromeURL = root.appending(path: "FitLog/Shared/Styles/CarbideChrome.swift")
        guard FileManager.default.fileExists(atPath: chromeURL.path) else { return }

        let chrome = try String(contentsOf: chromeURL, encoding: .utf8)
        #expect(chrome.contains("Text(isEditing ? \"Done\" : \"Edit\")"))
        #expect(chrome.contains("alignment: .center"))
        #expect(chrome.contains("CarbideHitTarget.minimum"))
        #expect(chrome.contains("carbideOwnedEditMode()"))
        #expect(chrome.contains("carbideInactiveEditMode()"))
        #expect(!chrome.contains("EditButton()"))
        #expect(chrome.contains("@Environment(\\.isEnabled)"))
        #expect(chrome.contains("disabledForeground"))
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
