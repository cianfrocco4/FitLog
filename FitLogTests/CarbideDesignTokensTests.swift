//
//  CarbideDesignTokensTests.swift
//  FitLogTests
//

import Foundation
import SwiftUI
import Testing
@testable import FitLog

@Suite struct CarbideDesignTokensTests {
    @Test func spacingScale_isLockedToFourPointGrid() {
        #expect(CarbideSpacing.xxs == 4)
        #expect(CarbideSpacing.xs == 8)
        #expect(CarbideSpacing.sm == 12)
        #expect(CarbideSpacing.md == 16)
        #expect(CarbideSpacing.lg == 20)
        #expect(CarbideSpacing.xl == 24)
        #expect(CarbideSpacing.xxl == 32)

        #expect(CarbideSpacing.scale == [
            CarbideSpacing.xxs,
            CarbideSpacing.xs,
            CarbideSpacing.sm,
            CarbideSpacing.md,
            CarbideSpacing.lg,
            CarbideSpacing.xl,
            CarbideSpacing.xxl
        ])

        for value in CarbideSpacing.scale {
            #expect(value > 0)
            #expect(value.truncatingRemainder(dividingBy: 4) == 0)
        }

        for index in 1..<CarbideSpacing.scale.count {
            #expect(CarbideSpacing.scale[index] > CarbideSpacing.scale[index - 1])
        }

        #expect(CarbideSpacing.xs.truncatingRemainder(dividingBy: 8) == 0)
        #expect(CarbideSpacing.md.truncatingRemainder(dividingBy: 8) == 0)
        #expect(CarbideSpacing.xl.truncatingRemainder(dividingBy: 8) == 0)
        #expect(CarbideSpacing.xxl.truncatingRemainder(dividingBy: 8) == 0)
    }

    @Test func semanticSpacing_matchesScaleAndLayoutRhythm() {
        #expect(CarbideSpacing.screenHorizontalMargin == 16)
        #expect(CarbideSpacing.screenHorizontalMargin == CarbideSpacing.md)
        #expect(CarbideSpacing.sectionGap == 24)
        #expect(CarbideSpacing.sectionGap == CarbideSpacing.xl)
        #expect(CarbideSpacing.cardPadding == 16)
        #expect(CarbideSpacing.cardPadding == CarbideSpacing.md)
        #expect(CarbideSpacing.rowVerticalPadding == 12)
        #expect(CarbideSpacing.rowVerticalPadding == CarbideSpacing.sm)
        #expect(CarbideSpacing.pillHorizontalPadding == 12)
        #expect(CarbideSpacing.pillVerticalPadding == 8)
        #expect(CarbideSpacing.hairlineDividerHeight == 1)
        #expect(CarbideSpacing.hairlineDividerHeight(displayScale: 2) == 0.5)
        #expect(abs(CarbideSpacing.hairlineDividerHeight(displayScale: 3) - (1.0 / 3.0)) < 0.0001)
        #expect(CarbideSpacing.hairlineDividerHeight(displayScale: 0) == 1)
    }

    @Test func hitTarget_meetsAppleHIGMinimum() {
        #expect(CarbideHitTarget.minimum >= 44)
        #expect(CarbideHitTarget.minimum == 44)
    }

    @Test func radius_isNonNegativeAndOrdered() {
        for value in CarbideRadius.all {
            #expect(value >= 0)
        }

        #expect(CarbideRadius.badge == 8)
        #expect(CarbideRadius.input == 12)
        #expect(CarbideRadius.cardCompact == 12)
        #expect(CarbideRadius.button == 14)
        #expect(CarbideRadius.card == 16)
        #expect(CarbideRadius.sheet == 20)
        #expect(CarbideRadius.pill == 20)

        #expect(CarbideRadius.badge <= CarbideRadius.input)
        #expect(CarbideRadius.cardCompact <= CarbideRadius.card)
        #expect(CarbideRadius.button <= CarbideRadius.card)
        #expect(CarbideRadius.card <= CarbideRadius.sheet)
        #expect(CarbideRadius.input <= CarbideRadius.card)
    }

    @Test func typographyTokens_areAvailable() {
        let tokens: [Font] = [
            CarbideTypography.heroMetric,
            CarbideTypography.screenTitle,
            CarbideTypography.sectionHeader,
            CarbideTypography.rowTitle,
            CarbideTypography.body,
            CarbideTypography.caption,
            CarbideTypography.tabularNumericPill
        ]
        #expect(tokens.count == 7)
        #expect(CarbideTypography.body == Font.body)
        #expect(CarbideTypography.caption == Font.caption)
        #expect(CarbideTypography.sectionHeader == Font.headline)
    }

    @Test func tokenSource_exposesHitTargetModifiersAndDynamicTypeStyles() throws {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let tokensURL = root.appending(path: "FitLog/CarbideDesignTokens.swift")
        guard FileManager.default.fileExists(atPath: tokensURL.path) else { return }

        let source = try String(contentsOf: tokensURL, encoding: .utf8)
        #expect(source.contains("enum CarbideSpacing"))
        #expect(source.contains("enum CarbideTypography"))
        #expect(source.contains("enum CarbideRadius"))
        #expect(source.contains("enum CarbideHitTarget"))
        #expect(source.contains("func carbideMinHitTarget"))
        #expect(source.contains("func carbideTapTarget"))
        #expect(source.contains("`Button` or `Menu`"))
        #expect(source.contains(".contentShape(Rectangle())"))
        #expect(!source.contains("CarbideHitTargetButtonStyle"))
        #expect(source.contains("monospacedDigit()"))
        #expect(source.contains("design: .rounded"))
        #expect(!source.contains("DataManager"))
    }
}
