//
//  InlineSetTypeBadgeContrast.swift
//  FitLog
//
//  + Drop and non-Work set-type badges use primary text on a light tint
//  so Light Mode and Dark Mode stay at or above 4.5:1.
//

import Foundation

enum InlineSetTypeBadgeContrast {
    static let minimumContrastRatio: Double = 4.5
    static let foregroundToken = "primaryText"
    static let badgeTintOpacity: Double = 0.16
    static let dropButtonTintOpacity: Double = 0.12

    static let lightPrimary = RGB(11, 15, 20)
    static let darkPrimary = RGB(243, 246, 250)
    static let lightCanvas = RGB(241, 244, 247)
    static let lightCard = RGB(255, 255, 255)
    static let darkCanvas = RGB(11, 15, 20)
    static let darkCard = RGB(21, 27, 35)
    static let lightCaution = RGB(180, 83, 9)
    static let darkCaution = RGB(245, 158, 11)
    static let lightAccent = RGB(2, 132, 199)
    static let darkAccent = RGB(56, 189, 248)
    static let lightDestructive = RGB(185, 28, 28)
    static let darkDestructive = RGB(239, 68, 68)
    static let lightDrop = RGB(2, 132, 199)
    static let darkDrop = RGB(56, 189, 248)

    struct RGB: Equatable, Sendable {
        let r: Double
        let g: Double
        let b: Double

        init(_ r: Double, _ g: Double, _ b: Double) {
            self.r = r / 255
            self.g = g / 255
            self.b = b / 255
        }
    }

    static func contrastRatio(foreground: RGB, background: RGB) -> Double {
        let lighter = max(relativeLuminance(foreground), relativeLuminance(background))
        let darker = min(relativeLuminance(foreground), relativeLuminance(background))
        return (lighter + 0.05) / (darker + 0.05)
    }

    static func composite(_ foreground: RGB, over background: RGB, opacity: Double) -> RGB {
        RGB(
            (foreground.r * opacity + background.r * (1 - opacity)) * 255,
            (foreground.g * opacity + background.g * (1 - opacity)) * 255,
            (foreground.b * opacity + background.b * (1 - opacity)) * 255
        )
    }

    static func badgeContrast(
        tint: RGB,
        over background: RGB,
        opacity: Double,
        foreground: RGB
    ) -> Double {
        contrastRatio(foreground: foreground, background: composite(tint, over: background, opacity: opacity))
    }

    private static func linearized(_ channel: Double) -> Double {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }

    private static func relativeLuminance(_ color: RGB) -> Double {
        0.2126 * linearized(color.r) + 0.7152 * linearized(color.g) + 0.0722 * linearized(color.b)
    }
}
