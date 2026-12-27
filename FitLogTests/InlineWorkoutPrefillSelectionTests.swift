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
