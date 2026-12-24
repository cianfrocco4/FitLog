//
//  AthleteStatusPresentation.swift
//  FitLog
//
//  Compact Home/More summary of active limitations and Consistency Lock.
//

import Foundation

enum AthleteStatusDestination: String, Equatable, Sendable {
    case consistencyLock
    case trainingLimitations
}

struct AthleteStatusPresentation: Equatable, Sendable {
    var isVisible: Bool
    var title: String
    var accessibilityLabel: String
    var accessibilityHint: String
    var destination: AthleteStatusDestination

    static let hidden = AthleteStatusPresentation(
        isVisible: false,
        title: "",
        accessibilityLabel: "",
        accessibilityHint: "",
        destination: .trainingLimitations
    )

    static func make(
        activeLimitationCount: Int,
        lockReason: ConsistencyLockReason?
    ) -> AthleteStatusPresentation {
        let limitationCount = max(0, activeLimitationCount)
        let hasLimitations = limitationCount > 0
        let hasLock = lockReason != nil
        guard hasLimitations || hasLock else { return .hidden }

        let title: String
        if lockReason != nil, hasLimitations {
            title = "Paused · \(limitationCount) limit\(limitationCount == 1 ? "" : "s")"
        } else if let lockReason {
            title = "Paused · \(lockReason.displayTitle)"
        } else {
            title = limitationCount == 1 ? "1 limitation" : "\(limitationCount) limitations"
        }

        let destination: AthleteStatusDestination = hasLock ? .consistencyLock : .trainingLimitations
        let hint = hasLock
            ? "Opens Consistency Lock"
            : "Opens injuries and limitations"

        return AthleteStatusPresentation(
            isVisible: true,
            title: title,
            accessibilityLabel: "Athlete status, \(title)",
            accessibilityHint: hint,
            destination: destination
        )
    }
}
