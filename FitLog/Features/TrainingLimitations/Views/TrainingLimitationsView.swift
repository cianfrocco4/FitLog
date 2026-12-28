//
//  TrainingLimitationsView.swift
//  FitLog
//
//  Hairline training-limitation list with region/side chips and a live
//  affected-exercise preview. Matching reuses LimitationExerciseMatcher.
//

import SwiftUI

struct TrainingLimitationsView: View {
    let exerciseLibrary: [Exercise]
    var displayName: (Exercise) -> String = { $0.name }

    @Environment(TrainingLimitationsModel.self) private var model
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editorItem: EditorItem?
    @State private var pendingDelete: TrainingLimitation?
    @State private var previewRegion: LimitationBodyRegion = .shoulder
    @State private var previewSide: LimitationSide = .both
    @State private var previewMode: LimitationMode = .modifyCapLoad

    private var livePreview: LimitationAffectedExercisePreview {
        if previewRegion == .other {
            let savedOther = model.active.filter {
                $0.region == .other && $0.side == previewSide && $0.mode == previewMode
            }
            if !savedOther.isEmpty {
                return LimitationAffectedExercisePreview.make(
                    library: exerciseLibrary,
                    limitations: savedOther,
                    displayName: displayName
                )
            }
        }
        return LimitationAffectedExercisePreview.make(
            library: exerciseLibrary,
            region: previewRegion,
            side: previewSide,
            mode: previewMode,
            displayName: displayName
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroSection

                ConservativeTrainingPresetSettingsSection()
                hairline

                if !model.dueForReview().isEmpty {
                    checkInSection
                }

                if let ramp = easeBackInRampModel.primaryActiveRamp {
                    EaseBackInActiveBanner(ramp: ramp) {
                        easeBackInRampModel.dismissRamp(id: ramp.id)
                    }
                    hairline
                }

                if showsLegacyBanner {
                    legacyBanner
                }

                previewSection
                limitationSection(title: "Active", items: model.active, empty: "No active limitations.")
                if !model.paused.isEmpty {
                    limitationSection(title: "Paused", items: model.paused, empty: "No paused limitations.")
                }
                if !model.resolved.isEmpty {
                    limitationSection(title: "Resolved", items: model.resolved, empty: "No resolved limitations.")
                }

                Text(LimitationCopy.preferencesFooter)
                    .font(.footnote)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(LimitationCopy.preferencesFooter)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(FitlogPalette.canvas)
        .navigationTitle(LimitationCopy.featureTitle)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if model.canAddNonResolvedLimitation() {
                ToolbarItem(placement: .primaryAction) {
                    Button(LimitationCopy.addLimitation) {
                        editorItem = EditorItem(limitation: nil, prefilledNote: nil)
                    }
                    .accessibilityLabel(LimitationCopy.addLimitation)
                    .accessibilityHint("Opens the training limitation editor")
                    .accessibilityAddTraits(.isButton)
                        .carbideToolbarTextButton()
                }
            }
        }
        .sheet(item: $editorItem) { item in
            TrainingLimitationEditorSheet(
                exerciseLibrary: exerciseLibrary,
                existing: item.limitation,
                nonResolvedCount: model.nonResolvedCount,
                prefilledNote: item.prefilledNote,
                displayName: displayName,
                onSave: { model.upsert($0) }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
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
        .onAppear(perform: seedPreviewFromActiveLimitation)
        .accessibilityIdentifier(FitLogA11yID.trainingLimitationsView)
        .easeBackInOfferPresentation()
    }

    private func resolveLimitation(_ limitation: TrainingLimitation) {
        model.resolve(id: limitation.id)
        if let resolved = model.limitations.first(where: { $0.id == limitation.id }) {
            easeBackInRampModel.offerAfterResolving(resolved)
        }
    }

    private var showsLegacyBanner: Bool {
        let notes = SplitBuilderPreferencesStore.load().limitationsNotes?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !notes.isEmpty && !model.legacyNotesPromptDismissed
    }

    private var heroSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(model.active.count)")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(FitlogPalette.primaryText)
            Text(model.active.count == 1 ? "Active limitation" : "Active limitations")
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            model.active.count == 1
                ? "1 active limitation"
                : "\(model.active.count) active limitations"
        )
    }

    private var checkInSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Check-in")
            ForEach(model.dueForReview()) { limitation in
                LimitationReviewCard(
                    limitation: limitation,
                    onKeep: { weeks in
                        model.keepAndReschedule(id: limitation.id, weeks: weeks)
                    },
                    onPause: { model.pause(id: limitation.id) },
                    onResolve: { resolveLimitation(limitation) },
                    onLater: { model.snoozeReview(id: limitation.id, days: 7) }
                )
                .padding(.vertical, 8)
                hairline
            }
        }
    }

    private var legacyBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("You previously noted training limitations in the program builder. Add them here so Carbide can use structured preferences.")
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.primaryText)
            HStack(spacing: 12) {
                Button("Add") {
                    editorItem = EditorItem(
                        limitation: nil,
                        prefilledNote: SplitBuilderPreferencesStore.load().limitationsNotes
                    )
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(minHeight: 44)
                .accessibilityLabel("Add from previous notes")
                .accessibilityHint("Opens the editor with your previous notes filled in")
                .accessibilityAddTraits(.isButton)

                Button("Dismiss") {
                    model.dismissLegacyNotesPrompt()
                }
                .font(.body)
                .foregroundStyle(FitlogPalette.secondaryText)
                .frame(minHeight: 44)
                .accessibilityLabel("Dismiss previous notes prompt")
                .accessibilityHint("Hides this banner")
                .accessibilityAddTraits(.isButton)
            }
            hairline
        }
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(LimitationCopy.previewSectionTitle)

            LimitationChipGrid(
                items: LimitationBodyRegion.allCases,
                title: \.displayTitle,
                isSelected: { $0 == previewRegion },
                accessibilityHintText: LimitationCopy.previewRegionHint,
                onSelect: { previewRegion = $0 }
            )

            LimitationChipGrid(
                items: LimitationSide.allCases,
                title: \.displayTitle,
                isSelected: { $0 == previewSide },
                accessibilityHintText: LimitationCopy.previewSideHint,
                onSelect: { previewSide = $0 }
            )

            LimitationChipGrid(
                items: Array(LimitationMode.allCases),
                title: \.displayTitle,
                isSelected: { $0 == previewMode },
                accessibilityHintText: LimitationCopy.previewModeHint,
                onSelect: { previewMode = $0 }
            )

            Text(livePreview.headline)
                .font(.headline)
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityLabel(livePreview.accessibilitySummary)

            if livePreview.isEmpty {
                Text(livePreview.emptyMessage)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.vertical, 8)
                    .accessibilityLabel(livePreview.emptyMessage)
                hairline
            } else {
                ForEach(livePreview.items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name)
                            .font(.body)
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text("\(item.modeTitle) · \(item.logging.caption)")
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.accessibilityLabel)
                    hairline
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: previewRegion)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: previewSide)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: previewMode)
        .accessibilityIdentifier(FitLogA11yID.limitationAffectedPreview)
    }

    @ViewBuilder
    private func limitationSection(title: String, items: [TrainingLimitation], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(title)
            if items.isEmpty {
                Text(empty)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.vertical, 12)
                    .accessibilityLabel(empty)
                hairline
            } else {
                ForEach(items) { limitation in
                    limitationRow(limitation)
                    hairline
                }
            }
        }
    }

    private func limitationRow(_ limitation: TrainingLimitation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                editorItem = EditorItem(limitation: limitation, prefilledNote: nil)
            } label: {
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
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(rowAccessibilityLabel(limitation))
            .accessibilityHint("Opens this limitation for editing")
            .accessibilityAddTraits(.isButton)

            HStack(spacing: 16) {
                if limitation.status == .active {
                    textAction("Pause") { model.pause(id: limitation.id) }
                        .accessibilityLabel("Pause \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")
                } else if limitation.status == .paused {
                    textAction("Resume") { model.resume(id: limitation.id) }
                        .accessibilityLabel("Resume \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")
                }
                if limitation.status != .resolved {
                    textAction("Resolve") { resolveLimitation(limitation) }
                        .accessibilityLabel("Resolve \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")
                }
                textAction("Delete", destructive: true) { pendingDelete = limitation }
                    .accessibilityLabel("Delete \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")
            }
        }
        .padding(.vertical, 8)
    }

    private func textAction(_ title: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(destructive ? FitlogPalette.destructive : FitlogPalette.accent)
            .frame(minHeight: 44)
            .accessibilityAddTraits(.isButton)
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

    private func seedPreviewFromActiveLimitation() {
        guard let first = model.active.first else { return }
        previewRegion = first.region
        previewSide = first.side
        previewMode = first.mode
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(FitlogPalette.secondaryText)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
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
            .environment(EaseBackInRampModel(store: InMemoryEaseBackInRampStore()))
            .environment(ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore()))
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
                                TrainingLimitation(region: .shoulder, side: .left, mode: .avoid),
                                TrainingLimitation(region: .knee, mode: .modifyCapLoad, status: .paused)
                            ],
                            legacyNotesPromptDismissed: true
                        )
                    )
                )
            )
            .environment(EaseBackInRampModel(store: InMemoryEaseBackInRampStore()))
            .environment(ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore()))
    }
    .preferredColorScheme(.dark)
}

#Preview("Training limitations large type") {
    NavigationStack {
        TrainingLimitationsView(exerciseLibrary: StrengthExerciseSeed.allExercises())
            .environment(TrainingLimitationsModel(store: InMemoryLimitationStore()))
            .environment(EaseBackInRampModel(store: InMemoryEaseBackInRampStore()))
            .environment(ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore()))
    }
    .environment(\.dynamicTypeSize, .accessibility2)
}
#endif
