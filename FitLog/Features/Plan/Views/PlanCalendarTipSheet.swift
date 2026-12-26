//
//  PlanCalendarTipSheet.swift
//  FitLog
//
//  Compact info sheet for Plan calendar gestures and rotation behavior.
//

import SwiftUI

struct PlanCalendarTipSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(PlanCalendarPresentation.calendarTipParagraphs.enumerated()), id: \.offset) { index, paragraph in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(index + 1)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .frame(width: 18, alignment: .leading)
                                .accessibilityHidden(true)
                            Text(paragraph)
                                .font(.body)
                                .foregroundStyle(FitlogPalette.primaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 14)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(paragraph)

                        if index < PlanCalendarPresentation.calendarTipParagraphs.count - 1 {
                            Rectangle()
                                .fill(FitlogPalette.cardBorder)
                                .frame(height: 1)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .carbideScreen()
            .navigationTitle(PlanCalendarPresentation.calendarTipTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityLabel("Done")
                        .accessibilityHint("Closes calendar tips")
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

#Preview("Calendar tips") {
    PlanCalendarTipSheet()
}

#Preview("Calendar tips Dark") {
    PlanCalendarTipSheet()
        .preferredColorScheme(.dark)
}

#Preview("Calendar tips XL") {
    PlanCalendarTipSheet()
        .dynamicTypeSize(.accessibility2)
}
