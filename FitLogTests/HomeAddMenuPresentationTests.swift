//
//  HomeAddMenuPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HomeAddMenuPresentationTests {
    @Test func addMenu_containsOnlyCreationActions() {
        #expect(
            HomeAddMenuPresentation.containsOnlyCreationActions(
                HomeAddMenuPresentation.creationActionTitles
            )
        )
        #expect(HomeAddMenuPresentation.creationActionTitles == [
            "New workout",
            ProgramBuilderCopy.homeAddMenuTitle,
            "New exercise"
        ])
        #expect(HomeAddMenuPresentation.buildProgramTitle == ProgramBuilderCopy.homeAddMenuTitle)
        #expect(
            HomeAddMenuPresentation.excludesViewShortcuts(
                HomeAddMenuPresentation.creationActionTitles
            )
        )
        #expect(HomeAddMenuPresentation.excludedViewShortcutTitles == [
            "Progress",
            "Readiness",
            "Ask Coach"
        ])
        #expect(HomeAddMenuPresentation.accessibilityHint == "New workout, program, or exercise")
    }

    @Test func homeSource_addMenuOmitsViewAndTabShortcuts() throws {
        guard let home = try homeViewSource() else { return }
        let addMenu = try homeAddMenuSource(in: home)

        #expect(addMenu.contains("HomeAddMenuPresentation.newWorkoutTitle"))
        #expect(addMenu.contains("HomeAddMenuPresentation.buildProgramTitle"))
        #expect(addMenu.contains("HomeAddMenuPresentation.newExerciseTitle"))
        #expect(home.contains("HomeAddMenuPresentation.accessibilityHint"))

        for shortcut in HomeAddMenuPresentation.excludedViewShortcutTitles {
            #expect(!addMenu.contains("Button(\"\(shortcut)\""))
        }
        #expect(!addMenu.contains("Button(\"Cardio get started\""))
        #expect(!addMenu.contains("FitLogA11yID.homeAskCoach"))
        #expect(!home.contains("homeShowsAskCoachInAddMenu"))
        #expect(!home.contains("New workout, program, exercise, or Ask Coach"))
    }

    @Test func homeHeroReadinessControl_opensReadinessInOneTap() throws {
        guard let home = try homeViewSource() else { return }

        #expect(home.contains("HomeReadinessHeroPill("))
        #expect(home.contains("action: openReadinessFromHero"))
        #expect(home.contains("onOpenReadiness: openReadinessFromHero"))
        #expect(home.contains("showReadinessDetail = true"))
        #expect(home.contains("ReadinessDetailView(viewModel: readinessVM"))
        #expect(!home.contains("parts.append(homeReadinessHeroPill.accessibilityLabel)"))
        #expect(home.contains("[hero.eyebrow, hero.title, hero.workoutMetadataLine]"))

        if let pill = try sourceFile("FitLog/Features/Home/Views/HomeReadinessHeroPill.swift") {
            #expect(pill.contains("FitLogA11yID.homeReadinessHero"))
            #expect(pill.contains(".carbideTapTarget()"))
            #expect(pill.contains("FitlogPalette.card"))
            #expect(pill.contains("FitlogPalette.hairline"))
            #expect(pill.contains("FitlogPalette.primaryText"))
            #expect(pill.contains(".monospacedDigit()"))
            #expect(pill.contains("chevron.right"))
        }

        if let firstRun = try firstRunHeroSource() {
            #expect(firstRun.contains("HomeReadinessHeroPill("))
            #expect(firstRun.contains(".accessibilityElement(children: .contain)"))
        }

        let missing = HomeTodayHeroPresentation.make(
            date: Date(timeIntervalSince1970: 1_798_156_800),
            plan: .missingWorkout,
            workoutDetail: nil,
            durationSummary: nil,
            readinessLine: "Moderate",
            nextWorkoutName: nil
        )
        #expect(missing.readinessLine == "Moderate")
        #expect(!missing.workoutMetadataLine.contains("Moderate"))

        #expect(
            HomeTodayHeroPresentation.readinessMetadata(
                score: nil,
                isLoading: false,
                healthConnectState: .hidden
            ) == "Readiness"
        )
        #expect(HomeReadinessStripPresentation.compactStatus(for: .moderate) == "Moderate")
        #expect(HomeReadinessStripPresentation.compactStatus(for: .optimal) == "Ready to push")
        #expect(HomeReadinessWhyPresentation.pillTitle == "Adjusted for readiness")
        #expect(home.contains("HStack(spacing: CarbideSpacing.xs)"))
        #expect(home.contains("Image(systemName: \"arrow.uturn.backward.circle.fill\")"))
        #expect(home.contains("Text(\"Catch up\")"))
        #expect(!home.contains("Label(\"Catch up\", systemImage: \"arrow.uturn.backward.circle.fill\")"))
    }

    @Test func heroReadinessStatus_meetsContrastFloorOnCanvas() {
        #expect(CarbideHitTarget.minimum == 44)

        let darkCanvas = RGB(11, 15, 20)
        let graphite = RGB(21, 27, 35)
        let titanium = RGB(243, 246, 250)
        let steel = RGB(142, 155, 174)
        let ice = RGB(56, 189, 248)
        let lightCanvas = RGB(241, 244, 247)
        let lightCard = RGB(255, 255, 255)
        let obsidian = RGB(11, 15, 20)
        let lightSecondary = RGB(71, 84, 102)

        #expect(contrastRatio(steel, darkCanvas) >= 4.5)
        #expect(contrastRatio(ice, darkCanvas) >= 4.5)
        #expect(contrastRatio(titanium, graphite) >= 4.5)
        #expect(contrastRatio(steel, graphite) >= 4.5)
        #expect(contrastRatio(lightSecondary, lightCanvas) >= 4.5)
        #expect(contrastRatio(obsidian, lightCard) >= 4.5)
        #expect(contrastRatio(lightSecondary, lightCard) >= 4.5)
    }

    private func homeViewSource() throws -> String? {
        try sourceFile("FitLog/HomeView.swift")
    }

    private func firstRunHeroSource() throws -> String? {
        try sourceFile("FitLog/Features/Onboarding/Views/FirstRunHomeHeroView.swift")
    }

    private func sourceFile(_ relativePath: String) throws -> String? {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: relativePath)
        // Xcode Cloud can run tests without the source checkout beside #filePath.
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func homeAddMenuSource(in home: String) throws -> String {
        guard let start = home.range(of: "Menu {"),
              let end = home.range(of: "} label: {\n                        Label(\"Add\"", range: start.upperBound..<home.endIndex)
        else {
            Issue.record("Home Add menu source was not found")
            return ""
        }
        return String(home[start.lowerBound..<end.upperBound])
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
