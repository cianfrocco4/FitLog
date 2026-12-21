//
//  TrialRecapSheetPresentation.swift
//  FitLog
//
//  Pure Day-12 recap copy and offer assembly. Charge language is allowed
//  only when `TrialRecapPresentation.mayMentionUpcomingCharge` is true.
//

import Foundation

struct TrialRecapOffer: Equatable, Identifiable, Sendable {
    var id: String { presentation.dedupeKey }
    var presentation: TrialRecapPresentation
    var summary: TrialRecapSummary
}

struct TrialRecapStatRow: Equatable, Identifiable, Sendable {
    var id: String { title }
    var title: String
    var value: String
}

struct TrialRecapSheetModel: Equatable, Sendable {
    var title: String
    var subtitle: String
    var body: String
    var emptyProgress: String?
    var stats: [TrialRecapStatRow]
    var topLifts: [TrialRecapTopLift]
    var weightUnit: WeightDisplayUnit
    var primaryTitle: String
    var primaryAction: TrialRecapAnalyticsAction
    var showsManageSubscription: Bool
    var manageTitle: String
    var dismissTitle: String
    var mayMentionUpcomingCharge: Bool

    var userFacingLines: [String] {
        var lines = [title, subtitle, body, primaryTitle, manageTitle, dismissTitle]
        if let emptyProgress {
            lines.append(emptyProgress)
        }
        lines.append(contentsOf: stats.flatMap { [$0.title, $0.value] })
        for lift in topLifts {
            lines.append(lift.exerciseName)
            lines.append(TrialRecapSheetPresentation.liftValue(lift, unit: weightUnit))
        }
        return lines
    }
}

enum TrialRecapSheetPresentation {
    static let trialLength: TimeInterval = 14 * 24 * 3_600
    static let title = "Your trial ends soon"
    static let keepPremium = "Keep Premium"
    static let viewPlans = "View plans"
    static let manageSubscription = "Manage subscription"
    static let dismiss = "Not now"
    static let emptyProgress = "No workouts logged during this trial yet."
    static let workoutsTitle = "Workouts"
    static let setsTitle = "Sets"
    static let volumeTitle = "Volume"
    static let recordsTitle = "Personal records"
    static let topLiftsTitle = "Top lifts"

    static func offer(
        details: PremiumAccessDetails,
        productID: String,
        policy: RecapWindowPolicy,
        alreadyShown: Bool,
        workouts: [TrialRecapWorkoutSnapshot],
        personalRecords: [TrialRecapPRSnapshot]
    ) -> TrialRecapOffer? {
        let evaluation = TrialRecapEvaluator.evaluate(
            details: details,
            productID: productID,
            policy: policy,
            alreadyShown: alreadyShown
        )
        guard case .present(let recap) = evaluation else { return nil }
        let summary = TrialRecapSummary.build(
            workouts: workouts,
            personalRecords: personalRecords,
            trialStartedAt: recap.expirationDate.addingTimeInterval(-trialLength),
            trialExpiresAt: recap.expirationDate
        )
        return TrialRecapOffer(presentation: recap, summary: summary)
    }

    static func model(
        recap: TrialRecapPresentation,
        summary: TrialRecapSummary,
        weightUnit: WeightDisplayUnit = .pounds
    ) -> TrialRecapSheetModel {
        let chargeAllowed = recap.mayMentionUpcomingCharge
        let stats = [
            TrialRecapStatRow(title: workoutsTitle, value: "\(summary.workoutsLogged)"),
            TrialRecapStatRow(title: setsTitle, value: "\(summary.setsLogged)"),
            TrialRecapStatRow(
                title: volumeTitle,
                value: WeightStoreConversion.formatVolumeLbRep(summary.totalVolumeLbRep, unit: weightUnit)
            ),
            TrialRecapStatRow(title: recordsTitle, value: "\(summary.personalRecordCount)")
        ]
        return TrialRecapSheetModel(
            title: title,
            subtitle: subtitle(hoursRemaining: recap.hoursRemaining),
            body: body(mayMentionUpcomingCharge: chargeAllowed),
            emptyProgress: summary.hasTrainingProgress ? nil : emptyProgress,
            stats: stats,
            topLifts: summary.topLifts,
            weightUnit: weightUnit,
            primaryTitle: chargeAllowed ? keepPremium : viewPlans,
            primaryAction: chargeAllowed ? .keepPremium : .viewPlans,
            showsManageSubscription: true,
            manageTitle: manageSubscription,
            dismissTitle: dismiss,
            mayMentionUpcomingCharge: chargeAllowed
        )
    }

    static func body(mayMentionUpcomingCharge: Bool) -> String {
        if mayMentionUpcomingCharge {
            return "Premium renews unless you cancel."
        }
        return "Premium access ends soon. Workout logging stays free after that."
    }

    static func subtitle(hoursRemaining: Double) -> String {
        let days = max(1, Int(ceil(hoursRemaining / 24)))
        if days == 1 {
            return "About 1 day left on this trial."
        }
        return "About \(days) days left on this trial."
    }

    static func liftValue(_ lift: TrialRecapTopLift, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: lift.weightLb, unit: unit)
        return "\(WeightStoreConversion.formatDisplay(display)) \(unit.shortLabel) × \(lift.reps)"
    }

    /// Upcoming-charge and auto-renewal billing language. Cancelled recaps must stay clear of these.
    static func mentionsUpcomingChargeOrRenewal(_ text: String) -> Bool {
        let lower = text.lowercased()
        let needles = [
            "charged",
            "charge",
            "auto-renew",
            "auto renew",
            "renews",
            "renewal",
            "billed",
            "billing",
            "$5.99",
            "$49.99"
        ]
        return needles.contains { lower.contains($0) }
    }
}

enum TrialRecapPresentationGate {
    /// A dismissal event counts only after the sheet has appeared and the user
    /// did not already take a primary or manage action.
    static func recordsDismissal(sheetAppeared: Bool, actionAlreadyTracked: Bool) -> Bool {
        sheetAppeared && !actionAlreadyTracked
    }

    /// Drop an offer that never appeared while something else is covering the screen,
    /// so the next clear refresh can present it again. A slow but unblocked sheet stays up.
    static func dropsUnpresentedOffer(hasOffer: Bool, sheetAppeared: Bool, blocked: Bool) -> Bool {
        hasOffer && !sheetAppeared && blocked
    }

    /// Ignore an appearance callback from a sheet that is no longer the current offer.
    static func acceptsAppearance(currentOfferID: String?, appearingOfferID: String) -> Bool {
        currentOfferID == appearingOfferID
    }
}

enum TrialRecapLifecycle {
    static let fallbackProductID = "subscription"

    static func productID(_ raw: String?) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? fallbackProductID : trimmed
    }

    @MainActor
    static func alreadyShown(
        details: PremiumAccessDetails,
        productID: String,
        store: TrialRecapDedupeStore
    ) -> Bool {
        guard let expiration = details.trialExpirationDate ?? details.expirationDate else {
            return false
        }
        return store.hasShown(productID: productID, expirationDate: expiration)
    }

    /// Keeps the Day-12 reminder aligned with the current entitlement snapshot.
    @MainActor
    static func syncNotifications(
        details: PremiumAccessDetails,
        productID: String,
        now: Date = Date(),
        dedupeStore: TrialRecapDedupeStore? = nil,
        center: (any TrialRecapNotificationCentering)? = nil,
        scheduleStore: TrialRecapNotificationScheduleStore? = nil
    ) async {
        let store = dedupeStore ?? .shared
        let resolvedProductID = Self.productID(productID)
        await TrialRecapNotificationScheduler.sync(
            details: details,
            productID: resolvedProductID,
            policy: .standard(now: now),
            alreadyShown: alreadyShown(details: details, productID: resolvedProductID, store: store),
            center: center,
            scheduleStore: scheduleStore
        )
    }
}
