//
//  PlanSegmentPickerView.swift
//  FitLog
//

import SwiftUI

struct PlanSegmentPickerView: View {
    @Binding var segment: PlanTabSegment

    var body: some View {
        Picker("Plan section", selection: $segment) {
            ForEach(PlanTabSegment.allCases) { item in
                Text(item.title)
                    .tag(item)
                    .accessibilityHint(item.accessibilityHint)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .accessibilityIdentifier(FitLogA11yID.planSegment)
        .accessibilityLabel("Plan section")
        .accessibilityHint("Switches between Schedule and Programs and Routines")
    }
}

#Preview("Schedule") {
    PlanSegmentPickerView(segment: .constant(.schedule))
        .carbideScreen()
}

#Preview("Programs Dark") {
    PlanSegmentPickerView(segment: .constant(.programsAndRoutines))
        .carbideScreen()
        .preferredColorScheme(.dark)
}
