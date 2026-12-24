//
//  FirstRunOnboardingTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct FirstRunOnboardingTests {

    @Test @MainActor func resetFirstRunExperience_clearsOnboardingAndSpotlight() {
        let suite = UserDefaults(suiteName: "fitlog.tests.first-run.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.markOnboardingComplete()
        prefs.markSpotlightTourCompleted()
        prefs.coachMarkHomeDismissed = true
        prefs.hasLoggedFirstWorkout = true
        prefs.dismissedCoachUpgradeCard = true
        prefs.snoozeCoachUpgradeCard()
        prefs.recordAppStoreReviewPrompt(at: Date(timeIntervalSince1970: 1_700_000_000))
        _ = prefs.registerFirstPersonalRecordIfNeeded(personalRecordCount: 1)
        prefs.recordPurchaseFailure()

        prefs.resetFirstRunExperience()

        #expect(!prefs.hasCompletedOnboarding)
        #expect(!prefs.spotlightTourCompleted)
        #expect(!prefs.coachMarkHomeDismissed)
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

    @Test @MainActor func applyUITestDefaults_skipsOnboardingAndSpotlight() {
        let suite = UserDefaults(suiteName: "fitlog.tests.uitest.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.applyUITestDefaults()
        #expect(prefs.hasCompletedOnboarding)
        #expect(prefs.spotlightTourCompleted)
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

    @Test @MainActor func spotlightTour_startsQueuedExploreAndCompletes() {
        let tour = SpotlightTourController()
        tour.queue(.explore)
        #expect(tour.hasQueuedTour)
        tour.startIfQueued(
            alreadyCompleted: false,
            hasProgram: false,
            hasWorkouts: false,
            workoutInProgress: false
        )
        #expect(tour.isActive)
        #expect(tour.currentStep?.target == .firstRunHero)
        #expect(!tour.isLastStep)
        tour.advance()
        tour.advance()
        #expect(tour.isLastStep)
        tour.advance()
        #expect(!tour.isActive)
        #expect(!tour.hasQueuedTour)
    }

    @Test @MainActor func spotlightTour_programQueueFallsBackToExploreWithoutContent() {
        let tour = SpotlightTourController()
        tour.queue(.afterProgram)
        tour.startIfQueued(
            alreadyCompleted: false,
            hasProgram: false,
            hasWorkouts: false,
            workoutInProgress: false
        )
        #expect(tour.currentStep?.target == .firstRunHero)
    }

    @Test @MainActor func spotlightTour_doesNotStartWhenAlreadyCompleted() {
        let tour = SpotlightTourController()
        tour.queue(.explore)
        tour.startIfQueued(
            alreadyCompleted: true,
            hasProgram: false,
            hasWorkouts: false,
            workoutInProgress: false
        )
        #expect(!tour.isActive)
        #expect(!tour.hasQueuedTour)
    }

    @Test @MainActor func spotlightTour_dropsQueueWhenAlreadyCompletedEvenDuringWorkout() {
        let tour = SpotlightTourController()
        tour.queue(.explore)
        tour.startIfQueued(
            alreadyCompleted: true,
            hasProgram: false,
            hasWorkouts: false,
            workoutInProgress: true
        )
        #expect(!tour.isActive)
        #expect(!tour.hasQueuedTour)
    }

    @Test @MainActor func spotlightTour_keepsQueueWhenWorkoutInProgressThenStartsLater() {
        let tour = SpotlightTourController()
        tour.queue(.afterWorkout)
        tour.startIfQueued(
            alreadyCompleted: false,
            hasProgram: false,
            hasWorkouts: true,
            workoutInProgress: true
        )
        #expect(!tour.isActive)
        #expect(tour.hasQueuedTour)

        tour.startIfQueued(
            alreadyCompleted: false,
            hasProgram: false,
            hasWorkouts: true,
            workoutInProgress: false
        )
        #expect(tour.isActive)
        #expect(!tour.hasQueuedTour)
        #expect(tour.currentStep?.target == .workoutsList)
    }

    @Test func catalog_hasThreeStepsPerKind() {
        #expect(SpotlightTourCatalog.steps(for: .explore).count == 3)
        #expect(SpotlightTourCatalog.steps(for: .afterProgram).count == 3)
        #expect(SpotlightTourCatalog.steps(for: .afterWorkout).count == 3)
    }

    @Test func catalog_exploreCopyIsValueFirst() {
        let hero = SpotlightTourCatalog.steps(for: .explore).first
        #expect(hero?.title == "Create something to train")
        #expect(hero?.body == OnboardingCopy.exploreTourBody)
        #expect(hero?.body.contains("A workout is a session") == false)
        #expect(SpotlightTourCatalog.steps(for: .afterProgram).contains { $0.title == "Change your week in Plan" })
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
