//
//  InSessionCoachActionCardContrast.swift
//  FitLog
//
//  WCAG contrast tokens for the in-session Coach action card and Apply CTA.
//  Apply uses primary fill so Light Mode stays at or above 4.5:1.
//

import Foundation

enum InSessionCoachActionCardContrast {
    static let minimumContrastRatio: Double = 4.5

    static let lightPrimary = RGB(11, 15, 20)
    static let darkPrimary = RGB(243, 246, 250)
    static let lightCanvas = RGB(241, 244, 247)
    static let lightCard = RGB(255, 255, 255)
    static let darkCanvas = RGB(11, 15, 20)
    static let darkCard = RGB(21, 27, 35)
    static let ice = RGB(56, 189, 248)
    static let obsidian = RGB(11, 15, 20)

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

    static func cardTextContrast(isLight: Bool) -> Double {
        contrastRatio(
            foreground: isLight ? lightPrimary : darkPrimary,
            background: isLight ? lightCard : darkCard
        )
    }

    static func applyCTAContrast(isLight: Bool) -> Double {
        _ = isLight
        return contrastRatio(foreground: obsidian, background: ice)
    }

    static func appliedLabelContrast(isLight: Bool) -> Double {
        contrastRatio(
            foreground: isLight ? lightPrimary : darkPrimary,
            background: isLight ? lightCard : darkCard
        )
    }

    static func impactLineContrast(isLight: Bool) -> Double {
        cardTextContrast(isLight: isLight)
    }

    private static func linearized(_ channel: Double) -> Double {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }

    private static func relativeLuminance(_ color: RGB) -> Double {
        0.2126 * linearized(color.r) + 0.7152 * linearized(color.g) + 0.0722 * linearized(color.b)
    }
}
