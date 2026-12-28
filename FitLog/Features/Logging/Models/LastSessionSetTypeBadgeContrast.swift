//
//  LastSessionSetTypeBadgeContrast.swift
//  FitLog
//
//  Last-session detail sheet set-type badge uses primary text on a light
//  accent tint so Light Mode stays at or above 4.5:1.
//

import Foundation

enum LastSessionSetTypeBadgeContrast {
    static let minimumContrastRatio: Double = 4.5
    static let foregroundToken = "primaryText"
    static let tintOpacity: Double = 0.14
}
