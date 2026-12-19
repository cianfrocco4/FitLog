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
    private(set) var errorMessage: String?
    private(set) var connectState: ReadinessHealthConnectState = .hidden
    private(set) var isHealthDataAvailable = false
    /// Last inputs used to score today, including training-load-only when Health is unavailable.
    private(set) var latestInputs: ReadinessInputs = .empty

    private let reader = HealthMetricsReader()

    /// Refreshes readiness without prompting for HealthKit permission.
    func refresh(dataVM: DataManager, dayKey: String, userPreferences: UserPreferences) async {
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

        let trainingLoad = dataVM.trainingLoadMetrics()
        do {
            let inputs = try await fetchInputsRespectingConsent(
                trainingLoad: trainingLoad,
                userPreferences: userPreferences
            )
            latestInputs = inputs

            let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: dayKey)
            todayScore = score
            errorMessage = nil
            connectState = Self.resolveConnectState(
                isHealthDataAvailable: isHealthDataAvailable,
                hasMetrics: inputs.hasAnyHealthKitMetric,
                authorizationAttempted: userPreferences.healthKitAuthorizationAttempted
            )
            try? dataVM.readinessStore.upsert(score)
            NotificationCenter.default.post(name: .fitlogReadinessDidUpdate, object: nil)
            dataVM.publishWidgetSnapshot(readiness: score)
            AnalyticsService.shared.track(.readinessViewed, properties: ["band": score.band.rawValue])
        } catch {
            errorMessage = error.localizedDescription
            if let cached = dataVM.readinessStore.load(dayKey: dayKey) {
                todayScore = cached
                // Keep the last successful inputs when the cached score includes Health signals.
                // Replacing them with training-load-only values would explain a health score as if sleep and HRV were missing.
                let cachedHasHealth = cached.components.contains { $0.isAvailable && $0.kind != .trainingLoad }
                if !cachedHasHealth {
                    latestInputs = trainingLoadOnlyInputs(trainingLoad)
                }
                dataVM.publishWidgetSnapshot(readiness: cached)
            } else {
                latestInputs = trainingLoadOnlyInputs(trainingLoad)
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
    func connectAppleHealth(dataVM: DataManager, dayKey: String, userPreferences: UserPreferences) async {
        guard reader.isHealthDataAvailable else {
            errorMessage = HealthMetricsReaderError.unavailable.localizedDescription
            return
        }
        isLoading = true
        defer { isLoading = false }

        do {
            if !userPreferences.healthKitAuthorizationAttempted {
                try await reader.requestAuthorization()
                userPreferences.healthKitAuthorizationAttempted = true
                AnalyticsService.shared.track(.readinessAuthorized)
            }
            await refresh(dataVM: dataVM, dayKey: dayKey, userPreferences: userPreferences)
        } catch {
            errorMessage = error.localizedDescription
            connectState = userPreferences.healthKitAuthorizationAttempted ? .noData : .connect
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

    private func fetchInputsRespectingConsent(
        trainingLoad: (recentHardSets: Int, typicalHardSets72h: Double),
        userPreferences: UserPreferences
    ) async throws -> ReadinessInputs {
        guard reader.isHealthDataAvailable else {
            return trainingLoadOnlyInputs(trainingLoad)
        }

        if userPreferences.healthKitAuthorizationAttempted {
            return try await reader.fetchInputs(trainingLoad: trainingLoad)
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
