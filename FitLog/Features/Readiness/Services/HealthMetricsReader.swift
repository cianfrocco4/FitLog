//
//  HealthMetricsReader.swift
//  FitLog
//
//  Reads sleep, HRV, resting HR, and related metrics from Apple Health.
//

import Foundation

#if canImport(HealthKit)
import HealthKit
#endif

enum HealthMetricsReaderError: LocalizedError {
    case unavailable
    case queryFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable: return "Apple Health is not available on this device."
        case .queryFailed(let detail): return "Could not read Apple Health data: \(detail)"
        }
    }
}

protocol ReadinessHealthMetricsReading: AnyObject {
    var isHealthDataAvailable: Bool { get }
    func authorizationRequestStatus() async -> HomeAppleHealthRequestStatus
    func requestAuthorization() async throws
    func fetchInputs(
        trainingLoad: (recentHardSets: Int, typicalHardSets72h: Double),
        morningOf: Date?,
        firstWorkoutStart: Date?,
        calendar: Calendar
    ) async throws -> ReadinessInputs
}

final class HealthMetricsReader: ReadinessHealthMetricsReading {
#if canImport(HealthKit)
    private let healthStore = HKHealthStore()
#endif

    var isHealthDataAvailable: Bool {
#if canImport(HealthKit)
        HKHealthStore.isHealthDataAvailable()
#else
        false
#endif
    }

    func authorizationRequestStatus() async -> HomeAppleHealthRequestStatus {
#if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        let readTypes = Self.readinessReadTypes()
        guard !readTypes.isEmpty else { return .unavailable }
        do {
            let status = try await healthStore.statusForAuthorizationRequest(toShare: [], read: readTypes)
            switch status {
            case .shouldRequest:
                return .shouldRequest
            case .unnecessary:
                return .alreadyRequested
            case .unknown:
                return .shouldRequest
            @unknown default:
                return .shouldRequest
            }
        } catch {
            return .shouldRequest
        }
#else
        return .unavailable
#endif
    }

    func requestAuthorization() async throws {
#if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthMetricsReaderError.unavailable }
        let readTypes = Self.readinessReadTypes()
        guard !readTypes.isEmpty else { throw HealthMetricsReaderError.unavailable }
        try await healthStore.requestAuthorization(toShare: [], read: readTypes)
#else
        throw HealthMetricsReaderError.unavailable
#endif
    }

    func fetchInputs(
        trainingLoad: (recentHardSets: Int, typicalHardSets72h: Double),
        morningOf: Date? = nil,
        firstWorkoutStart: Date? = nil,
        calendar: Calendar = .current
    ) async throws -> ReadinessInputs {
#if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthMetricsReaderError.unavailable }
        let now = Date()
        let morning = morningOf ?? calendar.startOfDay(for: now)
        let dayStart = calendar.startOfDay(for: morning)
        let historyStart = calendar.date(byAdding: .day, value: -29, to: dayStart) ?? dayStart

        async let sleep = latestSleepSummary(morningOf: dayStart, now: now, calendar: calendar)
        async let hrvSamples = quantitySamples(
            identifier: .heartRateVariabilitySDNN,
            unit: HKUnit.secondUnit(with: .milli),
            from: historyStart,
            to: now
        )
        async let rhrSamples = quantitySamples(
            identifier: .restingHeartRate,
            unit: HKUnit.count().unitDivided(by: .minute()),
            from: historyStart,
            to: now
        )

        let sleepSummary = try await sleep
        let sleepWindow = sleepSummary.map { SleepWindow(start: $0.sessionStart, end: $0.sessionEnd) }
        let hrv = try await hrvSamples
        let rhr = try await rhrSamples

        return ReadinessInputs(
            hrvSDNNMs: ReadinessBiometricAnchor.anchoredHRV(
                samples: hrv,
                day: dayStart,
                sleep: sleepWindow,
                firstWorkoutStart: firstWorkoutStart,
                now: now,
                calendar: calendar
            ),
            hrvBaselineMs: ReadinessBiometricAnchor.baselineMedian(
                dailyValues: ReadinessBiometricAnchor.dailyAnchoredHRVValues(
                    samples: hrv,
                    morningOf: dayStart,
                    calendar: calendar
                )
            ),
            restingHeartRateBpm: ReadinessBiometricAnchor.anchoredRestingHR(
                samples: rhr,
                day: dayStart,
                firstWorkoutStart: firstWorkoutStart,
                now: now,
                calendar: calendar
            ),
            restingHeartRateBaselineBpm: ReadinessBiometricAnchor.baselineMedian(
                dailyValues: ReadinessBiometricAnchor.dailyAnchoredRestingHRValues(
                    samples: rhr,
                    morningOf: dayStart,
                    calendar: calendar
                )
            ),
            sleepHours: sleepSummary?.hours,
            restorativeSleepFraction: sleepSummary?.restorativeFraction,
            recentHardSets: trainingLoad.recentHardSets,
            typicalHardSets72h: trainingLoad.typicalHardSets72h
        )
#else
        throw HealthMetricsReaderError.unavailable
#endif
    }

#if canImport(HealthKit)
    private static func readinessReadTypes() -> Set<HKObjectType> {
        var readTypes = Set<HKObjectType>()
        if let hrv = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) { readTypes.insert(hrv) }
        if let rhr = HKQuantityType.quantityType(forIdentifier: .restingHeartRate) { readTypes.insert(rhr) }
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { readTypes.insert(sleep) }
        return readTypes
    }

    private struct SleepSummary {
        let hours: Double
        let restorativeFraction: Double
        let sessionStart: Date
        let sessionEnd: Date
    }

    private func quantitySamples(
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        from: Date,
        to: Date
    ) async throws -> [ReadinessTimedValue] {
        guard let type = HKQuantityType.quantityType(forIdentifier: identifier) else { return [] }
        return try await withCheckedThrowingContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: HealthMetricsReaderError.queryFailed(error.localizedDescription))
                    return
                }
                let values = (samples as? [HKQuantitySample] ?? []).map { sample in
                    ReadinessTimedValue(
                        start: sample.startDate,
                        end: sample.endDate,
                        value: sample.quantity.doubleValue(for: unit)
                    )
                }
                continuation.resume(returning: values)
            }
            healthStore.execute(query)
        }
    }

    private func latestSleepSummary(morningOf day: Date, now: Date, calendar: Calendar) async throws -> SleepSummary? {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }
        let start = calendar.date(byAdding: .hour, value: -36, to: now) ?? now.addingTimeInterval(-36 * 3600)
        let categories = try await sleepSamples(from: sleepType, start: start, end: now)
        let asleepSamples = categories.filter { Self.isAsleep($0.value) }
        guard !asleepSamples.isEmpty else { return nil }

        let sessions = ReadinessBiometricAnchor.sleepSessions(
            fromAsleepIntervals: asleepSamples.map { (start: $0.startDate, end: $0.endDate) },
            restorativeIntervals: categories
                .filter { Self.isRestorative($0.value) }
                .map { (start: $0.startDate, end: $0.endDate) }
        )
        guard let overnight = ReadinessBiometricAnchor.mainOvernightSession(
            sessions: sessions,
            forMorningOf: day,
            calendar: calendar
        ) else { return nil }

        return SleepSummary(
            hours: overnight.asleepSeconds / 3600,
            restorativeFraction: overnight.restorativeSeconds / overnight.asleepSeconds,
            sessionStart: overnight.start,
            sessionEnd: overnight.end
        )
    }

    private func sleepSamples(from sleepType: HKCategoryType, start: Date, end: Date) async throws -> [HKCategorySample] {
        try await withCheckedThrowingContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: sleepType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, samples, error in
                if let error {
                    continuation.resume(throwing: HealthMetricsReaderError.queryFailed(error.localizedDescription))
                    return
                }
                continuation.resume(returning: samples as? [HKCategorySample] ?? [])
            }
            healthStore.execute(query)
        }
    }

    private static func isAsleep(_ value: Int) -> Bool {
        value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
            || value == HKCategoryValueSleepAnalysis.asleepCore.rawValue
            || value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
            || value == HKCategoryValueSleepAnalysis.asleepREM.rawValue
    }

    private static func isRestorative(_ value: Int) -> Bool {
        value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
            || value == HKCategoryValueSleepAnalysis.asleepREM.rawValue
    }
#endif
}
