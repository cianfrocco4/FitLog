//
//  HomeUtilityRowLayout.swift
//  FitLog
//
//  Shared leading-icon metrics so Home status rows line up.
//

import Foundation

enum HomeUtilityRowLayout {
    static let leadingIconWidth: Double = 22
    static let readinessSystemImage = "heart.text.square"
    static let programSystemImage = "rectangle.stack"
    static let buildProgramSystemImage = "rectangle.stack.badge.plus"

    /// Every Home utility/status row renders a leading SF Symbol so titles share one leading edge.
    static func showsLeadingIcon(systemImage: String?) -> Bool {
        guard let systemImage else { return false }
        return !systemImage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func programRowSystemImage(hasActiveProgram: Bool) -> String {
        hasActiveProgram ? programSystemImage : buildProgramSystemImage
    }
}
