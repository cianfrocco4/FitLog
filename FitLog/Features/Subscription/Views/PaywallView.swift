//
//  PaywallView.swift
//  FitLog
//
//  Premium paywall. Annual is selected by default. Prices come from StoreKit,
//  then RevenueCat, then the US list-price fallback. Purchase uses StoreKit 2
//  and syncs the RevenueCat entitlement.
//

import StoreKit
import SwiftUI

struct PaywallView: View {
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.firstRunGuidance) private var firstRunGuidance

    var triggerFeature: PremiumFeature?
    /// Analytics `source` for paywall and purchase funnel events.
    var analyticsSource: String?
    var onDismiss: (() -> Void)?

    @State private var alertMessage: String?
    @State private var showRestoreSuccess = false
    @State private var storeProducts: [Product] = []
    @State private var resolvedPlans = PaywallPlanPresentation.resolvedPlans(livePrices: [])
    @State private var selectedProductID = PaywallPlanPresentation.defaultProductID
    @State private var isRetryingStoreProducts = false
    @State private var isPurchasing = false
    @State private var didTrackDismiss = false
    @State private var didTrackPaywallPresentation = false
    @State private var paywallPresentationID = UUID().uuidString
    @State private var selectionTick = 0
    @State private var didLoadStoreProducts = false
    @State private var storeProductsLoadFailed = false
    @State private var lastProductsLoadResult: PaywallProductsLoadResult?
    @State private var didTrackCTAState = false
    @State private var checkout = PaywallCheckoutSession()

    private var selectedPlan: PaywallResolvedPlan? {
        resolvedPlans.first { $0.productID == selectedProductID } ?? resolvedPlans.first
    }

    private var selectedStoreProduct: Product? {
        storeProducts.first { $0.id == selectedProductID }
    }

    private var canPurchaseSelectedPlan: Bool {
        selectedStoreProduct != nil && !isPurchasing
    }

    private var selectedPlanShowsTrial: Bool {
        PaywallPlanPresentation.showsTrial(on: selectedPlan)
    }

    private var purchaseButtonTitle: String {
        PaywallPlanPresentation.purchaseButtonTitle(showsTrial: selectedPlanShowsTrial)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    heroSection
                    benefitsSection
                    planSection
                    legalSection
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                purchaseSection
            }
            .carbideScreen()
            .navigationTitle(PaywallUpgradeCopy.headerTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(FitlogPalette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        trackDismissIfNeeded()
                        dismiss()
                    }
                    .accessibilityLabel("Close Premium")
                    .accessibilityHint("Returns without subscribing. Workout logging stays free.")
                        .carbideToolbarTextButton()
                }
            }
        }
        .tint(FitlogPalette.accent)
        .task {
            trackPaywallPresentationIfNeeded()
            await refreshPlans()
            trackCTAStateIfNeeded()
        }
        .task {
            for await verification in StoreKit.Transaction.updates {
                await handleStoreKitTransactionUpdate(verification)
            }
        }
        .onAppear {
            firstRunGuidance?.beginPaywallPresentation()
        }
        .onDisappear {
            firstRunGuidance?.endPaywallPresentation()
            trackDismissIfNeeded()
        }
        .sensoryFeedback(.selection, trigger: selectionTick)
        .alert("Subscription", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .alert("Access restored", isPresented: $showRestoreSuccess) {
            Button("Continue") {
                if entitlementStore.isPremium { dismiss() }
            }
        } message: {
            Text("Your premium access is active.")
        }
    }

    private var heroSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(PaywallUpgradeCopy.headerTitle)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)

            Text(PaywallUpgradeCopy.paywallSubtitle)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let triggerFeature, PremiumFeature.paywallHighlights.contains(triggerFeature) {
                Text("Includes \(triggerFeature.displayTitle).")
                    .font(.footnote)
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
        }
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var benefitsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(PremiumFeature.paywallHighlights.enumerated()), id: \.element.id) { index, feature in
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: benefitSymbol(for: feature))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FitlogPalette.accent)
                        .frame(width: 28, height: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.displayTitle)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text(feature.paywallBullet)
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 14)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(feature.displayTitle). \(feature.paywallBullet)")

                if index < PremiumFeature.paywallHighlights.count - 1 {
                    Rectangle()
                        .fill(FitlogPalette.cardBorder)
                        .frame(height: 1)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.bottom, 8)
    }

    private func benefitSymbol(for feature: PremiumFeature) -> String {
        switch feature {
        case .aiCoach:
            return "bubble.left.and.bubble.right"
        case .aiProgramGeneration:
            return "calendar"
        case .readinessTrends:
            return "heart.text.square"
        case .advancedAnalytics:
            return "chart.bar"
        default:
            return "sparkles"
        }
    }

    private var planSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(PaywallUpgradeCopy.plansHeading)
                .font(.headline)
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 20)
                .padding(.bottom, 4)

            ForEach(Array(resolvedPlans.enumerated()), id: \.element.id) { index, plan in
                planRow(plan)
                if index < resolvedPlans.count - 1 {
                    Rectangle()
                        .fill(FitlogPalette.cardBorder)
                        .frame(height: 1)
                        .accessibilityHidden(true)
                }
            }

            if showsStoreRetry {
                Text(storeFailureMessage)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                Button {
                    Task { await retryLoadStoreProducts() }
                } label: {
                    if isRetryingStoreProducts {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Retrying…")
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Label(PaywallUpgradeCopy.retryPlans, systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(FitlogPalette.ice)
                .disabled(isRetryingStoreProducts)
                .padding(.top, 12)
                .accessibilityLabel(isRetryingStoreProducts ? "Retrying loading plans" : PaywallUpgradeCopy.retryPlans)
                .accessibilityHint("Tries again to load App Store subscription products")
            }
        }
        .padding(.bottom, 8)
    }

    private var showsStoreRetry: Bool {
        PaywallPlanPresentation.shouldOfferStoreRetry(
            loadFinished: didLoadStoreProducts,
            selectedProductID: selectedProductID,
            loadedProductIDs: storeProducts.map(\.id)
        ) || (didLoadStoreProducts && storeProducts.count < SubscriptionCatalog.autoRenewableProductIDs.count)
    }

    private var storeFailureMessage: String {
        if storeProducts.isEmpty {
            return resolvedPlans.contains(where: \.usesLivePrice)
                ? PaywallUpgradeCopy.purchaseWaiting
                : PaywallUpgradeCopy.plansUnavailable
        }
        return PaywallUpgradeCopy.plansPartial
    }

    private func planRow(_ plan: PaywallResolvedPlan) -> some View {
        let selected = plan.productID == selectedProductID
        return Button {
            guard !isPurchasing else { return }
            selectedProductID = plan.productID
            selectionTick += 1
            PaywallFunnelEvents.trackPlanSelected(plan: plan.period, source: analyticsSource)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? FitlogPalette.accent : FitlogPalette.secondaryText)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(plan.title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(FitlogPalette.primaryText)
                        if plan.period == .annual {
                            Text(PaywallUpgradeCopy.bestValue)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(FitlogPalette.accent)
                        }
                    }
                    Text(plan.priceLine)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                    if let trialLine = plan.trialLine {
                        Text(trialLine)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(plan.trailingPrice)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .multilineTextAlignment(.trailing)
                    if let caption = plan.trailingCaption {
                        Text(caption)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPurchasing)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityLabel(planAccessibilityLabel(plan, selected: selected))
        .accessibilityHint(selected ? "Selected plan" : "Selects this subscription plan")
    }

    private func planAccessibilityLabel(_ plan: PaywallResolvedPlan, selected: Bool) -> String {
        var parts = [plan.title, plan.duration, plan.priceLine, plan.trailingPrice]
        if let caption = plan.trailingCaption {
            parts.append(caption)
        }
        if let trialLine = plan.trialLine {
            parts.append(trialLine)
        }
        parts.append(plan.disclosure)
        if selected {
            parts.append("Selected")
        }
        return parts.joined(separator: ", ")
    }

    private var purchaseSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await purchaseSelectedPlan() }
            } label: {
                Group {
                    if isPurchasing {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Purchasing…")
                        }
                    } else {
                        Text(purchaseButtonTitle)
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.carbideProminent)
            .disabled(!canPurchaseSelectedPlan)
            .opacity(canPurchaseSelectedPlan ? 1 : 0.55)
            .accessibilityLabel(isPurchasing ? "Purchasing" : purchaseButtonTitle)
            .accessibilityHint(
                canPurchaseSelectedPlan
                    ? "Subscribes to the selected plan with your Apple ID"
                    : "Available after App Store plans finish loading"
            )

            Button {
                trackDismissIfNeeded()
                dismiss()
            } label: {
                Text(PaywallUpgradeCopy.paywallNotNow)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .frame(maxWidth: .infinity)
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PaywallUpgradeCopy.paywallNotNow)
            .accessibilityHint("Returns without subscribing. Workout logging stays free.")
            .accessibilityAddTraits(.isButton)

            if selectedPlanShowsTrial {
                Text(PaywallUpgradeCopy.trialCancelAnytime)
                    .font(.footnote)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                Text(PaywallUpgradeCopy.day12Reminder)
                    .font(.footnote)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(FitlogPalette.canvas)
    }

    private var legalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Not medical advice — general fitness coaching tool only.")
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
            Text("Payment is charged to your Apple ID. Subscriptions renew automatically unless cancelled at least 24 hours before the end of the period. Manage or cancel in iOS Settings or More → Subscription.")
                .font(.caption2)
                .foregroundStyle(FitlogPalette.secondaryText)
            LegalLinksView(style: .compact)
            Button {
                Task { await restorePurchasesFromPaywall() }
            } label: {
                if entitlementStore.isRestoring {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Restoring…")
                    }
                } else {
                    Text("Restore purchases")
                }
            }
            .font(.footnote)
            .disabled(entitlementStore.isRestoring)
            .accessibilityLabel(entitlementStore.isRestoring ? "Restoring purchases" : "Restore purchases")
            .accessibilityHint("Restores an existing Apple subscription and syncs Premium access")
            .accessibilityAddTraits(.isButton)
        }
    }

    @MainActor
    private func refreshPlans() async {
        await loadStoreProducts()
        guard !Task.isCancelled else { return }
        await entitlementStore.loadOfferings()
        guard !Task.isCancelled else { return }
        let merged = PaywallPlanPresentation.mergePrices(
            storeKit: storeKitPriceInputs(),
            revenueCat: entitlementStore.paywallLivePrices()
        )
        resolvedPlans = PaywallPlanPresentation.resolvedPlans(
            livePrices: merged,
            introEligibility: entitlementStore.introEligibilityByProductID
        )
        selectedProductID = PaywallPlanPresentation.purchasableSelection(
            current: selectedProductID,
            loadedProductIDs: storeProducts.map(\.id)
        )
        didLoadStoreProducts = true
        let result = PaywallProductsLoadResult.classify(
            loadedProductIDs: storeProducts.map(\.id),
            loadFailed: storeProductsLoadFailed
        )
        lastProductsLoadResult = result
        PaywallFunnelEvents.trackProductsLoaded(result)
    }

    private func loadStoreProducts() async {
        do {
            let products = try await Product.products(for: Set(SubscriptionCatalog.autoRenewableProductIDs))
            guard !Task.isCancelled else { return }
            storeProducts = products.filter { PaywallPlanPresentation.period(for: $0.id) != nil }
            storeProductsLoadFailed = false
        } catch is CancellationError {
            return
        } catch let urlError as URLError where urlError.code == .cancelled {
            return
        } catch {
            if PaywallProductsLoadResult.shouldIgnoreInterruptedLoad(error) || Task.isCancelled {
                return
            }
            storeProducts = []
            storeProductsLoadFailed = true
        }
    }

    private func storeKitPriceInputs() -> [PaywallPriceInput] {
        storeProducts.map { product in
            PaywallPriceInput(
                productID: product.id,
                displayPrice: product.displayPrice,
                freeTrialDays: freeTrialDays(for: product)
            )
        }
    }

    private func freeTrialDays(for product: Product) -> Int? {
        guard let offer = product.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial
        else { return nil }
        let unit: PaywallPeriodUnit
        switch offer.period.unit {
        case .day:
            unit = .day
        case .week:
            unit = .week
        case .month:
            unit = .month
        case .year:
            unit = .year
        @unknown default:
            return nil
        }
        return PaywallPlanPresentation.freeTrialDays(value: offer.period.value, unit: unit)
    }

    @MainActor
    private func retryLoadStoreProducts() async {
        guard !isRetryingStoreProducts else { return }
        PaywallFunnelEvents.trackRetryTapped()
        isRetryingStoreProducts = true
        defer { isRetryingStoreProducts = false }
        await refreshPlans()
    }

    @MainActor
    private func purchaseSelectedPlan() async {
        guard !isPurchasing, let product = selectedStoreProduct else { return }
        isPurchasing = true
        if let plan = PaywallPlanPresentation.period(for: product.id) {
            checkout.begin(plan: plan)
        }
        defer {
            isPurchasing = false
            checkout.finishCheckout()
        }
        var started = PaywallAnalytics.properties(
            feature: triggerFeature,
            source: analyticsSource,
            plan: PaywallPlanPresentation.period(for: product.id)
        )
        started["product_id"] = product.id
        AnalyticsService.shared.track(.purchaseStarted, properties: started)
        do {
            let result = try await product.purchase()
            await handlePurchaseCompletion(.success(result))
        } catch {
            await handlePurchaseCompletion(.failure(error))
        }
    }

    @MainActor
    private func handlePurchaseCompletion(_ result: Result<Product.PurchaseResult, Error>) async {
        switch result {
        case .success(let purchaseResult):
            switch purchaseResult {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    trackStoreKitFreeTrialIfNeeded(transaction)
                }
                _ = await entitlementStore.syncPurchases()
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                }
                if entitlementStore.isPremium {
                    if let plan = checkout.successPlanForCompletedCheckout() {
                        trackSubscriptionPurchased(plan: plan)
                    }
                    NotificationCenter.default.post(name: .fitlogPurchaseSucceeded, object: nil)
                    dismiss()
                } else {
                    trackPurchaseFailed(code: PurchaseFailureCode.entitlementNotActive.rawValue)
                    NotificationCenter.default.post(name: .fitlogPurchaseFailed, object: nil)
                    alertMessage = entitlementStore.lastErrorMessage
                        ?? "Purchase completed but Premium is not active yet. Use Restore purchases, or contact support with your App User ID."
                }
            case .userCancelled:
                AnalyticsService.shared.track(.purchaseCancelled, properties: sourcedProperties())
            case .pending:
                checkout.markPending()
                PaywallFunnelEvents.trackPurchasePending(
                    source: analyticsSource,
                    plan: selectedPlan?.period
                )
                alertMessage = "Your purchase is pending approval. Premium will unlock after Apple confirms the transaction."
            @unknown default:
                break
            }
        case .failure(let error):
            var props = AnalyticsPrivacy.purchaseFailureProperties(for: error)
            if let analyticsSource {
                props["source"] = analyticsSource
            }
            AnalyticsService.shared.track(.purchaseFailed, properties: props)
            NotificationCenter.default.post(name: .fitlogPurchaseFailed, object: nil)
            alertMessage = error.localizedDescription
        }
    }

    @MainActor
    private func restorePurchasesFromPaywall() async {
        let restored = await entitlementStore.restorePurchases()
        if restored {
            showRestoreSuccess = true
            NotificationCenter.default.post(name: .fitlogPurchaseSucceeded, object: nil)
            AnalyticsService.shared.track(.restoreCompleted, properties: ["source": "paywall"])
        } else if let msg = entitlementStore.lastErrorMessage {
            alertMessage = msg
            AnalyticsService.shared.track(.restoreFailed, properties: ["source": "paywall", "reason": msg])
        } else {
            alertMessage = "No active subscription found for this Apple ID."
            AnalyticsService.shared.track(.restoreFailed, properties: ["source": "paywall", "reason": "no_active_subscription"])
        }
    }

    @MainActor
    private func handleStoreKitTransactionUpdate(_ verification: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let transaction) = verification else { return }
        trackStoreKitFreeTrialIfNeeded(transaction)
        let wasPremium = entitlementStore.isPremium
        _ = await entitlementStore.syncPurchases()
        await transaction.finish()
        if !wasPremium && entitlementStore.isPremium {
            if let plan = checkout.successPlanForPendingUpdate(transactionProductID: transaction.productID) {
                trackSubscriptionPurchased(plan: plan)
            }
            NotificationCenter.default.post(name: .fitlogPurchaseSucceeded, object: nil)
            dismiss()
        }
    }

    private func trackPaywallPresentationIfNeeded() {
        guard !didTrackPaywallPresentation else { return }
        didTrackPaywallPresentation = true
        PaywallAnalytics.notePresentation(source: analyticsSource)
        let props = sourcedProperties()
        AnalyticsService.shared.track(.paywallShown, properties: props)
        AnalyticsService.shared.trackPaywallViewed(
            feature: triggerFeature?.rawValue ?? "unknown",
            source: props["source"],
            presentationID: paywallPresentationID
        )
    }

    private func trackSubscriptionPurchased(plan: PaywallBillingPeriod) {
        let props = PaywallAnalytics.properties(
            feature: triggerFeature,
            source: analyticsSource,
            plan: plan
        )
        AnalyticsService.shared.track(.purchaseCompleted, properties: props)
        AnalyticsService.shared.track(.subscriptionPurchased, properties: props)
    }

    private func trackPurchaseFailed(code: String) {
        var props = ["code": code]
        if let analyticsSource {
            props["source"] = analyticsSource
        }
        AnalyticsService.shared.track(.purchaseFailed, properties: props)
    }

    private func sourcedProperties() -> [String: String] {
        PaywallAnalytics.properties(feature: triggerFeature, source: analyticsSource, plan: selectedPlan?.period)
    }

    private func trackCTAStateIfNeeded() {
        guard !didTrackCTAState else { return }
        didTrackCTAState = true
        PaywallFunnelEvents.trackCTAState(
            enabled: canPurchaseSelectedPlan,
            plan: selectedPlan?.period,
            trialShown: selectedPlanShowsTrial
        )
    }

    /// Free-trial offer on a verified StoreKit transaction. RevenueCat's entitlement
    /// update uses the same local dedupe key, so the two hooks count as one trial.
    private func trackStoreKitFreeTrialIfNeeded(_ transaction: StoreKit.Transaction) {
        guard transaction.revocationDate == nil else { return }
        guard transaction.offer?.paymentMode == .freeTrial else { return }
        let observation = TrialStartDetector.makeObservation(
            productID: transaction.productID,
            startedAt: transaction.purchaseDate,
            channel: .storeKit
        )
        AnalyticsService.shared.trackTrialStarted(observation, source: analyticsSource)
    }

    private func trackDismissIfNeeded() {
        guard !didTrackDismiss else { return }
        didTrackDismiss = true
        AnalyticsService.shared.track(
            .paywallDismissed,
            properties: PaywallFunnelEvents.dismissProperties(
                base: sourcedProperties(),
                productsLoaded: lastProductsLoadResult,
                ctaEnabled: canPurchaseSelectedPlan
            )
        )
        if !entitlementStore.isPremium {
            ReviewPromptSuppressionRecorder.recordPaywallDismissedWithoutPurchase()
            NotificationCenter.default.post(name: .fitlogPaywallDismissedWithoutPurchase, object: nil)
        }
        onDismiss?()
    }
}

#Preview("Paywall") {
    PaywallView(triggerFeature: .aiCoach, analyticsSource: PaywallSource.homeHeader.rawValue)
        .environment(EntitlementStore())
}

#Preview("Paywall Dark") {
    PaywallView(triggerFeature: .aiCoach, analyticsSource: PaywallSource.homeCard.rawValue)
        .environment(EntitlementStore())
        .preferredColorScheme(.dark)
}

#Preview("Paywall iPad", traits: .fixedLayout(width: 834, height: 1194)) {
    PaywallView(triggerFeature: .readinessTrends, analyticsSource: PaywallSource.readinessDetail.rawValue)
        .environment(EntitlementStore())
}
