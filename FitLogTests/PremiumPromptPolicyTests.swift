//
//  PremiumPromptPolicyTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

private func eligibleReviewContext(
    completedSessionCount: Int,
    personalRecordCount: Int = 0,
    isPaywallPresented: Bool = false
) -> AppStoreReviewPromptContext {
    AppStoreReviewPromptContext(
        completedSessionCount: completedSessionCount,
        personalRecordCount: personalRecordCount,
        isFirstLaunch: false,
        isOnboarding: false,
        isPaywallPresented: isPaywallPresented,
        hasFailedPurchase: false,
        isWorkoutInProgress: false,
        lastPromptAt: nil,
        lastUserVisibleErrorAt: nil,
        lastPaywallDismissedAt: nil,
        lastCrashDetectedAt: nil,
        promptHistory: [],
        now: Date(timeIntervalSince1970: 1_700_000_000)
    )
}

struct PremiumPromptPolicyTests {

    @Test func postWorkout_requiresOneCompletionAndOnceEver() {
        #expect(PremiumPromptPolicy.postWorkoutMinimumCompletedSessions == 1)
        #expect(
            !PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
                isPremium: false,
                hasSeen: false,
                completedCount: 0
            )
        )
        #expect(
            PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
                isPremium: false,
                hasSeen: false,
                completedCount: 1
            )
        )
        #expect(
            PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
                isPremium: false,
                hasSeen: false,
                completedCount: 3
            )
        )
        #expect(
            !PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
                isPremium: false,
                hasSeen: true,
                completedCount: 10
            )
        )
        #expect(
            !PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
                isPremium: true,
                hasSeen: false,
                completedCount: 10
            )
        )
    }

    @Test func postWorkout_viewInHistoryAndDoneShareOneTimePaywall() {
        #expect(WorkoutCompletionNavigation.shouldOfferPostWorkoutPaywall(after: .done))
        #expect(WorkoutCompletionNavigation.shouldOfferPostWorkoutPaywall(after: .viewInHistory))
        #expect(!WorkoutCompletionNavigation.shouldOfferPostWorkoutPaywall(after: .askCoach))

        let firstWorkoutNeedsPaywall = PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
            isPremium: false,
            hasSeen: false,
            completedCount: 1
        )
        #expect(firstWorkoutNeedsPaywall)
        #expect(
            AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: false,
                isPremium: false,
                hasSeenPostWorkoutPaywall: false,
                completedSessionCount: 1
            )
        )

        let alreadySeen = PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
            isPremium: false,
            hasSeen: true,
            completedCount: 4
        )
        #expect(!alreadySeen)
    }

    @Test func postWorkoutPaywall_isMutuallyExclusiveWithReviewOnSameCompletion() {
        let paywallPending = AppStoreReviewPromptPolicy.blocksForPaywall(
            paywallPresented: false,
            isPremium: false,
            hasSeenPostWorkoutPaywall: false,
            completedSessionCount: 3
        )
        #expect(paywallPending)

        let blocked = eligibleReviewContext(
            completedSessionCount: 3,
            isPaywallPresented: paywallPending
        )
        #expect(!AppStoreReviewPromptPolicy.isEligible(blocked))
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: blocked) == .paywall)

        let afterPaywallSeen = AppStoreReviewPromptPolicy.blocksForPaywall(
            paywallPresented: false,
            isPremium: false,
            hasSeenPostWorkoutPaywall: true,
            completedSessionCount: 3
        )
        #expect(!afterPaywallSeen)
        let thirdWorkout = eligibleReviewContext(completedSessionCount: 3)
        #expect(AppStoreReviewPromptPolicy.trigger(for: thirdWorkout) == .completedSession)
    }

    @Test func upgradeUser_workoutThreePaywallDoesNotPermanentlyBlockWorkoutFourReview() {
        // User completed 1–2 workouts before this build, so the one-time paywall
        // still lands on workout #3. Review stays off that completion.
        #expect(
            PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
                isPremium: false,
                hasSeen: false,
                completedCount: 3
            )
        )
        #expect(
            AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: false,
                isPremium: false,
                hasSeenPostWorkoutPaywall: false,
                completedSessionCount: 3
            )
        )

        // Next eligible completion after the paywall was seen can request a review.
        #expect(
            !PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
                isPremium: false,
                hasSeen: true,
                completedCount: 4
            )
        )
        #expect(
            !AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: false,
                isPremium: false,
                hasSeenPostWorkoutPaywall: true,
                completedSessionCount: 4
            )
        )
        let fourthWorkout = eligibleReviewContext(completedSessionCount: 4)
        #expect(AppStoreReviewPromptPolicy.trigger(for: fourthWorkout) == .completedSession)

        let prAfterPaywall = eligibleReviewContext(
            completedSessionCount: 4,
            personalRecordCount: 1
        )
        #expect(AppStoreReviewPromptPolicy.trigger(for: prAfterPaywall) == .personalRecord)
    }

    @Test func homeCard_hiddenWhenPremiumDismissedOrSnoozed() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(
            !PremiumPromptPolicy.shouldShowHomePremiumCard(
                isPremium: false,
                dismissed: false,
                snoozeUntil: nil,
                completedSessionCount: 0,
                now: now
            )
        )
        #expect(
            PremiumPromptPolicy.shouldShowHomePremiumCard(
                isPremium: false,
                dismissed: false,
                snoozeUntil: nil,
                completedSessionCount: 1,
                now: now
            )
        )
        #expect(
            !PremiumPromptPolicy.shouldShowHomePremiumCard(
                isPremium: true,
                dismissed: false,
                snoozeUntil: nil,
                completedSessionCount: 1,
                now: now
            )
        )
        #expect(
            !PremiumPromptPolicy.shouldShowHomePremiumCard(
                isPremium: false,
                dismissed: true,
                snoozeUntil: nil,
                completedSessionCount: 1,
                now: now
            )
        )
        #expect(
            !PremiumPromptPolicy.shouldShowHomePremiumCard(
                isPremium: false,
                dismissed: false,
                snoozeUntil: now.addingTimeInterval(3600),
                completedSessionCount: 1,
                now: now
            )
        )
        #expect(
            PremiumPromptPolicy.shouldShowHomePremiumCard(
                isPremium: false,
                dismissed: false,
                snoozeUntil: now.addingTimeInterval(-60),
                completedSessionCount: 1,
                now: now
            )
        )
    }

    @Test func homeCardSnoozeDeadline_isFourteenDaysAhead() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let deadline = PremiumPromptPolicy.homeCardSnoozeDeadline(from: now)
        let days = Calendar.current.dateComponents([.day], from: now, to: deadline).day
        #expect(days == PremiumPromptPolicy.homeCardSnoozeDays)
    }

    @Test func coachUpgradeCard_hidesForPremiumDismissAndActiveSnooze() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(!PremiumPromptPolicy.shouldShowCoachUpgradeCard(
            isPremium: true,
            dismissed: false,
            snoozedUntil: nil,
            now: now
        ))
        #expect(!PremiumPromptPolicy.shouldShowCoachUpgradeCard(
            isPremium: false,
            dismissed: true,
            snoozedUntil: nil,
            now: now
        ))
        #expect(!PremiumPromptPolicy.shouldShowCoachUpgradeCard(
            isPremium: false,
            dismissed: false,
            snoozedUntil: now.addingTimeInterval(60),
            now: now
        ))
        #expect(PremiumPromptPolicy.shouldShowCoachUpgradeCard(
            isPremium: false,
            dismissed: false,
            snoozedUntil: now.addingTimeInterval(-60),
            now: now
        ))
    }
}
