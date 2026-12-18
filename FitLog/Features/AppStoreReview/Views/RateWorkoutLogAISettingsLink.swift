//
//  RateWorkoutLogAISettingsLink.swift
//  FitLog
//
//  Settings row that opens the App Store write-review page.
//

import SwiftUI

struct RateWorkoutLogAISettingsLink: View {
    var body: some View {
        Link(destination: AppStoreLinks.writeReview) {
            Label(AppStoreLinks.rateLinkTitle, systemImage: "star.fill")
        }
        .accessibilityLabel(AppStoreLinks.rateLinkTitle)
        .accessibilityHint("Opens the App Store page to rate \(AppBrand.name)")
        .accessibilityAddTraits(.isLink)
    }
}

#Preview("Rate link") {
    List {
        Section("Legal & Support") {
            RateWorkoutLogAISettingsLink()
        }
    }
}

#Preview("Rate link Dark") {
    List {
        Section("Legal & Support") {
            RateWorkoutLogAISettingsLink()
        }
    }
    .preferredColorScheme(.dark)
}
