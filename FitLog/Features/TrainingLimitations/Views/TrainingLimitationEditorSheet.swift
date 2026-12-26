//
//  TrainingLimitationEditorSheet.swift
//  FitLog
//
//  Hairline limitation editor with region/side chips and a live affected-exercise preview.
//

import SwiftUI

struct TrainingLimitationEditorSheet: View {
    let exerciseLibrary: [Exercise]
    let existing: TrainingLimitation?
    let nonResolvedCount: Int
    var prefilledNote: String? = nil
    var displayName: (Exercise) -> String = { $0.name }
    var onSave: (TrainingLimitation) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var region: LimitationBodyRegion = .shoulder
    @State private var side: LimitationSide = .both
    @State private var selectedPatterns: Set<MovementPattern> = []
    @State private var mode: LimitationMode = .modifyCapLoad
    @State private var excludedIDs: [UUID] = []
    @State private var excludedNames: [String] = []
    @State private var allowedIDs: Set<UUID> = []
    @State private var note: String = ""
    @State private var reviewInterval: LimitationReviewInterval = .none
    @State private var showExercisePicker = false
    @State private var showFlagsPreview = false
    @State private var showClinicianNotice = false
    @State private var hydratedReviewInterval: LimitationReviewInterval = .none
    @State private var storedReviewDate: Date?
    @State private var reviewIntervalChanged = false

    private var isEditing: Bool { existing != nil }

    private var draftLimitation: TrainingLimitation {
        TrainingLimitation(
            id: existing?.id ?? UUID(),
            region: region,
            side: side,
            movementPatterns: Array(selectedPatterns),
            mode: mode,
            excludedExerciseIDs: excludedIDs,
            excludedExerciseNames: excludedNames,
            allowedExerciseIDs: [],
            note: note,
            status: existing?.status ?? .active,
            createdAt: existing?.createdAt ?? Date(),
            updatedAt: Date(),
            reviewDate: resolvedReviewDate(),
            reviewSnoozedUntil: existing?.reviewSnoozedUntil,
            resolvedAt: existing?.resolvedAt
        )
    }

    private var previewLimitation: TrainingLimitation {
        var limitation = draftLimitation
        limitation.status = .active
        return limitation
    }

    private var livePreview: LimitationAffectedExercisePreview {
        LimitationAffectedExercisePreview.make(
            library: exerciseLibrary,
            limitations: [previewLimitation],
            displayName: displayName
        )
    }

    private var flaggedCount: Int {
        livePreview.items.filter { !allowedIDs.contains($0.id) }.count
    }

    private var wouldExceedLimit: Bool {
        if existing != nil {
            return false
        }
        return nonResolvedCount >= TrainingLimitation.maxNonResolved
    }

    private var canSave: Bool {
        if wouldExceedLimit { return false }
        if region == .other && excludedIDs.isEmpty { return false }
        return true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    regionSection
                    sideSection
                    patternSection
                    modeSection
                    explicitExerciseSection
                    flagsPreviewSection
                    noteSection
                    reviewSection
                    if !canSave {
                        Text(saveHint)
                            .font(.footnote)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .accessibilityLabel(saveHint)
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
            .navigationTitle(isEditing ? "Edit limitation" : "Add limitation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityLabel("Cancel")
                        .accessibilityHint("Closes without saving")
                        .accessibilityAddTraits(.isButton)
                        .carbideToolbarTextButton()
                }
                if canSave {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }
                            .accessibilityLabel("Save")
                            .accessibilityHint(saveHint)
                            .accessibilityAddTraits(.isButton)
                            .carbideToolbarTextButton()
                    }
                }
            }
            .sheet(isPresented: $showExercisePicker) {
                LimitationExercisePickerSheet(
                    library: exerciseLibrary,
                    selectedIDs: excludedIDs,
                    displayName: displayName,
                    onToggle: toggleExcluded
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .alert("A note about pain", isPresented: $showClinicianNotice) {
                Button("OK") {
                    dismiss()
                }
            } message: {
                Text(LimitationCopy.clinicianNotice)
            }
            .onAppear(perform: hydrate)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(FitlogPalette.canvas)
    }

    private var saveHint: String {
        if region == .other && excludedIDs.isEmpty {
            return "Choose at least one specific exercise for Other"
        }
        if wouldExceedLimit {
            return "You already have 12 active or paused limitations"
        }
        return "Saves this training limitation"
    }

    private var regionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Body area")
            LimitationChipGrid(
                items: LimitationBodyRegion.allCases,
                title: \.displayTitle,
                isSelected: { $0 == region },
                accessibilityHintText: "Selects this body area",
                onSelect: { region = $0 }
            )
            hairline
        }
    }

    private var sideSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Side")
            LimitationChipGrid(
                items: LimitationSide.allCases,
                title: \.displayTitle,
                isSelected: { $0 == side },
                accessibilityHintText: "Choose Left, Right, or Both. Both is the default.",
                onSelect: { side = $0 }
            )
            Text("Left or Right flags only that side on unilateral exercises. Both keeps the previous behavior.")
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            hairline
        }
    }

    private var patternSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Only certain movements")
            ForEach(MovementPattern.allCases) { pattern in
                Button {
                    if selectedPatterns.contains(pattern) {
                        selectedPatterns.remove(pattern)
                    } else {
                        selectedPatterns.insert(pattern)
                    }
                } label: {
                    HStack {
                        Text(pattern.rawValue)
                            .foregroundStyle(FitlogPalette.primaryText)
                        Spacer()
                        if selectedPatterns.contains(pattern) {
                            Text("Selected")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.accent)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(pattern.rawValue)
                .accessibilityHint("Limits matching to this movement when selected")
                .accessibilityAddTraits(selectedPatterns.contains(pattern) ? [.isButton, .isSelected] : .isButton)
                hairline
            }
            Text("Optional. When selected, body-area matching applies only to these movements. Specific exercises you flag still match.")
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var modeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("How Carbide should treat matches")
            LimitationChipGrid(
                items: Array(LimitationMode.allCases),
                title: \.displayTitle,
                isSelected: { $0 == mode },
                accessibilityHintText: "Choose Avoid or Modify / cap load",
                onSelect: { mode = $0 }
            )
            Text(mode.helperText)
                .font(.footnote)
                .foregroundStyle(FitlogPalette.secondaryText)
            hairline
        }
    }

    private var explicitExerciseSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Specific exercises")
            if excludedIDs.count < TrainingLimitation.maxExplicitExercises {
                Button("Also flag specific exercises") {
                    showExercisePicker = true
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityLabel("Also flag specific exercises")
                .accessibilityHint("Opens your exercise library. You can flag up to 10 exercises.")
                .accessibilityAddTraits(.isButton)
                hairline
            }

            ForEach(excludedIDs, id: \.self) { id in
                HStack {
                    Text(exerciseName(for: id))
                        .foregroundStyle(FitlogPalette.primaryText)
                    Spacer()
                    Button("Remove", role: .destructive) {
                        excludedIDs.removeAll { $0 == id }
                        excludedNames = names(for: excludedIDs)
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel("Remove \(exerciseName(for: id))")
                    .accessibilityAddTraits(.isButton)
                }
                hairline
            }

            Text("Up to 10 exercises. Other (specific exercises) needs at least one.")
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 8)
        }
    }

    private var flagsPreviewSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(LimitationCopy.previewSectionTitle)
            Text(LimitationCopy.flagsLibraryCount(flaggedCount))
                .font(.headline)
                .foregroundStyle(FitlogPalette.primaryText)
                .padding(.vertical, 8)
                .accessibilityLabel(LimitationCopy.flagsLibraryCount(flaggedCount))

            if livePreview.isEmpty {
                Text(livePreview.emptyMessage)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.vertical, 8)
                hairline
            } else {
                Button(showFlagsPreview ? "Hide exercise list" : "Show exercise list") {
                    showFlagsPreview.toggle()
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityHint("Shows library exercises that match this limitation")
                hairline

                if showFlagsPreview {
                    ForEach(livePreview.items) { item in
                        Toggle(isOn: dontFlagBinding(for: item.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .foregroundStyle(FitlogPalette.primaryText)
                                Text(item.logging.caption)
                                    .font(.caption)
                                    .foregroundStyle(FitlogPalette.secondaryText)
                            }
                        }
                        .tint(FitlogPalette.accent)
                        .padding(.vertical, 8)
                        .accessibilityLabel("Don't flag \(item.name)")
                        .accessibilityHint("When on, this exercise is allowed and will not be flagged by this limitation")
                        hairline
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: region)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: side)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: mode)
    }

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Note")
            TextField("Optional note", text: $note, axis: .vertical)
                .lineLimit(3...6)
                .foregroundStyle(FitlogPalette.primaryText)
                .onChange(of: note) { _, newValue in
                    if newValue.count > TrainingLimitation.maxNoteGraphemes {
                        note = String(newValue.prefix(TrainingLimitation.maxNoteGraphemes))
                    }
                }
                .accessibilityLabel("Optional note")
                .accessibilityHint("Up to 120 characters")
            Text("\(note.count)/\(TrainingLimitation.maxNoteGraphemes)")
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
            hairline
        }
    }

    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Check back in")
            ForEach(LimitationReviewInterval.allCases, id: \.self) { interval in
                Button {
                    if interval != reviewInterval {
                        reviewIntervalChanged = true
                    }
                    reviewInterval = interval
                } label: {
                    HStack {
                        Text(interval.displayTitle)
                            .foregroundStyle(FitlogPalette.primaryText)
                        Spacer()
                        if reviewInterval == interval {
                            Text("Selected")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.accent)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(interval.displayTitle)
                .accessibilityHint("Optional reminder to revisit this limitation")
                .accessibilityAddTraits(reviewInterval == interval ? [.isButton, .isSelected] : .isButton)
                hairline
            }

            if let storedReviewDate, reviewInterval == .none, !reviewIntervalChanged {
                Text("Current check-in \(storedReviewDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(.footnote)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.top, 8)
                Button("Clear check-in") {
                    self.storedReviewDate = nil
                    reviewIntervalChanged = true
                }
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityLabel("Clear check-in")
                .accessibilityHint("Removes the saved check-in date")
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func hydrate() {
        if let existing {
            region = existing.region
            side = existing.side
            selectedPatterns = Set(existing.movementPatterns)
            mode = existing.mode
            excludedIDs = existing.excludedExerciseIDs
            excludedNames = existing.excludedExerciseNames
            allowedIDs = Set(existing.allowedExerciseIDs)
            note = existing.note ?? ""
            reviewInterval = interval(for: existing.reviewDate)
            hydratedReviewInterval = reviewInterval
            storedReviewDate = existing.reviewDate
            reviewIntervalChanged = false
        } else if let prefilledNote, let cleaned = LimitationNoteSanitizer.clean(prefilledNote) {
            note = cleaned
        }
    }

    private func save() {
        var limitation = draftLimitation
        limitation.allowedExerciseIDs = Array(allowedIDs)
        limitation.note = LimitationNoteSanitizer.clean(note)
        limitation.excludedExerciseNames = names(for: excludedIDs)

        onSave(limitation)
        let isFirstSave = existing == nil
            && UserDefaults.standard.bool(forKey: LimitationCopy.firstSaveNoticeShownKey) == false
        if isFirstSave {
            UserDefaults.standard.set(true, forKey: LimitationCopy.firstSaveNoticeShownKey)
            showClinicianNotice = true
            return
        }
        dismiss()
    }

    private func toggleExcluded(_ exercise: Exercise) {
        if let index = excludedIDs.firstIndex(of: exercise.id) {
            excludedIDs.remove(at: index)
        } else if excludedIDs.count < TrainingLimitation.maxExplicitExercises {
            excludedIDs.append(exercise.id)
        }
        excludedNames = names(for: excludedIDs)
    }

    private func names(for ids: [UUID]) -> [String] {
        ids.compactMap { id in
            exerciseLibrary.first(where: { $0.id == id })?.name
        }
    }

    private func exerciseName(for id: UUID) -> String {
        exerciseLibrary.first(where: { $0.id == id }).map(displayName) ?? "Exercise"
    }

    private func dontFlagBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { allowedIDs.contains(id) },
            set: { newValue in
                if newValue {
                    allowedIDs.insert(id)
                } else {
                    allowedIDs.remove(id)
                }
            }
        )
    }

    private func resolvedReviewDate() -> Date? {
        if existing != nil, !reviewIntervalChanged {
            return storedReviewDate
        }
        return reviewDate(for: reviewInterval)
    }

    private func reviewDate(for interval: LimitationReviewInterval) -> Date? {
        guard interval != .none else { return nil }
        let start = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .day, value: interval.rawValue * 7, to: start)
    }

    private func interval(for reviewDate: Date?) -> LimitationReviewInterval {
        guard let reviewDate else { return .none }
        let start = Calendar.current.startOfDay(for: Date())
        let days = Calendar.current.dateComponents([.day], from: start, to: Calendar.current.startOfDay(for: reviewDate)).day ?? 0
        if days >= 50 { return .eightWeeks }
        if days >= 21 { return .fourWeeks }
        if days >= 1 { return .twoWeeks }
        return .none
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

private struct LimitationExercisePickerSheet: View {
    let library: [Exercise]
    let selectedIDs: [UUID]
    var displayName: (Exercise) -> String = { $0.name }
    var onToggle: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var filtered: [Exercise] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = library.sorted {
            displayName($0).localizedCaseInsensitiveCompare(displayName($1)) == .orderedAscending
        }
        guard !query.isEmpty else { return source }
        return source.filter { displayName($0).localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { exercise in
                Button {
                    onToggle(exercise)
                } label: {
                    HStack {
                        Text(displayName(exercise))
                            .foregroundStyle(FitlogPalette.primaryText)
                        Spacer()
                        if selectedIDs.contains(exercise.id) {
                            Text("Selected")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.accent)
                        }
                    }
                    .frame(minHeight: 44)
                }
                .disabled(!selectedIDs.contains(exercise.id) && selectedIDs.count >= TrainingLimitation.maxExplicitExercises)
                .accessibilityLabel(displayName(exercise))
                .accessibilityHint(selectedIDs.contains(exercise.id) ? "Removes this exercise from the flag list" : "Flags this exercise")
                .accessibilityAddTraits(selectedIDs.contains(exercise.id) ? [.isButton, .isSelected] : .isButton)
            }
            .searchable(text: $searchText, prompt: "Search exercises")
            .navigationTitle("Flag exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityLabel("Done")
                        .accessibilityAddTraits(.isButton)
                        .carbideToolbarTextButton()
                }
            }
        }
    }
}

#if DEBUG
#Preview("Add limitation") {
    TrainingLimitationEditorSheet(
        exerciseLibrary: Array(StrengthExerciseSeed.allExercises().prefix(20)),
        existing: nil,
        nonResolvedCount: 0,
        onSave: { _ in }
    )
}

#Preview("Edit limitation dark") {
    TrainingLimitationEditorSheet(
        exerciseLibrary: Array(StrengthExerciseSeed.allExercises().prefix(20)),
        existing: TrainingLimitation(region: .knee, side: .left, mode: .avoid, note: "Prefer machines"),
        nonResolvedCount: 1,
        onSave: { _ in }
    )
    .preferredColorScheme(.dark)
}
#endif
