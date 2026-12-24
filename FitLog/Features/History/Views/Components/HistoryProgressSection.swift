//
//  HistoryProgressSection.swift
//  FitLog
//
//  Robinhood-style hairline rows that open PRs, body measurements, and photos
//  from History Overview. Destinations inherit app stores from the tab shell.
//

import SwiftUI

struct HistoryProgressSection: View {
    @EnvironmentObject private var userPreferences: UserPreferences

    var body: some View {
        Section {
            ForEach(HistoryProgressPresentation.overviewDestinations) { destination in
                NavigationLink {
                    destinationView(destination)
                } label: {
                    MoreHairlineRow(
                        title: destination.title,
                        systemImage: destination.systemImage,
                        showsChevron: false
                    )
                }
                .accessibilityLabel(destination.title)
                .accessibilityHint(destination.accessibilityHint)
                .accessibilityIdentifier(destination.accessibilityIdentifier)
                .accessibilityAddTraits(.isButton)
            }
        } header: {
            Text(HistoryProgressPresentation.sectionTitle)
        } footer: {
            Text(HistoryProgressPresentation.sectionFooter)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .listRowSeparatorTint(FitlogPalette.cardBorder)
    }

    @ViewBuilder
    private func destinationView(_ destination: HistoryProgressDestination) -> some View {
        switch destination {
        case .personalRecords:
            PersonalRecordsView()
                .environmentObject(userPreferences)
        case .bodyMeasurements:
            BodyMeasurementsView()
                .environmentObject(userPreferences)
        case .progressPhotos:
            ProgressPhotosView()
        }
    }
}

#Preview("Records and body") {
    NavigationStack {
        List {
            HistoryProgressSection()
        }
        .listStyle(.plain)
        .navigationTitle("History")
    }
    .environmentObject(UserPreferences())
    .carbideScreen()
}

#Preview("Records and body dark") {
    NavigationStack {
        List {
            HistoryProgressSection()
        }
        .listStyle(.plain)
        .navigationTitle("History")
    }
    .environmentObject(UserPreferences())
    .carbideScreen()
    .preferredColorScheme(.dark)
}
