//
//  SDLoggedSetV2.swift
//  FitLog
//

import Foundation
import SwiftData

@Model
final class SDLoggedSetV2 {
    var setId: UUID = UUID()
    var orderIndex: Int = 0
    var weight: Double = 0
    var reps: Int = 0
    var restTime: Int = 90
    var timestamp: Date = Date()
    var setTypeRaw: String = "working"
    var rpe: Double?
    var cardioMetricsData: Data = Data()
    /// JSON-encoded `[String: String]` — per-set configuration k/v map (sparse, intentionally a blob).
    var configurationData: Data = Data()

    var log: SDExerciseLogV2?

    @Relationship(deleteRule: .cascade, inverse: \SDDropSegmentV2.parentSet)
    var dropSegments: [SDDropSegmentV2] = []

    init() {}

    init(
        setId: UUID,
        orderIndex: Int,
        weight: Double,
        reps: Int,
        restTime: Int,
        timestamp: Date,
        setTypeRaw: String,
        rpe: Double?,
        configurationData: Data,
        cardioMetricsData: Data = Data()
    ) {
        self.setId = setId
        self.orderIndex = orderIndex
        self.weight = weight
        self.reps = reps
        self.restTime = restTime
        self.timestamp = timestamp
        self.setTypeRaw = setTypeRaw
        self.rpe = rpe
        self.configurationData = configurationData
        self.cardioMetricsData = cardioMetricsData
    }

    func toDomain() -> LoggedSet {
        let setType = ExerciseSetType(rawValue: setTypeRaw) ?? .working
        let decodedConfig = Self.decodeConfigurationPayload(configurationData)
        let drops = dropSegments.sorted { $0.orderIndex < $1.orderIndex }.map { $0.toDomain() }
        let cardio = versionedDecode(CardioMetrics.self, from: cardioMetricsData)
        return LoggedSet(
            id: setId,
            weight: weight,
            reps: reps,
            restTime: restTime,
            timestamp: timestamp,
            setType: setType,
            configuration: decodedConfig.configuration,
            dropSegments: drops,
            rpe: rpe,
            cardioMetrics: cardio,
            unilateral: decodedConfig.unilateral
        )
    }

    static func from(_ s: LoggedSet, orderIndex: Int) -> SDLoggedSetV2 {
        let configData = encodeConfigurationPayload(configuration: s.configuration, unilateral: s.unilateral)
        let cardioData = s.cardioMetrics.map { versionedEncode($0) } ?? Data()
        let sd = SDLoggedSetV2(
            setId: s.id,
            orderIndex: orderIndex,
            weight: s.weight,
            reps: s.reps,
            restTime: s.restTime,
            timestamp: s.timestamp,
            setTypeRaw: s.setType.rawValue,
            rpe: s.rpe,
            configurationData: configData,
            cardioMetricsData: cardioData
        )
        sd.dropSegments = s.dropSegments.enumerated().map { idx, seg in
            SDDropSegmentV2.from(seg, orderIndex: idx)
        }
        return sd
    }

    /// Per-set L/R lives in the existing configuration JSON blob so Schema V6 stays put.
    /// Legacy rows remain a bare `[String: String]` map.
    private struct LoggedSetConfigurationSidecar: Codable {
        var configuration: [String: String]
        var unilateral: UnilateralSetEntry?
    }

    static func decodeConfigurationPayload(_ data: Data) -> (
        configuration: [String: String],
        unilateral: UnilateralSetEntry?
    ) {
        if data.isEmpty { return ([:], nil) }
        if let sidecar = versionedDecode(LoggedSetConfigurationSidecar.self, from: data),
           sidecar.unilateral != nil {
            return (sidecar.configuration, sidecar.unilateral)
        }
        let config = versionedDecode([String: String].self, from: data) ?? [:]
        return (config, nil)
    }

    private static func encodeConfigurationPayload(
        configuration: [String: String],
        unilateral: UnilateralSetEntry?
    ) -> Data {
        if let unilateral {
            return versionedEncode(
                LoggedSetConfigurationSidecar(configuration: configuration, unilateral: unilateral)
            )
        }
        return configuration.isEmpty ? Data() : versionedEncode(configuration)
    }
}
