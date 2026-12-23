//
//  ReadinessViewModelStabilityTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

final class StubReadinessHealthReader: ReadinessHealthMetricsReading {
    var isHealthDataAvailable = true
    var requestStatus: HomeAppleHealthRequestStatus = .shouldRequest
    var inputs: ReadinessInputs = .empty
    var fetchError: Error?
    var requestAuthorizationCallCount = 0
    var fetchDelayNanoseconds: UInt64 = 0

    func authorizationRequestStatus() async -> HomeAppleHealthRequestStatus {
        isHealthDataAvailable ? requestStatus : .unavailable
    }

    func requestAuthorization() async throws {
        requestAuthorizationCallCount += 1
        requestStatus = .alreadyRequested
    }

    func fetchInputs(
        trainingLoad: (recentHardSets: Int, typicalHardSets72h: Double),
        morningOf: Date?,
        firstWorkoutStart: Date?,
        calendar: Calendar
    ) async throws -> ReadinessInputs {
        if fetchDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: fetchDelayNanoseconds)
        }
        if let fetchError { throw fetchError }
        var resolved = inputs
        resolved.recentHardSets = trainingLoad.recentHardSets
        resolved.typicalHardSets72h = trainingLoad.typicalHardSets72h
        return resolved
    }
}

struct ReadinessViewModelStabilityTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    @Test @MainActor func chestDay_healthBacked_intradayRefreshKeepsMorningScore() async throws {
        let env = try makeEnvironment(authorized: true)
        env.reader.inputs = healthInputs(hrv: 90, rhr: 50, sleep: 7.8)
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        let morningScore = try #require(env.viewModel.todayScore)
        #expect(morningScore.score >= 80)
        #expect(env.viewModel.latestInputs.hrvSDNNMs == 90)

        env.dataVM.completedSessions = [chestSession(on: morning)]
        env.reader.inputs = healthInputs(hrv: 28, rhr: 68, sleep: 7.8)
        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: date(2026, 6, 28, 12, 0),
            calendar: calendar
        )

        #expect(env.viewModel.todayScore?.score == morningScore.score)
        #expect(env.dataVM.readinessStore.load(dayKey: dayKey)?.score == morningScore.score)
        #expect(env.viewModel.latestInputs.hrvSDNNMs == 90)
    }

    @Test @MainActor func chestDay_trainingLoadOnly_postWorkoutRefreshKeepsMorningScore() async throws {
        let env = try makeEnvironment(authorized: false)
        env.reader.isHealthDataAvailable = false
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        let morningScore = try #require(env.viewModel.todayScore)
        #expect(morningScore.isMeasured)

        env.dataVM.completedSessions = [chestSession(on: morning)]
        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: date(2026, 6, 28, 12, 0),
            calendar: calendar
        )

        #expect(env.viewModel.todayScore?.score == morningScore.score)
        #expect(env.dataVM.readinessStore.load(dayKey: dayKey)?.score == morningScore.score)
    }

    @Test @MainActor func postWorkout_healthReadsEmpty_doesNotDowngradeStoredScore() async throws {
        let env = try makeEnvironment(authorized: true)
        env.reader.inputs = healthInputs(hrv: 82, rhr: 51, sleep: 7.8)
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        let morningScore = try #require(env.viewModel.todayScore)

        env.reader.inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: 0,
            typicalHardSets72h: 18
        )
        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: date(2026, 6, 28, 13, 0),
            calendar: calendar
        )

        #expect(env.viewModel.todayScore?.score == morningScore.score)
        #expect(ReadinessMorningLock.healthCoverage(env.viewModel.todayScore!) == 3)
    }

    @Test @MainActor func workoutCompletedNotification_refresh_doesNotChangeTodayScore() async throws {
        let env = try makeEnvironment(authorized: true)
        env.reader.inputs = healthInputs(hrv: 80, rhr: 52, sleep: 7.5)
        let morning = date(2026, 6, 28, 7, 0)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        let morningScore = try #require(env.viewModel.todayScore?.score)

        env.dataVM.completedSessions = [chestSession(on: morning)]
        env.reader.inputs = healthInputs(hrv: 30, rhr: 70, sleep: 7.5)
        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: date(2026, 6, 28, 11, 45),
            calendar: calendar
        )

        #expect(env.viewModel.todayScore?.score == morningScore)
    }

    @Test @MainActor func lateMorningHealthSync_upgradesTrainingLoadOnlyScore() async throws {
        let env = try makeEnvironment(authorized: false)
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        let loadOnly = try #require(env.viewModel.todayScore)
        #expect(ReadinessMorningLock.healthCoverage(loadOnly) == 0)

        env.preferences.healthKitAuthorizationAttempted = true
        env.reader.inputs = healthInputs(hrv: 82, rhr: 51, sleep: 7.8)
        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: date(2026, 6, 28, 10, 15),
            calendar: calendar
        )

        let upgraded = try #require(env.viewModel.todayScore)
        #expect(ReadinessMorningLock.healthCoverage(upgraded) == 3)
        #expect(env.dataVM.readinessStore.load(dayKey: dayKey)?.score == upgraded.score)
        #expect(upgraded.score != loadOnly.score || ReadinessMorningLock.healthCoverage(upgraded) > 0)
    }

    @Test @MainActor func connectAppleHealth_requestsAuthorizationWhenUndetermined() async throws {
        let env = try makeEnvironment(authorized: false)
        env.reader.requestStatus = .shouldRequest
        env.reader.inputs = healthInputs(hrv: 82, rhr: 51, sleep: 7.8)
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        let outcome = await env.viewModel.connectAppleHealth(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )

        #expect(env.reader.requestAuthorizationCallCount == 1)
        #expect(env.preferences.healthKitAuthorizationAttempted)
        #expect(outcome == .connected)
    }

    @Test @MainActor func connectAppleHealth_unavailableHealthKit_asksForGuidance() async throws {
        let env = try makeEnvironment(authorized: false)
        env.reader.isHealthDataAvailable = false
        env.reader.requestStatus = .unavailable
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        let outcome = await env.viewModel.connectAppleHealth(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )

        #expect(env.reader.requestAuthorizationCallCount == 0)
        #expect(outcome == .presentUnavailableGuidance)
    }

    @Test @MainActor func connectAppleHealth_firstRequestWithoutSamples_doesNotShowDenialGuidance() async throws {
        let env = try makeEnvironment(authorized: false)
        env.reader.requestStatus = .shouldRequest
        env.reader.inputs = .empty
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        let outcome = await env.viewModel.connectAppleHealth(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )

        #expect(env.reader.requestAuthorizationCallCount == 1)
        #expect(outcome == .connected)
    }

    @Test @MainActor func connectAppleHealth_baselineOnlyReads_countAsConnected() async throws {
        let env = try makeEnvironment(authorized: false)
        env.reader.requestStatus = .shouldRequest
        env.reader.inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: 70,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: 55,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: 0,
            typicalHardSets72h: 18
        )
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )

        let outcome = await env.viewModel.connectAppleHealth(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )

        #expect(outcome == .connected)
        #expect(env.reader.inputs.hasAnyHealthKitMetric)
    }

    @Test @MainActor func connectAppleHealth_overlappingTap_doesNotShowGuidance() async throws {
        let env = try makeEnvironment(authorized: false)
        env.reader.requestStatus = .shouldRequest
        env.reader.inputs = healthInputs(hrv: 82, rhr: 51, sleep: 7.8)
        env.reader.fetchDelayNanoseconds = 80_000_000
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        async let first = env.viewModel.connectAppleHealth(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        try await Task.sleep(nanoseconds: 20_000_000)
        let second = await env.viewModel.connectAppleHealth(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        let firstOutcome = await first

        #expect(firstOutcome == .connected)
        #expect(second == .connected)
        #expect(env.reader.requestAuthorizationCallCount == 1)
    }

    @Test @MainActor func connectAppleHealth_alreadyRequestedWithoutMetrics_asksForGuidance() async throws {
        let env = try makeEnvironment(authorized: true)
        env.reader.requestStatus = .alreadyRequested
        env.reader.inputs = .empty
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        let outcome = await env.viewModel.connectAppleHealth(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )

        #expect(env.reader.requestAuthorizationCallCount == 0)
        #expect(outcome == .presentPermissionGuidance)
    }

    @Test @MainActor func morningLock_baselineOnlyReads_clearNoDataConnectState() async throws {
        let env = try makeEnvironment(authorized: true)
        env.reader.inputs = .empty
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        #expect(env.viewModel.connectState == .noData)

        env.reader.inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: 70,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: 55,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: 0,
            typicalHardSets72h: 18
        )
        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: date(2026, 6, 28, 12, 0),
            calendar: calendar
        )

        #expect(env.viewModel.connectState == .hidden)
    }

    @Test @MainActor func lockKeepsLatestInputsConsistent_onColdLaunch() async throws {
        let env = try makeEnvironment(authorized: true)
        env.reader.inputs = healthInputs(hrv: 82, rhr: 51, sleep: 7.8)
        let morning = date(2026, 6, 28, 7, 30)
        let dayKey = TrainingProgramState.dayKey(for: morning, calendar: calendar)

        await env.viewModel.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: morning,
            calendar: calendar
        )
        let stored = try #require(env.dataVM.readinessStore.load(dayKey: dayKey))

        let coldReader = StubReadinessHealthReader()
        coldReader.inputs = healthInputs(hrv: 28, rhr: 68, sleep: 7.8)
        let coldVM = ReadinessViewModel(reader: coldReader)
        await coldVM.refresh(
            dataVM: env.dataVM,
            dayKey: dayKey,
            userPreferences: env.preferences,
            now: date(2026, 6, 28, 16, 0),
            calendar: calendar
        )

        #expect(coldVM.todayScore?.score == stored.score)
        #expect(coldVM.latestInputs.hrvSDNNMs == nil)
        #expect(coldVM.latestInputs.sleepHours == nil)
        #expect(coldVM.latestInputs.recentHardSets == 0)
    }

    @MainActor
    private func makeEnvironment(authorized: Bool) throws -> (
        dataVM: DataManager,
        viewModel: ReadinessViewModel,
        reader: StubReadinessHealthReader,
        preferences: UserPreferences
    ) {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        let dataVM = DataManager(modelContainer: container)
        let reader = StubReadinessHealthReader()
        let suite = "fitlog.readiness.stability.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let preferences = UserPreferences(defaults: defaults)
        preferences.healthKitAuthorizationAttempted = authorized
        return (dataVM, ReadinessViewModel(reader: reader), reader, preferences)
    }

    private func healthInputs(hrv: Double, rhr: Double, sleep: Double) -> ReadinessInputs {
        ReadinessInputs(
            hrvSDNNMs: hrv,
            hrvBaselineMs: 70,
            restingHeartRateBpm: rhr,
            restingHeartRateBaselineBpm: 55,
            sleepHours: sleep,
            restorativeSleepFraction: 0.4,
            recentHardSets: 0,
            typicalHardSets72h: 18
        )
    }

    private func chestSession(on day: Date) -> WorkoutSession {
        let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
        let end = calendar.date(bySettingHour: 10, minute: 30, second: 0, of: day)!
        let workout = Workout(id: UUID(), name: "Chest", exercises: [])
        let loggedSets = (0..<18).map { _ in
            LoggedSet(
                id: UUID(),
                weight: 185,
                reps: 8,
                restTime: 90,
                timestamp: end,
                setType: .working
            )
        }
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench")),
            defaultRestTime: 90,
            recommendedSets: 3,
            recommendedReps: "8"
        )
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: start,
            endTime: end,
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: loggedSets)]
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}
