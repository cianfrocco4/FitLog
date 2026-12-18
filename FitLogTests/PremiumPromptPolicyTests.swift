//
//  PremiumPromptPolicyTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct PremiumPromptPolicyTests {

    @Test func postWorkout_requiresThreeCompletionsAndOnceEver() {
        #expect(
            !PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
                isPremium: false,
                hasSeen: false,
                completedCount: 2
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
