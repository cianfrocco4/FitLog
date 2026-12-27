//
//  HomeLimitationCheckInSheet.swift
//  FitLog
//
//  Full limitation review cards, opened from the compact Home check-in row.
//

import SwiftUI

struct HomeLimitationCheckInSheet: View {
    var onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                LimitationReviewHomeSection()
                    .padding(CarbideSpacing.lg)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Training check-in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                        .carbideToolbarTextButton()
                }
            }
        }
        .accessibilityIdentifier("home.limitations.sheet")
        .easeBackInOfferPresentation()
    }
}
