//
//  FirstRunOnboardingTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct FirstRunOnboardingTests {

    @Test @MainActor func resetFirstRunExperience_clearsOnboardingAndGuidance() {
        let suite = UserDefaults(suiteName: "fitlog.tests.first-run.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.markOnboardingComplete()
        prefs.gettingStartedChecklistDismissed = true
        prefs.gettingStartedStartedWorkout = true
        prefs.gettingStartedRestStepCompleted = true
        prefs.dismissFirstRunTip(.startFirstWorkout)
        prefs.hasLoggedFirstWorkout = true
        prefs.dismissedCoachUpgradeCard = true
        prefs.snoozeCoachUpgradeCard()
        prefs.recordAppStoreReviewPrompt(at: Date(timeIntervalSince1970: 1_700_000_000))
        _ = prefs.registerFirstPersonalRecordIfNeeded(personalRecordCount: 1)
        prefs.recordPurchaseFailure()

        prefs.resetFirstRunExperience()

        #expect(!prefs.hasCompletedOnboarding)
        #expect(!prefs.gettingStartedChecklistDismissed)
        #expect(!prefs.gettingStartedStartedWorkout)
        #expect(!prefs.gettingStartedRestStepCompleted)
        #expect(prefs.dismissedFirstRunTipIDs.isEmpty)
        #expect(!prefs.hasLoggedFirstWorkout)
        #expect(!prefs.dismissedCoachUpgradeCard)
        #expect(prefs.coachUpgradeCardSnoozedUntil == nil)
        #expect(prefs.lastAppStoreReviewPromptAt == nil)
        #expect(!prefs.hasLoggedPersonalRecord)
        #expect(!prefs.hasUnresolvedPurchaseFailure)
        #expect(prefs.appStoreReviewPromptHistory().isEmpty)
        #expect(prefs.lastUserVisibleErrorAt == nil)
        #expect(prefs.lastPaywallDismissedWithoutPurchaseAt == nil)
        #expect(prefs.lastCrashDetectedAt == nil)
    }

    @Test @MainActor func applyUITestDefaults_skipsOnboardingAndGuidance() {
        let suite = UserDefaults(suiteName: "fitlog.tests.uitest.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.applyUITestDefaults()
        #expect(prefs.hasCompletedOnboarding)
        #expect(prefs.gettingStartedChecklistDismissed)
        #expect(prefs.dismissedFirstRunTipIDs.contains(FirstRunTipID.homeTab.rawValue))
    }

    @Test @MainActor func prepareForUITestReviewProbe_isEligibleAndClearsCooldown() {
        let suite = UserDefaults(suiteName: "fitlog.tests.review-probe.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.recordAppStoreReviewPrompt(at: Date(timeIntervalSince1970: 1_700_000_000))
        _ = prefs.registerFirstPersonalRecordIfNeeded(personalRecordCount: 1)
        prefs.recordPurchaseFailure()

        prefs.prepareForUITestReviewProbe()

        #expect(prefs.lastAppStoreReviewPromptAt == nil)
        #expect(!prefs.hasLoggedPersonalRecord)
        #expect(!prefs.hasUnresolvedPurchaseFailure)
        #expect(prefs.appStoreReviewPromptHistory().isEmpty)
        #expect(prefs.appLaunchCount >= 2)
        #expect(!prefs.isFirstLaunch)
    }

    @Test func onboardingCopy_dropsDefinitionalWelcomeLanguage() {
        #expect(OnboardingCopy.welcomeHeadline == "Know what to train today")
        #expect(OnboardingCopy.getStarted == "Get started")
        #expect(OnboardingCopy.logWorkoutTitle == "Log a workout")
        #expect(OnboardingCopy.switchingAppsTitle == "Switching from Hevy, Strong, Fitbod…?")
        #expect(OnboardingCopy.achesTitle == "Any nagging aches?")
        #expect(OnboardingCopy.day1StartNow == "Start Now")
        #expect(!OnboardingCopy.welcomeHeadline.contains("A workout is a session"))
        #expect(!OnboardingCopy.benefitPlanDetail.contains("A workout is a session"))
        #expect(OfflineFirstConfidencePresentation.isVisible(on: .onboardingWelcome))
        #expect(
            OfflineFirstConfidencePresentation.onboardingFooter
                .localizedCaseInsensitiveContains("offline")
        )
    }
}
