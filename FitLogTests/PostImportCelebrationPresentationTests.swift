//
//  PostImportCelebrationPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct PostImportCelebrationPresentationTests {

    private let benchId = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let squatId = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!

    @Test func emptyImportYieldsZeroCountsAndNoPRs() {
        let summary = ThirdPartyCSVImportSummary(
            source: .hevy,
            sessions: [],
            linked: 0,
            custom: 0,
            skippedRows: 0,
            unmatchedExerciseNames: [],
            dateRange: nil
        )
        let presentation = PostImportCelebrationPresentation.make(
            summary: summary,
            priorSessions: [],
            displayUnit: .pounds
        )

        #expect(presentation.sessionCount == 0)
        #expect(presentation.exerciseCount == 0)
        #expect(presentation.setCount == 0)
        #expect(presentation.sessionCountLabel == "0 sessions")
        #expect(presentation.prCallouts.isEmpty)
        #expect(presentation.hasPersonalRecords == false)
        #expect(presentation.prCountLabel == "—")
        #expect(presentation.heroCaption == "sessions imported")
        #expect(presentation.sourceName == "Hevy")
        #expect(presentation.title == "Imported from Hevy")
    }

    @Test func multipleSessionsCountExercisesAndSets() {
        let first = session(
            name: "Push",
            start: 1_700_000_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 135, reps: 8, at: 1_700_000_100),
                    workingSet(weight: 145, reps: 6, at: 1_700_000_200)
                ])
            ]
        )
        let second = session(
            name: "Legs",
            start: 1_700_100_000,
            logs: [
                log(exerciseId: squatId, name: "Back Squat", sets: [
                    workingSet(weight: 185, reps: 5, at: 1_700_100_100)
                ])
            ]
        )
        let summary = ThirdPartyCSVImportSummary(
            source: .strong,
            sessions: [first, second],
            linked: 2,
            custom: 0,
            skippedRows: 1,
            unmatchedExerciseNames: [],
            dateRange: first.startTime...second.endTime!
        )
        let presentation = PostImportCelebrationPresentation.make(
            summary: summary,
            priorSessions: [],
            displayUnit: .pounds
        )

        #expect(presentation.sessionCount == 2)
        #expect(presentation.exerciseCount == 2)
        #expect(presentation.setCount == 3)
        #expect(presentation.sessionCountLabel == "2 sessions")
        #expect(presentation.exerciseCountLabel == "2 exercises")
        #expect(presentation.setCountLabel == "3 sets")
        #expect(presentation.showsSkippedRows)
        #expect(presentation.skippedRowsLabel == "1 skipped row")
        #expect(presentation.sourceName == "Strong")
    }

    @Test func detectsPRsAcrossExercisesAgainstPriorHistory() {
        let priorBench = session(
            name: "Push",
            start: 1_699_000_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 135, reps: 5, at: 1_699_000_100)
                ])
            ]
        )
        let importedPush = session(
            name: "Push",
            start: 1_700_000_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 155, reps: 5, at: 1_700_000_100)
                ]),
                log(exerciseId: squatId, name: "Back Squat", sets: [
                    workingSet(weight: 225, reps: 3, at: 1_700_000_200)
                ])
            ]
        )
        let summary = ThirdPartyCSVImportSummary(
            source: .fitbod,
            sessions: [importedPush],
            linked: 2,
            custom: 0,
            skippedRows: 0,
            unmatchedExerciseNames: [],
            dateRange: importedPush.startTime...importedPush.endTime!
        )
        let presentation = PostImportCelebrationPresentation.make(
            summary: summary,
            priorSessions: [priorBench],
            displayUnit: .pounds
        )

        let names = Set(presentation.prCallouts.map(\.exerciseName))
        #expect(names.contains("Barbell Bench Press"))
        #expect(names.contains("Back Squat"))
        #expect(presentation.prCallouts.contains { $0.exerciseName == "Barbell Bench Press" && $0.kind == .maxWeight })
        #expect(presentation.hasPersonalRecords)
        #expect(presentation.prCountLabel != "—")
    }

    @Test func doesNotAwardAPRWhenImportedLoadDoesNotBeatHistory() {
        let prior = session(
            name: "Push",
            start: 1_699_000_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 185, reps: 5, at: 1_699_000_100)
                ])
            ]
        )
        let imported = session(
            name: "Push",
            start: 1_700_000_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 135, reps: 5, at: 1_700_000_100)
                ])
            ]
        )
        let presentation = PostImportCelebrationPresentation.make(
            summary: ThirdPartyCSVImportSummary(
                source: .jefit,
                sessions: [imported],
                linked: 1,
                custom: 0,
                skippedRows: 0,
                unmatchedExerciseNames: [],
                dateRange: imported.startTime...imported.endTime!
            ),
            priorSessions: [prior],
            displayUnit: .pounds
        )

        #expect(presentation.prCallouts.filter { $0.kind == .maxWeight }.isEmpty)
    }

    @Test func formatsPRLoadsInPoundsAndKilograms() {
        let imported = session(
            name: "Push",
            start: 1_700_000_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 220.46226218, reps: 1, at: 1_700_000_100)
                ])
            ]
        )
        let summary = ThirdPartyCSVImportSummary(
            source: .boostcamp,
            sessions: [imported],
            linked: 1,
            custom: 0,
            skippedRows: 0,
            unmatchedExerciseNames: [],
            dateRange: imported.startTime...imported.endTime!
        )

        let pounds = PostImportCelebrationPresentation.make(
            summary: summary,
            priorSessions: [],
            displayUnit: .pounds
        )
        let kilograms = PostImportCelebrationPresentation.make(
            summary: summary,
            priorSessions: [],
            displayUnit: .kilograms
        )

        let poundPR = pounds.prCallouts.first { $0.kind == .maxWeight }
        let kiloPR = kilograms.prCallouts.first { $0.kind == .maxWeight }
        #expect(poundPR?.loadDisplay?.contains("lb") == true)
        #expect(poundPR?.displayLine.contains("lb") == true)
        #expect(kiloPR?.loadDisplay?.contains("kg") == true)
        #expect(kiloPR?.displayLine.contains("kg") == true)
        #expect(kiloPR?.displayLine.contains("lb") == false)
        #expect(PostImportCelebrationPresentation.formatLoad(220.46226218, unit: .kilograms).contains("kg"))
        #expect(PostImportCelebrationPresentation.formatLoad(225, unit: .pounds) == "225 lb")
    }

    @Test func skipsSessionsAlreadyPresentInPriorHistory() {
        let existing = session(
            name: "Push",
            start: 1_700_000_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 135, reps: 8, at: 1_700_000_100)
                ])
            ]
        )
        let kept = PostImportCelebrationPresentation.newlyImportedSessions(
            [existing],
            priorSessions: [existing]
        )
        #expect(kept.isEmpty)

        let presentation = PostImportCelebrationPresentation.make(
            summary: ThirdPartyCSVImportSummary(
                source: .hevy,
                sessions: [existing],
                linked: 1,
                custom: 0,
                skippedRows: 0,
                unmatchedExerciseNames: [],
                dateRange: existing.startTime...existing.endTime!
            ),
            priorSessions: [existing],
            displayUnit: .pounds
        )
        #expect(presentation.sessionCount == 0)
        #expect(presentation.setCount == 0)
        #expect(presentation.prCallouts.isEmpty)
        #expect(presentation.dateRangeText == nil)
    }

    @Test func laterImportedSessionReplacesEarlierPRLoad() {
        let first = session(
            name: "Push",
            start: 1_700_000_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 135, reps: 5, at: 1_700_000_100)
                ])
            ]
        )
        let later = session(
            name: "Push",
            start: 1_700_200_000,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 185, reps: 5, at: 1_700_200_100)
                ])
            ]
        )
        let presentation = PostImportCelebrationPresentation.make(
            summary: ThirdPartyCSVImportSummary(
                source: .hevy,
                sessions: [first, later],
                linked: 1,
                custom: 0,
                skippedRows: 0,
                unmatchedExerciseNames: [],
                dateRange: first.startTime...later.endTime!
            ),
            priorSessions: [],
            displayUnit: .pounds
        )

        let weightPR = presentation.prCallouts.first { $0.kind == .maxWeight }
        #expect(weightPR?.loadDisplay == "185 lb")
        #expect(presentation.prCallouts.filter { $0.kind == .maxWeight }.count == 1)
    }

    @Test func reportsEveryDetectedPRBeyondTheSessionWinDisplayCap() {
        let exerciseIds = (0..<5).map { index in
            UUID(uuidString: String(format: "CCCCCCCC-CCCC-CCCC-CCCC-%012d", index))!
        }
        let logs = exerciseIds.enumerated().map { index, exerciseId in
            log(
                exerciseId: exerciseId,
                name: "Lift \(index + 1)",
                sets: [workingSet(weight: 100 + Double(index), reps: 5, at: 1_700_000_100 + TimeInterval(index))]
            )
        }
        let imported = session(name: "Full Body", start: 1_700_000_000, logs: logs)
        let presentation = PostImportCelebrationPresentation.make(
            summary: ThirdPartyCSVImportSummary(
                source: .strong,
                sessions: [imported],
                linked: 5,
                custom: 0,
                skippedRows: 0,
                unmatchedExerciseNames: [],
                dateRange: imported.startTime...imported.endTime!
            ),
            priorSessions: [],
            displayUnit: .pounds
        )

        #expect(presentation.prCallouts.count > SessionWinHeroBuilder.prCalloutLimit)
        #expect(presentation.prCountLabel == "\(presentation.prCallouts.count)")
        #expect(Set(presentation.prCallouts.map(\.exerciseName)).count == 5)
    }

    @Test func laterWeakerSessionDoesNotOverwritePRWhenImportedSessionsLackEndTime() {
        let stronger = session(
            name: "Push",
            start: 1_700_000_000,
            completed: false,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 185, reps: 5, at: 1_700_000_100)
                ])
            ]
        )
        let weaker = session(
            name: "Push",
            start: 1_700_200_000,
            completed: false,
            logs: [
                log(exerciseId: benchId, name: "Barbell Bench Press", sets: [
                    workingSet(weight: 135, reps: 5, at: 1_700_200_100)
                ])
            ]
        )
        let presentation = PostImportCelebrationPresentation.make(
            summary: ThirdPartyCSVImportSummary(
                source: .boostcamp,
                sessions: [stronger, weaker],
                linked: 1,
                custom: 0,
                skippedRows: 0,
                unmatchedExerciseNames: [],
                dateRange: stronger.startTime...weaker.startTime
            ),
            priorSessions: [],
            displayUnit: .pounds
        )

        let weightPR = presentation.prCallouts.first { $0.kind == .maxWeight }
        #expect(weightPR?.loadDisplay == "185 lb")
        #expect(presentation.prCallouts.filter { $0.kind == .maxWeight }.count == 1)
    }

    private func workingSet(weight: Double, reps: Int, at timestamp: TimeInterval) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: weight,
            reps: reps,
            restTime: 90,
            timestamp: Date(timeIntervalSince1970: timestamp),
            setType: .working
        )
    }

    private func log(exerciseId: UUID, name: String, sets: [LoggedSet]) -> ExerciseLog {
        ExerciseLog(
            id: UUID(),
            workoutExercise: WorkoutExercise(
                id: UUID(),
                resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: name))
            ),
            loggedSets: sets
        )
    }

    private func session(
        name: String,
        start: TimeInterval,
        completed: Bool = true,
        logs: [ExerciseLog]
    ) -> WorkoutSession {
        WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: name, exercises: logs.map(\.workoutExercise)),
            startTime: Date(timeIntervalSince1970: start),
            endTime: completed ? Date(timeIntervalSince1970: start + 1_800) : nil,
            exerciseLogs: logs
        )
    }
}
