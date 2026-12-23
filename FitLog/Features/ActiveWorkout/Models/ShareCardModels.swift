//
//  ShareCardModels.swift
//  FitLog
//
//  Variant, format, and milestone rules for the post-workout share card.
//  Rendering stays on device; these types are pure so unit tests can lock the contract.
//

import Foundation
import SwiftUI

enum ShareCardVariant: String, CaseIterable, Identifiable {
    case summary
    case prCelebration
    case milestone

    var id: String { rawValue }

    var chipTitle: String {
        switch self {
        case .summary: return "Summary"
        case .prCelebration: return "PR"
        case .milestone: return "Milestone"
        }
    }

    var chipHint: String {
        switch self {
        case .summary: return "Shows the workout name, stats, and exercises"
        case .prCelebration: return "Shows personal records from this workout"
        case .milestone: return "Shows the streak milestone from this workout"
        }
    }

    /// Funnel token. `prCelebration` is reported as `pr`.
    var analyticsToken: String {
        switch self {
        case .summary: return "summary"
        case .prCelebration: return "pr"
        case .milestone: return "milestone"
        }
    }

    /// Default card. Milestone is never returned, even when one was reached.
    static func automatic(personalRecordCount: Int) -> ShareCardVariant {
        personalRecordCount > 0 ? .prCelebration : .summary
    }

    /// Chips offered in the preview. Milestone appears only when one was reached.
    /// PR appears only when this workout logged at least one personal record.
    static func choices(personalRecordCount: Int, milestone: ShareCardMilestone?) -> [ShareCardVariant] {
        var items: [ShareCardVariant] = [.summary]
        if personalRecordCount > 0 {
            items.append(.prCelebration)
        }
        if milestone != nil {
            items.append(.milestone)
        }
        return items
    }
}

enum ShareCardFormat: String, CaseIterable, Identifiable {
    case story9x16
    case portrait4x5
    case square1x1

    var id: String { rawValue }

    /// Default export. Portrait 4:5 is the feed post.
    static let `default` = ShareCardFormat.portrait4x5

    /// Layout points. Export multiplies by `exportScale` to hit the pixel sizes below.
    static let exportScale: CGFloat = 3

    var chipTitle: String {
        switch self {
        case .story9x16: return "Story 9:16"
        case .portrait4x5: return "Post 4:5"
        case .square1x1: return "Square 1:1"
        }
    }

    var chipHint: String {
        switch self {
        case .story9x16: return "Tall story image, 9 by 16"
        case .portrait4x5: return "Portrait post image, 4 by 5"
        case .square1x1: return "Square image, 1 by 1"
        }
    }

    var analyticsToken: String {
        switch self {
        case .story9x16: return "story_9x16"
        case .portrait4x5: return "post_4x5"
        case .square1x1: return "square_1x1"
        }
    }

    var pointSize: CGSize {
        switch self {
        case .story9x16: return CGSize(width: 360, height: 640)
        case .portrait4x5: return CGSize(width: 360, height: 450)
        case .square1x1: return CGSize(width: 360, height: 360)
        }
    }

    var exportPixelSize: CGSize {
        CGSize(
            width: pointSize.width * Self.exportScale,
            height: pointSize.height * Self.exportScale
        )
    }

    /// Story safe area so platform chrome never covers the footer. Other formats use a tighter inset.
    var topInset: CGFloat {
        switch self {
        case .story9x16: return 83
        case .portrait4x5: return 22
        case .square1x1: return 16
        }
    }

    var bottomInset: CGFloat {
        switch self {
        case .story9x16: return 113
        case .portrait4x5: return 20
        case .square1x1: return 16
        }
    }

    var horizontalInset: CGFloat {
        switch self {
        case .story9x16: return 22
        case .portrait4x5: return 20
        case .square1x1: return 16
        }
    }

    var contentInsets: EdgeInsets {
        EdgeInsets(top: topInset, leading: horizontalInset, bottom: bottomInset, trailing: horizontalInset)
    }

    /// How many exercise rows the layout can show without crowding the footer.
    /// Square is the compact format (4). Summary 4:5 lists 6 and 9:16 lists 10.
    /// PR celebration lists exercises on 9:16 only. Milestone has no exercise list.
    func exerciseRowLimit(for variant: ShareCardVariant) -> Int {
        switch variant {
        case .summary:
            switch self {
            case .story9x16: return 10
            case .portrait4x5: return 6
            case .square1x1: return 4
            }
        case .prCelebration:
            return self == .story9x16 ? 4 : 0
        case .milestone:
            return 0
        }
    }
}

/// A streak threshold worth a share card. The number is the threshold reached, not the raw streak.
struct ShareCardMilestone: Equatable {
    enum Kind: String, Equatable {
        case dayStreak
        case weekConsistency
    }

    let kind: Kind
    /// Highest eligible threshold, such as 30 for a 30-day streak.
    let value: Int

    var label: String {
        switch kind {
        case .dayStreak: return "day streak"
        case .weekConsistency: return "week consistency"
        }
    }

    private static let dayThresholds = [100, 30, 7]
    private static let weekThresholds = [52, 12, 4]

    /// Highest day threshold wins over any week threshold. Nil when nothing qualifies.
    static func detect(dayStreak: Int, weekStreak: Int) -> ShareCardMilestone? {
        if let day = dayThresholds.first(where: { dayStreak >= $0 }) {
            return ShareCardMilestone(kind: .dayStreak, value: day)
        }
        if let week = weekThresholds.first(where: { weekStreak >= $0 }) {
            return ShareCardMilestone(kind: .weekConsistency, value: week)
        }
        return nil
    }
}

enum ShareCardCopy {
    static var footerBrand: String { AppBrand.wordmark }
    static var footerStoreLine: String { "\(AppBrand.name) on the App Store" }
    static var footerSearchLine: String { "Search \"\(AppBrand.appStoreSearchHint)\"" }
    /// Printed on 9:16 cards only, under the search line.
    static var footerAppStoreURLLine: String { "apps.apple.com/app/id6759616774" }

    static func showsPrintedAppStoreURL(for format: ShareCardFormat) -> Bool {
        format == .story9x16
    }

    /// Optional QR on 9:16. Off unless a caller opts in.
    static let showQRCodeByDefault = false

    static var canvas: Color { FitlogPalette.obsidian }
    static var card: Color { FitlogPalette.graphite }
    static var ice: Color { FitlogPalette.ice }
    static var emerald: Color { FitlogPalette.emerald }
    static var amber: Color { FitlogPalette.amber }

    /// Smallest footer type. 9pt at 3× export is 27px, above the 24px / 8pt floor.
    static let minimumFooterPointSize: CGFloat = 9
}

/// Whether a readiness score may appear on a share card or in share text.
/// The preview toggle defaults off. Health values stay off unless the user opts in.
enum ShareCardReadiness {
    static let includeByDefault = false
    /// A stored placeholder of 0 is not a score worth publishing.
    static let validRange = 1...100

    static func normalized(_ score: Int?) -> Int? {
        displayedScore(optIn: true, score: score)
    }

    static func displayedScore(optIn: Bool, score: Int?) -> Int? {
        guard optIn, let score, validRange.contains(score) else { return nil }
        return score
    }
}

/// First personal-record set on a celebration card. Weight stays in stored pounds.
struct ShareCardPRHero: Equatable, Sendable {
    let exerciseName: String
    let weightPounds: Double?
    let reps: Int?
    let fallbackDetail: String
}

enum WorkoutShareFormatting {
    static func volume(storedPounds: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        return "\(String(format: "%.0f", display)) \(unit.shortLabel)"
    }

    static func prPhrase(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return count == 1 ? "1 PR" : "\(count) PRs"
    }

    static func morePRsPhrase(hiddenCount: Int) -> String {
        hiddenCount == 1 ? "+ 1 more PR" : "+ \(hiddenCount) more PRs"
    }

    static func sessionDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    static func grouped(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = value == floor(value) ? 0 : 1
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.0f", value)
    }

    static func posterVolume(storedPounds: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        return "\(grouped(display)) \(unit.shortLabel.uppercased()) VOLUME"
    }

    static func posterMinutes(_ seconds: Int) -> String {
        let minutes = max(0, Int((Double(seconds) / 60).rounded()))
        return "\(minutes) MIN"
    }

    static func heroLoad(weightPounds: Double, reps: Int, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: weightPounds, unit: unit)
        return "\(grouped(display)) \(unit.shortLabel.uppercased()) × \(reps)"
    }
}
