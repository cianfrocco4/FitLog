import Foundation
import Testing
@testable import CarbideWatchSync

@Suite struct WatchUIDecisionsTests {
    @Test func crown_weight_lb_stepsByFiveAndClampsAtZero() {
        #expect(WatchCrownMath.applyWeightDelta(0, delta: 1, unit: .lb) == 5)
        #expect(WatchCrownMath.applyWeightDelta(135, delta: -1, unit: .lb) == 130)
        #expect(WatchCrownMath.applyWeightDelta(2, delta: -10, unit: .lb) == 0)
    }

    @Test func crown_weight_kg_stepsByTwoPointFive() {
        #expect(WatchCrownMath.weightStep(for: .kg) == 2.5)
        #expect(WatchCrownMath.applyWeightDelta(0, delta: 1, unit: .kg) == 2.5)
        #expect(WatchCrownMath.applyWeightDelta(10, delta: -1, unit: .kg) == 7.5)
    }

    @Test func crown_reps_stepsByOneAndClamps() {
        #expect(WatchCrownMath.applyRepsDelta(8, delta: 1) == 9)
        #expect(WatchCrownMath.applyRepsDelta(1, delta: -2) == 0)
    }

    @Test func restCountdown_formatsMinutesAndSeconds() {
        #expect(WatchRestCountdownFormat.label(secondsRemaining: 0) == "0:00")
        #expect(WatchRestCountdownFormat.label(secondsRemaining: 65) == "1:05")
        #expect(WatchRestCountdownFormat.label(secondsRemaining: -3) == "0:00")
    }

    @Test func hapticPolicy_firesOnceEach() {
        var policy = WatchRestHapticPolicy()
        #expect(policy.events(whenSecondsRemaining: 10).isEmpty)
        #expect(policy.events(whenSecondsRemaining: 3) == [.warningAtThreeSeconds])
        #expect(policy.events(whenSecondsRemaining: 2).isEmpty)
        #expect(policy.events(whenSecondsRemaining: 0) == [.completedAtZero])
        #expect(policy.events(whenSecondsRemaining: 0).isEmpty)
    }

    @Test func displayPhase_prefersConfirmationThenRestThenUnreachable() {
        let active = WatchWorkoutSnapshot(
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Bench",
            setIndex: 1,
            totalSets: 4,
            prefillWeight: 135,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: Date().addingTimeInterval(60),
            isActive: true
        )
        let now = Date()
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: active,
                isReachable: false,
                pendingSyncCount: 2,
                showingLogConfirmation: true,
                now: now
            ) == .logConfirmation
        )
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: active,
                isReachable: false,
                pendingSyncCount: 2,
                showingLogConfirmation: false,
                now: now
            ) == .restCountdown(showsUnreachableBanner: true)
        )
        let noRest = WatchWorkoutSnapshot(
            workoutId: active.workoutId,
            exerciseId: active.exerciseId,
            exerciseName: active.exerciseName,
            setIndex: active.setIndex,
            totalSets: active.totalSets,
            prefillWeight: active.prefillWeight,
            prefillReps: active.prefillReps,
            weightUnit: active.weightUnit,
            restEndsAt: nil,
            isActive: true
        )
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: noRest,
                isReachable: false,
                pendingSyncCount: 1,
                showingLogConfirmation: false,
                now: now
            ) == .activeSet(showsUnreachableBanner: true)
        )
        #expect(
            WatchWorkoutScreenSelector.idleUnreachablePendingCount(
                snapshot: noRest,
                isReachable: false,
                pendingSyncCount: 2
            ) == 2
        )
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: .inactive,
                isReachable: true,
                pendingSyncCount: 0,
                showingLogConfirmation: false,
                now: now
            ) == .idleNoWorkout
        )
    }
}