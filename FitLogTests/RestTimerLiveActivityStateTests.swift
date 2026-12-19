//
//  RestTimerLiveActivityStateTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@MainActor
struct RestTimerLiveActivityStateTests {

    @Test func nextSetTarget_formatsPoundsAndKilograms() {
        let poundsDisplay = WeightStoreConversion.displayValue(storedPounds: 185, unit: .pounds)
        let poundsLabel = RestTimerLiveActivityFormatting.nextSetTarget(
            displayWeight: WeightStoreConversion.formatDisplay(poundsDisplay),
            unitLabel: WeightDisplayUnit.pounds.shortLabel,
            reps: 8
        )
        #expect(poundsLabel == "185 lb × 8")

        let storedFromKilograms = WeightStoreConversion.storedPounds(displayValue: 85, unit: .kilograms)
        let kilogramsDisplay = WeightStoreConversion.displayValue(
            storedPounds: storedFromKilograms,
            unit: .kilograms
        )
        let kilogramsLabel = RestTimerLiveActivityFormatting.nextSetTarget(
            displayWeight: WeightStoreConversion.formatDisplay(kilogramsDisplay),
            unitLabel: WeightDisplayUnit.kilograms.shortLabel,
            reps: 8
        )
        #expect(kilogramsLabel == "85 kg × 8")
    }

    @Test func addSeconds_extendsEndDateByFifteenSeconds() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let endDate = now.addingTimeInterval(40)
        let extended = RestTimerLiveActivityClock.extendedEndDate(
            currentEndDate: endDate,
            now: now,
            seconds: 15
        )
        #expect(extended.timeIntervalSince(endDate) == 15)
    }

    @Test func addSeconds_extendsFromNowWhenEndDateIsInThePast() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let expiredEnd = now.addingTimeInterval(-12)
        let extended = RestTimerLiveActivityClock.extendedEndDate(
            currentEndDate: expiredEnd,
            now: now,
            seconds: 15
        )
        #expect(extended.timeIntervalSince(now) == 15)
    }

    @Test func contentState_addSecondsPreservesMetadata() {
        let startedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let endDate = startedAt.addingTimeInterval(90)
        let state = RestTimerActivityAttributes.ContentState(
            startedAt: startedAt,
            endDate: endDate,
            exerciseName: "Bench Press",
            nextSetTarget: "185 lb × 8",
            setProgressLabel: "Set 3 of 4",
            isCompleted: false
        )
        let updated = state.addingTime(seconds: 15, now: startedAt.addingTimeInterval(10))
        #expect(updated.startedAt == startedAt)
        #expect(updated.endDate == endDate.addingTimeInterval(15))
        #expect(updated.exerciseName == "Bench Press")
        #expect(updated.nextSetTarget == "185 lb × 8")
        #expect(updated.setProgressLabel == "Set 3 of 4")
        #expect(updated.isCompleted == false)
    }

    @Test func command_roundTripPersistenceAndIdempotentReconcile() throws {
        let suiteName = "fitlog.tests.restTimer.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let bridge = RestTimerLiveActivityCommandBridge(defaults: defaults)

        let command = RestTimerControlCommand(
            id: UUID(),
            action: .addSeconds(15),
            issuedAt: Date(timeIntervalSince1970: 1_700_000_100),
            newEndDate: Date(timeIntervalSince1970: 1_700_000_190)
        )
        bridge.persist(command)

        let loaded = try #require(bridge.loadPendingCommand())
        #expect(loaded == command)

        let pending = bridge.reconcilePendingCommand()
        #expect(pending == command)

        #expect(bridge.markProcessedIfNeeded(command.id) == true)
        #expect(bridge.markProcessedIfNeeded(command.id) == false)
        #expect(bridge.hasProcessed(command.id) == true)

        bridge.persist(command)
        #expect(bridge.reconcilePendingCommand() == nil)
        #expect(bridge.loadPendingCommand() == nil)

        let replay = RestTimerControlCommand(
            id: command.id,
            action: .skip,
            issuedAt: Date(timeIntervalSince1970: 1_700_000_200),
            newEndDate: nil
        )
        bridge.persist(replay)
        bridge.removeQueuedCommand(id: replay.id)
        #expect(bridge.loadPendingCommand() == nil)
        #expect(bridge.reconcilePendingCommand() == nil)

        defaults.removePersistentDomain(forName: suiteName)
    }

    @Test func addSeconds_capsRemainingAtSixHundredSeconds() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let endDate = now.addingTimeInterval(590)
        let extended = RestTimerLiveActivityClock.extendedEndDate(
            currentEndDate: endDate,
            now: now,
            seconds: 15
        )
        #expect(extended.timeIntervalSince(now) == 600)
    }

    @Test func contentState_safeTimerIntervalAndCompletionTransitions() {
        let startedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let endDate = startedAt.addingTimeInterval(60)
        let running = RestTimerActivityAttributes.ContentState(
            startedAt: startedAt,
            endDate: endDate,
            exerciseName: "Squat",
            nextSetTarget: "225 lb × 5",
            setProgressLabel: "Set 2 of 4",
            isCompleted: false
        )
        #expect(running.safeTimerInterval == startedAt...endDate)
        #expect(running.shouldShowCompleted(at: startedAt.addingTimeInterval(10)) == false)
        #expect(running.shouldShowCompleted(at: endDate) == true)

        let inverted = RestTimerActivityAttributes.ContentState(
            startedAt: endDate,
            endDate: startedAt,
            exerciseName: "Squat",
            nextSetTarget: nil,
            setProgressLabel: "Set 2 of 4",
            isCompleted: false
        )
        #expect(inverted.safeTimerInterval == nil)

        let completed = running.completed()
        #expect(completed.isCompleted == true)
        #expect(completed.safeTimerInterval == nil)
        #expect(completed.shouldShowCompleted(at: startedAt) == true)
        #expect(
            RestTimerLiveActivityClock.safeTimerInterval(
                startedAt: startedAt,
                endDate: startedAt,
                isCompleted: false
            ) == nil
        )
    }

    @Test func contentState_decodesLegacyRemainingSecondsPayload() throws {
        struct LegacyState: Codable {
            var remainingSeconds: Int
            var headline: String
        }
        let data = try JSONEncoder().encode(LegacyState(remainingSeconds: 45, headline: "Rest between sets"))
        let decoded = try JSONDecoder().decode(RestTimerActivityAttributes.ContentState.self, from: data)
        #expect(decoded.exerciseName == "Rest between sets")
        #expect(decoded.isCompleted == false)
        #expect(decoded.endDate > decoded.startedAt)
        #expect(decoded.safeTimerInterval != nil)
    }
}
