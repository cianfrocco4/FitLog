//
//  FitlogPalette.swift
//  FitLog
//
//  Carbide dark-first color tokens. Dark mode uses the brand hexes.
//  Light mode keeps the same roles with darker text colors so small type stays legible.
//

import SwiftUI
import UIKit

enum FitlogPalette {
    /// Deep Obsidian Slate `#0B0F14`.
    static let obsidian = Color(red: 11.0 / 255, green: 15.0 / 255, blue: 20.0 / 255)
    /// Machined Graphite `#151B23`.
    static let graphite = Color(red: 21.0 / 255, green: 27.0 / 255, blue: 35.0 / 255)
    /// Metallic hairline `#26303D`.
    static let hairline = Color(red: 38.0 / 255, green: 48.0 / 255, blue: 61.0 / 255)
    /// Titanium White `#F3F6FA`.
    static let titanium = Color(red: 243.0 / 255, green: 246.0 / 255, blue: 250.0 / 255)
    /// Steel Gray `#8E9BAE`.
    static let steel = Color(red: 142.0 / 255, green: 155.0 / 255, blue: 174.0 / 255)
    /// Electric Ice-Blue `#38BDF8`. Filled buttons pair this with `obsidian` text.
    static let ice = Color(red: 56.0 / 255, green: 189.0 / 255, blue: 248.0 / 255)
    /// Emerald `#34D399`. Readiness peak/ready and completed checks.
    static let emerald = Color(red: 52.0 / 255, green: 211.0 / 255, blue: 153.0 / 255)
    /// Forged Amber `#F59E0B`. Moderate readiness and PR / milestone badges.
    static let amber = Color(red: 245.0 / 255, green: 158.0 / 255, blue: 11.0 / 255)
    /// Signal Coral `#EF4444`. Recover / deload readiness and destructive actions.
    static let coral = Color(red: 239.0 / 255, green: 68.0 / 255, blue: 68.0 / 255)

    static var canvas: Color { dynamic(dark: rgb(11, 15, 20), light: rgb(241, 244, 247)) }
    static var card: Color { dynamic(dark: rgb(21, 27, 35), light: rgb(255, 255, 255)) }
    static var cardBorder: Color { dynamic(dark: rgb(38, 48, 61), light: rgb(210, 216, 224)) }
    static var primaryText: Color { dynamic(dark: rgb(243, 246, 250), light: rgb(11, 15, 20)) }
    static var secondaryText: Color { dynamic(dark: rgb(142, 155, 174), light: rgb(71, 84, 102)) }

    /// Text and links. Darker ice in light mode so it clears the canvas.
    static var accent: Color { dynamic(dark: rgb(56, 189, 248), light: rgb(2, 132, 199)) }

    /// Completed checks and peak readiness. Darker emerald in light mode.
    static var success: Color { dynamic(dark: rgb(52, 211, 153), light: rgb(5, 150, 105)) }

    /// Moderate readiness and PR accents. Darker amber in light mode.
    static var caution: Color { dynamic(dark: rgb(245, 158, 11), light: rgb(180, 83, 9)) }
    static var highlight: Color { caution }

    /// Recover / deload and destructive actions.
    static var destructive: Color { dynamic(dark: rgb(239, 68, 68), light: rgb(185, 28, 28)) }

    /// Label on a bright emerald or amber chip. Dark on the bright dark-mode fills, white on the darker light-mode fills.
    static var onBrightFill: Color { dynamic(dark: rgb(11, 15, 20), light: rgb(255, 255, 255)) }

    static var chartPrimary: Color { accent }
    static var chartSecondary: Color { dynamic(dark: rgb(125, 211, 252), light: rgb(3, 105, 161)) }

    static var subtleFill: Color { dynamic(dark: rgb(21, 27, 35), light: UIColor.secondarySystemFill) }

    private static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> UIColor {
        UIColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
    }

    private static func dynamic(dark: UIColor, light: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}
