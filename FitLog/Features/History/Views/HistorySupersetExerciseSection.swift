//
//  HistorySupersetExerciseSection.swift
//  FitLog
//
//  History grouping for contiguous ExerciseLog rows that share a superset tag.
//

import SwiftUI

struct HistorySupersetGroupBanner: View {
    let label: String
    let accent: Color

    var body: some View {
        HStack(spacing: CarbideSpacing.xs) {
            Capsule()
                .fill(accent)
                .frame(width: 4, height: 16)
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
            Spacer()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
    }
}

struct HistoryNestedDropRows: View {
    let segments: [DropSetSegment]
    let unit: WeightDisplayUnit

    var body: some View {
        ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
            NestedDropSetSubRow(segment: segment, dropIndex: index + 1, unit: unit)
        }
    }
}
