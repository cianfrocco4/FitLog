//
//  AdaptiveOverloadEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct AdaptiveOverloadEngineTests {
    private let now = AdaptiveOverloadEngineTests.fixedNow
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
        components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 1_766_145_600)
    }

    @Test func recommendationsAreDeterministic() {
        let input = makeInput(
            sessions: [topRangeSession(daysAgo: 1, rpe: 7.5)],
            readiness: measured(band: .good, score: 72)
        )
        let first = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        let second = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(first == second)
        #expect(first.disclaimer == ReadinessDailyPlanAdjustment.medicalFooter)
    }

    @Test func topOfRangeAtRPE75AndGoodReadinessIncreasesLoad() {
        let input = makeInput(
            sessions: [
                topRangeSession(daysAgo: 1, rpe: 7.5),
                workingSession(daysAgo: 4, weight: 135, reps: 10, rpe: 8.0),
            ],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .increaseLoad)
        #expect(result.targetReps == 8)
        #expect(result.targetRPE == 8.0)
        #expect(result.targetWeightLb > 135)
        #expect(result.disclaimer == "General fitness guidance — not medical advice.")
    }

    @Test func healthKitOffAddsFactorAndDoesNotFabricateBiometrics() {
        let input = makeInput(
            sessions: [topRangeSession(daysAgo: 1, rpe: 7.5)],
            readiness: nil
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.factors.contains { $0.summary == AdaptiveOverloadEngine.healthKitUnavailableFactor })
        let blob = ([result.headline] + result.factors.map(\.summary) + [result.disclaimer]).joined(separator: " ")
        #expect(blob.localizedCaseInsensitiveContains("HRV") == false)
        #expect(blob.localizedCaseInsensitiveContains("sleep") == false)
        #expect(blob.localizedCaseInsensitiveContains("bpm") == false)
        #expect(result.disclaimer == ReadinessDailyPlanAdjustment.medicalFooter)
        #expect(result.kind == .increaseLoad)
    }

    @Test func unmeasuredPlaceholderDoesNotCountAsReadiness() {
        let placeholder = ReadinessScore.placeholder(dayKey: "2026-12-19")
        #expect(placeholder.isMeasured == false)
        let input = makeInput(
            sessions: [topRangeSession(daysAgo: 1, rpe: 7.5)],
            readiness: placeholder
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.factors.contains { $0.summary == AdaptiveOverloadEngine.healthKitUnavailableFactor })
        #expect(result.kind == .increaseLoad)
    }

    @Test func topOfRangeAtRPE90AndModerateReadinessDoesNotJumpLoad() {
        let input = makeInput(
            sessions: [
                topRangeSession(daysAgo: 1, rpe: 9.0),
                workingSession(daysAgo: 4, weight: 135, reps: 11, rpe: 8.5),
            ],
            readiness: measured(band: .moderate, score: 55)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind != .increaseLoad)
        #expect(result.kind == .maintain)
        #expect(abs(result.targetWeightLb - 135) < 0.001)
        #expect(result.targetReps == 12)
        #expect(result.targetRPE == 8.0)
    }

    @Test func moderateReadinessAtTopOfRangeWithRPEAboveEightMaintains() {
        let input = makeInput(
            sessions: [
                topRangeSession(daysAgo: 1, rpe: 8.2),
                workingSession(daysAgo: 4, weight: 135, reps: 11, rpe: 8.0),
            ],
            readiness: measured(band: .moderate, score: 55)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .maintain)
        #expect(result.targetReps == 12)
        #expect(abs(result.targetWeightLb - 135) < 0.001)
        #expect(result.headline.localizedCaseInsensitiveContains("top of the range"))
    }

    @Test func warmupOnlyNewestSnapshotDoesNotZeroOutTargets() {
        let warmupOnly = ExerciseSessionSnapshot.fromLoggedSets(
            date: now.addingTimeInterval(-3_600),
            sets: [
                LoggedSet(
                    id: UUID(),
                    weight: 95,
                    reps: 8,
                    restTime: 60,
                    timestamp: now,
                    setType: .warmup
                )
            ]
        )
        #expect(warmupOnly.workingSets.isEmpty)
        let input = makeInput(
            sessions: [
                warmupOnly,
                topRangeSession(daysAgo: 2, rpe: 7.5),
                workingSession(daysAgo: 5, weight: 135, reps: 10, rpe: 8.0),
            ],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .increaseLoad)
        #expect(result.targetWeightLb > 135)
        #expect(result.targetReps == 8)
    }

    @Test func recommendationRoundTripsThroughCodable() throws {
        let result = AdaptiveOverloadEngine.recommend(
            makeInput(
                sessions: [topRangeSession(daysAgo: 1, rpe: 7.5)],
                readiness: measured(band: .good, score: 72)
            ),
            calendar: calendar
        )
        let data = try JSONEncoder().encode(result)
        let decoded = try JSONDecoder().decode(AdaptiveOverloadRecommendation.self, from: data)
        #expect(decoded == result)
        #expect(decoded.factors.first?.source == result.factors.first?.source)
    }

    @Test func twoRegressedSessionsAtRPE95ProactivelyDeloads() {
        let input = makeInput(
            sessions: [
                workingSession(daysAgo: 1, weight: 135, reps: 6, rpe: 9.5),
                workingSession(daysAgo: 4, weight: 135, reps: 6, rpe: 9.5),
            ],
            readiness: measured(band: .good, score: 70)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .proactiveDeload)
        #expect(result.targetRPE == 7.0)
        #expect(result.targetReps == 8)
        #expect(result.targetWeightLb < 135)
        #expect(result.targetSets >= 1)
    }

    @Test func threePlateauedSessionsHighRPEAndLowReadinessProactivelyDeloads() {
        let input = makeInput(
            sessions: plateauSessions(rpe: 9.0),
            readiness: measured(band: .low, score: 38)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .proactiveDeload)
        #expect(result.targetRPE == 7.0)
    }

    @Test func threePlateauedSessionsGoodReadinessUsesTechniqueReset() {
        let input = makeInput(
            sessions: plateauSessions(rpe: 8.0),
            readiness: measured(band: .good, score: 74)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .techniqueReset)
        #expect(result.targetReps == 12)
        #expect(result.targetRPE == 8.0)
        #expect(result.targetWeightLb < 135)
    }

    @Test func kilogramIncrementsRoundToQuarterAndHalfKilo() {
        let accessory = Exercise(
            id: UUID(),
            name: "Dumbbell Curl",
            description: "",
            targetedMuscles: [.biceps],
            exerciseRole: .isolation
        )
        let lightLb = WeightStoreConversion.storedPounds(displayValue: 12.5, unit: .kilograms)
        let accessoryInput = AdaptiveOverloadInput(
            exercise: accessory,
            targetRepRange: 8...12,
            recentSessions: [
                ExerciseSessionSnapshot(
                    date: now.addingTimeInterval(-86_400),
                    workingSets: workingSets(weight: lightLb, reps: 12, count: 3, rpe: 7.5)
                )
            ],
            readiness: measured(band: .good, score: 72),
            displayUnit: .kilograms,
            now: now
        )
        let accessoryResult = AdaptiveOverloadEngine.recommend(accessoryInput, calendar: calendar)
        #expect(accessoryResult.kind == .increaseLoad)
        let accessoryDisplay = WeightStoreConversion.displayValue(
            storedPounds: accessoryResult.targetWeightLb,
            unit: .kilograms
        )
        #expect(abs(accessoryDisplay - 15.0) < 0.001)
        let accessorySteps = accessoryDisplay / 2.5
        #expect(abs(accessorySteps - accessorySteps.rounded()) < 0.001)

        let compound = benchPress()
        let compoundLb = WeightStoreConversion.storedPounds(displayValue: 60, unit: .kilograms)
        let compoundInput = AdaptiveOverloadInput(
            exercise: compound,
            targetRepRange: 8...12,
            recentSessions: [
                ExerciseSessionSnapshot(
                    date: now.addingTimeInterval(-86_400),
                    workingSets: workingSets(weight: compoundLb, reps: 12, count: 3, rpe: 7.5)
                )
            ],
            readiness: measured(band: .good, score: 72),
            displayUnit: .kilograms,
            now: now
        )
        let compoundResult = AdaptiveOverloadEngine.recommend(compoundInput, calendar: calendar)
        #expect(compoundResult.kind == .increaseLoad)
        let compoundDisplay = WeightStoreConversion.displayValue(
            storedPounds: compoundResult.targetWeightLb,
            unit: .kilograms
        )
        #expect(abs(compoundDisplay - 62.5) < 0.001)
        let compoundSteps = compoundDisplay / 2.5
        #expect(abs(compoundSteps - compoundSteps.rounded()) < 0.001)
    }

    @Test func warmupSetsAreExcludedFromSnapshotMetrics() {
        let warmup = LoggedSet(
            id: UUID(),
            weight: 225,
            reps: 5,
            restTime: 60,
            timestamp: now,
            setType: .warmup,
            rpe: 6
        )
        let working = workingSets(weight: 135, reps: 12, count: 3, rpe: 7.5)
        let snapshot = ExerciseSessionSnapshot.fromLoggedSets(date: now, sets: [warmup] + working)
        #expect(snapshot.workingSets.count == 3)
        #expect(snapshot.workingSets.allSatisfy { $0.setType != .warmup })
        #expect(snapshot.topWeightLb == 135)
        #expect(snapshot.meanRPE == 7.5)

        let input = makeInput(
            sessions: [snapshot],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .increaseLoad)
        #expect(result.targetWeightLb < 200)
    }

    @Test func scheduledDeloadWeekTakesPriority() {
        let context = BlockContext(
            blockId: UUID(),
            focus: BlockFocus(kind: .hypertrophy),
            volumeMultiplier: 1.0,
            progressionStrategy: .doubleProgression,
            weekIndexInBlock: 3,
            isDeloadBlock: true,
            blockDurationWeeks: 4
        )
        let input = makeInput(
            sessions: [topRangeSession(daysAgo: 1, rpe: 7.5)],
            readiness: measured(band: .optimal, score: 88),
            blockContext: context
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .deload)
        #expect(result.targetRPE == 6.5)
        #expect(result.targetReps == 12)
    }

    @Test func lowReadinessHoldsOrReducesWithoutRegression() {
        let input = makeInput(
            sessions: [workingSession(daysAgo: 1, weight: 135, reps: 10, rpe: 8.0)],
            readiness: measured(band: .low, score: 40)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .holdOrReduce)
        #expect(result.targetRPE == 7.5)
        #expect(result.targetWeightLb < 135)
    }

    @Test func missingRPEIsNeutralAndLowersConfidenceWhenHealthKitIsOff() {
        let withRPE = AdaptiveOverloadEngine.recommend(
            makeInput(
                sessions: [
                    workingSession(daysAgo: 1, weight: 135, reps: 10, rpe: 8.0),
                    workingSession(daysAgo: 4, weight: 135, reps: 10, rpe: 8.0),
                    workingSession(daysAgo: 8, weight: 135, reps: 9, rpe: 8.0),
                ],
                readiness: measured(band: .good, score: 72)
            ),
            calendar: calendar
        )
        let withoutRPE = AdaptiveOverloadEngine.recommend(
            makeInput(
                sessions: [
                    workingSession(daysAgo: 1, weight: 135, reps: 10, rpe: nil),
                    workingSession(daysAgo: 4, weight: 135, reps: 10, rpe: nil),
                    workingSession(daysAgo: 8, weight: 135, reps: 9, rpe: nil),
                ],
                readiness: nil
            ),
            calendar: calendar
        )
        #expect(withoutRPE.factors.contains { $0.source == .rpeRir } == false)
        #expect(confidenceRank(withoutRPE.confidence) <= confidenceRank(withRPE.confidence))
    }

    @Test func rpeRIRMappingClampsAndClassifiesZones() {
        #expect(AdaptiveEffortMapping.rir(fromRPE: 8.0) == 2.0)
        #expect(AdaptiveEffortMapping.rir(fromRPE: 4.0) == 5.0)
        #expect(AdaptiveEffortMapping.rir(fromRPE: 10.0) == 0.0)
        #expect(AdaptiveEffortMapping.isSubmaximal(rpe: 7.5))
        #expect(AdaptiveEffortMapping.isProductive(rpe: 8.0))
        #expect(AdaptiveEffortMapping.isHighStrain(rpe: 9.0))
    }

    @Test func progressingWithoutTopOfRangeIncreasesReps() {
        let input = makeInput(
            sessions: [
                workingSession(daysAgo: 1, weight: 135, reps: 10, rpe: 8.0),
                workingSession(daysAgo: 4, weight: 135, reps: 9, rpe: 8.0),
            ],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .increaseReps)
        #expect(result.targetReps == 11)
        #expect(abs(result.targetWeightLb - 135) < 0.001)
    }

    @Test func stableSessionMaintainsLoadAndReps() {
        let input = makeInput(
            sessions: [
                workingSession(daysAgo: 1, weight: 135, reps: 10, rpe: 8.0),
                workingSession(daysAgo: 4, weight: 135, reps: 10, rpe: 8.0),
            ],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .maintain)
        #expect(result.targetReps == 10)
        #expect(abs(result.targetWeightLb - 135) < 0.001)
    }

    @Test func parseTargetRepRangeFallsBackByRole() {
        #expect(AdaptiveOverloadInput.parseTargetRepRange("8-12", exerciseRole: .accessory) == 8...12)
        #expect(AdaptiveOverloadInput.parseTargetRepRange("nope", exerciseRole: .compound) == 6...10)
        #expect(AdaptiveOverloadInput.parseTargetRepRange("", exerciseRole: .isolation) == 8...12)
    }

    @Test func fourteenDayGapAfterTopOfRangeHoldsOrReduces() {
        let latest = calendar.date(byAdding: .day, value: -14, to: now) ?? now.addingTimeInterval(-14 * 86_400)
        let input = makeInput(
            sessions: [
                ExerciseSessionSnapshot(
                    date: latest,
                    workingSets: workingSets(weight: 135, reps: 12, count: 3, rpe: 7.5)
                )
            ],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        let expected = EquipmentLoadIncrementResolver.snapStoredPounds(
            135 * 0.90,
            exercise: benchPress(),
            unit: .pounds,
            mode: .floor,
            currentWeightLb: 135
        )
        #expect(result.kind == .holdOrReduce)
        #expect(result.kind != .increaseLoad)
        #expect(abs(result.targetWeightLb - expected) < 0.001)
        #expect(abs(expected - 120) < 0.001)
        #expect(result.targetReps == 8)
        #expect(result.targetRPE == 7.0)
        #expect(result.headline == "Welcome back — ease in with a lighter comeback load.")
        #expect(result.factors.contains { $0.summary == "Returning after 14-day break" })
    }

    @Test func twentyEightDayGapUsesDeeperComebackRamp() {
        let latest = calendar.date(byAdding: .day, value: -28, to: now) ?? now.addingTimeInterval(-28 * 86_400)
        let input = makeInput(
            sessions: [
                ExerciseSessionSnapshot(
                    date: latest,
                    workingSets: workingSets(weight: 135, reps: 12, count: 3, rpe: 7.5)
                )
            ],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        let expected = EquipmentLoadIncrementResolver.snapStoredPounds(
            135 * 0.85,
            exercise: benchPress(),
            unit: .pounds,
            mode: .floor,
            currentWeightLb: 135
        )
        #expect(result.kind == .holdOrReduce)
        #expect(result.kind != .increaseLoad)
        #expect(abs(result.targetWeightLb - expected) < 0.001)
        #expect(abs(expected - 110) < 0.001)
        #expect(result.targetReps == 8)
        #expect(result.targetRPE == 6.5)
        #expect(result.headline == "Welcome back — start light and rebuild momentum.")
        #expect(result.factors.contains { $0.summary == "Returning after 28-day break" })
    }

    @Test func comebackTierBoundaries() {
        #expect(tier(daysAgo: 13) == .none)
        #expect(tier(daysAgo: 14) == .short)
        #expect(tier(daysAgo: 27) == .short)
        #expect(tier(daysAgo: 28) == .long)
    }

    @Test func comebackTierIgnoresMissingRPEAndReadiness() {
        let sessions = [topRangeSession(daysAgo: 21, rpe: nil)]
        let withoutSignals = AdaptiveOverloadEngine.comebackTier(
            recentSessions: sessions,
            now: now,
            calendar: calendar
        )
        let withSignals = AdaptiveOverloadEngine.comebackTier(
            recentSessions: [topRangeSession(daysAgo: 21, rpe: 7.5)],
            now: now,
            calendar: calendar
        )
        #expect(withoutSignals == .short)
        #expect(withoutSignals == withSignals)

        let input = makeInput(sessions: sessions, readiness: nil)
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .holdOrReduce)
        #expect(result.kind != .increaseLoad)
        #expect(result.factors.contains { $0.summary == "Returning after 21-day break" })
    }

    @Test func thirteenDayGapStillProgressesNormally() {
        let latest = calendar.date(byAdding: .day, value: -13, to: now) ?? now.addingTimeInterval(-13 * 86_400)
        let input = makeInput(
            sessions: [
                ExerciseSessionSnapshot(
                    date: latest,
                    workingSets: workingSets(weight: 135, reps: 12, count: 3, rpe: 7.5)
                )
            ],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .increaseLoad)
        #expect(result.targetWeightLb > 135)
        #expect(result.factors.contains { $0.summary.contains("break") } == false)
    }

    @Test func recentNonqualifyingSessionDoesNotTriggerComebackRamp() {
        let recentFailureOnly = ExerciseSessionSnapshot.fromLoggedSets(
            date: calendar.date(byAdding: .day, value: -1, to: now) ?? now.addingTimeInterval(-86_400),
            sets: [
                LoggedSet(
                    id: UUID(),
                    weight: 135,
                    reps: 3,
                    restTime: 90,
                    timestamp: now,
                    setType: .failure,
                    rpe: 10
                )
            ]
        )
        #expect(recentFailureOnly.workingSets.isEmpty)
        let olderTopRange = ExerciseSessionSnapshot(
            date: calendar.date(byAdding: .day, value: -20, to: now) ?? now.addingTimeInterval(-20 * 86_400),
            workingSets: workingSets(weight: 135, reps: 12, count: 3, rpe: 7.5)
        )
        let input = makeInput(
            sessions: [recentFailureOnly, olderTopRange],
            readiness: measured(band: .good, score: 72)
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .increaseLoad)
        #expect(result.kind != .holdOrReduce)
        #expect(result.targetWeightLb > 135)
        #expect(result.factors.contains { $0.summary.contains("break") } == false)
    }

    @Test func missingRPEAndNilHealthKitStillIncreaseLoadOnRecentTopOfRange() {
        let input = makeInput(
            sessions: [topRangeSession(daysAgo: 1, rpe: nil)],
            readiness: nil
        )
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .increaseLoad)
        #expect(result.targetWeightLb > 135)
        #expect(result.factors.contains { $0.summary == AdaptiveOverloadEngine.healthKitUnavailableFactor })
        #expect(result.factors.contains { $0.source == .rpeRir } == false)
    }

    @Test func zeroSessionsMaintainsConservativeDefaults() {
        let input = makeInput(sessions: [], readiness: nil)
        let result = AdaptiveOverloadEngine.recommend(input, calendar: calendar)
        #expect(result.kind == .maintain)
        #expect(result.targetSets >= 1)
        #expect(result.disclaimer == ReadinessDailyPlanAdjustment.medicalFooter)
    }

    // MARK: - Fixtures

    private func tier(daysAgo: Int) -> AdaptiveOverloadEngine.ComebackTier {
        AdaptiveOverloadEngine.comebackTier(
            recentSessions: [topRangeSession(daysAgo: daysAgo, rpe: 7.5)],
            now: now,
            calendar: calendar
        )
    }

    private func makeInput(
        sessions: [ExerciseSessionSnapshot],
        readiness: ReadinessScore?,
        blockContext: BlockContext? = nil
    ) -> AdaptiveOverloadInput {
        AdaptiveOverloadInput(
            exercise: benchPress(),
            targetRepRange: 8...12,
            recentSessions: sessions,
            readiness: readiness,
            blockContext: blockContext,
            displayUnit: .pounds,
            now: now
        )
    }

    private func benchPress() -> Exercise {
        Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE") ?? UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
    }

    private func topRangeSession(daysAgo: Int, rpe: Double?) -> ExerciseSessionSnapshot {
        workingSession(daysAgo: daysAgo, weight: 135, reps: 12, rpe: rpe)
    }

    private func workingSession(daysAgo: Int, weight: Double, reps: Int, rpe: Double?) -> ExerciseSessionSnapshot {
        let date = calendar.date(byAdding: .day, value: -daysAgo, to: now)
            ?? now.addingTimeInterval(TimeInterval(-daysAgo * 86_400))
        return ExerciseSessionSnapshot(
            date: date,
            workingSets: workingSets(weight: weight, reps: reps, count: 3, rpe: rpe)
        )
    }

    private func plateauSessions(rpe: Double) -> [ExerciseSessionSnapshot] {
        [
            workingSession(daysAgo: 1, weight: 135, reps: 10, rpe: rpe),
            workingSession(daysAgo: 4, weight: 135, reps: 10, rpe: rpe),
            workingSession(daysAgo: 8, weight: 135, reps: 10, rpe: rpe),
        ]
    }

    private func workingSets(weight: Double, reps: Int, count: Int, rpe: Double?) -> [LoggedSet] {
        (0..<count).map { index in
            LoggedSet(
                id: UUID(),
                weight: weight,
                reps: reps,
                restTime: 90,
                timestamp: now.addingTimeInterval(TimeInterval(index)),
                setType: .working,
                rpe: rpe
            )
        }
    }

    private func measured(band: ReadinessBand, score: Int) -> ReadinessScore {
        ReadinessScore(
            id: UUID(),
            dayKey: "2026-12-19",
            computedAt: now,
            score: score,
            band: band,
            summary: band.displayTitle,
            components: [
                ReadinessComponent(
                    kind: .sleep,
                    score: Double(score),
                    weight: 1,
                    detail: "Measured sleep available.",
                    isAvailable: true
                )
            ]
        )
    }

    private func confidenceRank(_ confidence: ReadinessDailyPlanAdjustment.Confidence) -> Int {
        switch confidence {
        case .low: return 0
        case .medium: return 1
        case .high: return 2
        }
    }
}
