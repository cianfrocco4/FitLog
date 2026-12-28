//
//  InlineSetTypeBadgeContrastTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct InlineSetTypeBadgeContrastTests {
    @Test func dropAndNonWorkBadges_meetContrastInLightAndDark() {
        #expect(InlineSetTypeBadgeContrast.minimumContrastRatio == 4.5)
        #expect(InlineSetTypeBadgeContrast.foregroundToken == "primaryText")

        let floor = InlineSetTypeBadgeContrast.minimumContrastRatio
        let badgeOpacity = InlineSetTypeBadgeContrast.badgeTintOpacity
        let dropOpacity = InlineSetTypeBadgeContrast.dropButtonTintOpacity

        let surfaces: [(InlineSetTypeBadgeContrast.RGB, InlineSetTypeBadgeContrast.RGB)] = [
            (InlineSetTypeBadgeContrast.lightPrimary, InlineSetTypeBadgeContrast.lightCanvas),
            (InlineSetTypeBadgeContrast.lightPrimary, InlineSetTypeBadgeContrast.lightCard),
            (InlineSetTypeBadgeContrast.darkPrimary, InlineSetTypeBadgeContrast.darkCanvas),
            (InlineSetTypeBadgeContrast.darkPrimary, InlineSetTypeBadgeContrast.darkCard)
        ]

        for (foreground, background) in surfaces {
            let isLight = foreground == InlineSetTypeBadgeContrast.lightPrimary
            let warmup = isLight ? InlineSetTypeBadgeContrast.lightCaution : InlineSetTypeBadgeContrast.darkCaution
            let drop = isLight ? InlineSetTypeBadgeContrast.lightAccent : InlineSetTypeBadgeContrast.darkAccent
            let failure = isLight ? InlineSetTypeBadgeContrast.lightDestructive : InlineSetTypeBadgeContrast.darkDestructive
            let dropButton = isLight ? InlineSetTypeBadgeContrast.lightDrop : InlineSetTypeBadgeContrast.darkDrop

            #expect(
                InlineSetTypeBadgeContrast.badgeContrast(
                    tint: warmup,
                    over: background,
                    opacity: badgeOpacity,
                    foreground: foreground
                ) >= floor
            )
            #expect(
                InlineSetTypeBadgeContrast.badgeContrast(
                    tint: drop,
                    over: background,
                    opacity: badgeOpacity,
                    foreground: foreground
                ) >= floor
            )
            #expect(
                InlineSetTypeBadgeContrast.badgeContrast(
                    tint: failure,
                    over: background,
                    opacity: badgeOpacity,
                    foreground: foreground
                ) >= floor
            )
            #expect(
                InlineSetTypeBadgeContrast.badgeContrast(
                    tint: dropButton,
                    over: background,
                    opacity: dropOpacity,
                    foreground: foreground
                ) >= floor
            )
        }
    }
}
