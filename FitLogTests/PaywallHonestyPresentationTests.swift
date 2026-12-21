//
//  PaywallHonestyPresentationTests.swift
//  FitLogTests
//
//  Honest paywall copy: no CSV Pro perk, trial CTA, and Day-12 reminder lines.
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct PaywallHonestyPresentationTests {

    @Test func paywallHighlights_areRealProFeaturesAndNeverPitchCSV() {
        let highlights = PremiumFeature.paywallHighlights
        #expect((3...4).contains(highlights.count))
        #expect(!highlights.contains(.dataExport))
        #expect(highlights == [.aiCoach, .aiProgramGeneration, .readinessTrends, .advancedAnalytics])

        for line in PremiumFeature.paywallHighlights.map(\.paywallBullet) + PaywallUpgradeCopy.userFacingLines {
            #expect(!line.localizedCaseInsensitiveContains("csv"))
        }
        #expect(!PremiumFeature.dataExport.paywallBullet.localizedCaseInsensitiveContains("csv"))
        #expect(PremiumFeature.unlimitedHistory.paywallBullet.contains("heatmap"))
    }

    @Test func fallbackPlans_keepListPricesAndRightAlignedBreakdown() {
        let plans = PaywallPlanPresentation.resolvedPlans(livePrices: [])
        #expect(plans.map(\.period) == [.annual, .monthly])
        #expect(PaywallPlanPresentation.defaultProductID == RevenueCatConfig.annualProductID)
        #expect(plans[0].priceLine == "$49.99/yr")
        #expect(plans[0].trailingPrice == "$4.17/mo")
        #expect(plans[0].trailingCaption == "Save $21.89")
        #expect(plans[1].priceLine == "$5.99/mo")
        #expect(plans[1].trailingPrice == "$5.99/mo")
        #expect(plans[1].trailingCaption == nil)
        #expect(plans.allSatisfy { !PaywallUpgradeCopy.mentionsLifetime($0.priceLine) })
        #expect(plans.allSatisfy { $0.productID != RevenueCatConfig.lifetimeProductID })
    }

    @Test func trialEligibleCTA_startsFourteenDayTrialWithDay12Copy() {
        let annual = PaywallPlanPresentation.resolvedPlans(livePrices: []).first
        #expect(PaywallPlanPresentation.showsTrial(on: annual))
        #expect(PaywallPlanPresentation.purchaseButtonTitle(showsTrial: true) == "Start 14-day free trial")
        #expect(PaywallUpgradeCopy.startTrialButton == "Start 14-day free trial")
        #expect(PaywallUpgradeCopy.trialCancelAnytime == "14-day free trial — cancel anytime")
        #expect(PaywallUpgradeCopy.day12Reminder == "We'll remind you on Day 12 before you're charged")
        #expect(PaywallUpgradeCopy.userFacingLines.contains(PaywallUpgradeCopy.startTrialButton))
        #expect(PaywallUpgradeCopy.userFacingLines.contains(PaywallUpgradeCopy.trialCancelAnytime))
        #expect(PaywallUpgradeCopy.userFacingLines.contains(PaywallUpgradeCopy.day12Reminder))
    }

    @Test func ineligibleIntro_usesSubscribeFallbackAndHidesTrialDisclosure() {
        let plans = PaywallPlanPresentation.resolvedPlans(
            livePrices: [
                PaywallPriceInput(
                    productID: RevenueCatConfig.annualProductID,
                    displayPrice: "$49.99",
                    freeTrialDays: 14
                ),
                PaywallPriceInput(
                    productID: RevenueCatConfig.monthlyProductID,
                    displayPrice: "$5.99",
                    freeTrialDays: 14
                )
            ],
            introEligibility: [
                RevenueCatConfig.annualProductID: false,
                RevenueCatConfig.monthlyProductID: false
            ]
        )
        #expect(plans[0].trialLine == nil)
        #expect(plans[1].trialLine == nil)
        #expect(!PaywallPlanPresentation.showsTrial(on: plans[0]))
        #expect(PaywallPlanPresentation.purchaseButtonTitle(showsTrial: false) == "Subscribe")
        #expect(plans[0].priceLine == "$49.99/yr")
        #expect(plans[1].priceLine == "$5.99/mo")
    }

    @Test func liveAnnualPrice_keepsMonthlyEquivalentAndSavings() {
        let plans = PaywallPlanPresentation.resolvedPlans(
            livePrices: [
                PaywallPriceInput(
                    productID: RevenueCatConfig.annualProductID,
                    displayPrice: "$49.99",
                    freeTrialDays: 14
                ),
                PaywallPriceInput(
                    productID: RevenueCatConfig.monthlyProductID,
                    displayPrice: "$5.99",
                    freeTrialDays: 14
                )
            ]
        )
        #expect(plans[0].trailingPrice == "$4.17/mo")
        #expect(plans[0].trailingCaption == "Save $21.89")
        #expect(plans[0].trialLine == "14-day free trial")
    }

    @Test func liveAnnualWithoutALiveMonthlyPrice_doesNotSaveAgainstTheFallback() {
        let plans = PaywallPlanPresentation.resolvedPlans(livePrices: [
            PaywallPriceInput(
                productID: RevenueCatConfig.annualProductID,
                displayPrice: "$44.99",
                freeTrialDays: 14
            )
        ])
        #expect(plans[0].usesLivePrice)
        #expect(plans[0].priceLine == "$44.99/yr")
        #expect(plans[0].trailingPrice == "$3.75/mo")
        #expect(plans[0].trailingCaption == PaywallUpgradeCopy.bestValue)
        #expect(plans[1].usesLivePrice == false)
        #expect(plans[1].priceLine == "$5.99/mo")
    }

    @Test func localizedStorePrices_keepCommaDecimalsAndTrailingCurrency() {
        expectAmount("49,99 €", 49.99)
        expectAmount("$1,234.56", 1_234.56)
        expectAmount("1.234,56 €", 1_234.56)
        expectAmount("$49.99/yr", 49.99)
        #expect(PaywallPlanPresentation.monthlyEquivalent(fromAnnualPriceLine: "49,99 €") == "4,17 €/mo")
        #expect(PaywallPlanPresentation.monthlyEquivalent(fromAnnualPriceLine: "$49.99/yr") == "$4.17/mo")
        expectAmount("14.990", 14.99)
        expectAmount("14,990", 14.99)
        #expect(PaywallPlanPresentation.monthlyEquivalent(fromAnnualPriceLine: "14.990") == "1.25/mo")
    }

    @Test func fallbackAnnual_usesTheLiveMonthlyPriceWhenCurrenciesMatch() {
        let plans = PaywallPlanPresentation.resolvedPlans(livePrices: [
            PaywallPriceInput(
                productID: RevenueCatConfig.monthlyProductID,
                displayPrice: "$7.99",
                freeTrialDays: 14
            )
        ])
        #expect(plans[0].usesLivePrice == false)
        #expect(plans[0].priceLine == "$49.99/yr")
        #expect(plans[1].priceLine == "$7.99/mo")
        #expect(plans[0].trailingCaption == "Save $45.89")
    }

    @Test func fallbackAnnual_doesNotMixADifferentMonthlyCurrency() {
        let plans = PaywallPlanPresentation.resolvedPlans(livePrices: [
            PaywallPriceInput(
                productID: RevenueCatConfig.monthlyProductID,
                displayPrice: "€6.99",
                freeTrialDays: 14
            )
        ])
        #expect(plans[1].priceLine == "€6.99/mo")
        #expect(plans[0].trailingCaption == PaywallUpgradeCopy.bestValue)
    }

    private func expectAmount(_ text: String, _ amount: Double) {
        let parsed = PaywallPlanPresentation.parsePrice(text)
        #expect(parsed != nil)
        #expect(abs((parsed?.amount ?? 0) - amount) < 0.001)
    }
}
