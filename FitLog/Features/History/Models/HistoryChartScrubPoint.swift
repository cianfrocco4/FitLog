//
//  HistoryChartScrubPoint.swift
//  FitLog
//
//  One inspectable sample on a History strength or volume chart. Optional
//  left / right values carry unilateral (#162) work without changing the plot.
//

import Foundation

struct HistoryChartScrubPoint: Equatable, Identifiable, Sendable {
    var id: String
    var date: Date
    var value: Double
    var leftValue: Double?
    var rightValue: Double?

    init(
        id: String,
        date: Date,
        value: Double,
        leftValue: Double? = nil,
        rightValue: Double? = nil
    ) {
        self.id = id
        self.date = date
        self.value = value
        self.leftValue = leftValue
        self.rightValue = rightValue
    }

    var hasUnilateralValues: Bool {
        leftValue != nil || rightValue != nil
    }
}
