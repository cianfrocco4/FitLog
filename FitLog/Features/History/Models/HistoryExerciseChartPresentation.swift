//
//  HistoryExerciseChartPresentation.swift
//  FitLog
//
//  Builds inspectable est. 1RM, top-set, and volume samples for exercise
//  History charts, including per-side values when unilateral work exists.
//

import Foundation

enum HistoryExerciseChartKind: String, Equatable, Sendable {
    case estimatedOneRM
    case topSet
    case volume
}

enum HistoryExerciseChartPresentation {
    static func estimatedOneRMPoints(
        logs: [(sessionId: UUID, date: Date, log: ExerciseLog)]
    ) -> [HistoryChartScrubPoint] {
        logs.compactMap { item in
            guard let est = HistoryAggregator.bestWorkingEst1RM(for: item.log) else { return nil }
            return HistoryChartScrubPoint(
                id: item.sessionId.uuidString,
                date: item.date,
                value: est,
                leftValue: HistoryAggregator.bestWorkingEst1RM(for: item.log, side: .left),
                rightValue: HistoryAggregator.bestWorkingEst1RM(for: item.log, side: .right)
            )
        }
        .sorted { $0.date < $1.date }
    }

    static func topSetPoints(
        logs: [(sessionId: UUID, date: Date, log: ExerciseLog)]
    ) -> [HistoryChartScrubPoint] {
        logs.compactMap { item in
            guard let top = HistoryAggregator.bestWorkingTopSetWeight(for: item.log) else { return nil }
            return HistoryChartScrubPoint(
                id: item.sessionId.uuidString,
                date: item.date,
                value: top,
                leftValue: HistoryAggregator.bestWorkingTopSetWeight(for: item.log, side: .left),
                rightValue: HistoryAggregator.bestWorkingTopSetWeight(for: item.log, side: .right)
            )
        }
        .sorted { $0.date < $1.date }
    }

    static func volumePoints(
        logs: [(sessionId: UUID, date: Date, log: ExerciseLog)]
    ) -> [HistoryChartScrubPoint] {
        logs.map { item in
            let volume = item.log.loggedSets.reduce(0.0) { $0 + $1.totalVolumeLoad }
            return HistoryChartScrubPoint(
                id: item.sessionId.uuidString,
                date: item.date,
                value: volume,
                leftValue: HistoryAggregator.sideVolume(for: item.log, side: .left),
                rightValue: HistoryAggregator.sideVolume(for: item.log, side: .right)
            )
        }
        .sorted { $0.date < $1.date }
    }

    static func peakValue(in points: [HistoryChartScrubPoint]) -> Double? {
        let peak = points.map(\.value).max()
        guard let peak, peak > 0 else { return nil }
        return peak
    }
}
