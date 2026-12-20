//
//  TrainingProgramServiceTests.swift
//  FitLogTests
//
//  Direct coverage for the extracted training-program service, plus façade
//  parity checks that DataManager forwarding stays behavior-identical.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct TrainingProgramServiceTests {

    // MARK: - Persistence / dynamic state

    @Test func saveTrainingProgram_persistsAndDoesNotReportFailure() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var program = harness.program
        program.sessionsPerWeek = 5
        program.preferredWeekdays = [2, 4, 6]

        harness.service.saveTrainingProgram(program)

        #expect(harness.programStore.loadProgram()?.sessionsPerWeek == 5)
        #expect(harness.programStore.loadProgram()?.preferredWeekdays == [2, 4, 6])
        #expect(harness.reporter.alertMessage == nil)
    }

    @Test func saveDynamicProgramState_persistsAndSyncsIntoTrainingProgram() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let fixture = harness.materializedProgram(sessionsPerWeek: 4, preferredWeekdays: [2, 4, 6])
        harness.dynamic = fixture.state

        harness.saveDynamic()

        #expect(harness.dynamicStore.loadActiveState()?.program.id == fixture.state.program.id)
        #expect(harness.program.sessionsPerWeek == 4)
        #expect(harness.program.preferredWeekdays == [2, 4, 6])
        #expect(harness.program.cycleEntries == fixture.workoutIds.map { .workout($0) })
        #expect(harness.reporter.alertMessage == nil)
    }

    @Test func setDynamicProgramState_setsClearsAndSyncs() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let fixture = harness.materializedProgram(sessionsPerWeek: 3, preferredWeekdays: [2, 4, 6])

        harness.service.setDynamicProgramState(
            fixture.state,
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.dynamic?.program.id == fixture.state.program.id)
        #expect(harness.program.sessionsPerWeek == 3)
        #expect(harness.dynamicStore.loadActiveState()?.program.name == fixture.state.program.name)

        harness.service.setDynamicProgramState(
            nil,
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.dynamic == nil)
        #expect(harness.dynamicStore.loadActiveState() == nil)
        #expect(harness.program.sessionsPerWeek == 3)
    }

    @Test func saveDynamicProgramStateBlobOnly_writesWithoutSyncingTrainingProgram() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let fixture = harness.materializedProgram(sessionsPerWeek: 5, preferredWeekdays: [1, 3, 5])
        harness.program.sessionsPerWeek = 2

        harness.service.saveDynamicProgramStateBlobOnly(fixture.state)

        #expect(harness.dynamicStore.loadActiveState()?.program.defaultSessionsPerWeek == 5)
        #expect(harness.program.sessionsPerWeek == 2)
        #expect(harness.programStore.loadProgram() == nil)
    }

    // MARK: - Dynamic program updates

    @Test func setDynamicProgramBusyDay_shiftPolicyExtendsBlockShift() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var fixture = harness.materializedProgram(
            sessionsPerWeek: 7,
            preferredWeekdays: [1, 2, 3, 4, 5, 6, 7],
            busyDayPolicy: .shift
        )
        fixture.state.anchorDate = Calendar.current.startOfDay(for: Date())
        harness.dynamic = fixture.state
        let dayKey = TrainingProgramState.dayKey(for: Date())
        let blockId = fixture.state.program.blocks[0].id

        harness.service.setDynamicProgramBusyDay(
            dayKey: dayKey,
            isBusy: true,
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )

        #expect(harness.dynamic?.busyDayKeys.contains(dayKey) == true)
        #expect(harness.dynamic?.blockShiftDays[blockId] == 1)

        harness.service.setDynamicProgramBusyDay(
            dayKey: dayKey,
            isBusy: false,
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.dynamic?.busyDayKeys.contains(dayKey) == false)
        #expect(harness.dynamic?.blockShiftDays[blockId] == 1)
    }

    @Test func updateDynamicProgramName_trimsWhitespaceAndIgnoresEmpty() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        harness.dynamic = harness.materializedProgram().state
        harness.saveDynamic()

        harness.service.updateDynamicProgramName(
            "  Arena Block  ",
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.dynamic?.program.name == "Arena Block")

        harness.service.updateDynamicProgramName(
            "   ",
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.dynamic?.program.name == "Arena Block")
        #expect(harness.dynamicStore.loadActiveState()?.program.name == "Arena Block")
    }

    @Test func updateDynamicProgramSchedule_clampsSessionsAndFiltersWeekdays() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        harness.dynamic = harness.materializedProgram().state

        harness.service.updateDynamicProgramSchedule(
            sessionsPerWeek: 0,
            preferredWeekdays: [0, 2, 8, 6, 2],
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.dynamic?.program.defaultSessionsPerWeek == 1)
        #expect(harness.dynamic?.program.preferredWeekdays == [2, 2, 6])
        #expect(harness.program.sessionsPerWeek == 1)
        #expect(harness.program.preferredWeekdays == [2, 2, 6])

        harness.service.updateDynamicProgramSchedule(
            sessionsPerWeek: 9,
            preferredWeekdays: [1, 7],
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.dynamic?.program.defaultSessionsPerWeek == 7)
        #expect(harness.program.sessionsPerWeek == 7)
    }

    @Test func updateDynamicProgramBusyDayPolicyAndAnchorDate_persist() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        harness.dynamic = harness.materializedProgram().state
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let anchor = calendar.date(from: DateComponents(year: 2026, month: 4, day: 6, hour: 15))!

        harness.service.updateDynamicProgramBusyDayPolicy(
            .flexDay,
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        harness.service.updateDynamicProgramAnchorDate(
            anchor,
            calendar: calendar,
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )

        #expect(harness.dynamic?.program.busyDayPolicy == .flexDay)
        #expect(harness.dynamic?.anchorDate == calendar.startOfDay(for: anchor))
        #expect(harness.program.anchorDayKey == TrainingProgramState.dayKey(for: anchor, calendar: calendar))
        #expect(harness.dynamicStore.loadActiveState()?.program.busyDayPolicy == .flexDay)
    }

    // MARK: - Cycle fields / suggestions

    @Test func setTrainingCycleAndScheduleFields_updateProgram() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let push = UUID()
        let pull = UUID()
        let anchor = Date()

        harness.service.setTrainingCycleWorkoutIds(
            [push, pull],
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        harness.service.setTrainingSessionsPerWeek(
            9,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        harness.service.setTrainingPreferredWeekdays(
            [6, 2, 4],
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        harness.service.setTrainingAnchorDate(
            anchor,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )

        #expect(harness.program.cycleEntries == [.workout(push), .workout(pull)])
        #expect(harness.program.sessionsPerWeek == 7)
        #expect(harness.program.preferredWeekdays == [6, 2, 4])
        #expect(harness.program.anchorDayKey == TrainingProgramState.dayKey(for: anchor))

        harness.service.setTrainingCycleEntries(
            [.workout(pull)],
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.program.cycleEntries == [.workout(pull)])
        #expect(harness.programStore.loadProgram()?.cycleEntries == [.workout(pull)])
    }

    @Test func applyTrainingProgramSuggestion_resetsPhaseAndSkippedDays() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let ids = [UUID(), UUID()]
        harness.program.cyclePhaseOffset = 3
        harness.program.skippedCycleTrainingDayKeys = ["2026-01-01"]
        let anchor = Date()

        harness.service.applyTrainingProgramSuggestion(
            cycleWorkoutIds: ids,
            sessionsPerWeek: 0,
            preferredWeekdays: [2, 5],
            anchorDate: anchor,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )

        #expect(harness.program.cycleEntries == ids.map { .workout($0) })
        #expect(harness.program.sessionsPerWeek == 1)
        #expect(harness.program.preferredWeekdays == [2, 5])
        #expect(harness.program.cyclePhaseOffset == 0)
        #expect(harness.program.skippedCycleTrainingDayKeys.isEmpty)
        #expect(harness.program.anchorDayKey == TrainingProgramState.dayKey(for: anchor))
    }

    @Test func planCycleContextLineForCoach_describesEmptyAndConfiguredRotation() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let empty = harness.service.planCycleContextLineForCoach(
            trainingProgram: harness.program,
            planLabel: { _ in "Unused" }
        )
        #expect(empty.contains("No workout rotation configured yet"))

        let push = UUID()
        harness.program.cycleEntries = [.workout(push)]
        harness.program.sessionsPerWeek = 3
        harness.program.preferredWeekdays = [6, 2]
        harness.program.anchorDayKey = "2026-04-06"
        let line = harness.service.planCycleContextLineForCoach(
            trainingProgram: harness.program,
            planLabel: { _ in "Push" }
        )
        #expect(line.contains("Current rotation: Push"))
        #expect(line.contains("preferred weekdays: 2, 6"))
        #expect(line.contains("Anchor: 2026-04-06"))
    }

    // MARK: - Rotation skip / realign

    @Test func rotationSkipPreview_andSkipAdvanceLegacyCycle() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let push = Workout(id: UUID(), name: "Push", exercises: [])
        let pull = Workout(id: UUID(), name: "Pull", exercises: [])
        harness.workouts = [push, pull]
        harness.configureDailyCycle(ids: [push.id, pull.id])
        let today = Date()

        let preview = harness.skipPreview(on: today)
        #expect(preview?.currentName == "Push" || preview?.currentName == "Pull")
        #expect(preview?.nextName != preview?.currentName)
        #expect(preview != nil)

        let before = harness.program.cyclePhaseOffset
        harness.skipAdvance(on: today)
        #expect(harness.program.cyclePhaseOffset == (before + 1) % 2)
        let after = harness.skipPreview(on: today)
        #expect(after?.currentName == preview?.nextName)
    }

    @Test func rotationSkipPreview_nilWhenOverriddenOrSingleWorkout() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let push = Workout(id: UUID(), name: "Push", exercises: [])
        let pull = Workout(id: UUID(), name: "Pull", exercises: [])
        harness.workouts = [push, pull]
        harness.configureDailyCycle(ids: [push.id])
        #expect(harness.skipPreview(on: Date()) == nil)

        harness.configureDailyCycle(ids: [push.id, pull.id])
        let key = TrainingProgramState.dayKey(for: Date())
        harness.service.setTrainingDayOverride(
            dayKey: key,
            intent: .rest,
            trainingProgram: &harness.program
        )
        #expect(harness.skipPreview(on: Date()) == nil)
    }

    @Test func skipPlannedWorkoutAndAdvanceRotation_dynamicProgramAdvancesPhase() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let fixture = harness.materializedProgram(
            sessionsPerWeek: 7,
            preferredWeekdays: [1, 2, 3, 4, 5, 6, 7],
            templateCount: 2
        )
        harness.workouts = [
            Workout(id: fixture.workoutIds[0], name: "Push", exercises: []),
            Workout(id: fixture.workoutIds[1], name: "Pull", exercises: [])
        ]
        var state = fixture.state
        state.anchorDate = Calendar.current.startOfDay(for: Date())
        harness.service.setDynamicProgramState(
            state,
            dynamicProgramState: &harness.dynamic,
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )

        let preview = harness.skipPreview(on: Date())
        #expect(preview != nil)
        harness.skipAdvance(on: Date())
        #expect(harness.dynamic?.rotationPhaseOffset == 1)
        #expect(harness.skipPreview(on: Date())?.currentName == preview?.nextName)
    }

    @Test func realignTrainingCycleAnchor_setsAnchorAndPhaseForChosenWorkout() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let push = UUID()
        let pull = UUID()
        harness.configureDailyCycle(ids: [push, pull])
        let date = Date()

        harness.service.realignTrainingCycleAnchor(
            to: date,
            for: .workout(pull),
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )

        #expect(harness.program.anchorDayKey == TrainingProgramState.dayKey(for: date))
        #expect(harness.program.cyclePhaseOffset == 1)

        harness.service.realignTrainingCycleAnchor(
            to: date,
            for: .workout(UUID()),
            trainingProgram: &harness.program,
            applyAfterFreezingPast: harness.freeze
        )
        #expect(harness.program.cyclePhaseOffset == 1)
    }

    // MARK: - Missed sessions

    @Test func outstandingMissedMakeups_honorsLimitAndOrdering() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        let fixture = harness.monWedFriProgram(calendar: calendar)
        let friWeek2 = calendar.date(byAdding: .day, value: 7, to: fixture.fri)!
        let friKey1 = TrainingProgramState.dayKey(for: fixture.fri, calendar: calendar)
        let friKey2 = TrainingProgramState.dayKey(for: friWeek2, calendar: calendar)
        var state = fixture.state
        state.skippedProgramTrainingDayKeys = [friKey2, friKey1]
        harness.workouts = [
            Workout(id: fixture.workoutIds[0], name: "Push", exercises: []),
            Workout(id: fixture.workoutIds[1], name: "Pull", exercises: []),
            Workout(id: fixture.workoutIds[2], name: "Legs", exercises: [])
        ]

        let all = harness.service.outstandingMissedMakeups(
            calendar: calendar,
            dynamicProgramState: state,
            userWorkouts: harness.workouts
        )
        #expect(all.count == 2)
        #expect(all[0].dayKey == friKey1)
        #expect(all[1].dayKey == friKey2)
        #expect(all[0].workout.name == "Legs")

        let limited = harness.service.outstandingMissedMakeups(
            calendar: calendar,
            limit: 1,
            dynamicProgramState: state,
            userWorkouts: harness.workouts
        )
        #expect(limited.count == 1)
        #expect(limited[0].dayKey == friKey1)

        #expect(
            harness.service.outstandingMissedMakeups(
                calendar: calendar,
                limit: 0,
                dynamicProgramState: state,
                userWorkouts: harness.workouts
            ).isEmpty
        )
    }

    @Test func reconcileSkippedCycleTrainingDays_legacyClearsSkipsWhenCycleEmpty() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        harness.program.cycleEntries = []
        harness.program.skippedCycleTrainingDayKeys = ["2026-01-02"]

        harness.reconcile()

        #expect(harness.program.skippedCycleTrainingDayKeys.isEmpty)
        #expect(harness.programStore.loadProgram()?.skippedCycleTrainingDayKeys.isEmpty == true)
    }

    @Test func reconcileSkippedCycleTrainingDays_dynamicMarksPastMissesAndInvokesBlockTransition() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let anchor = calendar.date(byAdding: .day, value: -8, to: today)!
        let fixture = harness.twoBlockProgram(anchor: anchor, durationWeeks: 1)
        harness.workouts = fixture.workoutIds.map { Workout(id: $0, name: "Day", exercises: []) }
        harness.dynamic = fixture.state
        harness.program.dayOverrides = [:]

        var posted: [(PeriodizationEngine, DynamicProgramState)] = []
        var programState = harness.program
        var dynamicState = harness.dynamic
        let programSnapshot = programState
        let dynamicSnapshot = dynamicState
        harness.service.reconcileSkippedCycleTrainingDays(
            calendar: calendar,
            trainingProgram: &programState,
            dynamicProgramState: &dynamicState,
            completedSessions: [],
            resolvedScheduleDay: { date, cal in
                Harness.resolveScheduleDay(
                    date: date,
                    calendar: cal,
                    program: programSnapshot,
                    dynamic: dynamicSnapshot
                )
            },
            primaryCompletedSession: { _, _ in nil },
            applyAfterFreezingPast: harness.freeze,
            postBlockTransitionIfNeeded: { engine, state, _ in
                posted.append((engine, state))
            }
        )
        harness.program = programState
        harness.dynamic = dynamicState

        #expect(harness.dynamic?.completedBlockIds.contains(fixture.state.program.blocks[0].id) == true)
        #expect(!(harness.dynamic?.skippedProgramTrainingDayKeys.isEmpty ?? true))
        #expect(posted.count == 1)
        #expect(harness.dynamicStore.loadActiveState()?.completedBlockIds.contains(fixture.state.program.blocks[0].id) == true)

        programState = harness.program
        dynamicState = harness.dynamic
        let programSnapshotAfterFirst = programState
        let dynamicSnapshotAfterFirst = dynamicState
        harness.service.reconcileSkippedCycleTrainingDays(
            calendar: calendar,
            trainingProgram: &programState,
            dynamicProgramState: &dynamicState,
            completedSessions: [],
            resolvedScheduleDay: { date, cal in
                Harness.resolveScheduleDay(
                    date: date,
                    calendar: cal,
                    program: programSnapshotAfterFirst,
                    dynamic: dynamicSnapshotAfterFirst
                )
            },
            primaryCompletedSession: { _, _ in nil },
            applyAfterFreezingPast: harness.freeze,
            postBlockTransitionIfNeeded: { engine, state, _ in
                posted.append((engine, state))
            }
        )
        harness.program = programState
        harness.dynamic = dynamicState
        #expect(posted.count == 2)
    }

    // MARK: - Overrides / display names

    @Test func dayAndWeekOverrides_persistAndPruneInherit() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let workoutId = UUID()
        let dayKey = "2026-12-21"
        let weekKey = "2026-W52"

        harness.service.setTrainingDayOverride(
            dayKey: dayKey,
            intent: .workout,
            planRef: .workout(workoutId),
            trainingProgram: &harness.program
        )
        #expect(harness.program.dayOverrides[dayKey]?.intent == .workout)
        #expect(harness.program.dayOverrides[dayKey]?.planRef == .workout(workoutId))

        harness.service.clearTrainingDayOverride(dayKey: dayKey, trainingProgram: &harness.program)
        #expect(harness.program.dayOverrides[dayKey] == nil)

        harness.service.setWeekDayOverride(
            weekKey: weekKey,
            weekday: 2,
            intent: .rest,
            trainingProgram: &harness.program
        )
        harness.service.setWeekDayOverride(
            weekKey: weekKey,
            weekday: 4,
            intent: .workout,
            planRef: .workout(workoutId),
            trainingProgram: &harness.program
        )
        #expect(harness.program.weekOverrides[weekKey]?.weekdayOverrides.count == 2)

        harness.service.setWeekDayOverride(
            weekKey: weekKey,
            weekday: 2,
            intent: .inherit,
            trainingProgram: &harness.program
        )
        #expect(harness.program.weekOverrides[weekKey]?.weekdayOverrides["2"] == nil)
        #expect(harness.program.weekOverrides[weekKey]?.weekdayOverrides["4"]?.intent == .workout)

        harness.service.setWeekDayOverride(
            weekKey: weekKey,
            weekday: 4,
            intent: .inherit,
            trainingProgram: &harness.program
        )
        #expect(harness.program.weekOverrides[weekKey] == nil)

        harness.service.setWeekDayOverride(
            weekKey: weekKey,
            weekday: 3,
            intent: .rest,
            trainingProgram: &harness.program
        )
        harness.service.clearWeekOverride(weekKey: weekKey, trainingProgram: &harness.program)
        #expect(harness.program.weekOverrides[weekKey] == nil)
        #expect(harness.programStore.loadProgram()?.weekOverrides[weekKey] == nil)
        #expect(harness.reporter.alertMessage == nil)
    }

    @Test func workoutDisplayName_returnsLibraryNameOrMissingFallback() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let workout = Workout(id: UUID(), name: "Tempo Squat", exercises: [])
        #expect(
            harness.service.workoutDisplayName(forWorkoutId: workout.id, userWorkouts: [workout]) == "Tempo Squat"
        )
        #expect(
            harness.service.workoutDisplayName(forWorkoutId: UUID(), userWorkouts: [workout]) == "Missing workout"
        )
    }

    // MARK: - Façade parity

    @Test func facade_dynamicProgramSetClearAndUpdates_matchServiceBehavior() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        var state = DataManagerTestSupport.sampleDynamicProgramState(sessionsPerWeek: 4)
        state.anchorDate = Calendar.current.startOfDay(for: Date())

        dm.setDynamicProgramState(state)
        #expect(dm.dynamicProgramState?.program.id == state.program.id)
        #expect(dm.trainingProgram.sessionsPerWeek == 4)
        #expect(dm.trainingProgram.preferredWeekdays == [2, 4, 6])

        dm.updateDynamicProgramName("  Facade Program  ")
        #expect(dm.dynamicProgramState?.program.name == "Facade Program")
        dm.updateDynamicProgramName("   ")
        #expect(dm.dynamicProgramState?.program.name == "Facade Program")

        dm.updateDynamicProgramSchedule(sessionsPerWeek: 12, preferredWeekdays: [9, 3, 1])
        #expect(dm.dynamicProgramState?.program.defaultSessionsPerWeek == 7)
        #expect(dm.dynamicProgramState?.program.preferredWeekdays == [1, 3])
        #expect(dm.trainingProgram.sessionsPerWeek == 7)

        dm.updateDynamicProgramBusyDayPolicy(.shift)
        #expect(dm.dynamicProgramState?.program.busyDayPolicy == .shift)

        let dayKey = TrainingProgramState.dayKey(for: Date())
        dm.setDynamicProgramBusyDay(dayKey: dayKey, isBusy: true)
        #expect(dm.dynamicProgramState?.busyDayKeys.contains(dayKey) == true)
        #expect(dm.dynamicProgramState?.blockShiftDays[state.program.blocks[0].id] == 1)

        let newAnchor = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        dm.updateDynamicProgramAnchorDate(newAnchor)
        #expect(dm.dynamicProgramState?.anchorDate == Calendar.current.startOfDay(for: newAnchor))

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.dynamicProgramState?.program.name == "Facade Program")
        #expect(reloaded.trainingProgram.sessionsPerWeek == 7)

        reloaded.setDynamicProgramState(nil)
        #expect(reloaded.dynamicProgramState == nil)
        let afterClear = DataManager(modelContainer: container)
        #expect(afterClear.dynamicProgramState == nil)
        #expect(afterClear.dynamicProgramStore.loadActiveState() == nil)
    }

    @Test func facade_cycleOverridesSkipAndMakeups_persistAndReload() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let push = dm.createWorkout(name: "Push")
        let pull = dm.createWorkout(name: "Pull")
        dm.setTrainingCycleWorkoutIds([push, pull])
        dm.setTrainingSessionsPerWeek(7)
        dm.setTrainingPreferredWeekdays([1, 2, 3, 4, 5, 6, 7])
        dm.setTrainingAnchorDate(Date())

        let preview = dm.rotationSkipPreview()
        #expect(preview != nil)
        dm.skipPlannedWorkoutAndAdvanceRotation()
        #expect(dm.trainingProgram.cyclePhaseOffset == 1)

        dm.realignTrainingCycleAnchor(to: Date(), for: .workout(pull))
        #expect(dm.trainingProgram.cyclePhaseOffset == 1)

        let dayKey = "2026-12-21"
        dm.setTrainingDayOverride(dayKey: dayKey, intent: .rest)
        #expect(dm.trainingProgram.dayOverrides[dayKey]?.intent == .rest)
        dm.clearTrainingDayOverride(dayKey: dayKey)
        #expect(dm.trainingProgram.dayOverrides[dayKey] == nil)

        let weekKey = TrainingProgramState.isoWeekKey(for: Date())
        dm.setWeekDayOverride(weekKey: weekKey, weekday: 2, intent: .rest)
        dm.setWeekDayOverride(weekKey: weekKey, weekday: 2, intent: .inherit)
        #expect(dm.trainingProgram.weekOverrides[weekKey] == nil)
        dm.setWeekDayOverride(weekKey: weekKey, weekday: 3, intent: .workout, planRef: .workout(push))
        dm.clearWeekOverride(weekKey: weekKey)
        #expect(dm.trainingProgram.weekOverrides[weekKey] == nil)

        #expect(dm.workoutDisplayName(forWorkoutId: push) == "Push")
        #expect(dm.workoutDisplayName(forWorkoutId: UUID()) == "Missing workout")

        dm.applyTrainingProgramSuggestion(
            cycleWorkoutIds: [push, pull],
            sessionsPerWeek: 4,
            preferredWeekdays: [2, 4, 6]
        )
        #expect(dm.trainingProgram.sessionsPerWeek == 4)
        #expect(dm.planCycleContextLineForCoach().contains("Push"))

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.trainingProgram.cycleEntries == [.workout(push), .workout(pull)])
        #expect(reloaded.trainingProgram.sessionsPerWeek == 4)
    }

    @Test func facade_reconcileBlockTransition_postsOncePerBlockChange() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let firstAnchor = today
        var state = Self.twoBlockState(anchor: firstAnchor, durationWeeks: 1)
        dm.setDynamicProgramState(state)
        _ = dm.resolvedScheduleDay(for: today)

        var notes = 0
        let token = NotificationCenter.default.addObserver(
            forName: .fitlogDynamicProgramBlockChanged,
            object: nil,
            queue: nil
        ) { _ in
            notes += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }

        state.anchorDate = calendar.date(byAdding: .day, value: -8, to: today)!
        dm.dynamicProgramState = state
        dm.saveDynamicProgramState()
        dm.reconcileSkippedCycleTrainingDays()
        #expect(notes == 1)
        #expect(dm.dynamicProgramState?.completedBlockIds.contains(state.program.blocks[0].id) == true)

        dm.reconcileSkippedCycleTrainingDays()
        #expect(notes == 1)
    }

    @Test func facade_outstandingMissedMakeups_matchesExistingOrderingContract() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let fixture = harness.monWedFriProgram(calendar: calendar)
        let friWeek2 = calendar.date(byAdding: .day, value: 7, to: fixture.fri)!
        var state = fixture.state
        state.skippedProgramTrainingDayKeys = [
            TrainingProgramState.dayKey(for: friWeek2, calendar: calendar),
            TrainingProgramState.dayKey(for: fixture.fri, calendar: calendar)
        ]

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dynamicProgramState = state
        dm.userWorkouts = [
            Workout(id: fixture.workoutIds[0], name: "Push", exercises: []),
            Workout(id: fixture.workoutIds[1], name: "Pull", exercises: []),
            Workout(id: fixture.workoutIds[2], name: "Legs", exercises: [])
        ]

        let makeups = dm.outstandingMissedMakeups(calendar: calendar)
        #expect(makeups.count == 2)
        #expect(makeups[0].workout.name == "Legs")
        #expect(dm.outstandingMissedMakeups(calendar: calendar, limit: 1).count == 1)
    }
}

// MARK: - Fixtures

extension TrainingProgramServiceTests {
    static func twoBlockState(anchor: Date, durationWeeks: Int) -> DynamicProgramState {
        let slot = SplitBuilderEditableSlot(
            label: "Main",
            targetMuscleNames: [MuscleGroup.chest.rawValue],
            sets: 3,
            reps: "8"
        )
        let templateA = BlockWeeklyTemplate(dayName: "A", focus: "A", slots: [slot])
        let templateB = BlockWeeklyTemplate(dayName: "B", focus: "B", slots: [slot])
        let block1 = ProgramBlock(
            name: "Base",
            focus: BlockFocus(kind: .general),
            durationWeeks: durationWeeks,
            weeklyTemplates: [templateA]
        )
        let block2 = ProgramBlock(
            name: "Build",
            focus: BlockFocus(kind: .hypertrophy),
            durationWeeks: durationWeeks,
            weeklyTemplates: [templateB]
        )
        let program = DynamicProgram(
            name: "Two Block",
            blocks: [block1, block2],
            defaultSessionsPerWeek: 7,
            preferredWeekdays: [1, 2, 3, 4, 5, 6, 7]
        )
        let workoutA = UUID()
        let workoutB = UUID()
        return DynamicProgramState(
            program: program,
            anchorDate: anchor,
            materializedTemplateWorkoutIds: [
                templateA.id: workoutA,
                templateB.id: workoutB
            ]
        )
    }
}

@MainActor
private final class Harness {
    let container: ModelContainer
    let programStore: TrainingProgramStore
    let dynamicStore: DynamicProgramStore
    let reporter: PersistenceFailureReporter
    let service: TrainingProgramService
    var program: TrainingProgramState
    var dynamic: DynamicProgramState?
    var workouts: [Workout] = []
    var sessions: [WorkoutSession] = []

    static func make() throws -> Harness {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let context = ModelContext(container)
        let reporter = PersistenceFailureReporter()
        let programStore = TrainingProgramStore(modelContext: context)
        let dynamicStore = DynamicProgramStore(modelContext: context)
        let service = TrainingProgramService(
            programPersistence: programStore,
            dynamicPersistence: dynamicStore,
            failureReporter: reporter
        )
        return Harness(
            container: container,
            programStore: programStore,
            dynamicStore: dynamicStore,
            reporter: reporter,
            service: service,
            program: TrainingProgramState.empty(anchorDayKey: TrainingProgramState.dayKey(for: Date()))
        )
    }

    init(
        container: ModelContainer,
        programStore: TrainingProgramStore,
        dynamicStore: DynamicProgramStore,
        reporter: PersistenceFailureReporter,
        service: TrainingProgramService,
        program: TrainingProgramState
    ) {
        self.container = container
        self.programStore = programStore
        self.dynamicStore = dynamicStore
        self.reporter = reporter
        self.service = service
        self.program = program
    }

    func cleanup() {}

    var freeze: TrainingProgramService.ApplyAfterFreezingPast {
        { newProgram, _ in
            self.service.saveTrainingProgram(newProgram)
            return newProgram
        }
    }

    var planLabel: (WorkoutPlanRef) -> String {
        { ref in
            self.workouts.first(where: { $0.id == ref.libraryWorkoutId })?.name ?? "Missing workout"
        }
    }

    var resolvedScheduleDay: (Date, Calendar) -> ResolvedScheduleDay {
        { date, calendar in
            Self.resolveScheduleDay(
                date: date,
                calendar: calendar,
                program: self.program,
                dynamic: self.dynamic
            )
        }
    }

    /// Snapshot closures so skip/reconcile can take `inout` program state without overlapping access.
    func skipAdvance(on date: Date) {
        var programState = program
        var dynamicState = dynamic
        let workoutsSnapshot = workouts
        let programSnapshot = programState
        let dynamicSnapshot = dynamicState
        service.skipPlannedWorkoutAndAdvanceRotation(
            on: date,
            trainingProgram: &programState,
            dynamicProgramState: &dynamicState,
            planLabel: { ref in
                workoutsSnapshot.first(where: { $0.id == ref.libraryWorkoutId })?.name ?? "Missing workout"
            },
            resolvedScheduleDay: { date, calendar in
                Self.resolveScheduleDay(
                    date: date,
                    calendar: calendar,
                    program: programSnapshot,
                    dynamic: dynamicSnapshot
                )
            },
            applyAfterFreezingPast: freeze
        )
        program = programState
        dynamic = dynamicState
    }

    static func resolveScheduleDay(
        date: Date,
        calendar: Calendar,
        program: TrainingProgramState,
        dynamic: DynamicProgramState?
    ) -> ResolvedScheduleDay {
        let todayStart = calendar.startOfDay(for: Date())
        let dateStart = calendar.startOfDay(for: date)
        if dateStart < todayStart {
            return .unscheduled
        }
        let engine = TrainingScheduleEngine(calendar: calendar)
        if let overridden = engine.resolveOverriddenDay(date: date, program: program) {
            return overridden
        }
        if let dyn = dynamic {
            switch PeriodizationEngine(calendar: calendar).resolvedTemplateDay(on: date, state: dyn) {
            case .rest:
                return .rest
            case .unscheduled:
                return .unscheduled
            case .training(let template), .flex(let template):
                if let workoutId = dyn.materializedTemplateWorkoutIds[template.id] {
                    return .workout(.workout(workoutId))
                }
                return .unscheduled
            }
        }
        return engine.defaultPlan(for: date, program: program)
    }

    func saveDynamic() {
        service.saveDynamicProgramState(
            dynamicProgramState: dynamic,
            trainingProgram: &program,
            applyAfterFreezingPast: freeze
        )
    }

    func skipPreview(on date: Date) -> (currentName: String, nextName: String)? {
        service.rotationSkipPreview(
            on: date,
            trainingProgram: program,
            dynamicProgramState: dynamic,
            planLabel: planLabel,
            resolvedScheduleDay: resolvedScheduleDay
        )
    }

    func reconcile() {
        var programState = program
        var dynamicState = dynamic
        let programSnapshot = programState
        let dynamicSnapshot = dynamicState
        let completed = sessions
        service.reconcileSkippedCycleTrainingDays(
            trainingProgram: &programState,
            dynamicProgramState: &dynamicState,
            completedSessions: completed,
            resolvedScheduleDay: { date, calendar in
                Self.resolveScheduleDay(
                    date: date,
                    calendar: calendar,
                    program: programSnapshot,
                    dynamic: dynamicSnapshot
                )
            },
            primaryCompletedSession: { _, _ in nil },
            applyAfterFreezingPast: freeze,
            postBlockTransitionIfNeeded: { _, _, _ in }
        )
        program = programState
        dynamic = dynamicState
    }

    func configureDailyCycle(ids: [UUID]) {
        program.cycleEntries = ids.map { .workout($0) }
        program.sessionsPerWeek = 7
        program.preferredWeekdays = [1, 2, 3, 4, 5, 6, 7]
        program.anchorDayKey = TrainingProgramState.dayKey(for: Date())
        program.cyclePhaseOffset = 0
        program.skippedCycleTrainingDayKeys = []
        program.dayOverrides = [:]
        program.weekOverrides = [:]
    }

    struct MaterializedProgram {
        var state: DynamicProgramState
        var workoutIds: [UUID]
    }

    func materializedProgram(
        sessionsPerWeek: Int = 3,
        preferredWeekdays: [Int] = [2, 4, 6],
        busyDayPolicy: BusyDayPolicy = .skip,
        templateCount: Int = 1
    ) -> MaterializedProgram {
        let slot = SplitBuilderEditableSlot(
            label: "Bench Press",
            targetMuscleNames: ["chest"],
            sets: 3,
            reps: "8"
        )
        let templates = (0 ..< templateCount).map { index in
            BlockWeeklyTemplate(dayName: "Day \(index + 1)", focus: "Focus", slots: [slot])
        }
        let workoutIds = templates.map { _ in UUID() }
        let block = ProgramBlock(
            name: "Base",
            focus: BlockFocus(kind: .general, emphasisLabel: ""),
            durationWeeks: 4,
            weeklyTemplates: templates,
            progressionStrategy: .doubleProgression
        )
        let program = DynamicProgram(
            name: "Characterization Block",
            blocks: [block],
            defaultSessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: preferredWeekdays,
            busyDayPolicy: busyDayPolicy
        )
        let state = DynamicProgramState(
            program: program,
            anchorDate: Calendar.current.startOfDay(for: Date()),
            materializedTemplateWorkoutIds: Dictionary(uniqueKeysWithValues: zip(templates.map(\.id), workoutIds))
        )
        return MaterializedProgram(state: state, workoutIds: workoutIds)
    }

    func monWedFriProgram(calendar: Calendar) -> (
        state: DynamicProgramState,
        fri: Date,
        workoutIds: [UUID]
    ) {
        let anchor = calendar.date(from: DateComponents(year: 2026, month: 3, day: 16))!
        let fri = calendar.date(byAdding: .day, value: 4, to: anchor)!
        let slot = SplitBuilderEditableSlot(
            label: "Main",
            targetMuscleNames: [MuscleGroup.chest.rawValue],
            sets: 3,
            reps: "8-12"
        )
        let templates = [
            BlockWeeklyTemplate(id: UUID(), dayName: "Push", focus: "Push", slots: [slot]),
            BlockWeeklyTemplate(id: UUID(), dayName: "Pull", focus: "Pull", slots: [slot]),
            BlockWeeklyTemplate(id: UUID(), dayName: "Legs", focus: "Legs", slots: [slot])
        ]
        let workoutIds = [UUID(), UUID(), UUID()]
        let block = ProgramBlock(
            name: "Block 1",
            focus: BlockFocus(kind: .hypertrophy),
            durationWeeks: 8,
            weeklyTemplates: templates
        )
        let program = DynamicProgram(
            name: "Test",
            blocks: [block],
            defaultSessionsPerWeek: 3,
            preferredWeekdays: [2, 4, 6]
        )
        let state = DynamicProgramState(
            program: program,
            anchorDate: anchor,
            materializedTemplateWorkoutIds: Dictionary(uniqueKeysWithValues: zip(templates.map(\.id), workoutIds))
        )
        return (state, fri, workoutIds)
    }

    func twoBlockProgram(anchor: Date, durationWeeks: Int) -> MaterializedProgram {
        let state = TrainingProgramServiceTests.twoBlockState(anchor: anchor, durationWeeks: durationWeeks)
        let workoutIds = state.program.blocks.flatMap { block in
            block.weeklyTemplates.compactMap { state.materializedTemplateWorkoutIds[$0.id] }
        }
        return MaterializedProgram(state: state, workoutIds: workoutIds)
    }
}
