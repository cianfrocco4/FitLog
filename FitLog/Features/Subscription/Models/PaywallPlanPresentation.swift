//
//  PaywallPlanPresentation.swift
//  FitLog
//
//  Annual-default plan rows. Live StoreKit or RevenueCat prices win.
//  Static copy is the Guideline 3.1.2 fallback when the store is unreachable.
//

import Foundation

enum PaywallBillingPeriod: String, Sendable, Equatable, CaseIterable {
    case monthly
    case annual
}

enum PaywallPeriodUnit: Sendable, Equatable {
    case day
    case week
    case month
    case year
}

struct PaywallPriceInput: Equatable, Sendable {
    var productID: String
    var displayPrice: String
    var freeTrialDays: Int?
}

enum PaywallTrialDisplay: Equatable, Sendable {
    case fallback
    case live(days: Int)
    case hidden
}

struct PaywallResolvedPlan: Equatable, Identifiable, Sendable {
    var id: String { productID }
    var productID: String
    var period: PaywallBillingPeriod
    var title: String
    var duration: String
    var priceLine: String
    var trialLine: String?
    var disclosure: String
    var usesLivePrice: Bool
    /// Right-aligned per-month price. Annual plans show the monthly equivalent.
    var trailingPrice: String
    /// Right-aligned savings or value caption. Nil when there is nothing extra to show.
    var trailingCaption: String?
}

enum PaywallPlanPresentation {
    static let defaultProductID = RevenueCatConfig.annualProductID
    static let defaultPeriod = PaywallBillingPeriod.annual
    static let monthlyFallbackPrice = "$5.99/mo"
    static let annualFallbackPrice = "$49.99/yr"
    static let trialFallback = "14-day free trial"

    static func period(for productID: String) -> PaywallBillingPeriod? {
        switch productID {
        case RevenueCatConfig.annualProductID:
            return .annual
        case RevenueCatConfig.monthlyProductID:
            return .monthly
        default:
            return nil
        }
    }

    /// StoreKit quotes replace RevenueCat quotes for the same product.
    /// Any other product id, including a non-renewing SKU, is dropped.
    static func mergePrices(storeKit: [PaywallPriceInput], revenueCat: [PaywallPriceInput]) -> [PaywallPriceInput] {
        var byID: [String: PaywallPriceInput] = [:]
        for price in revenueCat where period(for: price.productID) != nil {
            byID[price.productID] = price
        }
        for price in storeKit where period(for: price.productID) != nil {
            byID[price.productID] = price
        }
        return [RevenueCatConfig.annualProductID, RevenueCatConfig.monthlyProductID].compactMap { byID[$0] }
    }

    static func resolvedPlans(
        livePrices: [PaywallPriceInput],
        introEligibility: [String: Bool] = [:]
    ) -> [PaywallResolvedPlan] {
        let byID = Dictionary(livePrices.map { ($0.productID, $0) }, uniquingKeysWith: { _, latest in latest })
        return [RevenueCatConfig.annualProductID, RevenueCatConfig.monthlyProductID].compactMap { productID in
            guard let period = period(for: productID),
                  let catalog = SubscriptionCatalog.autoRenewablePlans.first(where: { $0.productID == productID })
            else { return nil }
            let live = byID[productID]
            let trimmed = live?.displayPrice.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let usableLive = isUsableLivePrice(trimmed)
            let priceLine = priceLine(live: usableLive ? trimmed : nil, period: period)
            let trial = trialDisplay(
                hasLiveProduct: usableLive,
                freeTrialDays: live?.freeTrialDays,
                introEligible: introEligibility[productID]
            )
            return PaywallResolvedPlan(
                productID: productID,
                period: period,
                title: catalog.title,
                duration: catalog.duration,
                priceLine: priceLine,
                trialLine: trialCopy(trial),
                disclosure: disclosure(
                    catalog: catalog.disclosure,
                    livePriceLine: usableLive ? priceLine : nil,
                    trial: trial
                ),
                usesLivePrice: usableLive,
                trailingPrice: priceLine,
                trailingCaption: nil
            )
        }.map { plan in
            decoratedTrailing(plan, among: livePrices)
        }
    }

    /// Annual rows show a per-month equivalent and savings versus monthly.
    static func decoratedTrailing(
        _ plan: PaywallResolvedPlan,
        among livePrices: [PaywallPriceInput]
    ) -> PaywallResolvedPlan {
        var next = plan
        switch plan.period {
        case .monthly:
            next.trailingPrice = plan.priceLine
            next.trailingCaption = nil
        case .annual:
            let monthlyLine = priceLine(
                live: livePrices.first(where: { $0.productID == RevenueCatConfig.monthlyProductID })?.displayPrice,
                period: .monthly
            )
            next.trailingPrice = monthlyEquivalent(fromAnnualPriceLine: plan.priceLine) ?? plan.priceLine
            next.trailingCaption = annualSavingsCaption(
                annualPriceLine: plan.priceLine,
                monthlyPriceLine: monthlyLine
            ) ?? PaywallUpgradeCopy.bestValue
        }
        return next
    }

    static func monthlyEquivalent(fromAnnualPriceLine priceLine: String) -> String? {
        guard let parsed = parsePrice(priceLine) else { return nil }
        return "\(formatMoney(symbol: parsed.symbol, amount: parsed.amount / 12))/mo"
    }

    static func annualSavingsCaption(annualPriceLine: String, monthlyPriceLine: String) -> String? {
        guard let annual = parsePrice(annualPriceLine),
              let monthly = parsePrice(monthlyPriceLine)
        else { return nil }
        let yearlyAtMonthly = monthly.amount * 12
        let saved = yearlyAtMonthly - annual.amount
        guard saved > 0.009 else { return nil }
        return "Save \(formatMoney(symbol: annual.symbol.isEmpty ? monthly.symbol : annual.symbol, amount: saved))"
    }

    static func parsePrice(_ text: String) -> (symbol: String, amount: Double)? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = trimmed.firstIndex(where: \.isNumber) else { return nil }
        let symbol = String(trimmed[..<start]).trimmingCharacters(in: .whitespacesAndNewlines)
        var digits = ""
        var sawDecimal = false
        for character in trimmed[start...] {
            if character.isNumber {
                digits.append(character)
            } else if character == "," {
                continue
            } else if character == ".", !sawDecimal {
                sawDecimal = true
                digits.append(".")
            } else {
                break
            }
        }
        guard let amount = Double(digits), amount > 0 else { return nil }
        return (symbol.isEmpty ? "$" : symbol, amount)
    }

    static func formatMoney(symbol: String, amount: Double) -> String {
        String(format: "\(symbol)%.2f", amount)
    }

    static func showsTrial(on plan: PaywallResolvedPlan?) -> Bool {
        plan?.trialLine != nil
    }

    static func purchaseButtonTitle(showsTrial: Bool) -> String {
        showsTrial ? PaywallUpgradeCopy.startTrialButton : PaywallUpgradeCopy.subscribeButton
    }

    static func priceLine(live: String?, period: PaywallBillingPeriod) -> String {
        if let live, isUsableLivePrice(live) {
            if live.contains("/") { return live }
            switch period {
            case .monthly:
                return "\(live)/mo"
            case .annual:
                return "\(live)/yr"
            }
        }
        switch period {
        case .monthly:
            return monthlyFallbackPrice
        case .annual:
            return annualFallbackPrice
        }
    }

    /// Fallback rows always state the catalog trial. A loaded product shows a trial
    /// only when the store reports one and the user is not known to be ineligible.
    static func trialDisplay(
        hasLiveProduct: Bool,
        freeTrialDays: Int?,
        introEligible: Bool?
    ) -> PaywallTrialDisplay {
        if !hasLiveProduct { return .fallback }
        if introEligible == false { return .hidden }
        if let days = freeTrialDays, days > 0 { return .live(days: days) }
        return .hidden
    }

    static func trialCopy(_ display: PaywallTrialDisplay) -> String? {
        switch display {
        case .fallback:
            return trialFallback
        case .live(let days):
            if days == 14 { return trialFallback }
            if days == 1 { return "1-day free trial" }
            return "\(days)-day free trial"
        case .hidden:
            return nil
        }
    }

    static func disclosure(catalog: String, livePriceLine: String?, trial: PaywallTrialDisplay) -> String {
        guard let livePriceLine else { return catalog }
        switch trial {
        case .fallback, .live:
            let trialText = trialCopy(trial) ?? trialFallback
            return "\(trialText), then \(livePriceLine). Auto-renews until cancelled."
        case .hidden:
            return "\(livePriceLine). Auto-renews until cancelled."
        }
    }

    static func freeTrialDays(value: Int, unit: PaywallPeriodUnit) -> Int? {
        guard value > 0 else { return nil }
        switch unit {
        case .day:
            return value
        case .week:
            return value * 7
        case .month:
            return value * 30
        case .year:
            return value * 365
        }
    }

    /// Keep the current plan when StoreKit returned it. Otherwise select a loaded
    /// plan, preferring Annual, so Continue is not stuck on a missing product.
    static func purchasableSelection(current: String, loadedProductIDs: [String]) -> String {
        if loadedProductIDs.contains(current) { return current }
        if loadedProductIDs.contains(defaultProductID) { return defaultProductID }
        if let monthly = loadedProductIDs.first(where: { $0 == RevenueCatConfig.monthlyProductID }) {
            return monthly
        }
        return current
    }

    /// `true` eligible, `false` only when RevenueCat reports ineligible.
    /// Unknown and "no offer" stay `nil` so they do not hide a StoreKit trial.
    static func introEligibilityFlag(statusToken: String) -> Bool? {
        switch statusToken {
        case "eligible":
            return true
        case "ineligible":
            return false
        default:
            return nil
        }
    }

    /// Retry is offered only after StoreKit returns and the selected plan is missing.
    static func shouldOfferStoreRetry(
        loadFinished: Bool,
        selectedProductID: String,
        loadedProductIDs: [String]
    ) -> Bool {
        loadFinished && !loadedProductIDs.contains(selectedProductID)
    }

    static func isUsableLivePrice(_ price: String) -> Bool {
        let trimmed = price.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return !PaywallUpgradeCopy.mentionsLifetime(trimmed)
    }
}

/// Captures the plan chosen at checkout so a later selection change cannot
/// rewrite the success event. Pending approval records that same plan once.
struct PaywallCheckoutSession: Equatable, Sendable {
    private(set) var checkoutPlan: PaywallBillingPeriod?
    private(set) var pendingPlan: PaywallBillingPeriod?
    private(set) var didTrackSuccess = false

    mutating func begin(plan: PaywallBillingPeriod) {
        checkoutPlan = plan
        pendingPlan = nil
    }

    mutating func markPending() {
        pendingPlan = checkoutPlan
    }

    mutating func finishCheckout() {
        checkoutPlan = nil
    }

    /// Plan to record for a completed checkout. Nil if already recorded or no checkout is active.
    mutating func successPlanForCompletedCheckout() -> PaywallBillingPeriod? {
        guard !didTrackSuccess, let checkoutPlan else { return nil }
        didTrackSuccess = true
        return checkoutPlan
    }

    /// Plan to record when a pending purchase later unlocks Premium.
    /// The verified transaction wins so a later checkout cannot record the old plan.
    mutating func successPlanForPendingUpdate(transactionProductID: String) -> PaywallBillingPeriod? {
        guard !didTrackSuccess else { return nil }
        guard pendingPlan != nil || checkoutPlan != nil else { return nil }
        let plan = PaywallPlanPresentation.period(for: transactionProductID) ?? pendingPlan
        guard let plan else { return nil }
        didTrackSuccess = true
        pendingPlan = nil
        return plan
    }
}

enum PaywallUpgradeCopy {
    static let homeCardTitle = "\(AppBrand.name) Premium"
    static let homeCardBody = "AI coaching, readiness trends, and advanced analytics when you want to go deeper. Logging stays free."
    static let upgradeButton = "Upgrade"
    static let remindLater = "Remind me later"
    static let dismissLabel = "Dismiss Premium card"
    static let dismissHint = "Hides this card. Premium stays available from the Home header."
    static let headerTitle = "Premium"
    static let headerAccessibilityLabel = "Upgrade to Premium"
    static let headerHint = "Opens Premium plans. Workout logging stays free."
    static let settingsUpgrade = "Upgrade to Premium"
    static let settingsFooter = "Logging stays free. Premium adds AI coaching, readiness trends, and advanced analytics."
    static let paywallSubtitle = "Unlock AI coaching, readiness trends, and advanced analytics. Logging stays free. General fitness guidance, not medical advice."
    static let bestValue = "Best value"
    static let plansHeading = "Choose a plan"
    static let startTrialButton = "Start 14-day free trial"
    static let subscribeButton = "Subscribe"
    static let continueButton = startTrialButton
    static let trialCancelAnytime = "14-day free trial — cancel anytime"
    static let day12Reminder = "We'll remind you on Day 12 before you're charged"
    static let plansUnavailable = "Plans could not be loaded from the App Store right now. Purchase stays disabled until they appear. US list prices for \(AppBrand.name) Premium:"
    static let purchaseWaiting = "Prices are shown from your store account. Purchase unlocks when the App Store products finish loading."
    static let plansPartial = "One or more plans could not be loaded from the App Store. Purchase is available for the plans that loaded."
    static let retryPlans = "Retry loading plans"

    static var userFacingLines: [String] {
        var lines = [
            homeCardTitle,
            homeCardBody,
            upgradeButton,
            remindLater,
            dismissLabel,
            dismissHint,
            headerTitle,
            headerAccessibilityLabel,
            headerHint,
            settingsUpgrade,
            settingsFooter,
            paywallSubtitle,
            bestValue,
            plansHeading,
            startTrialButton,
            subscribeButton,
            trialCancelAnytime,
            day12Reminder,
            plansUnavailable,
            purchaseWaiting,
            plansPartial,
            retryPlans,
            PaywallPlanPresentation.monthlyFallbackPrice,
            PaywallPlanPresentation.annualFallbackPrice,
            PaywallPlanPresentation.trialFallback
        ]
        lines.append(contentsOf: PremiumFeature.paywallUserFacingLines)
        for plan in PaywallPlanPresentation.resolvedPlans(livePrices: []) {
            lines.append(plan.title)
            lines.append(plan.duration)
            lines.append(plan.priceLine)
            lines.append(plan.trailingPrice)
            if let caption = plan.trailingCaption {
                lines.append(caption)
            }
            if let trialLine = plan.trialLine {
                lines.append(trialLine)
            }
            lines.append(plan.disclosure)
        }
        return lines
    }

    static func mentionsLifetime(_ text: String) -> Bool {
        text.range(of: "lifetime", options: .caseInsensitive) != nil
    }
}
