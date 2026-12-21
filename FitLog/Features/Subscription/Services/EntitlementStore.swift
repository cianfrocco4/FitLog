//
//  EntitlementStore.swift
//  FitLog
//
//  Single source of truth for premium access via RevenueCat.
//

import Foundation
import Observation
import os

#if canImport(RevenueCat)
import RevenueCat
#endif

private let log = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "EntitlementStore"
)

/// UI-facing Premium status derived from RevenueCat entitlement (cancel ≠ immediate revoke).
struct PremiumAccessDetails: Equatable, Sendable {
    var isActive: Bool
    /// `false` when the user canceled (or promo/lifetime with no renewal).
    var willRenew: Bool
    var expirationDate: Date?
    var isPromotional: Bool
    /// `true` when the active entitlement is in a free-trial period (`periodType == .trial`).
    var isInTrialPeriod: Bool
    /// Trial end date. Populated only when `isInTrialPeriod == true`.
    var trialExpirationDate: Date?

    static let inactive = PremiumAccessDetails(
        isActive: false,
        willRenew: false,
        expirationDate: nil,
        isPromotional: false,
        isInTrialPeriod: false,
        trialExpirationDate: nil
    )

    /// Backward-compatible initializer. Existing callers that omit trial fields keep compiling.
    init(
        isActive: Bool,
        willRenew: Bool,
        expirationDate: Date?,
        isPromotional: Bool,
        isInTrialPeriod: Bool = false,
        trialExpirationDate: Date? = nil
    ) {
        self.isActive = isActive
        self.willRenew = willRenew
        self.expirationDate = expirationDate
        self.isPromotional = isPromotional
        self.isInTrialPeriod = isInTrialPeriod
        self.trialExpirationDate = isInTrialPeriod ? (trialExpirationDate ?? expirationDate) : nil
    }

    /// Maps store fields into UI details. Trial expiration is copied only while the trial is active.
    static func make(
        isActive: Bool,
        willRenew: Bool,
        expirationDate: Date?,
        isPromotional: Bool,
        periodTypeIsTrial: Bool
    ) -> PremiumAccessDetails {
        let inTrial = isActive && periodTypeIsTrial && !isPromotional
        return PremiumAccessDetails(
            isActive: isActive,
            willRenew: willRenew,
            expirationDate: expirationDate,
            isPromotional: isPromotional,
            isInTrialPeriod: inTrial,
            trialExpirationDate: inTrial ? expirationDate : nil
        )
    }
}

@Observable @MainActor
final class EntitlementStore {
    private(set) var isPremium = false
    /// False until the first entitlement refresh finishes, or until RevenueCat is known to be unavailable.
    private(set) var hasResolvedEntitlements = false
    /// Richer status for Subscription settings (canceled-but-still-active, renewal date, etc.).
    private(set) var premiumDetails = PremiumAccessDetails.inactive
    private(set) var appUserID: String?
    private(set) var isConfigured = false
    private(set) var isLoadingOfferings = false
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    private(set) var lastErrorMessage: String?
    /// Product ID → intro/trial eligibility. `true` eligible, `false` known ineligible. A missing key is unknown.
    private(set) var introEligibilityByProductID: [String: Bool] = [:]
    /// Active entitlement product. `"subscription"` when the catalog product is unknown.
    private(set) var activeSubscriptionProductID = TrialRecapLifecycle.fallbackProductID

#if canImport(RevenueCat)
    private(set) var offerings: Offerings?
    private(set) var customerInfo: CustomerInfo?
    private var customerInfoTask: Task<Void, Never>?
#endif

    init() {
#if DEBUG
        if FitLogUITestLaunch.isActive {
            applyUITestPersonaEntitlements()
        }
#endif
    }

    func configureIfNeeded() {
        guard !isConfigured else { return }
#if canImport(RevenueCat)
        guard let apiKey = RevenueCatConfig.apiKey else {
            log.notice("RevenueCat API key missing — premium features remain locked")
            // Do not call Purchases.shared before configure — that crashes.
            setAppUserID(nil)
            hasResolvedEntitlements = true
            return
        }
        Purchases.logLevel = .warn
        Purchases.configure(withAPIKey: apiKey)
        isConfigured = true
        setAppUserID(Purchases.shared.appUserID)
        listenForCustomerInfoUpdates()
        Task { await refreshCustomerInfo() }
        Task { await loadOfferings() }
#else
        log.notice("RevenueCat SDK not linked — premium features remain locked")
        hasResolvedEntitlements = true
#endif
    }

    /// A failed customer-info refresh leaves status unresolved. No live store is already resolved.
    nonisolated static func shouldMarkEntitlementsResolved(
        customerInfoApplied: Bool,
        liveStoreAvailable: Bool
    ) -> Bool {
        !liveStoreAvailable || customerInfoApplied
    }

    nonisolated static func grantsAccess(isPremium: Bool, to feature: PremiumFeature) -> Bool {
        switch feature.requiredTier {
        case .premium:
            return isPremium
        }
    }

    func hasAccess(to feature: PremiumFeature) -> Bool {
        Self.grantsAccess(isPremium: isPremium, to: feature)
    }

    /// Test seam for unit tests — do not use in production UI.
#if DEBUG
    func setPremiumForTesting(_ premium: Bool) {
        isPremium = premium
        hasResolvedEntitlements = true
        premiumDetails = premium
            ? PremiumAccessDetails(isActive: true, willRenew: true, expirationDate: nil, isPromotional: false)
            : .inactive
    }

    /// Test seam for trial recap and conversion coverage.
    func setPremiumDetailsForTesting(_ details: PremiumAccessDetails) {
        premiumDetails = details
        isPremium = details.isActive
        hasResolvedEntitlements = true
    }
#endif

    /// Returns true when the user may proceed; false when paywall should be shown.
    func requirePremium(for feature: PremiumFeature) -> Bool {
        hasAccess(to: feature)
    }

    private func setAppUserID(_ userID: String?) {
        appUserID = userID
        FitLogProxyConfig.setRevenueCatUserID(userID)
    }

#if DEBUG
    private func applyUITestPersonaEntitlements() {
        let premium = FitLogUITestLaunch.persona?.isPremium ?? true
        isPremium = premium
        premiumDetails = premium
            ? PremiumAccessDetails(isActive: true, willRenew: true, expirationDate: nil, isPromotional: false)
            : .inactive
        setAppUserID("uitest-\(FitLogUITestLaunch.persona?.rawValue ?? "default")")
        isConfigured = true
        hasResolvedEntitlements = true
    }
#endif

#if canImport(RevenueCat)
    func refreshCustomerInfo() async {
        guard isConfigured, Purchases.isConfigured else {
            if isConfigured,
               Self.shouldMarkEntitlementsResolved(customerInfoApplied: false, liveStoreAvailable: false) {
                hasResolvedEntitlements = true
            }
            return
        }
        var customerInfoApplied = false
        do {
            let info = try await Purchases.shared.customerInfo()
            apply(customerInfo: info)
            customerInfoApplied = true
        } catch {
            lastErrorMessage = error.localizedDescription
            log.error("Failed to refresh customer info: \(error.localizedDescription, privacy: .public)")
        }
        if Self.shouldMarkEntitlementsResolved(
            customerInfoApplied: customerInfoApplied,
            liveStoreAvailable: true
        ) {
            hasResolvedEntitlements = true
        }
    }

    func loadOfferings() async {
        guard isConfigured else { return }
        isLoadingOfferings = true
        defer { isLoadingOfferings = false }
        do {
            offerings = try await PurchaseService.fetchOfferings()
            await refreshIntroEligibility()
        } catch {
            lastErrorMessage = error.localizedDescription
            log.error("Failed to load offerings: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// True only when StoreKit/RevenueCat reports the user is eligible for an intro/trial on this product.
    func isIntroEligible(forProductID productID: String) -> Bool {
        introEligibilityByProductID[productID] == true
    }

    func purchase(package: Package) async -> Bool {
        guard isConfigured else {
            lastErrorMessage = PurchaseServiceError.notConfigured.localizedDescription
            return false
        }
        isPurchasing = true
        lastErrorMessage = nil
        defer { isPurchasing = false }
        do {
            AnalyticsService.shared.track(.purchaseStarted)
            let info = try await PurchaseService.purchase(package: package)
            apply(customerInfo: info)
            if isPremium {
                AnalyticsService.shared.track(.purchaseCompleted)
                NotificationCenter.default.post(name: .fitlogPurchaseSucceeded, object: nil)
                return true
            }
            // StoreKit can succeed while the RevenueCat entitlement is not attached yet.
            if let synced = try? await PurchaseService.syncPurchases() {
                apply(customerInfo: synced)
            }
            if isPremium {
                AnalyticsService.shared.track(.purchaseCompleted)
                NotificationCenter.default.post(name: .fitlogPurchaseSucceeded, object: nil)
                return true
            }
            let message = "Purchase completed but Premium is not active yet. Tap Restore purchases, or contact support with your App User ID."
            lastErrorMessage = message
            AnalyticsService.shared.track(
                .purchaseFailed,
                properties: ["code": PurchaseFailureCode.entitlementNotActive.rawValue]
            )
            NotificationCenter.default.post(name: .fitlogPurchaseFailed, object: nil)
            log.error("Purchase succeeded without active premium entitlement")
            return false
        } catch PurchaseServiceError.purchaseCancelled {
            AnalyticsService.shared.track(.purchaseCancelled)
            return false
        } catch {
            lastErrorMessage = error.localizedDescription
            AnalyticsService.shared.track(
                .purchaseFailed,
                properties: AnalyticsPrivacy.purchaseFailureProperties(for: error)
            )
            NotificationCenter.default.post(name: .fitlogPurchaseFailed, object: nil)
            return false
        }
    }

    private func refreshIntroEligibility() async {
        guard Purchases.isConfigured else {
            introEligibilityByProductID = [:]
            return
        }
        guard let packages = offerings?.current?.availablePackages, !packages.isEmpty else {
            introEligibilityByProductID = [:]
            return
        }
        let productIDs = packages.map(\.storeProduct.productIdentifier)
        let map = await Purchases.shared.checkTrialOrIntroDiscountEligibility(productIdentifiers: productIDs)
        var result: [String: Bool] = [:]
        for (id, eligibility) in map {
            let token: String
            switch eligibility.status {
            case .eligible:
                token = "eligible"
            case .ineligible:
                token = "ineligible"
            case .noIntroOfferExists, .unknown:
                token = "unknown"
            @unknown default:
                token = "unknown"
            }
            if let flag = PaywallPlanPresentation.introEligibilityFlag(statusToken: token) {
                result[id] = flag
            }
        }
        introEligibilityByProductID = result
    }

    func restorePurchases() async -> Bool {
        guard isConfigured else {
            lastErrorMessage = PurchaseServiceError.notConfigured.localizedDescription
            return false
        }
        isRestoring = true
        lastErrorMessage = nil
        defer { isRestoring = false }
        do {
            let info = try await PurchaseService.restorePurchases()
            apply(customerInfo: info)
            if isPremium {
                NotificationCenter.default.post(name: .fitlogPurchaseSucceeded, object: nil)
            }
            return isPremium
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    func syncPurchases() async -> Bool {
        guard isConfigured else {
            lastErrorMessage = PurchaseServiceError.notConfigured.localizedDescription
            return false
        }
        isRestoring = true
        defer { isRestoring = false }
        do {
            let info = try await PurchaseService.syncPurchases()
            apply(customerInfo: info)
            if isPremium {
                NotificationCenter.default.post(name: .fitlogPurchaseSucceeded, object: nil)
            }
            return isPremium
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    /// Stable App User ID for Sign in with Apple users (enables promotional entitlements from dashboard).
    func logIn(appUserID: String) async {
        // UI/unit tests set `isConfigured` without calling `Purchases.configure`.
        guard isConfigured, Purchases.isConfigured else { return }
        do {
            let result = try await PurchaseService.logIn(appUserID: appUserID)
            apply(customerInfo: result.customerInfo, identityChanged: true)
            setAppUserID(Purchases.shared.appUserID)
        } catch {
            lastErrorMessage = error.localizedDescription
            log.error("RevenueCat logIn failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func logOut() async {
        guard isConfigured, Purchases.isConfigured else { return }
        do {
            let info = try await PurchaseService.logOut()
            apply(customerInfo: info, identityChanged: true)
            setAppUserID(Purchases.shared.appUserID)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func listenForCustomerInfoUpdates() {
        customerInfoTask?.cancel()
        customerInfoTask = Task { @MainActor [weak self] in
            for await info in Purchases.shared.customerInfoStream {
                self?.apply(customerInfo: info)
            }
        }
    }

    private func apply(customerInfo: CustomerInfo, identityChanged: Bool = false) {
        let wasPremium = isPremium
        self.customerInfo = customerInfo
        isPremium = PurchaseService.isPremiumActive(in: customerInfo)
        premiumDetails = PurchaseService.premiumAccessDetails(in: customerInfo)
        if let entitlement = customerInfo.entitlements[RevenueCatConfig.premiumEntitlementID],
           entitlement.isActive {
            activeSubscriptionProductID = TrialRecapLifecycle.productID(entitlement.productIdentifier)
        } else {
            activeSubscriptionProductID = TrialRecapLifecycle.fallbackProductID
        }
        if Purchases.isConfigured {
            setAppUserID(Purchases.shared.appUserID)
        }
        noteTrialStartIfNeeded(customerInfo)
        noteTrialConversionIfNeeded(customerInfo, identityChanged: identityChanged)
        // Settings restore, sync, and customer-info updates all land here. A rising
        // edge clears a prior purchase failure so review prompts are not stuck after Premium returns.
        if isPremium && !wasPremium {
            NotificationCenter.default.post(name: .fitlogPurchaseSucceeded, object: nil)
        }
        hasResolvedEntitlements = true
    }

    /// Free-trial funnel only. Repeating customer-info refreshes dedupe locally.
    /// Promotional grants and paid periods do not count. No App User ID is recorded.
    private func noteTrialStartIfNeeded(_ customerInfo: CustomerInfo) {
        guard let entitlement = customerInfo.entitlements[RevenueCatConfig.premiumEntitlementID] else { return }
        guard let startedAt = entitlement.latestPurchaseDate ?? entitlement.originalPurchaseDate else { return }
        let isPromotional = entitlement.store == .promotional
            || entitlement.productIdentifier.lowercased().hasPrefix("rc_promo")
        guard let observation = TrialStartDetector.revenueCatObservation(
            isActive: entitlement.isActive,
            isTrialPeriod: entitlement.periodType == .trial,
            isPromotional: isPromotional,
            productID: entitlement.productIdentifier,
            startedAt: startedAt
        ) else { return }
        AnalyticsService.shared.trackTrialStarted(observation, source: PaywallAnalytics.lastSource)
    }

    /// Trial → paid (`periodType` `.trial` → `.normal`) with local dedupe. No App User ID is recorded.
    private func noteTrialConversionIfNeeded(_ customerInfo: CustomerInfo, identityChanged: Bool) {
        let entitlement = customerInfo.entitlements[RevenueCatConfig.premiumEntitlementID]
        let isPromotional = entitlement.map {
            $0.store == .promotional || $0.productIdentifier.lowercased().hasPrefix("rc_promo")
        } ?? false
        let periodKind = TrialConversionDetector.periodKind(
            isTrial: entitlement?.periodType == .trial,
            isIntro: entitlement?.periodType == .intro,
            isNormal: entitlement?.periodType == .normal
        )
        let fingerprint = TrialPurchaseFingerprint.make(
            productID: entitlement?.productIdentifier ?? "",
            originalPurchaseDate: entitlement?.originalPurchaseDate
        )
        let previous = fingerprint.flatMap { TrialPeriodMemoryStore.shared.snapshot(for: $0) }
        if let observation = TrialConversionDetector.observation(
            previousWasTrial: previous?.wasInTrial == true,
            previousProductID: previous?.productToken,
            previousFingerprint: previous?.fingerprint,
            currentFingerprint: fingerprint,
            isActive: entitlement?.isActive == true,
            periodKind: periodKind,
            isPromotional: isPromotional,
            productID: entitlement?.productIdentifier ?? previous?.productToken ?? "",
            convertedAt: Date(),
            identityChanged: identityChanged
        ) {
            AnalyticsService.shared.trackTrialConvertedToPaid(observation)
        }
        TrialPeriodMemoryStore.shared.record(
            fingerprint: fingerprint,
            isActive: entitlement?.isActive == true,
            isInTrialPeriod: premiumDetails.isInTrialPeriod,
            isPromotional: isPromotional,
            productID: entitlement?.productIdentifier,
            expirationDate: entitlement?.expirationDate
        )
    }

    /// Localized prices from the current RevenueCat offering. Monthly and annual only.
    func paywallLivePrices() -> [PaywallPriceInput] {
        guard let packages = offerings?.current?.availablePackages else { return [] }
        return packages.compactMap { package in
            let product = package.storeProduct
            guard PaywallPlanPresentation.period(for: product.productIdentifier) != nil else { return nil }
            let price = product.localizedPriceString.trimmingCharacters(in: .whitespacesAndNewlines)
            guard PaywallPlanPresentation.isUsableLivePrice(price) else { return nil }
            return PaywallPriceInput(
                productID: product.productIdentifier,
                displayPrice: price,
                freeTrialDays: Self.freeTrialDays(from: product.introductoryDiscount)
            )
        }
    }

    private static func freeTrialDays(from discount: StoreProductDiscount?) -> Int? {
        guard let discount, discount.paymentMode == .freeTrial else { return nil }
        let unit: PaywallPeriodUnit
        switch discount.subscriptionPeriod.unit {
        case .day:
            unit = .day
        case .week:
            unit = .week
        case .month:
            unit = .month
        case .year:
            unit = .year
        }
        return PaywallPlanPresentation.freeTrialDays(value: discount.subscriptionPeriod.value, unit: unit)
    }
#else
    func refreshCustomerInfo() async {
        hasResolvedEntitlements = true
    }
    func loadOfferings() async {}
    func paywallLivePrices() -> [PaywallPriceInput] { [] }
    func purchase(package: Any) async -> Bool { false }
    func restorePurchases() async -> Bool { false }
    func syncPurchases() async -> Bool { false }
    func logIn(appUserID: String) async {}
    func logOut() async {}
#endif
}
