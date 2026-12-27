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
            next.trailingPrice = monthlyEquivalent(fromAnnualPriceLine: plan.priceLine) ?? plan.priceLine
            let monthlyLine = comparableMonthlyPriceLine(for: plan, among: livePrices)
            next.trailingCaption = monthlyLine.flatMap {
                annualSavingsCaption(annualPriceLine: plan.priceLine, monthlyPriceLine: $0)
            } ?? PaywallUpgradeCopy.bestValue
        }
        return next
    }

    /// Prefer the monthly price shown on the paywall. A live annual quote is not
    /// compared with the catalog fallback when the monthly product did not load.
    static func comparableMonthlyPriceLine(
        for annualPlan: PaywallResolvedPlan,
        among livePrices: [PaywallPriceInput]
    ) -> String? {
        let monthlyLive = livePrices.first { $0.productID == RevenueCatConfig.monthlyProductID }?.displayPrice
        let monthlyUsable = monthlyLive.flatMap { isUsableLivePrice($0) ? $0 : nil }
        if let monthlyUsable {
            return priceLine(live: monthlyUsable, period: .monthly)
        }
        guard !annualPlan.usesLivePrice else { return nil }
        return priceLine(live: nil, period: .monthly)
    }

    static func monthlyEquivalent(fromAnnualPriceLine priceLine: String) -> String? {
        guard let parsed = parsePrice(priceLine) else { return nil }
        return "\(formatMoney(parsed, amount: parsed.amount / 12))/mo"
    }

    static func annualSavingsCaption(annualPriceLine: String, monthlyPriceLine: String) -> String? {
        guard let annual = parsePrice(annualPriceLine),
              let monthly = parsePrice(monthlyPriceLine)
        else { return nil }
        guard currencyMark(annual) == currencyMark(monthly) else { return nil }
        let yearlyAtMonthly = monthly.amount * 12
        let saved = yearlyAtMonthly - annual.amount
        guard saved > 0.009 else { return nil }
        return "Save \(formatMoney(annual, amount: saved))"
    }

    static func currencyMark(_ parsed: ParsedStorePrice) -> String {
        (parsed.prefix + parsed.suffix)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct ParsedStorePrice: Equatable {
        var prefix: String
        var suffix: String
        var amount: Double
        var decimalSeparator: Character
    }

    /// Reads StoreKit and RevenueCat display strings, including a trailing currency
    /// mark and a comma decimal (`49,99 €`, `$1,234.56`).
    static func parsePrice(_ text: String) -> ParsedStorePrice? {
        let head = text.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first
            .map(String.init) ?? text
        let trimmed = head.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let firstDigit = trimmed.firstIndex(where: \.isNumber),
              let lastDigit = trimmed.lastIndex(where: \.isNumber)
        else { return nil }
        let prefix = String(trimmed[..<firstDigit])
        let suffix = String(trimmed[trimmed.index(after: lastDigit)...])
        let numeric = String(trimmed[firstDigit...lastDigit])
        let decimalSeparator = decimalSeparator(in: numeric)
        guard let amount = numericAmount(numeric, decimalSeparator: decimalSeparator), amount > 0 else {
            return nil
        }
        return ParsedStorePrice(
            prefix: prefix,
            suffix: suffix,
            amount: amount,
            decimalSeparator: decimalSeparator ?? "."
        )
    }

    static func formatMoney(_ parsed: ParsedStorePrice, amount: Double) -> String {
        let formatted = String(format: "%.2f", amount)
        let number = parsed.decimalSeparator == ","
            ? formatted.replacingOccurrences(of: ".", with: ",")
            : formatted
        return parsed.prefix + number + parsed.suffix
    }

    private static func decimalSeparator(in numeric: String) -> Character? {
        let separators: [(Character, String.Index)] = [
            numeric.lastIndex(of: ",").map { (",", $0) },
            numeric.lastIndex(of: ".").map { (".", $0) }
        ].compactMap { $0 }
        guard let rightmost = separators.max(by: { $0.1 < $1.1 }) else { return nil }
        let trailingDigits = numeric[numeric.index(after: rightmost.1)...].filter(\.isNumber).count
        if trailingDigits == 1 || trailingDigits == 2 {
            return rightmost.0
        }
        // A lone separator with three digits is a 3-decimal price (`14.990`),
        // not a thousands group. Repeated separators stay grouping marks.
        if trailingDigits == 3, numeric.filter({ $0 == rightmost.0 }).count == 1 {
            return rightmost.0
        }
        return nil
    }

    private static func numericAmount(_ numeric: String, decimalSeparator: Character?) -> Double? {
        var cleaned = ""
        for character in numeric {
            if character.isNumber {
                cleaned.append(character)
            } else if character == decimalSeparator {
                cleaned.append(".")
            }
        }
        return Double(cleaned)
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
    static let headerTrialTitle = "Try Premium free"
    static let headerAccessibilityLabel = "Upgrade to Premium"
    static let headerTrialAccessibilityLabel = "Try Premium free"
    static let headerHint = "Opens Premium plans. Workout logging stays free."
    static let headerTrialHint = "Opens the 14-day free trial. Workout logging stays free."
    static let paywallNotNow = "Not now"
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
            headerTrialTitle,
            headerAccessibilityLabel,
            headerTrialAccessibilityLabel,
            headerHint,
            headerTrialHint,
            paywallNotNow,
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
