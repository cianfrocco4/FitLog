//
//  TrialRecapEvaluator.swift
//  FitLog
//
//  Pure Day-12 trial recap trigger. Default window is the last 48 hours of an
//  unexpired trial. Sandbox / TestFlight QA can widen `RecapWindowPolicy`.
//

import Foundation

/// Configurable recap trigger window. Inject `now` so tests and QA stay deterministic.
struct RecapWindowPolicy: Equatable, Sendable {
    var now: Date
    /// Inclusive upper bound on hours remaining. Default matches Day 12 of a 14-day trial.
    var maximumHoursRemaining: Double
    /// Exclusive lower bound. Default `0` so an expired trial never qualifies.
    var minimumHoursRemainingExclusive: Double

    init(
        now: Date,
        maximumHoursRemaining: Double = 48,
        minimumHoursRemainingExclusive: Double = 0
    ) {
        self.now = now
        self.maximumHoursRemaining = maximumHoursRemaining
        self.minimumHoursRemainingExclusive = minimumHoursRemainingExclusive
    }

    static func standard(now: Date) -> RecapWindowPolicy {
        RecapWindowPolicy(now: now)
    }

    /// Wider window so Sandbox / TestFlight can exercise the recap without waiting 12 days.
    static func sandboxQA(now: Date, maximumHoursRemaining: Double = 14 * 24) -> RecapWindowPolicy {
        RecapWindowPolicy(now: now, maximumHoursRemaining: maximumHoursRemaining)
    }

    func hoursRemaining(until expiration: Date) -> Double {
        expiration.timeIntervalSince(now) / 3_600
    }

    func contains(hoursRemaining: Double) -> Bool {
        hoursRemaining <= maximumHoursRemaining && hoursRemaining > minimumHoursRemainingExclusive
    }
}

enum TrialRecapCopyKind: String, Equatable, Sendable {
    /// Trial is still set to renew. Copy may mention an upcoming charge.
    case renewingWillCharge = "renewing_will_charge"
    /// User already cancelled. Copy must not say they are about to be charged.
    case cancelledAccessEnds = "cancelled_access_ends"
}

enum TrialRecapHiddenReason: String, Equatable, Sendable {
    case notInTrial = "not_in_trial"
    case promotional
    case missingExpiration = "missing_expiration"
    case beforeWindow = "before_window"
    case expired
    case alreadyShown = "already_shown"
}

struct TrialRecapPresentation: Equatable, Sendable {
    var hoursRemaining: Double
    var willRenew: Bool
    var copyKind: TrialRecapCopyKind
    var expirationDate: Date
    var dedupeKey: String

    /// Charge copy is allowed only while the trial will renew.
    var mayMentionUpcomingCharge: Bool {
        willRenew && copyKind == .renewingWillCharge
    }
}

enum TrialRecapEvaluation: Equatable, Sendable {
    case hidden(TrialRecapHiddenReason)
    case present(TrialRecapPresentation)

    var presentation: TrialRecapPresentation? {
        if case .present(let value) = self { return value }
        return nil
    }

    var shouldPresent: Bool { presentation != nil }
}

enum TrialRecapEvaluator {
    static func evaluate(
        details: PremiumAccessDetails,
        productID: String,
        policy: RecapWindowPolicy,
        alreadyShown: Bool
    ) -> TrialRecapEvaluation {
        guard details.isActive, details.isInTrialPeriod else {
            return .hidden(.notInTrial)
        }
        guard !details.isPromotional else {
            return .hidden(.promotional)
        }
        guard let expiration = details.trialExpirationDate ?? details.expirationDate else {
            return .hidden(.missingExpiration)
        }

        let hoursRemaining = policy.hoursRemaining(until: expiration)
        if hoursRemaining <= policy.minimumHoursRemainingExclusive {
            return .hidden(.expired)
        }
        if hoursRemaining > policy.maximumHoursRemaining {
            return .hidden(.beforeWindow)
        }
        guard policy.contains(hoursRemaining: hoursRemaining) else {
            return .hidden(.beforeWindow)
        }
        if alreadyShown {
            return .hidden(.alreadyShown)
        }

        let copyKind: TrialRecapCopyKind = details.willRenew ? .renewingWillCharge : .cancelledAccessEnds
        return .present(
            TrialRecapPresentation(
                hoursRemaining: hoursRemaining,
                willRenew: details.willRenew,
                copyKind: copyKind,
                expirationDate: expiration,
                dedupeKey: TrialRecapDedupeKey.make(productID: productID, expirationDate: expiration)
            )
        )
    }

    /// Reads once-per-trial state from the local dedupe store. Does not mark the recap shown.
    @MainActor
    static func evaluate(
        details: PremiumAccessDetails,
        productID: String,
        policy: RecapWindowPolicy,
        store: TrialRecapDedupeStore
    ) -> TrialRecapEvaluation {
        guard let expiration = details.trialExpirationDate ?? details.expirationDate else {
            return evaluate(
                details: details,
                productID: productID,
                policy: policy,
                alreadyShown: false
            )
        }
        return evaluate(
            details: details,
            productID: productID,
            policy: policy,
            alreadyShown: store.hasShown(productID: productID, expirationDate: expiration)
        )
    }
}
