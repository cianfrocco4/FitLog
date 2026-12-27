//
//  ActiveWorkoutExerciseHistoryPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutExerciseHistoryPresentationTests {
    @Test func rangeAndAllTime_areNotTheSameListWhenHistoryIsOlderThan30Days() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let recent = makeSession(
            name: "Upper A",
            ended: now.addingTimeInterval(-2 * 86400)
        )
        let old = makeSession(
            name: "Upper A",
            ended: now.addingTimeInterval(-45 * 86400)
        )

        let lists = ActiveWorkoutExerciseHistoryPresentation.lists(
            from: [recent, old],
            now: now
        )

        #expect(lists.rangeSessions.map(\.id) == [recent.id])
        #expect(Set(lists.allSessionsSorted.map(\.id)) == Set([recent.id, old.id]))
        #expect(lists.rangeSessions.count != lists.allSessionsSorted.count)
    }

    private func makeSession(name: String, ended: Date) -> WorkoutSession {
        WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: name, exercises: []),
            startTime: ended.addingTimeInterval(-3600),
            endTime: ended,
            exerciseLogs: []
        )
    }
}
