//
//  WorkoutSummaryStoryCardTests.swift
//  FitLogTests
//

import UIKit
import XCTest
@testable import FitLog

final class WorkoutSummaryStoryCardTests: XCTestCase {

    func testTotalsModelFormatsUnitsDurationAndQuietZeroPRs() {
        let pounds = WorkoutSummaryStoryCardModel.make(from: strengthSummary(), unit: .pounds)
        XCTAssertEqual(pounds.workoutName, "Push Day")
        XCTAssertEqual(pounds.durationLine, "45:00")
        XCTAssertEqual(pounds.volumeTitle, "Volume")
        XCTAssertEqual(pounds.volumeLine, "4500 lb")
        XCTAssertEqual(pounds.setsLine, "12 sets")
        XCTAssertNil(pounds.prCountLine)
        XCTAssertTrue(pounds.prHighlights.isEmpty)
        XCTAssertEqual(pounds.footerBrand, "CARBIDE")
        XCTAssertEqual(pounds.dateLine, WorkoutShareFormatting.sessionDate(sampleDate))

        let storedKg = WeightStoreConversion.storedPounds(displayValue: 100, unit: .kilograms)
        let kilograms = WorkoutSummaryStoryCardModel.make(
            from: strengthSummary(volume: storedKg),
            unit: .kilograms
        )
        XCTAssertEqual(kilograms.volumeLine, "100 kg")
        XCTAssertFalse(kilograms.volumeLine.contains("lb"))
    }

    func testDurationUsesPaddedMinutesAndHourFormat() {
        XCTAssertEqual(WorkoutSummaryStoryCardModel.duration(0), "00:00")
        XCTAssertEqual(WorkoutSummaryStoryCardModel.duration(65), "01:05")
        XCTAssertEqual(WorkoutSummaryStoryCardModel.duration(45 * 60), "45:00")
        XCTAssertEqual(WorkoutSummaryStoryCardModel.duration(3600), "1:00:00")
        XCTAssertEqual(WorkoutSummaryStoryCardModel.duration(3903), "1:05:03")
        XCTAssertEqual(
            WorkoutSummaryStoryCardModel.make(from: strengthSummary(duration: 3723), unit: .pounds).durationLine,
            "1:02:03"
        )
    }

    func testZeroPRHidesCountAndBodyweightVolumeStaysReadable() {
        let quiet = WorkoutSummaryStoryCardModel.make(from: strengthSummary(personalRecords: 0), unit: .pounds)
        XCTAssertNil(quiet.prCountLine)
        XCTAssertFalse(quiet.publishedCopy.contains { $0.localizedCaseInsensitiveContains("0 PR") })

        let celebrated = WorkoutSummaryStoryCardModel.make(
            from: strengthSummary(
                personalRecords: 2,
                highlights: ["Barbell Bench Press — New weight PR", "Back Squat — New weight PR"]
            ),
            unit: .pounds
        )
        XCTAssertEqual(celebrated.prCountLine, "2 PRs")
        XCTAssertEqual(celebrated.prHighlights.count, 2)

        let bodyweight = WorkoutSummaryStoryCardModel.make(
            from: strengthSummary(sets: 4, volume: 0, exercises: [
                WorkoutCompletionExerciseLine(
                    exerciseName: "Pull-Up",
                    workingSetCount: 4,
                    volumePounds: 0,
                    newPRSetCount: 0,
                    topSetWeightPounds: 0,
                    topSetReps: 8
                )
            ]),
            unit: .kilograms
        )
        XCTAssertEqual(bodyweight.volumeLine, "Bodyweight")
        XCTAssertEqual(bodyweight.exerciseRows.first?.topSetSummary, "8 reps")
        XCTAssertFalse(bodyweight.volumeLine.contains("0 kg"))
    }

    func testTimedSetTopSummaryAndHourDuration() {
        let summary = strengthSummary(
            duration: 3723,
            sets: 0,
            volume: 0,
            exercises: [
                WorkoutCompletionExerciseLine(
                    exerciseName: "Plank",
                    workingSetCount: 0,
                    volumePounds: 0,
                    newPRSetCount: 0,
                    completedSetCount: 3,
                    topSetDurationSeconds: 75
                )
            ]
        )
        let timed = WorkoutSummaryStoryCardModel.make(from: summary, unit: .pounds)
        XCTAssertEqual(timed.durationLine, "1:02:03")
        XCTAssertEqual(timed.volumeLine, "0 lb")
        XCTAssertEqual(timed.setsLine, "3 sets")
        XCTAssertEqual(timed.exerciseRows.first?.setCountLabel, "3 sets")
        XCTAssertEqual(timed.exerciseRows.first?.topSetSummary, "1:15 hold")
        XCTAssertEqual(
            WorkoutSummaryStoryCardModel.shareCaption(from: summary, unit: .pounds),
            "Push Day done: 3 sets · 0 lb\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertEqual(
            summary.shareCaption(displayUnit: .pounds),
            "Push Day done: 0 sets · 0 lb\n\(AppBrand.storeCreditLine)"
        )
    }

    func testTimedHoldsWithCardioAreNotClassifiedAsCardioOnly() {
        let summary = WorkoutCompletionSummary(
            id: UUID(),
            workoutName: "Plank and Run",
            durationSeconds: 2100,
            totalSets: 0,
            totalVolumePounds: 0,
            exercisesWithSets: 2,
            totalResolvedExercises: 2,
            personalRecordCount: 0,
            exerciseBreakdown: [
                WorkoutCompletionExerciseLine(
                    exerciseName: "Plank",
                    workingSetCount: 0,
                    volumePounds: 0,
                    newPRSetCount: 0,
                    completedSetCount: 3,
                    topSetWeightPounds: 25,
                    topSetDurationSeconds: 60
                ),
                WorkoutCompletionExerciseLine(
                    exerciseName: "Outdoor Run",
                    workingSetCount: 1,
                    volumePounds: 0,
                    newPRSetCount: 0,
                    cardioSummary: "20:00 · 3.00 km",
                    completedSetCount: 1
                )
            ],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: 1200,
            totalCardioDistanceMeters: 3000,
            cardioSegmentCount: 1,
            completedAt: sampleDate
        )
        let model = WorkoutSummaryStoryCardModel.make(from: summary, unit: .pounds)
        XCTAssertFalse(WorkoutSummaryStoryCardModel.isCardioOnly(summary))
        XCTAssertEqual(model.volumeTitle, "Volume")
        XCTAssertEqual(model.volumeLine, "0 lb")
        XCTAssertEqual(model.setsLine, "4 sets")
        XCTAssertEqual(model.exerciseRows.first?.topSetSummary, "25 lb · 1:00 hold")
        XCTAssertEqual(model.exerciseRows.last?.topSetSummary, "20:00 · 3.00 km")
        XCTAssertEqual(
            WorkoutSummaryStoryCardModel.shareCaption(from: summary, unit: .pounds),
            "Plank and Run done: 4 sets · 0 lb\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertFalse(
            WorkoutSummaryStoryCardModel.shareCaption(from: summary, unit: .pounds).contains("0 sets")
        )
    }

    func testCardioOnlyStoryCardPublishesDurationDistanceAndSegments() {
        let summary = WorkoutCompletionSummary(
            id: UUID(),
            workoutName: "Morning Run",
            durationSeconds: 1800,
            totalSets: 0,
            totalVolumePounds: 0,
            exercisesWithSets: 1,
            totalResolvedExercises: 1,
            personalRecordCount: 0,
            exerciseBreakdown: [
                WorkoutCompletionExerciseLine(
                    exerciseName: "Outdoor Run",
                    workingSetCount: 1,
                    volumePounds: 0,
                    newPRSetCount: 0,
                    cardioSummary: "30:00 · 5.00 km",
                    completedSetCount: 1
                )
            ],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: 1800,
            totalCardioDistanceMeters: 5000,
            cardioSegmentCount: 1,
            completedAt: sampleDate
        )
        let model = WorkoutSummaryStoryCardModel.make(from: summary, unit: .pounds)
        XCTAssertEqual(model.volumeTitle, "Cardio")
        XCTAssertEqual(model.volumeLine, "30:00 · 5.00 km")
        XCTAssertEqual(model.setsLine, "1 set")
        XCTAssertEqual(model.exerciseRows.first?.setCountLabel, "1 set")
        XCTAssertEqual(model.exerciseRows.first?.topSetSummary, "30:00 · 5.00 km")
        XCTAssertFalse(model.volumeLine.contains("0 lb"))
        XCTAssertFalse(model.setsLine.contains("0 sets"))

        let noDistance = WorkoutCompletionSummary(
            id: UUID(),
            workoutName: "Indoor Ride",
            durationSeconds: 1200,
            totalSets: 0,
            totalVolumePounds: 0,
            exercisesWithSets: 1,
            totalResolvedExercises: 1,
            personalRecordCount: 0,
            exerciseBreakdown: [],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: 1200,
            totalCardioDistanceMeters: 0,
            cardioSegmentCount: 2,
            completedAt: sampleDate
        )
        let ride = WorkoutSummaryStoryCardModel.make(from: noDistance, unit: .kilograms)
        XCTAssertEqual(ride.volumeTitle, "Cardio")
        XCTAssertEqual(ride.volumeLine, "20:00")
        XCTAssertEqual(ride.setsLine, "2 sets")
        XCTAssertFalse(ride.volumeLine.contains("0 kg"))
        XCTAssertEqual(
            WorkoutSummaryStoryCardModel.shareCaption(from: summary, unit: .pounds),
            "Morning Run done: 30:00 · 5.00 km\n\(AppBrand.storeCreditLine)"
        )
    }

    func testStoryShareCaptionUsesPublishedCountsForMixedWork() {
        let mixed = strengthSummary(
            name: "Push + Row",
            sets: 8,
            volume: 2000,
            exercises: [
                WorkoutCompletionExerciseLine(
                    exerciseName: "Barbell Bench Press",
                    workingSetCount: 8,
                    volumePounds: 2000,
                    newPRSetCount: 0,
                    completedSetCount: 8,
                    topSetWeightPounds: 185,
                    topSetReps: 5
                ),
                WorkoutCompletionExerciseLine(
                    exerciseName: "Plank",
                    workingSetCount: 0,
                    volumePounds: 0,
                    newPRSetCount: 0,
                    completedSetCount: 2,
                    topSetDurationSeconds: 45
                ),
                WorkoutCompletionExerciseLine(
                    exerciseName: "Outdoor Run",
                    workingSetCount: 1,
                    volumePounds: 0,
                    newPRSetCount: 0,
                    cardioSummary: "10:00 · 2.00 km",
                    completedSetCount: 1
                )
            ]
        )
        let model = WorkoutSummaryStoryCardModel.make(from: mixed, unit: .pounds)
        XCTAssertEqual(model.setsLine, "11 sets")
        XCTAssertEqual(
            WorkoutSummaryStoryCardModel.shareCaption(from: mixed, unit: .pounds),
            "Push + Row done: 11 sets · 2000 lb\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertEqual(
            mixed.shareCaption(displayUnit: .pounds),
            "Push + Row done: 8 sets · 2000 lb\n\(AppBrand.storeCreditLine)"
        )
    }

    func testWarmupOnlyExerciseIsNotLabeledTimed() {
        let warmupOnly = WorkoutSummaryStoryCardModel.make(
            from: strengthSummary(
                sets: 0,
                volume: 0,
                exercises: [
                    WorkoutCompletionExerciseLine(
                        exerciseName: "Barbell Bench Press",
                        workingSetCount: 0,
                        volumePounds: 0,
                        newPRSetCount: 0,
                        completedSetCount: 0
                    )
                ]
            ),
            unit: .pounds
        )
        XCTAssertEqual(warmupOnly.exerciseRows.first?.setCountLabel, "0 sets")
        XCTAssertEqual(warmupOnly.exerciseRows.first?.topSetSummary, "Warm-up")
        XCTAssertNotEqual(warmupOnly.exerciseRows.first?.topSetSummary, "Timed")
    }

    func testExerciseListTemplateTruncatesLongWorkouts() {
        let exercises = (1...12).map { index in
            WorkoutCompletionExerciseLine(
                exerciseName: "Exercise \(index)",
                workingSetCount: 3,
                volumePounds: 900,
                newPRSetCount: index == 1 ? 1 : 0,
                topSetWeightPounds: 185,
                topSetReps: 5
            )
        }
        let model = WorkoutSummaryStoryCardModel.make(
            from: strengthSummary(exercises: exercises),
            unit: .pounds
        )
        XCTAssertEqual(model.exerciseRows.count, WorkoutSummaryStoryCardModel.exerciseRowLimit)
        XCTAssertEqual(model.moreExercisesLine, "+6 more")
        XCTAssertEqual(model.exerciseRows.first?.name, "Exercise 1")
        XCTAssertEqual(model.exerciseRows.first?.setCountLabel, "3 sets")
        XCTAssertEqual(model.exerciseRows.first?.topSetSummary, "185 lb × 5")
        XCTAssertTrue(model.exerciseRows.first?.isPersonalRecord == true)
        XCTAssertEqual(model.exerciseRows.last?.name, "Exercise 6")
        XCTAssertFalse(model.exerciseRows.contains { $0.name == "Exercise 7" })

        let kilograms = WorkoutSummaryStoryCardModel.make(
            from: strengthSummary(exercises: exercises),
            unit: .kilograms
        )
        XCTAssertTrue(kilograms.exerciseRows.first?.topSetSummary.contains("kg") == true)
        XCTAssertFalse(kilograms.exerciseRows.first?.topSetSummary.contains("lb") == true)
    }

    func testSingleExerciseQuickWorkoutBuildsBothTemplates() {
        let summary = strengthSummary(
            name: "Quick Bench",
            sets: 3,
            volume: 1665,
            exercises: [
                WorkoutCompletionExerciseLine(
                    exerciseName: "Barbell Bench Press",
                    workingSetCount: 3,
                    volumePounds: 1665,
                    newPRSetCount: 0,
                    topSetWeightPounds: 185,
                    topSetReps: 5
                )
            ]
        )
        let model = WorkoutSummaryStoryCardModel.make(from: summary, unit: .pounds)
        XCTAssertEqual(model.workoutName, "Quick Bench")
        XCTAssertEqual(model.exerciseRows.count, 1)
        XCTAssertNil(model.moreExercisesLine)
        XCTAssertEqual(model.exerciseRows[0].topSetSummary, "185 lb × 5")
        XCTAssertNil(model.prCountLine)
    }

    func testPublishedCopyOmitsNotesHealthAndLegacyBrand() {
        let summary = strengthSummary(
            personalRecords: 1,
            highlights: ["Barbell Bench Press — New weight PR"],
            readinessScore: 88
        )
        let model = WorkoutSummaryStoryCardModel.make(from: summary, unit: .pounds)
        let blob = model.publishedCopy.joined(separator: "\n")
        XCTAssertFalse(blob.localizedCaseInsensitiveContains("Workout Log AI"))
        XCTAssertFalse(blob.localizedCaseInsensitiveContains("readiness"))
        XCTAssertFalse(blob.contains("88"))
        XCTAssertFalse(blob.localizedCaseInsensitiveContains("note"))
        XCTAssertFalse(blob.contains("@"))
        XCTAssertTrue(blob.contains("CARBIDE"))
        XCTAssertEqual(AppBrand.name, "Carbide")
        XCTAssertEqual(WorkoutSummaryStoryTheme.preferred(for: nil), .dark)
        XCTAssertEqual(WorkoutSummaryStoryTheme.preferred(for: .light), .light)
        XCTAssertEqual(WorkoutSummaryStoryCardModel.exportPixelSize, CGSize(width: 1080, height: 1920))
    }

    func testTopSetCapturePrefersHeaviestWorkingSetAndTimedHold() {
        let working = [
            LoggedSet(id: UUID(), weight: 135, reps: 8, restTime: 90, timestamp: sampleDate, setType: .working),
            LoggedSet(id: UUID(), weight: 185, reps: 5, restTime: 90, timestamp: sampleDate, setType: .working),
            LoggedSet(id: UUID(), weight: 185, reps: 3, restTime: 90, timestamp: sampleDate, setType: .working)
        ]
        let captured = WorkoutSummaryStoryTopSet.capture(from: working)
        XCTAssertEqual(captured.weightPounds, 185)
        XCTAssertEqual(captured.reps, 5)
        XCTAssertNil(captured.durationSeconds)
        XCTAssertEqual(captured.completedSetCount, 3)

        let timed = LoggedSet(id: UUID(), weight: 0, reps: 45, restTime: 60, timestamp: sampleDate, setType: .timed)
        let timedCapture = WorkoutSummaryStoryTopSet.capture(from: [timed])
        XCTAssertEqual(timedCapture.durationSeconds, 45)
        XCTAssertEqual(timedCapture.completedSetCount, 1)
        XCTAssertNil(timedCapture.reps)
    }

    @MainActor
    func testImageRendererProducesStoryPNGsInBothThemes() throws {
        let model = WorkoutSummaryStoryCardModel.make(
            from: strengthSummary(
                personalRecords: 1,
                highlights: ["Barbell Bench Press — New weight PR"],
                exercises: sampleExercises()
            ),
            unit: .pounds
        )
        let previewDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("carbide-story-cards", isDirectory: true)
        try FileManager.default.createDirectory(at: previewDirectory, withIntermediateDirectories: true)

        for template in WorkoutSummaryStoryTemplate.allCases {
            for theme in WorkoutSummaryStoryTheme.allCases {
                try assertStoryImage(model: model, template: template, theme: theme, directory: previewDirectory)
            }
        }

        let longExercises = (1...12).map { index in
            WorkoutCompletionExerciseLine(
                exerciseName: "Exercise \(index)",
                workingSetCount: 3,
                volumePounds: 900,
                newPRSetCount: 0,
                topSetWeightPounds: 135,
                topSetReps: 8
            )
        }
        let overflow = WorkoutSummaryStoryCardModel.make(
            from: strengthSummary(exercises: longExercises),
            unit: .pounds
        )
        XCTAssertEqual(overflow.moreExercisesLine, "+6 more")
        try assertStoryImage(
            model: overflow,
            template: .exerciseList,
            theme: .dark,
            directory: previewDirectory,
            nameSuffix: "overflow"
        )
    }

    @MainActor
    private func assertStoryImage(
        model: WorkoutSummaryStoryCardModel,
        template: WorkoutSummaryStoryTemplate,
        theme: WorkoutSummaryStoryTheme,
        directory: URL,
        nameSuffix: String? = nil
    ) throws {
        let image = try XCTUnwrap(
            WorkoutSummaryStoryCardRenderer.image(model: model, template: template, theme: theme),
            "Renderer should produce a \(template.rawValue) \(theme.rawValue) image"
        )
        XCTAssertGreaterThan(image.size.width, 0)
        XCTAssertGreaterThan(image.size.height, 0)
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        XCTAssertEqual(pixelWidth / pixelHeight, 9.0 / 16.0, accuracy: 0.01)
        XCTAssertEqual(pixelWidth, 1080, accuracy: 1)
        XCTAssertEqual(pixelHeight, 1920, accuracy: 1)
        let png = try XCTUnwrap(image.pngData())
        XCTAssertGreaterThan(png.count, 1_000)
        let suffix = nameSuffix.map { "-\($0)" } ?? ""
        let filename = "\(template.rawValue)-\(theme.rawValue)\(suffix).png"
        try png.write(to: directory.appendingPathComponent(filename))
        let attachment = XCTAttachment(image: image)
        attachment.name = "story-\(filename)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private let sampleDate = Date(timeIntervalSince1970: 1_766_000_000)

    private func strengthSummary(
        name: String = "Push Day",
        duration: Int = 2700,
        sets: Int = 12,
        volume: Double = 4500,
        personalRecords: Int = 0,
        highlights: [String] = [],
        exercises: [WorkoutCompletionExerciseLine] = [],
        readinessScore: Int? = nil
    ) -> WorkoutCompletionSummary {
        WorkoutCompletionSummary(
            id: UUID(),
            workoutName: name,
            durationSeconds: duration,
            totalSets: sets,
            totalVolumePounds: volume,
            exercisesWithSets: max(exercises.count, 1),
            totalResolvedExercises: max(exercises.count, 1),
            personalRecordCount: personalRecords,
            exerciseBreakdown: exercises,
            personalRecordHighlights: highlights,
            totalCardioDurationSeconds: 0,
            totalCardioDistanceMeters: 0,
            cardioSegmentCount: 0,
            completedAt: sampleDate,
            readinessScore: readinessScore
        )
    }

    private func sampleExercises() -> [WorkoutCompletionExerciseLine] {
        [
            WorkoutCompletionExerciseLine(
                exerciseName: "Barbell Bench Press",
                workingSetCount: 3,
                volumePounds: 3525,
                newPRSetCount: 1,
                topSetWeightPounds: 245,
                topSetReps: 5
            ),
            WorkoutCompletionExerciseLine(
                exerciseName: "Overhead Press",
                workingSetCount: 3,
                volumePounds: 1800,
                newPRSetCount: 0,
                topSetWeightPounds: 95,
                topSetReps: 8
            )
        ]
    }
}
