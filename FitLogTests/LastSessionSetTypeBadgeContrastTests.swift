//
//  LastSessionSetTypeBadgeContrastTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct LastSessionSetTypeBadgeContrastTests {
    @Test func badgeForeground_meetsContrastOnAccentTintInLightAndDark() {
        #expect(LastSessionSetTypeBadgeContrast.minimumContrastRatio == 4.5)
        #expect(LastSessionSetTypeBadgeContrast.foregroundToken == "primaryText")

        let lightPrimary = RGB(11, 15, 20)
        let darkPrimary = RGB(243, 246, 250)
        let lightAccent = RGB(2, 132, 199)
        let darkAccent = RGB(56, 189, 248)
        let lightCanvas = RGB(241, 244, 247)
        let lightCard = RGB(255, 255, 255)
        let darkCanvas = RGB(11, 15, 20)
        let darkCard = RGB(21, 27, 35)
        let opacity = LastSessionSetTypeBadgeContrast.tintOpacity
        let floor = LastSessionSetTypeBadgeContrast.minimumContrastRatio

        #expect(contrastRatio(lightPrimary, composite(lightAccent, over: lightCanvas, opacity: opacity)) >= floor)
        #expect(contrastRatio(lightPrimary, composite(lightAccent, over: lightCard, opacity: opacity)) >= floor)
        #expect(contrastRatio(darkPrimary, composite(darkAccent, over: darkCanvas, opacity: opacity)) >= floor)
        #expect(contrastRatio(darkPrimary, composite(darkAccent, over: darkCard, opacity: opacity)) >= floor)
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

private func composite(_ foreground: RGB, over background: RGB, opacity: Double) -> RGB {
    RGB(
        (foreground.r * opacity + background.r * (1 - opacity)) * 255,
        (foreground.g * opacity + background.g * (1 - opacity)) * 255,
        (foreground.b * opacity + background.b * (1 - opacity)) * 255
    )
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
