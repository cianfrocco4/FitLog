//
//  ActiveWorkoutSetTableColumns.swift
//  FitLog
//
//  Shared column widths and spacing for Active Workout set rows (upcoming logger
//  and logged Sets table) so headers stay centered on their fields.
//

import SwiftUI

enum ActiveWorkoutSetTableColumns {
    static let rowSpacing: CGFloat = 6

    static let setNumberWidth: CGFloat = 28
    /// Matches `InlineSetTypeBadge` ("Work" + pill padding) on small phones.
    static let setTypeBadgeWidth: CGFloat = 48

    static let previousMinWidth: CGFloat = 52
    static let previousMaxWidth: CGFloat = 68

    static let weightMinWidth: CGFloat = 44

    /// Inner numeric field width before pill padding.
    static let repsFieldMinWidth: CGFloat = 36
    /// Padded reps pill: field min width plus horizontal pill padding.
    static let repsWidth: CGFloat = 60
    /// Timed hold timer: `00:00` + play/pause icon + pill padding.
    static let timedRepsWidth: CGFloat = 96

    /// Fits `RPE 8.5` / `RIR 4.5` and the 44pt tap target.
    static let effortColumnWidth: CGFloat = 56

    static let completeWidth: CGFloat = CarbideHitTarget.minimum

    static func repsWidth(timed: Bool) -> CGFloat {
        timed ? timedRepsWidth : repsWidth
    }
}

extension View {
    func activeWorkoutSetNumberColumn(alignment: Alignment = .leading) -> some View {
        frame(width: ActiveWorkoutSetTableColumns.setNumberWidth, alignment: alignment)
    }

    func activeWorkoutSetTypeColumn() -> some View {
        fixedSize(horizontal: true, vertical: false)
            .frame(
                minWidth: ActiveWorkoutSetTableColumns.setTypeBadgeWidth,
                alignment: .center
            )
    }

    func activeWorkoutPreviousColumn() -> some View {
        frame(
            minWidth: ActiveWorkoutSetTableColumns.previousMinWidth,
            maxWidth: ActiveWorkoutSetTableColumns.previousMaxWidth,
            alignment: .center
        )
    }

    func activeWorkoutWeightColumn(contentAlignment: Alignment = .center) -> some View {
        frame(
            minWidth: ActiveWorkoutSetTableColumns.weightMinWidth,
            maxWidth: .infinity,
            alignment: contentAlignment
        )
    }

    func activeWorkoutRepsColumn(timed: Bool = false, contentAlignment: Alignment = .center) -> some View {
        fixedSize(horizontal: true, vertical: false)
            .frame(
                minWidth: ActiveWorkoutSetTableColumns.repsWidth(timed: timed),
                alignment: contentAlignment
            )
    }

    func activeWorkoutEffortColumn() -> some View {
        frame(width: ActiveWorkoutSetTableColumns.effortColumnWidth, alignment: .center)
    }

    func activeWorkoutCompleteColumn() -> some View {
        frame(width: ActiveWorkoutSetTableColumns.completeWidth, alignment: .center)
    }
}
