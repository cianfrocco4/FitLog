//
//  PlanDragRescheduleEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct PlanDragRescheduleEngineTests {
    private let push = UUID()
    private let pull = UUID()

    @Test func sameDayDrop_isNoOpAndLeavesOverridesUntouched() {
        let prior: [String: ScheduleDayOverride] = [
            "2026-12-21": ScheduleDayOverride(intent: .workout, planRef: .workout(push))
        ]
        let result = PlanDragRescheduleEngine.apply(
            sourceDayKey: "2026-12-21",
            targetDayKey: "2026-12-21",
            sourceResolved: .workout(.workout(push)),
            targetResolved: .workout(.workout(push)),
            currentOverrides: prior
        )
        #expect(result.kind == .noOp)
        #expect(!result.didChange)
        #expect(result.overrides == prior)
        #expect(result.undo == nil)
    }

    @Test func restSource_isNoOp() {
        let result = PlanDragRescheduleEngine.apply(
            sourceDayKey: "2026-12-21",
            targetDayKey: "2026-12-22",
            sourceResolved: .rest,
            targetResolved: .unscheduled,
            currentOverrides: [:]
        )
        #expect(result.kind == .noOp)
        #expect(result.overrides.isEmpty)
    }

    @Test func moveOntoEmptyDay_placesWorkoutAndMarksSourceRest() {
        let prior: [String: ScheduleDayOverride] = [
            "2026-12-20": ScheduleDayOverride(intent: .rest)
        ]
        let result = PlanDragRescheduleEngine.apply(
            sourceDayKey: "2026-12-21",
            targetDayKey: "2026-12-23",
            sourceResolved: .workout(.workout(push)),
            targetResolved: .unscheduled,
            currentOverrides: prior,
            sourceLabel: "Push A"
        )
        #expect(result.kind == .moved)
        #expect(result.didChange)
        #expect(result.overrides["2026-12-21"] == ScheduleDayOverride(intent: .rest))
        #expect(result.overrides["2026-12-23"] == ScheduleDayOverride(intent: .workout, planRef: .workout(push)))
        #expect(result.overrides["2026-12-20"] == ScheduleDayOverride(intent: .rest))
        #expect(result.undo?.message == "Moved Push A")
        #expect(result.undo?.priorOverrides == prior)
    }

    @Test func moveOntoRestDay_placesWorkoutAndMarksSourceRest() {
        let result = PlanDragRescheduleEngine.apply(
            sourceDayKey: "2026-12-21",
            targetDayKey: "2026-12-22",
            sourceResolved: .workout(.workout(push)),
            targetResolved: .rest,
            currentOverrides: [:],
            sourceLabel: "Push A"
        )
        #expect(result.kind == .moved)
        #expect(result.overrides["2026-12-22"]?.planRef == .workout(push))
        #expect(result.overrides["2026-12-21"]?.intent == .rest)
    }

    @Test func dropOntoOccupiedDay_swapsAssignments() {
        let result = PlanDragRescheduleEngine.apply(
            sourceDayKey: "2026-12-21",
            targetDayKey: "2026-12-23",
            sourceResolved: .workout(.workout(push)),
            targetResolved: .workout(.workout(pull)),
            currentOverrides: [:],
            sourceLabel: "Push A",
            targetLabel: "Pull A"
        )
        #expect(result.kind == .swapped)
        #expect(result.overrides["2026-12-21"] == ScheduleDayOverride(intent: .workout, planRef: .workout(pull)))
        #expect(result.overrides["2026-12-23"] == ScheduleDayOverride(intent: .workout, planRef: .workout(push)))
        #expect(result.undo?.message == "Swapped Push A and Pull A")
    }

    @Test func undo_restoresExactPriorOverrideMap() {
        let prior: [String: ScheduleDayOverride] = [
            "2026-12-19": ScheduleDayOverride(intent: .workout, planRef: .workout(pull)),
            "2026-12-24": ScheduleDayOverride(intent: .rest)
        ]
        let moved = PlanDragRescheduleEngine.apply(
            sourceDayKey: "2026-12-21",
            targetDayKey: "2026-12-22",
            sourceResolved: .workout(.workout(push)),
            targetResolved: .rest,
            currentOverrides: prior,
            sourceLabel: "Push A"
        )
        guard let undo = moved.undo else {
            Issue.record("Expected an undo token after a real move")
            return
        }
        #expect(PlanDragRescheduleEngine.undoIsStillValid(undo: undo, currentOverrides: moved.overrides))
        let restored = PlanDragRescheduleEngine.undoing(undo: undo, currentOverrides: moved.overrides)
        #expect(restored == prior)
        #expect(restored["2026-12-21"] == nil)
        #expect(restored["2026-12-22"] == nil)
    }

    @Test func undo_isIgnoredAfterALaterOverrideChange() {
        let moved = PlanDragRescheduleEngine.apply(
            sourceDayKey: "2026-12-21",
            targetDayKey: "2026-12-22",
            sourceResolved: .workout(.workout(push)),
            targetResolved: .unscheduled,
            currentOverrides: [:]
        )
        guard let undo = moved.undo else {
            Issue.record("Expected an undo token after a real move")
            return
        }
        var later = moved.overrides
        later["2026-12-23"] = ScheduleDayOverride(intent: .rest)
        #expect(!PlanDragRescheduleEngine.undoIsStillValid(undo: undo, currentOverrides: later))
        #expect(PlanDragRescheduleEngine.undoing(undo: undo, currentOverrides: later) == later)
    }
}
