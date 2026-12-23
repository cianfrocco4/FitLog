//
//  ReadinessViewModel.swift
//  FitLog
//

import Foundation
import Observation

@Observable @MainActor
final class ReadinessViewModel {
    private(set) var todayScore: ReadinessScore?
    private(set) var trendScores: [ReadinessScore] = []
    private(set) var isLoading = false
    private(set) var isConnectingAppleHealth = false
    private(set) var errorMessage: String?
    private(set) var connectState: ReadinessHealthConnectState = .hidden
    private(set) var isHealthDataAvailable = false
    /// Last inputs used to score today, including training-load-only when Health is unavailable.
    private(set) var latestInputs: ReadinessInputs = .empty

    private let reader: any ReadinessHealthMetricsReading
    private var latestInputsDayKey: String?

    init(reader: any ReadinessHealthMetricsReading = HealthMetricsReader()) {
        self.reader = reader
    }

    /// Refreshes readiness without prompting for HealthKit permission.
    func refresh(
        dataVM: DataManager,
        dayKey: String,
        userPreferences: UserPreferences,
        now: Date = Date(),
        calendar: Calendar = .current,
        activeWorkoutStart: Date? = nil
    ) async {
        if FitLogUITestLaunch.readinessScore != nil,
           let cached = dataVM.readinessStore.load(dayKey: dayKey) {
            todayScore = cached
            isLoading = false
            return
        }
        isLoading = true
        defer { isLoading = false }
        isHealthDataAvailable = reader.isHealthDataAvailable

        if let overrideScore = FitLogUITestLaunch.uiTestingReadinessScoreOverride {
            applyUITestReadinessOverride(score: overrideScore, dataVM: dataVM, dayKey: dayKey)
            return
        }

        let morningOf = calendar.startOfDay(for: now)
        let trainingLoad = dataVM.trainingLoadMetrics(forMorningOf: morningOf, calendar: calendar)
        let firstWorkoutStart = dataVM.firstWorkoutStart(
            on: morningOf,
            calendar: calendar,
            now: now,
            activeSessionStart: activeWorkoutStart
        )
        do {
            let inputs = try await fetchInputsRespectingConsent(
                trainingLoad: trainingLoad,
                morningOf: morningOf,
                firstWorkoutStart: firstWorkoutStart,
                calendar: calendar,
                userPreferences: userPreferences
            )

            let candidate = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: dayKey, now: now)
            let stored = dataVM.readinessStore.load(dayKey: dayKey)
            if ReadinessMorningLock.shouldReplace(stored: stored, with: candidate) {
                latestInputs = inputs
                latestInputsDayKey = dayKey
                todayScore = candidate
                errorMessage = nil
                connectState = Self.resolveConnectState(
                    isHealthDataAvailable: isHealthDataAvailable,
                    hasMetrics: inputs.hasAnyHealthKitMetric,
                    authorizationAttempted: userPreferences.healthKitAuthorizationAttempted
                )
                try? dataVM.readinessStore.upsert(candidate)
                NotificationCenter.default.post(name: .fitlogReadinessDidUpdate, object: nil)
                dataVM.publishWidgetSnapshot(readiness: candidate)
                AnalyticsService.shared.track(.readinessViewed, properties: ["band": candidate.band.rawValue])
            } else if let stored {
                todayScore = stored
                errorMessage = nil
                connectState = Self.resolveConnectState(
                    isHealthDataAvailable: isHealthDataAvailable,
                    hasMetrics: stored.components.contains { $0.isAvailable && $0.kind != .trainingLoad }
                        || inputs.hasAnyHealthKitMetric,
                    authorizationAttempted: userPreferences.healthKitAuthorizationAttempted
                )
                if latestInputsDayKey == dayKey {
                    // Keep the inputs that produced the locked morning score.
                } else {
                    latestInputs = trainingLoadOnlyInputs(trainingLoad)
                    latestInputsDayKey = dayKey
                }
                dataVM.publishWidgetSnapshot(readiness: stored)
            }
        } catch {
            errorMessage = error.localizedDescription
            if let cached = dataVM.readinessStore.load(dayKey: dayKey) {
                todayScore = cached
                // Keep the last successful inputs when the cached score includes Health signals.
                // Replacing them with training-load-only values would explain a health score as if sleep and HRV were missing.
                let cachedHasHealth = cached.components.contains { $0.isAvailable && $0.kind != .trainingLoad }
                if !cachedHasHealth {
                    latestInputs = trainingLoadOnlyInputs(trainingLoad)
                    latestInputsDayKey = dayKey
                }
                dataVM.publishWidgetSnapshot(readiness: cached)
            } else {
                latestInputs = trainingLoadOnlyInputs(trainingLoad)
                latestInputsDayKey = dayKey
                todayScore = ReadinessScore.placeholder(dayKey: dayKey)
            }
            connectState = Self.resolveConnectState(
                isHealthDataAvailable: isHealthDataAvailable,
                hasMetrics: false,
                authorizationAttempted: userPreferences.healthKitAuthorizationAttempted
            )
        }
    }

    /// User-initiated Apple Health connection — only path that requests read authorization.
    @discardableResult
    func connectAppleHealth(
        dataVM: DataManager,
        dayKey: String,
        userPreferences: UserPreferences,
        now: Date = Date(),
        calendar: Calendar = .current,
        activeWorkoutStart: Date? = nil
    ) async -> HomeAppleHealthConnectOutcome {
        guard !isConnectingAppleHealth else { return .connected }
        isConnectingAppleHealth = true
        defer { isConnectingAppleHealth = false }

        isHealthDataAvailable = reader.isHealthDataAvailable
        let requestStatus = await reader.authorizationRequestStatus()
        let action = HomeAppleHealthConnectPolicy.actionOnTap(
            isHealthDataAvailable: isHealthDataAvailable,
            requestStatus: requestStatus
        )
        switch action {
        case .presentUnavailableGuidance:
            errorMessage = HealthMetricsReaderError.unavailable.localizedDescription
            return .presentUnavailableGuidance
        case .presentPermissionGuidance:
            return .presentPermissionGuidance
        case .requestAuthorization, .refreshThenGuideIfNeeded:
            break
        }

        isLoading = true
        defer { isLoading = false }

        do {
            if action == .requestAuthorization {
                try await reader.requestAuthorization()
                AnalyticsService.shared.track(.readinessAuthorized)
            }
            userPreferences.healthKitAuthorizationAttempted = true
            await refresh(
                dataVM: dataVM,
                dayKey: dayKey,
                userPreferences: userPreferences,
                now: now,
                calendar: calendar,
                activeWorkoutStart: activeWorkoutStart
            )
            // `refresh` clears `isLoading` when it finishes. Keep the connect
            // row busy through the follow-up Health read so a second tap cannot
            // race in after authorization was already requested.
            isLoading = true
            let morningOf = calendar.startOfDay(for: now)
            let fetchedInputs = await healthInputsAfterConnect(
                trainingLoad: dataVM.trainingLoadMetrics(forMorningOf: morningOf, calendar: calendar),
                firstWorkoutStart: dataVM.firstWorkoutStart(
                    on: morningOf,
                    calendar: calendar,
                    now: now,
                    activeSessionStart: activeWorkoutStart
                ),
                morningOf: morningOf,
                calendar: calendar
            )
            let hasMetrics = fetchedInputs.hasAnyHealthKitMetric
                || todayScore?.hasHealthRecoveryMetrics == true
            return HomeAppleHealthConnectPolicy.outcomeAfterConnectAttempt(
                didPresentSystemSheet: action == .requestAuthorization,
                hasHealthMetrics: hasMetrics
            )
        } catch {
            errorMessage = error.localizedDescription
            connectState = userPreferences.healthKitAuthorizationAttempted ? .noData : .connect
            return .presentPermissionGuidance
        }
    }

    func loadTrend(dataVM: DataManager, days: Int, endingDayKey: String) {
        let keys = Self.dayKeys(endingAt: endingDayKey, count: days)
        trendScores = dataVM.readinessStore.loadTrend(dayKeys: keys)
    }

    nonisolated static func dayKeys(endingAt dayKey: String, count: Int) -> [String] {
        guard count > 0 else { return [] }
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let endDate = formatter.date(from: dayKey) else { return [] }
        return (0..<count).compactMap { offset in
            guard let date = Calendar.current.date(byAdding: .day, value: -(count - 1 - offset), to: endDate) else { return nil }
            return TrainingProgramState.dayKey(for: date)
        }
    }

    nonisolated static func resolveConnectState(
        isHealthDataAvailable: Bool,
        hasMetrics: Bool,
        authorizationAttempted: Bool
    ) -> ReadinessHealthConnectState {
        guard isHealthDataAvailable, !hasMetrics else { return .hidden }
        return authorizationAttempted ? .noData : .connect
    }

    /// Reads Health after a connect tap without relying on morning-lock `latestInputs`,
    /// which can still be the pre-connect training-load snapshot.
    private func healthInputsAfterConnect(
        trainingLoad: (recentHardSets: Int, typicalHardSets72h: Double),
        firstWorkoutStart: Date?,
        morningOf: Date,
        calendar: Calendar
    ) async -> ReadinessInputs {
        do {
            return try await reader.fetchInputs(
                trainingLoad: trainingLoad,
                morningOf: morningOf,
                firstWorkoutStart: firstWorkoutStart,
                calendar: calendar
            )
        } catch {
            return latestInputs
        }
    }

    private func fetchInputsRespectingConsent(
        trainingLoad: (recentHardSets: Int, typicalHardSets72h: Double),
        morningOf: Date,
        firstWorkoutStart: Date?,
        calendar: Calendar,
        userPreferences: UserPreferences
    ) async throws -> ReadinessInputs {
        guard reader.isHealthDataAvailable else {
            return trainingLoadOnlyInputs(trainingLoad)
        }

        if userPreferences.healthKitAuthorizationAttempted {
            return try await reader.fetchInputs(
                trainingLoad: trainingLoad,
                morningOf: morningOf,
                firstWorkoutStart: firstWorkoutStart,
                calendar: calendar
            )
        }

        return trainingLoadOnlyInputs(trainingLoad)
    }

    /// UI-test-only populated score so Simulator Home can show a real readiness gauge.
    private func applyUITestReadinessOverride(score: Int, dataVM: DataManager, dayKey: String) {
        let measured = ReadinessScore.uiTestMeasured(
            score: score,
            dayKey: dayKey,
            summary: "Primed for heavy upper push"
        )
        todayScore = measured
        latestInputs = ReadinessScore.uiTestMeasuredInputs
        latestInputsDayKey = dayKey
        errorMessage = nil
        connectState = .hidden
        isHealthDataAvailable = true
        try? dataVM.readinessStore.upsert(measured)
        NotificationCenter.default.post(name: .fitlogReadinessDidUpdate, object: nil)
        dataVM.publishWidgetSnapshot(readiness: measured)
    }

    private func trainingLoadOnlyInputs(
        _ trainingLoad: (recentHardSets: Int, typicalHardSets72h: Double)
    ) -> ReadinessInputs {
        ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: trainingLoad.recentHardSets,
            typicalHardSets72h: trainingLoad.typicalHardSets72h
        )
    }
}
