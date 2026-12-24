//
//  HistoryChartScrubTests.swift
//  FitLogTests
//
//  Nearest-point mapping, readout formatting, unilateral L/R copy, VoiceOver
//  stepping, haptic gating, and timeframe selection resets.
//

import CoreGraphics
import Foundation
import Testing
@testable import FitLog

@Suite
struct HistoryChartScrubTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func nearestIndex_emptySeries_returnsNil() {
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2026, 12, 1), in: []) == nil)
        #expect(HistoryChartScrubSelection.nearestIndex(x: 40, plotWidth: 200, count: 0) == nil)
        #expect(HistoryChartScrubSelection.clampedIndex(0, count: 0) == nil)
        #expect(HistoryChartScrubSelection.steppedIndex(from: nil, count: 0, step: .increment) == nil)
    }

    @Test func nearestIndex_singlePoint_alwaysSelectsThatSample() {
        let only = date(2026, 12, 8)
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2026, 11, 1), in: [only]) == 0)
        #expect(HistoryChartScrubSelection.nearestIndex(for: only, in: [only]) == 0)
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2027, 1, 1), in: [only]) == 0)
        #expect(HistoryChartScrubSelection.nearestIndex(x: -20, plotWidth: 180, count: 1) == 0)
        #expect(HistoryChartScrubSelection.nearestIndex(x: 400, plotWidth: 180, count: 1) == 0)
    }

    @Test func nearestIndex_multiPoint_snapsToClosestDate() {
        let dates = [date(2026, 12, 1), date(2026, 12, 8), date(2026, 12, 15), date(2026, 12, 22)]
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2026, 12, 1), in: dates) == 0)
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2026, 12, 9), in: dates) == 1)
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2026, 12, 16), in: dates) == 2)
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2026, 12, 22), in: dates) == 3)
    }

    @Test func nearestIndex_outOfBounds_clampsToEnds() {
        let dates = [date(2026, 12, 1), date(2026, 12, 8), date(2026, 12, 15)]
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2026, 10, 1), in: dates) == 0)
        #expect(HistoryChartScrubSelection.nearestIndex(for: date(2027, 2, 1), in: dates) == 2)
        #expect(HistoryChartScrubSelection.nearestIndex(x: -12, plotWidth: 300, count: 3) == 0)
        #expect(HistoryChartScrubSelection.nearestIndex(x: 0, plotWidth: 300, count: 3) == 0)
        #expect(HistoryChartScrubSelection.nearestIndex(x: 150, plotWidth: 300, count: 3) == 1)
        #expect(HistoryChartScrubSelection.nearestIndex(x: 300, plotWidth: 300, count: 3) == 2)
        #expect(HistoryChartScrubSelection.nearestIndex(x: 480, plotWidth: 300, count: 3) == 2)
        #expect(HistoryChartScrubSelection.clampedIndex(-4, count: 3) == 0)
        #expect(HistoryChartScrubSelection.clampedIndex(9, count: 3) == 2)
    }

    @Test func nearestIndex_invalidPlotWidth_returnsNil() {
        #expect(HistoryChartScrubSelection.nearestIndex(x: 10, plotWidth: 0, count: 4) == nil)
        #expect(HistoryChartScrubSelection.nearestIndex(x: 10, plotWidth: -8, count: 4) == nil)
    }

    @Test func readout_formatsDateAndValueWithoutUnilateralCopy() {
        let point = HistoryChartScrubPoint(id: "w1", date: date(2026, 12, 8), value: 8400)
        let readout = HistoryChartScrubFormatting.selectedReadout(
            point: point,
            valueText: HistoryChartScrubFormatting.volumeText(8400, unit: .pounds),
            datePrefix: "Week of"
        )
        #expect(readout.isScrubbing)
        #expect(readout.valueText.contains("lb·rep"))
        #expect(readout.captionText.hasPrefix("Week of"))
        #expect(readout.captionText.contains(HistoryFormatters.formatMediumDate(point.date)))
        #expect(readout.accessibilityAnnouncement.contains(readout.valueText))
        #expect(readout.accessibilityAnnouncement.contains(readout.captionText))
        #expect(!readout.accessibilityAnnouncement.contains("L "))
    }

    @Test func readout_summaryStaysReservedWhenNotScrubbing() {
        let points = [
            HistoryChartScrubPoint(id: "a", date: date(2026, 12, 1), value: 10),
            HistoryChartScrubPoint(id: "b", date: date(2026, 12, 8), value: 20)
        ]
        let summary = HistoryChartScrubFormatting.readout(
            points: points,
            selectedIndex: nil,
            summaryValueText: "30 lb·rep",
            summaryCaption: "Last 30 days",
            valueText: { "\($0.value)" }
        )
        #expect(!summary.isScrubbing)
        #expect(summary.valueText == "30 lb·rep")
        #expect(summary.captionText == "Last 30 days")

        let selected = HistoryChartScrubFormatting.readout(
            points: points,
            selectedIndex: 1,
            summaryValueText: "30 lb·rep",
            summaryCaption: "Last 30 days",
            valueText: { HistoryChartScrubFormatting.countText($0.value, noun: "set") },
            datePrefix: "Week of"
        )
        #expect(selected.isScrubbing)
        #expect(selected.valueText == "20 sets")
        #expect(selected.captionText.contains("Week of"))
    }

    @Test func readout_formatsUnilateralLeftAndRightLoads() {
        let text = HistoryChartScrubFormatting.unilateralLoadText(
            left: 80,
            right: 75,
            unit: .pounds
        )
        #expect(text == "L 80 lb · R 75 lb")

        let partial = HistoryChartScrubFormatting.unilateralLoadText(
            left: 40,
            right: nil,
            unit: .kilograms
        )
        #expect(partial?.contains("L ") == true)
        #expect(partial?.contains("R —") == true)
        #expect(HistoryChartScrubFormatting.unilateralLoadText(left: nil, right: nil, unit: .pounds) == nil)

        let point = HistoryChartScrubPoint(
            id: "u1",
            date: date(2026, 12, 8),
            value: 90,
            leftValue: 80,
            rightValue: 75
        )
        let readout = HistoryChartScrubFormatting.selectedReadout(
            point: point,
            valueText: HistoryChartScrubFormatting.compactLoadText(90, unit: .pounds),
            unilateralText: text
        )
        #expect(readout.detailText == "L 80 lb · R 75 lb")
        #expect(readout.accessibilityAnnouncement.contains("L 80 lb · R 75 lb"))
        #expect(readout.accessibilityAnnouncement.contains("90 lb"))
    }

    @Test func readout_formatsUnilateralVolume() {
        let text = HistoryChartScrubFormatting.unilateralVolumeText(
            left: 800,
            right: 675,
            unit: .pounds
        )
        #expect(text == "L 800 lb·rep · R 675 lb·rep")
    }

    @Test func voiceOver_stepsThroughPointsAndStopsAtBounds() {
        #expect(HistoryChartScrubSelection.steppedIndex(from: nil, count: 4, step: .increment) == 0)
        #expect(HistoryChartScrubSelection.steppedIndex(from: nil, count: 4, step: .decrement) == 3)
        #expect(HistoryChartScrubSelection.steppedIndex(from: 0, count: 4, step: .increment) == 1)
        #expect(HistoryChartScrubSelection.steppedIndex(from: 2, count: 4, step: .decrement) == 1)
        #expect(HistoryChartScrubSelection.steppedIndex(from: 3, count: 4, step: .increment) == 3)
        #expect(HistoryChartScrubSelection.steppedIndex(from: 0, count: 4, step: .decrement) == 0)
        #expect(HistoryChartScrubSelection.steppedIndex(from: 0, count: 1, step: .increment) == 0)
        #expect(HistoryChartScrubSelection.steppedIndex(from: 0, count: 1, step: .decrement) == 0)
    }

    @Test func haptic_firesOnlyWhenSnappedIndexChanges() {
        #expect(HistoryChartScrubSelection.shouldFireSelectionHaptic(previousIndex: nil, newIndex: 0))
        #expect(HistoryChartScrubSelection.shouldFireSelectionHaptic(previousIndex: 0, newIndex: 1))
        #expect(!HistoryChartScrubSelection.shouldFireSelectionHaptic(previousIndex: 2, newIndex: 2))
        #expect(!HistoryChartScrubSelection.shouldFireSelectionHaptic(previousIndex: 2, newIndex: nil))
    }

    @Test func gesture_requiresHorizontalTravelSoListsKeepScrolling() {
        #expect(
            HistoryChartScrubSelection.isHorizontalScrub(
                translation: CGSize(width: 24, height: 4)
            )
        )
        #expect(
            !HistoryChartScrubSelection.isHorizontalScrub(
                translation: CGSize(width: 6, height: 28)
            )
        )
        #expect(
            !HistoryChartScrubSelection.isHorizontalScrub(
                translation: CGSize(width: 4, height: 1)
            )
        )
    }

    @Test func timeframeSwitch_clearsStaleSelection() {
        let stale = date(2026, 12, 8)
        #expect(
            HistoryChartScrubSelection.selectionAfterTimeframeChange(
                previousRange: HistoryDayRange.d30,
                newRange: HistoryDayRange.m3,
                selection: stale
            ) == nil
        )
        #expect(
            HistoryChartScrubSelection.selectionAfterTimeframeChange(
                previousRange: HistoryDayRange.d30,
                newRange: HistoryDayRange.d30,
                selection: stale
            ) == stale
        )
        #expect(
            HistoryChartScrubSelection.selectionAfterTimeframeChange(
                previousRange: HistoryDayRange.y1,
                newRange: HistoryDayRange.all,
                selection: Optional<Date>.none
            ) == nil
        )
    }

    @Test @MainActor func viewModel_clearChartSelections_dropsEveryHeroSelection() {
        let viewModel = HistoryViewModel()
        let stamp = date(2026, 12, 8)
        viewModel.selectedVolumeWeek = stamp
        viewModel.selectedWorkoutsWeek = stamp
        viewModel.selectedSetsWeek = stamp
        viewModel.selectedCardioWeek = stamp
        viewModel.dayRange = .m3
        viewModel.clearChartSelections()
        #expect(viewModel.selectedVolumeWeek == nil)
        #expect(viewModel.selectedWorkoutsWeek == nil)
        #expect(viewModel.selectedSetsWeek == nil)
        #expect(viewModel.selectedCardioWeek == nil)
        #expect(viewModel.dayRange == .m3)
    }

    @Test func exercisePresentation_includesUnilateralSidesOnStrengthAndVolume() {
        let exercise = Exercise(id: UUID(), name: "Split Squat", description: "", targetedMuscles: [.quads])
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(from: exercise)),
            defaultRestTime: 90,
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let first = LoggedSet(
            id: UUID(),
            weight: 40,
            reps: 8,
            restTime: 0,
            timestamp: date(2026, 12, 1),
            setType: .working,
            unilateral: UnilateralSetEntry(leftWeight: 40, leftReps: 8, rightWeight: 35, rightReps: 8)
        )
        let second = LoggedSet(
            id: UUID(),
            weight: 45,
            reps: 8,
            restTime: 0,
            timestamp: date(2026, 12, 8),
            setType: .working,
            unilateral: UnilateralSetEntry(leftWeight: 45, leftReps: 8, rightWeight: 40, rightReps: 7)
        )
        let logs: [(sessionId: UUID, date: Date, log: ExerciseLog)] = [
            (
                UUID(),
                date(2026, 12, 1),
                ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [first], isUnilateral: true)
            ),
            (
                UUID(),
                date(2026, 12, 8),
                ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [second], isUnilateral: true)
            )
        ]

        let strength = HistoryExerciseChartPresentation.estimatedOneRMPoints(logs: logs)
        #expect(strength.count == 2)
        #expect(strength[0].leftValue != nil)
        #expect(strength[0].rightValue != nil)
        #expect((strength[0].leftValue ?? 0) > (strength[0].rightValue ?? 0))

        let top = HistoryExerciseChartPresentation.topSetPoints(logs: logs)
        #expect(top.map(\.value) == [40, 45])
        #expect(top[1].leftValue == 45)
        #expect(top[1].rightValue == 40)

        let volume = HistoryExerciseChartPresentation.volumePoints(logs: logs)
        #expect(volume[0].leftValue == 320)
        #expect(volume[0].rightValue == 280)
        #expect(volume[0].value == 600)
    }

    @Test func exercisePresentation_sideVolumeIncludesSplitDropSegments() {
        let exercise = Exercise(id: UUID(), name: "Split Squat", description: "", targetedMuscles: [.quads])
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(from: exercise)),
            defaultRestTime: 90,
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let set = LoggedSet(
            id: UUID(),
            weight: 40,
            reps: 8,
            restTime: 0,
            timestamp: date(2026, 12, 1),
            setType: .working,
            dropSegments: [DropSetSegment(weight: 30, reps: 6)],
            unilateral: UnilateralSetEntry(leftWeight: 40, leftReps: 8, rightWeight: 35, rightReps: 8)
        )
        let logs: [(sessionId: UUID, date: Date, log: ExerciseLog)] = [
            (
                UUID(),
                date(2026, 12, 1),
                ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [set], isUnilateral: true)
            )
        ]
        let volume = HistoryExerciseChartPresentation.volumePoints(logs: logs)
        // Top set 40×8 + 35×8 = 600; drop 30×6 = 180 split evenly across sides.
        #expect(volume[0].value == 780)
        #expect(volume[0].leftValue == 410)
        #expect(volume[0].rightValue == 370)
        #expect((volume[0].leftValue ?? 0) + (volume[0].rightValue ?? 0) == volume[0].value)
    }

    @Test func freeHeroAndRecordsRows_stayIntact() {
        #expect(HistoryOverviewPresentation.showsHeroChartSection(hasAdvancedAnalytics: false))
        #expect(HistoryOverviewPresentation.pillRanges.map(\.pillLabel) == ["30D", "3M", "1Y", "All"])
        #expect(HistoryProgressPresentation.overviewRowTitles.contains("Personal records"))
        #expect(HistoryProgressPresentation.sectionTitle == "Records & body")
    }
}
