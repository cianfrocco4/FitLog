//
//  WeeklyMomentumShareCardModel.swift
//  FitLog
//
//  Share-card copy and attribution defaults for the weekly momentum card.
//

import Foundation

enum WeeklyMomentumShareCardCopy {
    static var footerBrand: String { ShareCardCopy.footerBrand }
    static var footerStoreLine: String { ShareCardCopy.footerStoreLine }
    static var footerSearchLine: String { ShareCardCopy.footerSearchLine }
    static var footerAppStoreURLLine: String { ShareCardCopy.footerAppStoreURLLine }
    static let showQRCodeByDefault = ShareCardCopy.showQRCodeByDefault
    static let campaign = "weekly-momentum-card"
}

struct WeeklyMomentumShareCardModel: Equatable, Sendable {
    var weekKey: String
    var weekRangeLine: String
    var headline: String
    var sessionsValue: String
    var sessionsCaption: String
    var volumeValue: String
    var volumeCaption: String
    var prValue: String
    var musclesValue: String
    var streakBadge: String
    var consistencyBadge: String?
    var footerBrand: String
    var footerStoreLine: String
    var footerAppStoreURLLine: String
    var showQRCodeByDefault: Bool

    static func make(
        from recap: WeeklyRecap,
        unit: WeightDisplayUnit,
        calendar: Calendar = .current
    ) -> WeeklyMomentumShareCardModel {
        let sessionsValue: String
        if let planned = recap.sessionsPlanned {
            sessionsValue = "\(recap.sessionsCompleted)/\(planned)"
        } else {
            sessionsValue = "\(recap.sessionsCompleted)"
        }
        let volumeValue = WeightStoreConversion.formatVolumeLbRep(recap.volumeLbRep, unit: unit)
        let volumeCaption: String
        if let delta = recap.volumeDeltaFraction {
            let pct = Int((delta * 100).rounded())
            volumeCaption = pct >= 0 ? "+\(pct)% vs last week" : "\(pct)% vs last week"
        } else {
            volumeCaption = "this week"
        }
        let muscles = recap.topMuscles.map(\.name).joined(separator: " · ")
        let streakBadge: String
        if recap.consistencyLockActive {
            streakBadge = recap.dayStreak > 0 ? "Lock · \(recap.dayStreak)d" : "Consistency Lock"
        } else if recap.dayStreak > 0 {
            streakBadge = "\(recap.dayStreak)d streak"
        } else {
            streakBadge = "Week \(recap.weekKey)"
        }
        return WeeklyMomentumShareCardModel(
            weekKey: recap.weekKey,
            weekRangeLine: recap.weekRangeLine(calendar: calendar),
            headline: recap.consistencyLockActive ? "Planned pause" : "This week's momentum",
            sessionsValue: sessionsValue,
            sessionsCaption: recap.sessionsPlanned == nil ? "sessions" : "sessions vs plan",
            volumeValue: volumeValue,
            volumeCaption: volumeCaption,
            prValue: recap.prCount == 1 ? "1 PR" : "\(recap.prCount) PRs",
            musclesValue: muscles.isEmpty ? "—" : muscles,
            streakBadge: streakBadge,
            consistencyBadge: recap.consistencyLockActive ? "Zero-guilt pause" : nil,
            footerBrand: WeeklyMomentumShareCardCopy.footerBrand,
            footerStoreLine: WeeklyMomentumShareCardCopy.footerStoreLine,
            footerAppStoreURLLine: WeeklyMomentumShareCardCopy.footerAppStoreURLLine,
            showQRCodeByDefault: WeeklyMomentumShareCardCopy.showQRCodeByDefault
        )
    }
}
