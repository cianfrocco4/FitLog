//
//  TrainingLimitationEditorSheet.swift
//  FitLog
//

import SwiftUI

struct TrainingLimitationEditorSheet: View {
    let exerciseLibrary: [Exercise]
    let existing: TrainingLimitation?
    let nonResolvedCount: Int
    var prefilledNote: String? = nil
    var onSave: (TrainingLimitation) -> Void

    @Environment(\.dismiss) private var dismiss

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

    private var previewMatches: [Exercise] {
        exerciseLibrary.filter { exercise in
            LimitationExerciseMatcher.matches(
                exercise: exercise,
                limitation: draftLimitation
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var flaggedCount: Int {
        previewMatches.filter { !allowedIDs.contains($0.id) }.count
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
            Form {
                regionSection
                sideSection
                patternSection
                modeSection
                explicitExerciseSection
                flagsPreviewSection
                noteSection
                reviewSection
                footerSection
            }
            .navigationTitle(isEditing ? "Edit limitation" : "Add limitation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityLabel("Cancel")
                        .accessibilityHint("Closes without saving")
                        .accessibilityAddTraits(.isButton)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                        .accessibilityLabel("Save")
                        .accessibilityHint(saveHint)
                        .accessibilityAddTraits(.isButton)
                }
            }
            .sheet(isPresented: $showExercisePicker) {
                LimitationExercisePickerSheet(
                    library: exerciseLibrary,
                    selectedIDs: excludedIDs,
                    onToggle: toggleExcluded
                )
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
        Section("Body area") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                ForEach(LimitationBodyRegion.allCases) { item in
                    Button {
                        region = item
                    } label: {
                        Text(item.displayTitle)
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.horizontal, 6)
                            .background(
                                region == item ? FitlogPalette.accent.opacity(0.18) : FitlogPalette.card,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        region == item ? FitlogPalette.accent : FitlogPalette.cardBorder,
                                        lineWidth: region == item ? 1.5 : 0.5
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.displayTitle)
                    .accessibilityHint("Selects this body area")
                    .accessibilityAddTraits(region == item ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var sideSection: some View {
        Section {
            Picker("Side", selection: $side) {
                ForEach(LimitationSide.allCases) { item in
                    Text(item.displayTitle).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Affected side")
            .accessibilityHint("Choose Left, Right, or Both. Both is the default.")
        } header: {
            Text("Side")
        } footer: {
            Text("Left or Right flags only that side on unilateral exercises. Both keeps the previous behavior.")
        }
    }

    private var patternSection: some View {
        Section {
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
                            Image(systemName: "checkmark")
                                .foregroundStyle(FitlogPalette.accent)
                        }
                    }
                }
                .accessibilityLabel(pattern.rawValue)
                .accessibilityHint("Limits matching to this movement when selected")
                .accessibilityAddTraits(selectedPatterns.contains(pattern) ? [.isButton, .isSelected] : .isButton)
            }
        } header: {
            Text("Only certain movements")
        } footer: {
            Text("Optional. When selected, body-area matching applies only to these movements. Specific exercises you flag still match.")
        }
    }

    private var modeSection: some View {
        Section {
            Picker("Preference", selection: $mode) {
                ForEach(LimitationMode.allCases, id: \.self) { item in
                    Text(item.displayTitle).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Limitation preference")
            .accessibilityHint("Choose Avoid or Modify / cap load")

            Text(mode.helperText)
                .font(.footnote)
                .foregroundStyle(FitlogPalette.secondaryText)
        } header: {
            Text("How Carbide should treat matches")
        }
    }

    private var explicitExerciseSection: some View {
        Section {
            Button {
                showExercisePicker = true
            } label: {
                Label("Also flag specific exercises", systemImage: "plus.circle")
            }
            .disabled(excludedIDs.count >= TrainingLimitation.maxExplicitExercises)
            .accessibilityLabel("Also flag specific exercises")
            .accessibilityHint("Opens your exercise library. You can flag up to 10 exercises.")
            .accessibilityAddTraits(.isButton)

            ForEach(excludedIDs, id: \.self) { id in
                HStack {
                    Text(exerciseName(for: id))
                    Spacer()
                    Button("Remove", role: .destructive) {
                        excludedIDs.removeAll { $0 == id }
                        excludedNames = names(for: excludedIDs)
                    }
                    .accessibilityLabel("Remove \(exerciseName(for: id))")
                    .accessibilityAddTraits(.isButton)
                }
            }
        } header: {
            Text("Specific exercises")
        } footer: {
            Text("Up to 10 exercises. Other (specific exercises) needs at least one.")
        }
    }

    private var flagsPreviewSection: some View {
        Section {
            DisclosureGroup(isExpanded: $showFlagsPreview) {
                if previewMatches.isEmpty {
                    Text("No library exercises currently match.")
                        .foregroundStyle(FitlogPalette.secondaryText)
                } else {
                    ForEach(previewMatches) { exercise in
                        Toggle(isOn: dontFlagBinding(for: exercise.id)) {
                            Text(exercise.name)
                        }
                        .accessibilityLabel("Don't flag \(exercise.name)")
                        .accessibilityHint("When on, this exercise is allowed and will not be flagged by this limitation")
                    }
                }
            } label: {
                Text(LimitationCopy.flagsLibraryCount(flaggedCount))
            }
            .accessibilityHint("Shows library exercises that match this limitation")
        }
    }

    private var noteSection: some View {
        Section {
            TextField("Optional note", text: $note, axis: .vertical)
                .lineLimit(3...6)
                .onChange(of: note) { _, newValue in
                    if newValue.count > TrainingLimitation.maxNoteGraphemes {
                        note = String(newValue.prefix(TrainingLimitation.maxNoteGraphemes))
                    }
                }
                .accessibilityLabel("Optional note")
                .accessibilityHint("Up to 120 characters")
        } header: {
            Text("Note")
        } footer: {
            Text("\(note.count)/\(TrainingLimitation.maxNoteGraphemes)")
        }
    }

    private var reviewSection: some View {
        Section("Check back in") {
            Picker("Check back in", selection: reviewIntervalBinding) {
                ForEach(LimitationReviewInterval.allCases, id: \.self) { interval in
                    Text(interval.displayTitle).tag(interval)
                }
            }
            .accessibilityLabel("Check back in")
            .accessibilityHint("Optional reminder to revisit this limitation")

            if let storedReviewDate, reviewInterval == .none, !reviewIntervalChanged {
                Text("Current check-in \(storedReviewDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(.footnote)
                    .foregroundStyle(FitlogPalette.secondaryText)
                Button("Clear check-in") {
                    self.storedReviewDate = nil
                    reviewIntervalChanged = true
                }
                .accessibilityLabel("Clear check-in")
                .accessibilityHint("Removes the saved check-in date")
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private var footerSection: some View {
        Section {
            Text(LimitationCopy.preferencesFooter)
                .font(.footnote)
                .foregroundStyle(FitlogPalette.secondaryText)
                .accessibilityLabel(LimitationCopy.preferencesFooter)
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
        exerciseLibrary.first(where: { $0.id == id })?.name ?? "Exercise"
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

    private var reviewIntervalBinding: Binding<LimitationReviewInterval> {
        Binding(
            get: { reviewInterval },
            set: { newValue in
                if newValue != reviewInterval {
                    reviewIntervalChanged = true
                }
                reviewInterval = newValue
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
}

private struct LimitationExercisePickerSheet: View {
    let library: [Exercise]
    let selectedIDs: [UUID]
    var onToggle: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var filtered: [Exercise] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = library.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        guard !query.isEmpty else { return source }
        return source.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { exercise in
                Button {
                    onToggle(exercise)
                } label: {
                    HStack {
                        Text(exercise.name)
                            .foregroundStyle(FitlogPalette.primaryText)
                        Spacer()
                        if selectedIDs.contains(exercise.id) {
                            Image(systemName: "checkmark")
                                .foregroundStyle(FitlogPalette.accent)
                        }
                    }
                }
                .disabled(!selectedIDs.contains(exercise.id) && selectedIDs.count >= TrainingLimitation.maxExplicitExercises)
                .accessibilityLabel(exercise.name)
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
        existing: TrainingLimitation(region: .knee, mode: .avoid, note: "Prefer machines"),
        nonResolvedCount: 1,
        onSave: { _ in }
    )
    .preferredColorScheme(.dark)
}
#endif
