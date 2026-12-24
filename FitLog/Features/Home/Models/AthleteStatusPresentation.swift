//
//  AthleteStatusPresentation.swift
//  FitLog
//
//  Shared Home/More summary of active limitations and Consistency Lock.
//

import Foundation

enum AthleteStatusDestination: String, Equatable, Sendable {
    case athleteStatus
    case consistencyLock
    case trainingLimitations
}

struct AthleteStatusPresentation: Equatable, Sendable {
    var isVisible: Bool
    var isHealthy: Bool
    var title: String
    var accessibilityLabel: String
    var accessibilityHint: String
    var destination: AthleteStatusDestination
    var activeLimitationCount: Int
    var hasActiveLock: Bool
    var lockReasonTitle: String?
    var summaryHeadline: String
    var summaryDetail: String
    var moreRowTitle: String
    var moreRowValue: String
    var sheetAccessibilitySummary: String

    static let sheetTitle = "Athlete Status"
    static let moreRowTitle = "Athlete Status"
    static let healthyHeadline = "Clear"
    static let healthyDetail = "No active limitations. Consistency Lock is off."
    static let disclaimer = LimitationCopy.preferencesFooter

    static let hidden = AthleteStatusPresentation(
        isVisible: false,
        isHealthy: true,
        title: "",
        accessibilityLabel: "",
        accessibilityHint: "",
        destination: .athleteStatus,
        activeLimitationCount: 0,
        hasActiveLock: false,
        lockReasonTitle: nil,
        summaryHeadline: healthyHeadline,
        summaryDetail: healthyDetail,
        moreRowTitle: moreRowTitle,
        moreRowValue: healthyHeadline,
        sheetAccessibilitySummary: "Athlete status, clear. \(healthyDetail)"
    )

    static func make(
        activeLimitationCount: Int,
        lockReason: ConsistencyLockReason?
    ) -> AthleteStatusPresentation {
        let limitationCount = max(0, activeLimitationCount)
        let hasLimitations = limitationCount > 0
        let hasLock = lockReason != nil
        let lockTitle = lockReason?.displayTitle

        let title: String
        if hasLock, hasLimitations {
            title = "Paused · \(limitationCount) limit\(limitationCount == 1 ? "" : "s")"
        } else if let lockReason {
            title = "Paused · \(lockReason.displayTitle)"
        } else if hasLimitations {
            title = limitationCount == 1 ? "1 limitation" : "\(limitationCount) limitations"
        } else {
            title = healthyHeadline
        }

        let summaryDetail: String
        if hasLock, hasLimitations {
            let limitationPhrase = limitationCount == 1 ? "1 active limitation" : "\(limitationCount) active limitations"
            summaryDetail = "Consistency Lock is on for \(lockTitle ?? "a pause"). \(limitationPhrase)."
        } else if let lockTitle {
            summaryDetail = "Consistency Lock is on for \(lockTitle). No active limitations."
        } else if hasLimitations {
            let limitationPhrase = limitationCount == 1 ? "1 active limitation" : "\(limitationCount) active limitations"
            summaryDetail = "\(limitationPhrase). Consistency Lock is off."
        } else {
            summaryDetail = healthyDetail
        }

        let isHealthy = !hasLimitations && !hasLock
        let hint = "Opens Athlete Status"
        let sheetSummary = "Athlete status, \(title). \(summaryDetail)"

        return AthleteStatusPresentation(
            isVisible: !isHealthy,
            isHealthy: isHealthy,
            title: title,
            accessibilityLabel: isHealthy ? "Athlete status, clear" : "Athlete status, \(title)",
            accessibilityHint: hint,
            destination: .athleteStatus,
            activeLimitationCount: limitationCount,
            hasActiveLock: hasLock,
            lockReasonTitle: lockTitle,
            summaryHeadline: title,
            summaryDetail: summaryDetail,
            moreRowTitle: moreRowTitle,
            moreRowValue: title,
            sheetAccessibilitySummary: sheetSummary
        )
    }
}
