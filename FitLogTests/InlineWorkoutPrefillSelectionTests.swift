//
//  InlineWorkoutPrefillSelectionTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct InlineWorkoutPrefillSelectionTests {
    @Test func decliningRepsSession_matchesEachUpcomingSetIndex() {
        let prior = [
            makeSet(weight: 225, reps: 10, secondsFromNow: 30),
            makeSet(weight: 225, reps: 9, secondsFromNow: 20),
            makeSet(weight: 225, reps: 8, secondsFromNow: 10),
        ]

        let set1 = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 0,
            priorSessionSets: prior
        )
        let set2 = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 1,
            priorSessionSets: prior
        )
        let set3 = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 2,
            priorSessionSets: prior
        )
        let set4 = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 3,
            priorSessionSets: prior
        )

        #expect(set1?.weight == 225)
        #expect(set1?.reps == 10)
        #expect(set2?.weight == 225)
        #expect(set2?.reps == 9)
        #expect(set3?.weight == 225)
        #expect(set3?.reps == 8)
        #expect(set4?.weight == 225)
        #expect(set4?.reps == 8)
    }

    @Test func latestTimestampDoesNotWinOverMatchingIndex() {
        let prior = [
            makeSet(weight: 225, reps: 10, secondsFromNow: 1),
            makeSet(weight: 225, reps: 8, secondsFromNow: 90),
        ]

        let set1 = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 0,
            priorSessionSets: prior
        )
        #expect(set1?.reps == 10)
    }

    @Test func emptyPriorSession_returnsNil() {
        #expect(
            InlineWorkoutPrefillSelection.priorSet(
                upcomingSetIndex: 0,
                priorSessionSets: []
            ) == nil
        )
    }

    @Test func warmupRows_alignWithPriorWarmupsNotWorkingSets() {
        let prior = [
            makeSet(weight: 45, reps: 10, secondsFromNow: 1, type: .warmup),
            makeSet(weight: 225, reps: 10, secondsFromNow: 2),
            makeSet(weight: 225, reps: 9, secondsFromNow: 3),
        ]

        let firstWorking = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 0,
            priorSessionSets: prior,
            currentSets: [],
            upcomingSetType: .working
        )
        #expect(firstWorking?.weight == 225)
        #expect(firstWorking?.reps == 10)
        #expect(firstWorking?.setType == .working)

        let firstWarmup = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 0,
            priorSessionSets: prior,
            currentSets: [],
            upcomingSetType: .warmup
        )
        #expect(firstWarmup?.weight == 45)
        #expect(firstWarmup?.reps == 10)
        #expect(firstWarmup?.setType == .warmup)

        let secondWorking = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 1,
            priorSessionSets: prior,
            currentSets: [makeSet(weight: 225, reps: 10, secondsFromNow: 4)],
            upcomingSetType: .working
        )
        #expect(secondWorking?.reps == 9)
    }

    @Test func extraWorkingSet_fallsBackToLastPriorWorkingSet() {
        let prior = [
            makeSet(weight: 45, reps: 8, secondsFromNow: 1, type: .warmup),
            makeSet(weight: 225, reps: 10, secondsFromNow: 2),
            makeSet(weight: 225, reps: 8, secondsFromNow: 3),
        ]
        let current = [
            makeSet(weight: 225, reps: 10, secondsFromNow: 4),
            makeSet(weight: 225, reps: 8, secondsFromNow: 5),
        ]

        let extra = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 2,
            priorSessionSets: prior,
            currentSets: current,
            upcomingSetType: .working
        )
        #expect(extra?.weight == 225)
        #expect(extra?.reps == 8)
        #expect(extra?.setType == .working)
    }

    @Test func cardioEntries_areIgnoredWhenMatchingIndex() {
        let prior = [
            makeSet(weight: 0, reps: 0, secondsFromNow: 1, type: .steadyState),
            makeSet(weight: 185, reps: 8, secondsFromNow: 2),
            makeSet(weight: 185, reps: 7, secondsFromNow: 3),
        ]

        let set1 = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 0,
            priorSessionSets: prior
        )
        #expect(set1?.weight == 185)
        #expect(set1?.reps == 8)
    }

    @Test func upcomingWorkingSet_skipsLeadingWarmupToMatchPrevColumn() {
        let prior = [
            makeSet(weight: 45, reps: 10, secondsFromNow: 1, type: .warmup),
            makeSet(weight: 135, reps: 8, secondsFromNow: 2),
            makeSet(weight: 135, reps: 7, secondsFromNow: 3),
        ]

        let set1 = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 0,
            priorSessionSets: prior,
            currentSets: [],
            upcomingSetType: .working
        )
        #expect(set1?.weight == 135)
        #expect(set1?.reps == 8)
        #expect(set1?.setType == .working)
    }

    @Test func upcomingWarmup_usesPreviousWarmupSlot() {
        let prior = [
            makeSet(weight: 65, reps: 8, secondsFromNow: 1, type: .warmup),
            makeSet(weight: 185, reps: 5, secondsFromNow: 2),
        ]

        let warmup = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 0,
            priorSessionSets: prior,
            currentSets: [],
            upcomingSetType: .warmup
        )
        #expect(warmup?.weight == 65)
        #expect(warmup?.reps == 8)
    }

    @Test func afterLoggingWarmup_nextWorkingSetUsesFirstPriorWorkingSet() {
        let priorWarmup = makeSet(weight: 45, reps: 10, secondsFromNow: 1, type: .warmup)
        let priorWorking = makeSet(weight: 135, reps: 8, secondsFromNow: 2)
        let loggedWarmup = makeSet(weight: 45, reps: 10, secondsFromNow: 3, type: .warmup)

        let next = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 1,
            priorSessionSets: [priorWarmup, priorWorking],
            currentSets: [loggedWarmup],
            upcomingSetType: .working
        )
        #expect(next?.weight == 135)
        #expect(next?.reps == 8)
    }

    @Test func extraWorkingSets_fallBackToLastPriorWorkingSet() {
        let prior = [
            makeSet(weight: 45, reps: 10, secondsFromNow: 1, type: .warmup),
            makeSet(weight: 225, reps: 5, secondsFromNow: 2),
            makeSet(weight: 225, reps: 4, secondsFromNow: 3),
        ]
        let current = [
            makeSet(weight: 225, reps: 5, secondsFromNow: 4),
            makeSet(weight: 225, reps: 4, secondsFromNow: 5),
        ]

        let extra = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: 2,
            priorSessionSets: prior,
            currentSets: current,
            upcomingSetType: .working
        )
        #expect(extra?.weight == 225)
        #expect(extra?.reps == 4)
    }

    private func makeSet(
        weight: Double,
        reps: Int,
        secondsFromNow: TimeInterval,
        type: ExerciseSetType = .working
    ) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: weight,
            reps: reps,
            restTime: 90,
            timestamp: Date(timeIntervalSince1970: 1_700_000_000 + secondsFromNow),
            setType: type
        )
    }
}
