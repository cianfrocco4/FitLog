//
//  PaywallSource.swift
//  FitLog
//
//  Distinct, privacy-safe sources for paywall funnel events.
//  History surfaces keep their own string literals and are not edited here.
//

import Foundation

/// Where a Premium paywall was opened. Raw values are categorical tokens only.
enum PaywallSource: String, CaseIterable, Sendable, Equatable {
    case homeHeader = "home_header"
    case homeCard = "home_card"
    case homeReadiness = "home_readiness_card"
    case planHeader = "plan_header"
    case subscriptionSettings = "subscription_settings"
    case postWorkout = "post_workout"
    case aiChat = "ai_chat"
    case coachUpgradeCard = "coach_free_upgrade_card"
    case dailyAdjust = "daily_adjust"
    case dailyAdjustFreeWhy = "daily_adjust_free_why"
    case weeklyInsight = "weekly_insight"
    case readinessDetail = "readiness_detail_trends"
    case dataExport = "data_export"
    case programBuilder = "program_builder"
    case programTemplates = "program_template_gallery"
    case aiProgramChat = "ai_program_chat"
    case guidedCoachProgram = "guided_coach_program"
    case guidedCoachMessage = "guided_coach_message"
}

/// Persistent Premium entry outside More. Hidden for subscribers.
/// Dismissing the Home card does not remove this entry.
enum PremiumUpgradeEntry {
    /// Hidden until the entitlement refresh finishes so a subscriber does not
    /// see Upgrade while `isPremium` is still the launch default.
    static func showsPersistentUpgrade(isPremium: Bool, entitlementsResolved: Bool) -> Bool {
        entitlementsResolved && !isPremium
    }

    /// Trial header copy when the user is free and not known to be intro-ineligible
    /// on every auto-renewable plan. Unknown eligibility still surfaces the catalog trial.
    static func showsTrialHeaderCopy(
        isPremium: Bool,
        introEligibilityByProductID: [String: Bool]
    ) -> Bool {
        guard !isPremium else { return false }
        let annual = introEligibilityByProductID[RevenueCatConfig.annualProductID]
        let monthly = introEligibilityByProductID[RevenueCatConfig.monthlyProductID]
        if annual == false && monthly == false {
            return false
        }
        return true
    }

    /// Home header pill. Trial-eligible free users see the 14-day offer.
    static func homeHeaderTitle(
        isPremium: Bool,
        introEligibilityByProductID: [String: Bool]
    ) -> String {
        showsTrialHeaderCopy(
            isPremium: isPremium,
            introEligibilityByProductID: introEligibilityByProductID
        ) ? PaywallUpgradeCopy.headerTrialTitle : PaywallUpgradeCopy.headerTitle
    }

    /// Plan header pill. Trial-eligible free users see the 14-day offer.
    /// Known-ineligible users keep the compact sparkles control (`nil` title).
    static func planHeaderTitle(
        isPremium: Bool,
        introEligibilityByProductID: [String: Bool]
    ) -> String? {
        showsTrialHeaderCopy(
            isPremium: isPremium,
            introEligibilityByProductID: introEligibilityByProductID
        ) ? PaywallUpgradeCopy.headerTrialTitle : nil
    }
}

/// Last paywall source, so a trial that confirms after purchase still attributes.
enum PaywallAnalytics {
    @MainActor static var lastSource: String?

    @MainActor
    static func notePresentation(source: String?) {
        guard let source, AnalyticsPrivacy.safeToken(source) != nil else { return }
        lastSource = source
    }

    static func properties(
        feature: PremiumFeature?,
        source: String?,
        plan: PaywallBillingPeriod? = nil
    ) -> [String: String] {
        var props: [String: String] = [
            "feature": feature?.rawValue ?? "unknown"
        ]
        if let source, let token = AnalyticsPrivacy.safeToken(source) {
            props["source"] = token
        }
        if let plan {
            props["plan"] = plan.rawValue
        }
        return props
    }
}
