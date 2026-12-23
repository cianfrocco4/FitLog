//
//  TrainingLimitationsView.swift
//  FitLog
//

import SwiftUI

struct TrainingLimitationsView: View {
    let exerciseLibrary: [Exercise]

    @Environment(TrainingLimitationsModel.self) private var model
    @State private var editorItem: EditorItem?
    @State private var pendingDelete: TrainingLimitation?

    var body: some View {
        List {
            if !model.dueForReview().isEmpty {
                Section("Check-in") {
                    ForEach(model.dueForReview()) { limitation in
                        LimitationReviewCard(
                            limitation: limitation,
                            onKeep: { weeks in
                                model.keepAndReschedule(id: limitation.id, weeks: weeks)
                            },
                            onPause: { model.pause(id: limitation.id) },
                            onResolve: { model.resolve(id: limitation.id) },
                            onLater: { model.snoozeReview(id: limitation.id, days: 7) }
                        )
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                        .listRowBackground(Color.clear)
                    }
                }
            }

            if showsLegacyBanner {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("You previously noted training limitations in the program builder. Add them here so Carbide can use structured preferences.")
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.primaryText)
                        HStack {
                            Button("Add") {
                                editorItem = EditorItem(
                                    limitation: nil,
                                    prefilledNote: SplitBuilderPreferencesStore.load().limitationsNotes
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityLabel("Add from previous notes")
                            .accessibilityHint("Opens the editor with your previous notes filled in")
                            .accessibilityAddTraits(.isButton)

                            Button("Dismiss") {
                                model.dismissLegacyNotesPrompt()
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Dismiss previous notes prompt")
                            .accessibilityHint("Hides this banner")
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            limitationSection(title: "Active", items: model.active, empty: "No active limitations.")
            limitationSection(title: "Paused", items: model.paused, empty: "No paused limitations.")
            limitationSection(title: "Resolved", items: model.resolved, empty: "No resolved limitations.")

            Section {
                Text(LimitationCopy.preferencesFooter)
                    .font(.footnote)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .accessibilityLabel(LimitationCopy.preferencesFooter)
            }
        }
        .navigationTitle(LimitationCopy.featureTitle)
        .navigationBarTitleDisplayMode(.large)
        .scrollContentBackground(.hidden)
        .background(FitlogPalette.canvas)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editorItem = EditorItem(limitation: nil, prefilledNote: nil)
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(!model.canAddNonResolvedLimitation())
                .accessibilityLabel("Add limitation")
                .accessibilityHint("Opens the training limitation editor")
                .accessibilityAddTraits(.isButton)
            }
        }
        .sheet(item: $editorItem) { item in
            TrainingLimitationEditorSheet(
                exerciseLibrary: exerciseLibrary,
                existing: item.limitation,
                nonResolvedCount: model.nonResolvedCount,
                prefilledNote: item.prefilledNote,
                onSave: { model.upsert($0) }
            )
        }
        .confirmationDialog(
            "Delete this limitation?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let pendingDelete {
                    model.delete(id: pendingDelete.id)
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) {
                pendingDelete = nil
            }
        }
        .sensoryFeedback(.selection, trigger: model.limitations.count)
    }

    private var showsLegacyBanner: Bool {
        let notes = SplitBuilderPreferencesStore.load().limitationsNotes?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !notes.isEmpty && !model.legacyNotesPromptDismissed
    }

    @ViewBuilder
    private func limitationSection(title: String, items: [TrainingLimitation], empty: String) -> some View {
        Section(title) {
            if items.isEmpty {
                Text(empty)
                    .foregroundStyle(FitlogPalette.secondaryText)
            } else {
                ForEach(items) { limitation in
                    Button {
                        editorItem = EditorItem(limitation: limitation, prefilledNote: nil)
                    } label: {
                        limitationRow(limitation)
                    }
                    .accessibilityLabel(rowAccessibilityLabel(limitation))
                    .accessibilityHint("Opens this limitation for editing")
                    .accessibilityAddTraits(.isButton)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Delete", role: .destructive) {
                            pendingDelete = limitation
                        }
                        .accessibilityLabel("Delete \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")

                        if limitation.status != .resolved {
                            Button("Resolve") {
                                model.resolve(id: limitation.id)
                            }
                            .tint(FitlogPalette.emerald)
                            .accessibilityLabel("Resolve \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")
                        }

                        if limitation.status == .active {
                            Button("Pause") {
                                model.pause(id: limitation.id)
                            }
                            .tint(FitlogPalette.amber)
                            .accessibilityLabel("Pause \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")
                        } else if limitation.status == .paused {
                            Button("Resume") {
                                model.resume(id: limitation.id)
                            }
                            .tint(FitlogPalette.accent)
                            .accessibilityLabel("Resume \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")
                        }
                    }
                }
            }
        }
    }

    private func limitationRow(_ limitation: TrainingLimitation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side))
                    .font(.headline)
                    .foregroundStyle(FitlogPalette.primaryText)
                Spacer()
                LimitationBadge(model: badgeModel(for: limitation))
            }
            if !limitation.movementPatterns.isEmpty {
                Text(limitation.movementPatterns.map(\.rawValue).joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
            if let reviewDate = limitation.reviewDate {
                Text("Check-in \(reviewDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
        }
        .padding(.vertical, 4)
    }

    private func badgeModel(for limitation: TrainingLimitation) -> LimitationBadgeModel {
        switch limitation.mode {
        case .avoid: return .avoid(regions: [limitation.region], sides: [limitation.side])
        case .modifyCapLoad: return .modify(regions: [limitation.region], sides: [limitation.side])
        }
    }

    private func rowAccessibilityLabel(_ limitation: TrainingLimitation) -> String {
        var parts = [
            LimitationCopy.displayTitle(region: limitation.region, side: limitation.side),
            limitation.mode.displayTitle
        ]
        if !limitation.movementPatterns.isEmpty {
            parts.append(limitation.movementPatterns.map(\.rawValue).joined(separator: ", "))
        }
        if let reviewDate = limitation.reviewDate {
            parts.append("Check-in \(reviewDate.formatted(date: .abbreviated, time: .omitted))")
        }
        return parts.joined(separator: ", ")
    }
}

private struct EditorItem: Identifiable {
    let id = UUID()
    var limitation: TrainingLimitation?
    var prefilledNote: String?
}

#if DEBUG
#Preview("Training limitations") {
    NavigationStack {
        TrainingLimitationsView(exerciseLibrary: StrengthExerciseSeed.allExercises())
            .environment(TrainingLimitationsModel(store: InMemoryLimitationStore()))
    }
}

#Preview("Training limitations dark") {
    NavigationStack {
        TrainingLimitationsView(exerciseLibrary: StrengthExerciseSeed.allExercises())
            .environment(
                TrainingLimitationsModel(
                    store: InMemoryLimitationStore(
                        envelope: TrainingLimitationEnvelopeV1(
                            limitations: [
                                TrainingLimitation(region: .shoulder, mode: .avoid),
                                TrainingLimitation(region: .knee, mode: .modifyCapLoad, status: .paused)
                            ],
                            legacyNotesPromptDismissed: true
                        )
                    )
                )
            )
    }
    .preferredColorScheme(.dark)
}
#endif
