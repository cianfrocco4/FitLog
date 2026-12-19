//
//  MuscleVolumeRecoveryCardPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct MuscleVolumeRecoveryCardPresentationTests {
    private let now = MuscleVolumeRecoveryCardPresentationTests.fixedNow
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()

    private static var fixedNow: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 19
        components.hour = 18
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 1_766_167_200)
    }

    @Test func emptyStateWhenNoRecentSessionsExist() {
        let report = MuscleVolumeRecoveryEngine.report(
            sessions: [],
            exercisesById: [:],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        let presentation = MuscleVolumeRecoveryCardPresentation.make(
            report: report,
            completedSessions: []
        )
        #expect(presentation.isEmpty)
        #expect(presentation.emptyTitle == "No recent sessions")
        #expect(presentation.rows.count == CanonicalMuscleGroup.allCases.count)
        #expect(presentation.windowLabel == "Last 7 days")
    }

    @Test func populatedCardShowsSetsZoneAndRecovery() {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound
        )
        let session = makeSession(exercise: bench, hoursAgo: 3, workingSets: 10)
        let report = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: [bench.id: bench],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        let presentation = MuscleVolumeRecoveryCardPresentation.make(
            report: report,
            completedSessions: [session]
        )
        #expect(presentation.isEmpty == false)
        let chest = presentation.rows.first { $0.group == .chest }
        #expect(chest?.setsText == "10")
        #expect(chest?.zone == .productive)
        #expect(chest?.zoneLabel == "MAV")
        #expect(chest?.recoveryState == .fatigued)
        #expect(chest?.hoursSinceText?.contains("since last trained") == true)
        #expect(chest?.landmarksText.contains("MEV") == true)
        #expect(presentation.disclaimer == ReadinessDailyPlanAdjustment.medicalFooter)
    }

    @Test func zoneLabelsCoverEngineBands() {
        #expect(MuscleVolumeRecoveryCardPresentation.zoneLabel(.belowMEV) == "Below MEV")
        #expect(MuscleVolumeRecoveryCardPresentation.zoneLabel(.productive) == "MAV")
        #expect(MuscleVolumeRecoveryCardPresentation.zoneLabel(.high) == "High")
        #expect(MuscleVolumeRecoveryCardPresentation.zoneLabel(.aboveMRV) == "Above MRV")
        #expect(MuscleVolumeRecoveryCardPresentation.formatSets(7.5) == "7.5")
        #expect(MuscleVolumeRecoveryCardPresentation.formatSets(8.0) == "8")
    }

    private func makeSession(exercise: Exercise, hoursAgo: Double, workingSets: Int) -> WorkoutSession {
        let start = now.addingTimeInterval(-hoursAgo * 3600)
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let sets = (0..<workingSets).map { _ in
            LoggedSet(
                id: UUID(),
                weight: 135,
                reps: 8,
                restTime: 90,
                timestamp: start,
                setType: .working
            )
        }
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: sets)
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(2_400),
            exerciseLogs: [log]
        )
    }
}
