//
//  CurrentWorkoutPullUpSheet.swift
//  FitLog
//
//  Created by Anthony Cianfrocco on 2/24/26.
//

import SwiftUI
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Drives `LogSetView` presentation so the sheet always has a defined exercise index (avoids empty `sheet` content).
private struct LogSetSheetSelection: Identifiable {
    let id = UUID()
    let exerciseIndex: Int
    var prefillDisplayWeight: Double? = nil
    var prefillReps: Int? = nil
    /// When true, `LogSetView` opens in reps-first bodyweight layout (added / assisted optional).
    var prefillBodyweightMode: Bool = false
    /// Opens `LogSetView` with drop-set mode enabled and first drop row seeded.
    var prefillDropSetEnabled: Bool = false
    var prefillUnilateral: UnilateralSetEntry? = nil
}

private struct ActiveWorkoutExerciseDetailPresentation: Identifiable {
    let id = UUID()
    let exercise: Exercise?
    let exerciseId: UUID?
    let workoutExerciseId: UUID
    let displayName: String
}

private struct LastSessionDetailPresentation: Identifiable {
    let id = UUID()
    let performance: PriorWorkoutPerformance
    let showsSetup: Bool
    let logId: UUID
}

private struct ExerciseRestPresentation: Identifiable {
    let id = UUID()
    let exerciseIndex: Int
}


private struct ResolveSlotWE: Identifiable {
    let workoutExerciseId: UUID
    let templateSlotId: UUID?
    var isSwapExercise: Bool = false
    var id: UUID { workoutExerciseId }
}

private struct ResolveSlotExerciseSheet: View {
    let workoutExerciseId: UUID
    let templateSlotId: UUID?
    var isSwapExercise: Bool = false
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var equipmentChip: ExerciseEquipmentChip = .all
    @State private var flaggedLimitationsExpanded = false
    @State private var showTrainingLimitations = false

    private var swappedWorkoutExercise: WorkoutExercise? {
        currentVM.currentSession?.exerciseLogs.first { $0.workoutExercise.id == workoutExerciseId }?.workoutExercise
    }

    /// Full library exercise for the row being swapped, when still in the catalog.
    private var exerciseBeingSwapped: Exercise? {
        guard isSwapExercise, let snap = swappedWorkoutExercise?.snapshot else { return nil }
        return dataVM.resolveExercise(for: snap)
    }

    private var priorSubstitution: PriorWorkoutSubstitution? {
        guard isSwapExercise,
              let session = currentVM.currentSession,
              let index = session.exerciseLogs.firstIndex(where: { $0.workoutExercise.id == workoutExerciseId })
        else { return nil }
        let log = session.exerciseLogs[index]
        let library = PriorWorkoutSubstitutionLookup.libraryWorkout(for: session) { dataVM.workout(id: $0) }
        return PriorWorkoutSubstitutionLookup.lastSubstitution(
            for: log,
            exerciseIndex: index,
            session: session,
            libraryWorkout: library,
            completedSessions: dataVM.completedSessions
        )
    }

    private var priorSubstitutionExercise: Exercise? {
        guard let id = priorSubstitution?.exerciseId else { return nil }
        return dataVM.globalExercises.first { $0.id == id }
    }

    private var priorSubstitutionMatchesEquipmentFilter: Bool {
        guard let exercise = priorSubstitutionExercise else { return equipmentChip == .all }
        return ExerciseEquipmentFilter.matches(exercise, chip: equipmentChip)
    }

    private var templateSlot: TemplateSlot? {
        guard let slotId = templateSlotId,
              let origin = currentVM.currentSession?.sessionPlanOrigin,
              case .workout(let libraryId) = origin,
              let lib = dataVM.workout(id: libraryId)
        else { return nil }
        return dataVM.flexibleSlots(from: lib).first(where: { $0.id == slotId })
    }

    private var slotMuscles: Set<MuscleGroup> {
        guard let slot = templateSlot else { return [] }
        return Set(slot.targetedMuscles)
    }

    private func matchesSearch(_ ex: Exercise) -> Bool {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchesText = q.isEmpty
            || dataVM.resolvedDisplayName(for: ex).localizedCaseInsensitiveContains(q)
            || ex.name.localizedCaseInsensitiveContains(q)
        return matchesText && ExerciseEquipmentFilter.matches(ex, chip: equipmentChip)
    }

    private func matchesSlot(_ ex: Exercise) -> Bool {
        let muscles = slotMuscles
        guard !muscles.isEmpty else { return false }
        return ex.targetedMuscles.contains(where: { muscles.contains($0) })
    }

    private var suggestedExercises: [Exercise] {
        dataVM.globalExercises.filter { matchesSlot($0) && matchesSearch($0) }
    }

    private var otherExercises: [Exercise] {
        let muscles = slotMuscles
        if muscles.isEmpty {
            return dataVM.globalExercises.filter { matchesSearch($0) }
        }
        return dataVM.globalExercises.filter { !matchesSlot($0) && matchesSearch($0) }
    }

    /// Sorted strongest → weakest for template-session swap; excludes current exercise id.
    private var swapRankedExercises: [(exercise: Exercise, score: Int)] {
        let baseline = exerciseBeingSwapped
        let slot = templateSlot
        let excludeId = baseline?.id
        let searchActive = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let scored = dataVM.globalExercises
            .filter { matchesSearch($0) && $0.id != excludeId }
            .map { ex -> (exercise: Exercise, score: Int) in
                let score: Int
                if let b = baseline {
                    score = ExerciseSwapSimilarity.score(
                        candidate: ex,
                        baseline: b,
                        slotMuscleMatch: matchesSlot(ex)
                    )
                } else if let s = slot {
                    score = ExerciseSwapSimilarity.scoreFromSlotOnly(
                        candidate: ex,
                        slot: s,
                        slotMuscleMatch: matchesSlot(ex)
                    )
                } else {
                    score = matchesSlot(ex) ? 40 : 0
                }
                return (exercise: ex, score: score)
            }
            .sorted { $0.score > $1.score }
        let partitioned = LimitationSwapRanker.partition(
            candidates: scored,
            limitations: trainingLimitationsModel.active,
            searchActive: searchActive,
            displayName: { dataVM.resolvedDisplayName(for: $0) },
            priorSubstitutionID: priorSubstitution?.exerciseId
        )
        let presetPartitioned = ConservativeTrainingPresetSwapRanker.apply(
            limitationResult: partitioned,
            kind: conservativeTrainingPresetModel.kind,
            library: dataVM.globalExercises,
            baseline: baseline,
            displayName: { dataVM.resolvedDisplayName(for: $0) },
            priorSubstitutionID: priorSubstitution?.exerciseId,
            limitations: trainingLimitationsModel.active
        )
        let pinnedPriorId: UUID? = (!searchActive && presetPartitioned.shouldPinPriorSubstitution)
            ? priorSubstitution?.exerciseId
            : nil
        return presetPartitioned.recommended.filter { pinnedPriorId == nil || $0.exercise.id != pinnedPriorId }
    }

    private var swapPartition: LimitationSwapRanker.Result {
        let baseline = exerciseBeingSwapped
        let slot = templateSlot
        let excludeId = baseline?.id
        let searchActive = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let scored = dataVM.globalExercises
            .filter { matchesSearch($0) && $0.id != excludeId }
            .map { ex -> (exercise: Exercise, score: Int) in
                let score: Int
                if let b = baseline {
                    score = ExerciseSwapSimilarity.score(
                        candidate: ex,
                        baseline: b,
                        slotMuscleMatch: matchesSlot(ex)
                    )
                } else if let s = slot {
                    score = ExerciseSwapSimilarity.scoreFromSlotOnly(
                        candidate: ex,
                        slot: s,
                        slotMuscleMatch: matchesSlot(ex)
                    )
                } else {
                    score = matchesSlot(ex) ? 40 : 0
                }
                return (exercise: ex, score: score)
            }
            .sorted { $0.score > $1.score }
        return LimitationSwapRanker.partition(
            candidates: scored,
            limitations: trainingLimitationsModel.active,
            searchActive: searchActive,
            displayName: { dataVM.resolvedDisplayName(for: $0) },
            priorSubstitutionID: priorSubstitution?.exerciseId
        )
    }

    private var presetSwapPartition: ConservativeTrainingPresetSwapRanker.Result {
        ConservativeTrainingPresetSwapRanker.apply(
            limitationResult: swapPartition,
            kind: conservativeTrainingPresetModel.kind,
            library: dataVM.globalExercises,
            baseline: exerciseBeingSwapped,
            displayName: { dataVM.resolvedDisplayName(for: $0) },
            priorSubstitutionID: priorSubstitution?.exerciseId,
            limitations: trainingLimitationsModel.active
        )
    }

    private var swappedOutLimitationMatch: LimitationMatch {
        LimitationActiveLookup.match(
            exercise: exerciseBeingSwapped,
            displayName: exerciseBeingSwapped.map { dataVM.resolvedDisplayName(for: $0) },
            limitations: trainingLimitationsModel.active
        )
    }

    /// Groups consecutive same-tier rows (list stays strongest → weakest within each tier).
    private func swapGroupedSections() -> [(tier: String, items: [(Exercise, Int)])] {
        var out: [(String, [(Exercise, Int)])] = []
        for pair in swapRankedExercises {
            let tier = ExerciseSwapSimilarity.tierLabel(score: pair.score)
            if !out.isEmpty, out[out.count - 1].0 == tier {
                var last = out.removeLast()
                last.1.append((pair.exercise, pair.score))
                out.append(last)
            } else {
                out.append((tier, [(pair.exercise, pair.score)]))
            }
        }
        return out.map { (tier: $0.0, items: $0.1) }
    }

    var body: some View {
        resolveSlotList
            .searchable(text: $searchText, prompt: "Search exercises")
            .exerciseEquipmentFilterInset(selection: $equipmentChip)
            .navigationTitle(isSwapExercise ? "Swap exercise" : "Choose exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
            .sheet(isPresented: $showTrainingLimitations) {
                NavigationStack {
                    TrainingLimitationsView(
                        exerciseLibrary: dataVM.globalExercises,
                        displayName: { dataVM.resolvedDisplayName(for: $0) }
                    )
                }
                .environment(trainingLimitationsModel)
                .environment(easeBackInRampModel)
                .environment(conservativeTrainingPresetModel)
                .environment(dataVM)
            }
    }

    private var resolveSlotList: some View {
        List {
            if isSwapExercise {
                swapExerciseSections
            } else {
                chooseExerciseSections
            }
        }
    }

    @ViewBuilder
    private var swapExerciseSections: some View {
        swapContextSection
        if LimitationActiveLookup.isConstrained(swappedOutLimitationMatch) {
            Section {
                LimitationSwapBanner(onManage: { showTrainingLimitations = true })
            }
        }
        if conservativeTrainingPresetModel.isActive,
           let baseline = exerciseBeingSwapped,
           ConservativeTrainingPresetMatcher.isFlagged(
            exercise: baseline,
            displayName: dataVM.resolvedDisplayName(for: baseline),
            kind: conservativeTrainingPresetModel.kind
           ) {
            Section {
                ConservativeTrainingPresetSwapBanner()
            }
        }
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let prior = priorSubstitution,
           priorSubstitutionMatchesEquipmentFilter,
           presetSwapPartition.shouldPinPriorSubstitution {
            priorSubstitutionSection(prior)
        }

        if exerciseBeingSwapped != nil || templateSlot != nil {
            let groups = swapGroupedSections()
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                Section {
                    ForEach(group.items, id: \.0.id) { item in
                        swapSuggestionButton(
                            item.0,
                            showsLastSwap: item.0.id == priorSubstitution?.exerciseId
                        )
                    }
                } header: {
                    Text(group.tier)
                }
            }
        } else {
            Section {
                ForEach(swapRankedExercises, id: \.exercise.id) { item in
                    swapSuggestionButton(
                        item.exercise,
                        showsLastSwap: item.exercise.id == priorSubstitution?.exerciseId
                    )
                }
            } header: {
                Text("Exercises")
            }
        }

        limitationFlaggedSwapSections
        presetFlaggedSwapSections
    }

    @ViewBuilder
    private var chooseExerciseSections: some View {
        let suggested = suggestedExercises
        if !suggested.isEmpty {
            Section {
                ForEach(suggested) { ex in
                    exerciseButton(ex)
                }
            } header: {
                Text("Suggested")
            }
        }

        Section {
            ForEach(otherExercises) { ex in
                exerciseButton(ex)
            }
        } header: {
            if !suggested.isEmpty {
                Text("All exercises")
            }
        }
    }

    @ViewBuilder
    private var limitationFlaggedSwapSections: some View {
        let flagged = swapPartition.flaggedAvoid
        let searchActive = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if swapPartition.isEmptyRecommended, !searchActive {
            Section {
                LimitationSwapEmptyState()
            }
        }
        if !flagged.isEmpty {
            if searchActive {
                Section("Flagged by your limitations") {
                    ForEach(flagged, id: \.exercise.id) { item in
                        swapSuggestionButton(
                            item.exercise,
                            showsLastSwap: item.exercise.id == priorSubstitution?.exerciseId,
                            badge: swapPartition.badges[item.exercise.id]
                        )
                    }
                }
            } else {
                Section {
                    LimitationFlaggedFooterRow(
                        hiddenCount: flagged.count,
                        isExpanded: flaggedLimitationsExpanded,
                        onToggle: { flaggedLimitationsExpanded.toggle() }
                    )
                    if flaggedLimitationsExpanded {
                        ForEach(flagged, id: \.exercise.id) { item in
                            swapSuggestionButton(
                                item.exercise,
                                showsLastSwap: item.exercise.id == priorSubstitution?.exerciseId,
                                badge: swapPartition.badges[item.exercise.id]
                            )
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var presetFlaggedSwapSections: some View {
        let flagged = presetSwapPartition.presetFlagged
        if !flagged.isEmpty {
            Section(ConservativeTrainingPresetCopy.flaggedSection) {
                ForEach(flagged, id: \.exercise.id) { item in
                    swapSuggestionButton(
                        item.exercise,
                        showsLastSwap: item.exercise.id == priorSubstitution?.exerciseId,
                        badge: swapPartition.badges[item.exercise.id]
                    )
                }
                ConservativeTrainingPresetDisclaimerText()
            }
        }
    }

    @ViewBuilder
    private var swapContextSection: some View {
        if let ex = exerciseBeingSwapped {
            Section {
                LabeledContent("Name") {
                    Text(dataVM.resolvedDisplayName(for: ex))
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Movement pattern") {
                    Text(ex.movementPattern.map(\.rawValue) ?? "Not set")
                }
                LabeledContent("Role") {
                    Text(ex.exerciseRole.rawValue)
                }
                LabeledContent("Target muscles") {
                    Text(ex.targetedMuscles.isEmpty ? "—" : ex.targetedMuscles.map(\.rawValue).joined(separator: ", "))
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Exercise you’re swapping out")
            } footer: {
                if templateSlot == nil {
                    Text("Suggestions below are ordered by movement pattern, role, and shared target muscles (strongest match first).")
                        .carbideCaption()
                }
            }
        } else if let we = swappedWorkoutExercise, we.snapshot != nil {
            Section {
                LabeledContent("Name") {
                    Text(dataVM.displayName(for: we))
                        .multilineTextAlignment(.trailing)
                }
                Text("This exercise isn’t in your library anymore. Rankings use your template slot criteria.")
                    .carbideCaption()
                    .foregroundStyle(.secondary)
            } header: {
                Text("Exercise you’re swapping out")
            }
        }

        if let slot = templateSlot {
            Section {
                LabeledContent("Slot label") {
                    Text(slot.label.isEmpty ? "—" : slot.label)
                }
                if !slot.targetedMuscles.isEmpty {
                    LabeledContent("Target muscles") {
                        Text(slot.targetedMuscles.map(\.rawValue).joined(separator: ", "))
                            .multilineTextAlignment(.trailing)
                    }
                }
                if let sr = slot.exerciseRole {
                    LabeledContent("Role") {
                        Text(sr.rawValue)
                    }
                }
                if let sp = slot.movementPattern {
                    LabeledContent("Movement pattern") {
                        Text(sp.rawValue)
                    }
                }
            } header: {
                Text("Template slot criteria")
            } footer: {
                if exerciseBeingSwapped != nil {
                    Text("Each suggestion is scored like the exercise you’re replacing, then gets a boost when it also fits this slot’s muscles.")
                        .carbideCaption()
                } else {
                    Text("Suggestions are ordered to match this slot (pattern, role, muscles), strongest first.")
                        .carbideCaption()
                }
            }
        }
    }

    private func exerciseButton(_ ex: Exercise) -> some View {
        Button {
            currentVM.resolveSlotPlaceholder(workoutExerciseId: workoutExerciseId, exercise: ex)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(dataVM.resolvedDisplayName(for: ex))
                if !ex.targetedMuscles.isEmpty {
                    Text(ex.targetedMuscles.map(\.rawValue).joined(separator: ", "))
                        .carbideCaption()
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func priorSubstitutionSection(_ prior: PriorWorkoutSubstitution) -> some View {
        let name = priorSubstitutionExercise.map { dataVM.resolvedDisplayName(for: $0) } ?? prior.exerciseName
        Section {
            if let exercise = priorSubstitutionExercise {
                swapSuggestionButton(exercise, showsLastSwap: true)
            } else {
                VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                    Text(name)
                        .fontWeight(.medium)
                    Text("No longer in your library, so it cannot be swapped in again.")
                        .carbideCaption()
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Last time in this workout")
        } footer: {
            Text("You swapped to \(name) the last time you completed this workout.")
        }
    }

    private func swapSuggestionButton(
        _ ex: Exercise,
        showsLastSwap: Bool = false,
        badge: LimitationBadgeModel? = nil
    ) -> some View {
        let resolvedBadge = badge ?? swapPartition.badges[ex.id]
        return Button {
            currentVM.resolveSlotPlaceholder(workoutExerciseId: workoutExerciseId, exercise: ex)
            dismiss()
        } label: {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                    Text(dataVM.resolvedDisplayName(for: ex))
                        .font(.body.weight(.medium))
                    Text(ExerciseSwapSimilarity.matchSummary(
                        candidate: ex,
                        baseline: exerciseBeingSwapped,
                        slot: templateSlot,
                        slotMuscleMatch: matchesSlot(ex)
                    ))
                    .carbideCaption()
                    .foregroundStyle(.secondary)
                    if !ex.targetedMuscles.isEmpty {
                        Text(ex.targetedMuscles.map(\.rawValue).joined(separator: ", "))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    if let resolvedBadge {
                        LimitationBadge(model: resolvedBadge)
                    }
                    if presetSwapPartition.presetFlagged.contains(where: { $0.exercise.id == ex.id }) {
                        ConservativeTrainingPresetBadge()
                    }
                }
                Spacer(minLength: CarbideSpacing.xs)
                if showsLastSwap {
                    LastSessionSwapBadge()
                }
            }
        }
        .accessibilityLabel(
            showsLastSwap
                ? "Swap to \(dataVM.resolvedDisplayName(for: ex)). Last time you completed this workout you swapped to this exercise."
                : "Swap to \(dataVM.resolvedDisplayName(for: ex))"
        )
        .accessibilityHint("Replaces the current exercise")
    }
}

private enum PullUpNumericFieldFocus: Hashable {
    case inlineWeight(UUID)
    case inlineAdded(UUID)
    case inlineAssisted(UUID)
    case inlineReps(UUID)
    case inlineLeftWeight(UUID)
    case inlineLeftReps(UUID)
    case inlineRightWeight(UUID)
    case inlineRightReps(UUID)
    case editWeight
    case editReps
    case editLeftWeight
    case editLeftReps
    case editRightWeight
    case editRightReps

    var logId: UUID? {
        switch self {
        case .inlineWeight(let id), .inlineAdded(let id), .inlineAssisted(let id), .inlineReps(let id),
             .inlineLeftWeight(let id), .inlineLeftReps(let id), .inlineRightWeight(let id), .inlineRightReps(let id):
            return id
        case .editWeight, .editReps, .editLeftWeight, .editLeftReps, .editRightWeight, .editRightReps:
            return nil
        }
    }

    var keyboardFocusKind: ActiveWorkoutKeyboardFocusKind {
        switch self {
        case .inlineWeight, .inlineAdded, .inlineAssisted, .inlineLeftWeight, .inlineRightWeight, .editWeight, .editLeftWeight, .editRightWeight:
            return .weight
        case .inlineReps, .inlineLeftReps, .inlineRightReps, .editReps, .editLeftReps, .editRightReps:
            return .reps
        }
    }
}

private struct PlateCalculatorInlinePick: Identifiable {
    let logId: UUID
    var id: UUID { logId }
}

private struct SwapSheetIndex: Identifiable {
    let index: Int
    let generation: Int
    var id: String { "\(generation)-\(index)" }
}

struct CurrentWorkoutPullUpSheet: View {
    @Binding private var sheetDetent: PresentationDetent

    init(sheetDetent: Binding<PresentationDetent> = .constant(FitlogWorkoutSheetDetent.defaultOpen)) {
        _sheetDetent = sheetDetent
    }

    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @Environment(DataManager.self) var dataVM
    @EnvironmentObject var aiService: AIService
    @EnvironmentObject var userPreferences: UserPreferences
    @Environment(ExerciseFormGuideService.self) private var formGuideService
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(RampInModel.self) private var rampInModel
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.undoManager) private var undoManager
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @Environment(\.fitlogCoachDeepLink) private var coachDeepLink
    @Environment(\.dismissCurrentWorkoutSheet) private var dismissCurrentWorkoutSheet
    @Environment(\.firstRunGuidance) private var firstRunGuidance

    @FocusState private var numericFieldFocus: PullUpNumericFieldFocus?
    /// Steppers stay hidden until a weight/reps field is focused or the active row is tapped.
    @State private var revealedStepperLogId: UUID?
    
    @State private var expandedExerciseIndex: Int? = nil
    /// Exercise that has met its plan and should move on when rest ends.
    @State private var pendingAutoAdvanceLogId: UUID?
    /// User chose to stay and log extra sets, so rest ending does not leave the exercise.
    @State private var autoAdvanceHeldLogIds: Set<UUID> = []
    @State private var logSetSheetSelection: LogSetSheetSelection?
    @State private var resolveSlotSelection: ResolveSlotWE?
    @State private var showFinishConfirmation = false
    @State private var showFinishEmptyConfirm = false
    @State private var showCardioFinisherOffer = false
    @State private var cardioFinisherOffered = false
    @State private var exerciseLogCountBeforeFinisherQuickAdd: Int?
    @State private var showCardioResolveFailureAlert = false
    @State private var showDiscardWorkoutConfirmation = false
    @State private var showQuickAddExercise = false
    @State private var showFullAddExercise = false
    @State private var showExerciseReorderSheet = false
    @State private var plateCalculatorInlinePick: PlateCalculatorInlinePick?

    /// Inline quick-log draft per exercise log (stable across reorder).
    @State private var draftStore = SetEntryDraftStore()
    /// Timed-hold clock. Mutates on start/pause/reset only — never once per second.
    @State private var timeSetTimer = InlineTimeSetTimerState()

    /// Inline edit for an existing set (array indices; stable until list mutates).
    @State private var editingSetExerciseIndex: Int?
    @State private var editingSetIndex: Int?
    @State private var editingSetId: UUID?
    @State private var editWeightDisplay: Double = 0
    @State private var editReps: Int = 0
    @State private var editSetType: ExerciseSetType = .working
    @State private var editLeftWeightDisplay: Double = 0
    @State private var editLeftReps: Int = 0
    @State private var editRightWeightDisplay: Double = 0
    @State private var editRightReps: Int = 0

    /// Shown briefly after auto-advance when rest completes.
    @State private var restCompleteBannerMessage: String?

    /// Brief highlight on the most recently logged set (chronological list).
    @State private var highlightedLoggedSetId: UUID?
    /// Collapsed by default so the expanded exercise shows a simple “log next set → sets” flow first.
    @State private var exerciseDetailMoreExpandedLogId: UUID?
    /// Quick exercise swap sheet (long-press on exercise card header).
    @State private var swapSheetExerciseIndex: Int?
    @State private var intendedSwapSheetIndex: Int?
    @State private var swapSheetGeneration = 0
    @State private var swapSheetDidAppear = false
    @State private var swapSheetAppearAttempts = 0
    @State private var lastDisappearedSwapGeneration: Int?
    @State private var showTrainingLimitations = false
    @State private var skipReasonPresentation: ExerciseSkipReasonPresentation?
    @State private var pendingSkipFinishLogId: UUID?
    @State private var pendingPainSkipConfirmation = false
    @State private var pendingShowLimitationsAfterSkip = false
    @State private var pendingSwapRetryTask: Task<Void, Never>?
    /// PR celebration overlay (replaces the simple in-list banner).
    @State private var celebratedPREvent: PersonalRecordEvent?
    @State private var celebratedPRSetId: UUID?
    @State private var showPRCompareSheet = false
    /// Swipe-delete undo (brief window).
    @State private var pendingUndoSet: PendingUndoSet?
    @State private var pendingAutoDoneUndo: PendingAutoDoneUndo?
    @State private var deferredAutoDoneUndoQueue: [PendingAutoDoneUndo] = []
    @State private var exerciseOptionsPresentation: ActiveWorkoutExerciseOptionsPresentation?
    @State private var unilateralFocusedField: UnilateralSetEntryField?
    @State private var unilateralLastSideByLogId: [UUID: ExerciseSide] = [:]
    @State private var inlineLogSuccessTick = 0
    @State private var exerciseSwipeTick = 0
    @State private var exerciseDetailPresentation: ActiveWorkoutExerciseDetailPresentation?
    @State private var lastSessionDetailPresentation: LastSessionDetailPresentation?
    @State private var showWorkoutNotesSheet = false
    @State private var exerciseRestPresentation: ExerciseRestPresentation?
    @State private var warmupCalculatorPresentation: WarmupCalculatorPresentationToken?
    @State private var supersetPairingPresentation: SupersetPairingPresentationToken?
    @State private var supersetAdvanceToastMessage: String?
    @State private var supersetAdvanceHapticTick = 0

    private struct PendingAutoDoneUndo: Identifiable {
        let id = UUID()
        let exerciseId: UUID
        let exerciseIndex: Int
        let expandedExerciseIndex: Int?
        let triggeringLoggedSetId: UUID?
    }

    private struct PendingUndoSet: Identifiable {
        enum Kind {
            case deleted
            case logged
            case dropSegment
        }

        let id: UUID
        let exerciseIndex: Int
        let insertAt: Int
        let set: LoggedSet
        let kind: Kind
        let previousSet: LoggedSet?
        let activeExerciseIds: [UUID]
        let completedExerciseIds: [UUID]
        let expandedExerciseIndex: Int?
        let supersetTagsByLogId: [UUID: ExerciseSupersetTag?]
        let dropIndex: Int?
        /// Exercise whose auto-done completion was reverted by this delete; restore on undo insert.
        let autoDoneCompletionRevertedExerciseId: UUID?

        init(
            exerciseIndex: Int,
            insertAt: Int,
            set: LoggedSet,
            kind: Kind = .deleted,
            previousSet: LoggedSet? = nil,
            activeExerciseIds: [UUID] = [],
            completedExerciseIds: [UUID] = [],
            expandedExerciseIndex: Int? = nil,
            supersetTagsByLogId: [UUID: ExerciseSupersetTag?] = [:],
            dropIndex: Int? = nil,
            autoDoneCompletionRevertedExerciseId: UUID? = nil
        ) {
            self.id = UUID()
            self.exerciseIndex = exerciseIndex
            self.insertAt = insertAt
            self.set = set
            self.kind = kind
            self.previousSet = previousSet
            self.activeExerciseIds = activeExerciseIds
            self.completedExerciseIds = completedExerciseIds
            self.expandedExerciseIndex = expandedExerciseIndex
            self.supersetTagsByLogId = supersetTagsByLogId
            self.dropIndex = dropIndex
            self.autoDoneCompletionRevertedExerciseId = autoDoneCompletionRevertedExerciseId
        }
    }

    private var activeSessionWorkout: Workout? {
        currentVM.currentSession?.workout
    }

    private var isFlexibleLibrarySession: Bool {
        guard let origin = currentVM.currentSession?.sessionPlanOrigin,
              case .workout(let libraryId) = origin,
              let lib = dataVM.workout(id: libraryId) else { return false }
        return lib.hasFlexibleSlots
    }

    private func effectiveFocusedExerciseIndex(in logs: [ExerciseLog]) -> Int {
        if let idx = expandedExerciseIndex, logs.indices.contains(idx) { return idx }
        return primaryExerciseLogIndex ?? 0
    }

    private func nextFocusIndex(after index: Int, logs: [ExerciseLog]) -> Int? {
        guard let session = currentVM.currentSession else { return nil }
        if isSupersetLoggingContext(exerciseIndex: index) {
            let members = SupersetPairing.members(containing: logs[index], in: session)
            if let pos = members.firstIndex(where: { $0.id == logs[index].id }),
               pos < members.count - 1,
               let nextIdx = logs.firstIndex(where: { $0.id == members[pos + 1].id }) {
                return nextIdx
            }
        }
        let next = index + 1
        return logs.indices.contains(next) ? next : nil
    }

    private func previousFocusIndex(before index: Int, logs: [ExerciseLog]) -> Int? {
        guard let session = currentVM.currentSession else { return nil }
        if isSupersetLoggingContext(exerciseIndex: index) {
            let members = SupersetPairing.members(containing: logs[index], in: session)
            if let pos = members.firstIndex(where: { $0.id == logs[index].id }),
               pos > 0,
               let prevIdx = logs.firstIndex(where: { $0.id == members[pos - 1].id }) {
                return prevIdx
            }
        }
        let prev = index - 1
        return prev >= 0 ? prev : nil
    }

    private func advanceFocusedExercise(by delta: Int) {
        guard let logs = currentVM.currentSession?.exerciseLogs, !logs.isEmpty else { return }
        let cur = effectiveFocusedExerciseIndex(in: logs)
        let target: Int?
        if delta > 0 {
            target = nextFocusIndex(after: cur, logs: logs)
        } else {
            target = previousFocusIndex(before: cur, logs: logs)
        }
        guard let target else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            expandedExerciseIndex = target
        }
        exerciseSwipeTick += 1
    }

    private func supersetRoundIndices(in logs: [ExerciseLog]) -> [Int] {
        guard let session = currentVM.currentSession,
              logs.indices.contains(effectiveFocusedExerciseIndex(in: logs))
        else { return [] }
        let focused = logs[effectiveFocusedExerciseIndex(in: logs)]
        let members = SupersetPairing.members(containing: focused, in: session)
        guard members.count >= 2 else { return [] }
        return members.compactMap { member in
            logs.firstIndex(where: { $0.id == member.id })
        }
    }

    @ViewBuilder
    private func supersetRoundSwitcher(exerciseIndex: Int, logs: [ExerciseLog]) -> some View {
        let indices = supersetRoundIndices(in: logs)
        if indices.count > 1, indices.contains(exerciseIndex) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Label("Superset", systemImage: "bolt.horizontal")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: CarbideSpacing.xs)
                    Button("End") {
                        currentVM.endSupersetRound()
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .frame(minHeight: 32)
                    .accessibilityLabel("End superset round")
                    .accessibilityHint("Keeps only the current exercise active and restores normal rest")
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: CarbideSpacing.xs) {
                        ForEach(indices, id: \.self) { idx in
                            let log = logs[idx]
                            let letter = supersetLetter(for: log) ?? "?"
                            let name = dataVM.displayName(for: log.workoutExercise)
                            let isCurrent = idx == exerciseIndex
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    expandedExerciseIndex = idx
                                }
                                if let exId = log.workoutExercise.exerciseId {
                                    currentVM.setPrimaryExercise(exerciseId: exId)
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(letter)
                                        .font(.caption.weight(.bold))
                                    Text(supersetSwitcherName(name))
                                        .font(.caption.weight(isCurrent ? .semibold : .regular))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                                .frame(minHeight: 36)
                                .background(isCurrent ? Color.accentColor : Color.blue.opacity(0.15))
                                .foregroundStyle(isCurrent ? Color.white : Color.primary)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Superset \(letter), \(name)")
                            .accessibilityHint("Switches logging to this exercise in the round")
                            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.horizontal, CarbideSpacing.xxs)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Superset round")
        }
    }

    private func supersetSwitcherName(_ name: String) -> String {
        name.count <= 16 ? name : String(name.prefix(14)) + "…"
    }

    @ViewBuilder
    private func largeSheetWorkoutList(scrollProxy: ScrollViewProxy) -> some View {
                    List {
                        if showsInListCoachingBanner,
                           sessionLoggedSetCount > 0,
                           let primaryIndex = primaryExerciseLogIndex,
                           let logs = currentVM.currentSession?.exerciseLogs,
                           logs.indices.contains(primaryIndex) {
                            Section {
                                expandedListNextExerciseBanner(
                                    log: logs[primaryIndex],
                                    exerciseIndex: primaryIndex,
                                    scrollProxy: scrollProxy
                                )
                            }
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }

                        if let exerciseLogs = currentVM.currentSession?.exerciseLogs, !exerciseLogs.isEmpty {
                            let focusIndex = effectiveFocusedExerciseIndex(in: exerciseLogs)
                            let log = exerciseLogs[focusIndex]

                            Section {
                                        if log.workoutExercise.isSlotPlaceholder {
                                            Button {
                                                resolveSlotSelection = ResolveSlotWE(workoutExerciseId: log.workoutExercise.id, templateSlotId: log.workoutExercise.templateSlotId)
                                            } label: {
                                                HStack {
                                                    Image(systemName: "square.dashed")
                                                        .font(.title3)
                                                        .foregroundStyle(.orange)
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(log.workoutExercise.slotLabel.isEmpty ? "Choose exercise" : log.workoutExercise.slotLabel)
                                                            .carbideSectionHeader()
                                                        Text("Tap to pick an exercise")
                                                            .carbideCaption()
                                                            .foregroundStyle(.orange)
                                                    }
                                                    Spacer()
                                                    Image(systemName: "chevron.right")
                                                        .foregroundStyle(.orange)
                                                }
                                                .padding(.vertical, CarbideSpacing.xxs)
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                            .listRowBackground(Color.orange.opacity(0.08))
                                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                                Button("Remove", role: .destructive) {
                                                    removeExerciseAtListIndex(focusIndex, rowId: log.workoutExercise.id)
                                                }
                                            }
                                        } else {
                                            exerciseCollapsedHeader(log: log, exerciseIndex: focusIndex, isExpanded: true)
                                                .overlay(alignment: .leading) {
                                                    RoundedRectangle(cornerRadius: 2)
                                                        .fill(focusedExerciseAccent(for: log))
                                                        .frame(width: 4)
                                                        .padding(.vertical, CarbideSpacing.xxs)
                                                        .offset(x: -12)
                                                }
                                                .listRowInsets(EdgeInsets(top: CarbideSpacing.xs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xxs, trailing: CarbideSpacing.screenHorizontalMargin))
                                                .listRowBackground(FitlogPalette.canvas)

                                            if isSupersetLoggingContext(exerciseIndex: focusIndex) {
                                                Text(supersetInlineHint(exerciseIndex: focusIndex))
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(.secondary)
                                                    .listRowInsets(EdgeInsets(top: 0, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xxs, trailing: CarbideSpacing.screenHorizontalMargin))
                                                    .listRowBackground(FitlogPalette.canvas)

                                                supersetRoundSwitcher(exerciseIndex: focusIndex, logs: exerciseLogs)
                                                    .listRowInsets(EdgeInsets(top: 0, leading: CarbideSpacing.sm, bottom: 6, trailing: CarbideSpacing.screenHorizontalMargin))
                                                    .listRowBackground(FitlogPalette.canvas)
                                            }
                                            setupPickerRow(log: log, exerciseIndex: focusIndex)
                                                .moveDisabled(true)
                                                .listRowInsets(EdgeInsets(top: CarbideSpacing.xxs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xxs, trailing: CarbideSpacing.screenHorizontalMargin))
                                                .listRowSeparator(.hidden)
                                                .listRowBackground(FitlogPalette.canvas)

                                            if let performance = priorPerformance(for: log, exerciseIndex: focusIndex),
                                               !performance.sets.isEmpty {
                                                LastSessionExerciseReviewCard(
                                                    performance: performance,
                                                    unit: userPreferences.weightDisplayUnit,
                                                    showsSetup: log.loggedSets.isEmpty,
                                                    style: .compact,
                                                    onOpenDetails: {
                                                        lastSessionDetailPresentation = LastSessionDetailPresentation(
                                                            performance: performance,
                                                            showsSetup: log.loggedSets.isEmpty,
                                                            logId: log.id
                                                        )
                                                    }
                                                )
                                                .moveDisabled(true)
                                                .listRowInsets(EdgeInsets(top: CarbideSpacing.xxs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xxs, trailing: CarbideSpacing.screenHorizontalMargin))
                                                .listRowSeparator(.hidden)
                                                .listRowBackground(FitlogPalette.canvas)
                                            }

                                            autoAdvanceStayRow(log: log)
                                                .moveDisabled(true)
                                                .listRowInsets(EdgeInsets(top: CarbideSpacing.xxs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xxs, trailing: CarbideSpacing.screenHorizontalMargin))
                                                .listRowBackground(FitlogPalette.canvas)

                                            if let limitationNotice = limitationNotice(for: log) {
                                                limitationNoticeRow(notice: limitationNotice, log: log, exerciseIndex: focusIndex)
                                                    .moveDisabled(true)
                                                    .listRowInsets(EdgeInsets(top: 2, leading: CarbideSpacing.screenHorizontalMargin, bottom: 2, trailing: CarbideSpacing.screenHorizontalMargin))
                                                    .listRowSeparator(.hidden)
                                                    .listRowBackground(FitlogPalette.canvas)
                                            } else if let easeNotice = easeBackInNotice(for: log) {
                                                EaseBackInNoticeView(notice: easeNotice)
                                                    .moveDisabled(true)
                                                    .listRowInsets(EdgeInsets(top: 2, leading: CarbideSpacing.screenHorizontalMargin, bottom: 2, trailing: CarbideSpacing.screenHorizontalMargin))
                                                    .listRowSeparator(.hidden)
                                                    .listRowBackground(FitlogPalette.canvas)
                                            }

                                            if let presetNotice = conservativePresetNotice(for: log) {
                                                ConservativeTrainingPresetNoticeView(notice: presetNotice)
                                                    .moveDisabled(true)
                                                    .listRowInsets(EdgeInsets(top: 2, leading: CarbideSpacing.screenHorizontalMargin, bottom: 2, trailing: CarbideSpacing.screenHorizontalMargin))
                                                    .listRowSeparator(.hidden)
                                                    .listRowBackground(FitlogPalette.canvas)
                                            }

                                            if let rampInNotice = rampInNotice(for: log) {
                                                RampInNoticeView(notice: rampInNotice)
                                                    .moveDisabled(true)
                                                    .listRowInsets(EdgeInsets(top: 2, leading: CarbideSpacing.screenHorizontalMargin, bottom: 2, trailing: CarbideSpacing.screenHorizontalMargin))
                                                    .listRowSeparator(.hidden)
                                                    .listRowBackground(FitlogPalette.canvas)
                                            }

                                            // No swipe-to-change-exercise here: this row holds the
                                            // numeric fields for the upcoming set.
                                            inlineSetEntryRow(exerciseIndex: focusIndex, log: log)
                                                .moveDisabled(true)
                                                .listRowInsets(EdgeInsets(top: 6, leading: CarbideSpacing.screenHorizontalMargin, bottom: 6, trailing: CarbideSpacing.screenHorizontalMargin))
                                                .listRowBackground(FitlogPalette.canvas)

                                            if CardioWorkoutExerciseHelpers.isCardioLoggingRow(
                                                log.workoutExercise,
                                                exercises: dataVM.globalExercises
                                            ) {
                                                cardioLoggedSetsSection(exerciseIndex: focusIndex, log: log)
                                                    .moveDisabled(true)
                                                    .listRowInsets(EdgeInsets(top: CarbideSpacing.xxs, leading: CarbideSpacing.screenHorizontalMargin, bottom: 6, trailing: CarbideSpacing.screenHorizontalMargin))
                                                    .listRowBackground(FitlogPalette.canvas)
                                                cardioLoggedSetRows(exerciseIndex: focusIndex, log: log)
                                            } else {
                                                currentAndPreviousSetsSection(
                                                    exerciseIndex: focusIndex,
                                                    log: log
                                                )
                                                .moveDisabled(true)
                                                .listRowInsets(EdgeInsets(top: CarbideSpacing.xxs, leading: CarbideSpacing.screenHorizontalMargin, bottom: 6, trailing: CarbideSpacing.screenHorizontalMargin))
                                                .listRowBackground(FitlogPalette.canvas)
                                                loggedSetListRows(
                                                    exerciseIndex: focusIndex,
                                                    log: log,
                                                    previousSets: priorPerformance(for: log, exerciseIndex: focusIndex)?.sets
                                                        ?? lastCompletedLog(for: log)?.loggedSets
                                                        ?? []
                                                )
                                                if log.loggedSets.filter({ $0.setType != .warmup }).count >= 2 {
                                                    setsChartRow(log: log)
                                                }
                                            }

                                            // Button + conditional instead of DisclosureGroup. Expanding a
                                            // disclosure group in this List crashed on cardio rows.
                                            notesAndRestExpansionRow(log: log, exerciseIndex: focusIndex)
                                                .moveDisabled(true)
                                                .listRowInsets(EdgeInsets(top: CarbideSpacing.xxs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xs, trailing: CarbideSpacing.screenHorizontalMargin))
                                                .listRowBackground(FitlogPalette.canvas)
                                        }
                                }
                                .id(log.id)

                        } else {
                            Section {
                                VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
                                    Text("No exercises in current session")
                                        .carbideBody()
                                        .foregroundStyle(FitlogPalette.secondaryText)
                                    Button {
                                        showQuickAddExercise = true
                                    } label: {
                                        Text("Add exercise")
                                            .carbideRowTitle()
                                            .foregroundStyle(FitlogPalette.accent)
                                            .carbideTapTarget()
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Add exercise")
                                    .accessibilityHint("Opens the exercise picker")
                                    .accessibilityIdentifier(FitLogA11yID.emptySessionAddExercise)
                                }
                                .listRowInsets(EdgeInsets(top: CarbideSpacing.sm, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.sm, trailing: CarbideSpacing.screenHorizontalMargin))
                            }
                        }

                        Section {
                            Color.clear
                                .frame(height: CarbideSpacing.xl)
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .accessibilityHidden(true)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(FitlogPalette.canvas)
                    .scrollDismissesKeyboard(.interactively)
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            if editingSetId != nil {
                                Button("Cancel", role: .cancel) {
                                    cancelEditingSet()
                                }
                                    .carbideKeyboardToolbarTextButton()
                                keyboardAccessoryBar
                                Button("Save") {
                                    fitlogDismissKeyboard()
                                    numericFieldFocus = nil
                                    confirmEditingSet()
                                }
                                    .carbideKeyboardToolbarTextButton()
                                .disabled(editSaveDisabled)
                            } else {
                                keyboardAccessoryBar
                                Button("Done") {
                                    fitlogDismissKeyboard()
                                    numericFieldFocus = nil
                                }
                                    .carbideKeyboardToolbarTextButton()
                            }
                        }
                    }
                    .onChange(of: numericFieldFocus) { _, newFocus in
                        if newFocus != nil {
                            DispatchQueue.main.async {
                                fitlogSelectAllFocusedText()
                            }
                        }
                        // Moving to the next-set row (or any other field) leaves edit mode.
                        guard editingSetId != nil, let newFocus else { return }
                        switch newFocus {
                        case .editWeight, .editReps, .editLeftWeight, .editLeftReps, .editRightWeight, .editRightReps:
                            break
                        default:
                            clearEditingSet()
                        }
                    }
                    .onChange(of: expandedExerciseIndex) { _, newValue in
                        if newValue != nil, sheetDetent != FitlogWorkoutSheetDetent.expanded {
                            withAnimation(.easeInOut(duration: 0.35)) {
                                sheetDetent = FitlogWorkoutSheetDetent.expanded
                            }
                        }
                        exerciseDetailMoreExpandedLogId = nil
                        initializeInlineDraftIfNeeded(forExpandedIndex: newValue)
                        resetTimeSetTimerForExerciseSwitch(expandedIndex: newValue)
                        guard let idx = newValue,
                              let logs = currentVM.currentSession?.exerciseLogs,
                              idx < logs.count else { return }
                        if let currentExercise = libraryExercise(for: logs[idx]) {
                            formGuideService.preloadGuide(for: currentExercise)
                            if idx + 1 < logs.count, let nextExercise = libraryExercise(for: logs[idx + 1]) {
                                formGuideService.preloadGuide(for: nextExercise)
                            }
                        }
                        let targetId = logs[idx].id
                        DispatchQueue.main.async {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                scrollProxy.scrollTo(targetId, anchor: .top)
                            }
                        }
                    }
    }

    @ViewBuilder
    private func exercisePillStrip(logs: [ExerciseLog]) -> some View {
        let appliesReadinessOverlay = todayOverlayApplies
        WorkoutExercisePillStrip(
            logs: logs,
            expandedExerciseIndex: $expandedExerciseIndex,
            activeExerciseIdsCount: currentVM.currentSession?.activeExerciseIds.count ?? 0,
            displayName: { dataVM.displayName(for: $0) },
            isExerciseCompleted: { isExerciseCompleted($0) },
            isExerciseActive: { isExerciseActive($0) },
            supersetLetter: { supersetLetter(for: $0) },
            supersetAccent: { log in
                guard let session = currentVM.currentSession else { return nil }
                return SupersetAccent.color(for: log, in: session)
            },
            repGoal: { repGoalText(for: $0) },
            appliesReadinessOverlay: appliesReadinessOverlay,
            onSelectExercise: { _ in
                if sheetDetent != FitlogWorkoutSheetDetent.expanded {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        sheetDetent = FitlogWorkoutSheetDetent.expanded
                    }
                }
            },
            onAddExercise: { showQuickAddExercise = true },
            onQuickSwap: { presentSwapSheet(at: $0) },
            onToggleSuperset: { idx in
                guard logs.indices.contains(idx),
                      let exId = logs[idx].workoutExercise.exerciseId else { return }
                currentVM.toggleSupersetExercise(exerciseId: exId)
            },
            onMarkCompleted: { idx in
                guard logs.indices.contains(idx) else { return }
                requestSkipOrEarlyEnd(log: logs[idx], isSkip: false)
            },
            onRemoveExercise: { idx in
                guard logs.indices.contains(idx) else { return }
                removeExerciseAtListIndex(idx, rowId: logs[idx].workoutExercise.id)
            }
        )
    }

    var body: some View {
        pullUpLifecycle
    }

    private var pullUpStack: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let session = currentVM.currentSession {
                    ActiveWorkoutMergedHeader(
                        presentation: .make(
                            workoutTitle: session.workout.name,
                            elapsedFormatted: "",
                            remainingRestSeconds: 0,
                            isPaused: currentVM.isWorkoutPaused,
                            isSheetExpanded: sheetDetent == FitlogWorkoutSheetDetent.expanded,
                            isRestActive: currentVM.isRestCountdownActive
                        ),
                        elapsedSnapshot: ActiveWorkoutElapsedTimerSnapshot(
                            startTime: session.startTime,
                            totalPausedDuration: currentVM.totalPausedDuration,
                            pausedAt: currentVM.workoutPausedAt
                        ),
                        restSnapshot: ActiveWorkoutRestTimerSnapshot(
                            endsAt: currentVM.restEndsAt,
                            totalSeconds: currentVM.restCountdownTotalSeconds
                        ),
                        onPauseResume: {
                            if currentVM.isWorkoutPaused {
                                currentVM.resumeWorkout()
                            } else {
                                currentVM.pauseWorkout()
                            }
                        },
                        onWorkoutNotes: { showWorkoutNotesSheet = true },
                        onReorder: { showExerciseReorderSheet = true },
                        onDiscard: { showDiscardWorkoutConfirmation = true },
                        onFinish: { handleFinishTap() },
                        onAdjustRest: { currentVM.adjustRestCountdown(by: $0) },
                        onSkipRest: {
                            let shouldContinue = pendingAutoAdvanceLogId != nil
                            currentVM.cancelRestTimer()
                            if shouldContinue {
                                applyPendingAutoAdvanceIfNeeded()
                            }
                        }
                    )
                }

                contextualBannerAboveExercise

                if let logs = currentVM.currentSession?.exerciseLogs {
                    exercisePillStrip(logs: logs)
                }

                // Keep the list mounted at every detent. Swapping to a peek placeholder when
                // collapsing races MainTabView’s dismiss-on-collapsed and can crash the sheet.
                ScrollViewReader { scrollProxy in
                    largeSheetWorkoutList(scrollProxy: scrollProxy)
                }

                activeWorkoutBottomChrome
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(FitlogPalette.canvas)
        }
    }

    private var resolvedBottomToast: ActiveWorkoutResolvedToast? {
        ActiveWorkoutToastArbitration.resolve(
            undoTitle: bottomToastUndoTitle,
            personalRecordTitle: celebratedPREvent?.title
        )
    }

    private var bottomToastUndoTitle: String? {
        if let pendingUndoSet {
            return undoSnackBarTitle(pendingUndoSet.kind)
        }
        if pendingAutoDoneUndo != nil {
            return ActiveWorkoutExerciseAutoDoneCopy.markedDoneTitle
        }
        return nil
    }

    @ViewBuilder
    private var activeWorkoutBottomChrome: some View {
        VStack(spacing: 0) {
            if let resolved = resolvedBottomToast {
                ActiveWorkoutBottomToastBar(
                    resolved: resolved,
                    undoAccessibilityLabel: pendingUndoSet.map { undoSnackBarAccessibilityLabel($0.kind) }
                        ?? (pendingAutoDoneUndo == nil ? nil : "Undo mark done"),
                    undoAccessibilityHint: pendingUndoSet.map { undoSnackBarAccessibilityHint($0.kind) }
                        ?? (pendingAutoDoneUndo == nil ? nil : "Marks the exercise in progress again"),
                    onUndo: bottomToastUndoAction,
                    onOpenPersonalRecord: celebratedPREvent == nil ? nil : {
                        showPRCompareSheet = true
                    },
                    onDismissPersonalRecord: celebratedPREvent == nil ? nil : {
                        celebratedPREvent = nil
                        celebratedPRSetId = nil
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            focusedExerciseSwitcherBar
        }
    }

    @ViewBuilder
    private var focusedExerciseSwitcherBar: some View {
        if let logs = currentVM.currentSession?.exerciseLogs, !logs.isEmpty {
            let focusIndex = effectiveFocusedExerciseIndex(in: logs)
            let log = logs[focusIndex]
            if !log.workoutExercise.isSlotPlaceholder {
                WorkoutFocusedExerciseNavBar(
                    exerciseTitle: dataVM.displayName(for: log.workoutExercise),
                    positionLabel: "Exercise \(focusIndex + 1) of \(logs.count)",
                    canGoPrevious: previousFocusIndex(before: focusIndex, logs: logs) != nil,
                    canGoNext: nextFocusIndex(after: focusIndex, logs: logs) != nil,
                    onPrevious: { advanceFocusedExercise(by: -1) },
                    onNext: { advanceFocusedExercise(by: 1) }
                )
            }
        }
    }

    private var pullUpSheets: some View {
        pullUpStack
            .sheet(item: $logSetSheetSelection) { selection in
                LogSetView(
                    sessionVM: currentVM,
                    exerciseIndex: selection.exerciseIndex,
                    prefillDisplayWeight: selection.prefillDisplayWeight,
                    prefillReps: selection.prefillReps,
                    prefillBodyweightMode: selection.prefillBodyweightMode,
                    prefillDropSetEnabled: selection.prefillDropSetEnabled,
                    prefillUnilateral: selection.prefillUnilateral
                )
                .environment(dataVM)
                .environment(trainingLimitationsModel)
                .environmentObject(userPreferences)
            }
            .sheet(item: $resolveSlotSelection, onDismiss: {
                schedulePendingSwapRetry()
            }) { sel in
                NavigationStack {
                    ResolveSlotExerciseSheet(
                        workoutExerciseId: sel.workoutExerciseId,
                        templateSlotId: sel.templateSlotId,
                        isSwapExercise: sel.isSwapExercise
                    )
                    .environment(dataVM)
                    .environment(currentVM)
                    .environment(trainingLimitationsModel)
                }
            }
            .sheet(isPresented: $showPRCompareSheet, onDismiss: {
                if let event = celebratedPREvent {
                    scheduleCelebratedPRDismiss(for: event)
                }
            }) {
                if let event = celebratedPREvent {
                    PRCompareSheet(event: event, unit: userPreferences.weightDisplayUnit)
                        .presentationDetents([.medium])
                }
            }
            .sheet(isPresented: $showTrainingLimitations, onDismiss: {
                schedulePendingSwapRetry()
            }) {
                trainingLimitationsSheet
            }
            .sheet(item: $skipReasonPresentation, onDismiss: handleSkipReasonSheetDismissed) { presentation in
                skipReasonSheet(presentation)
            }
            .sheet(item: swapSheetItem, onDismiss: {
                handleSwapSheetDismissed()
            }) { sel in
                inlineSwapSheetContent(sel)
            }
            .sheet(isPresented: $showQuickAddExercise) {
                quickAddExerciseSheet
            }
            .onChange(of: showQuickAddExercise) { _, isPresented in
                guard !isPresented, let before = exerciseLogCountBeforeFinisherQuickAdd else { return }
                exerciseLogCountBeforeFinisherQuickAdd = nil
                let after = currentVM.currentSession?.exerciseLogs.count ?? 0
                if after > before {
                    cardioFinisherOffered = true
                }
            }
            .sheet(isPresented: $showFullAddExercise) {
                fullAddExerciseSheet
            }
            .sheet(isPresented: $showExerciseReorderSheet) {
                ExerciseReorderSheet()
                    .environment(currentVM)
                    .environment(dataVM)
            }
            .sheet(item: $plateCalculatorInlinePick) { pick in
                plateCalculatorSheet(pick)
            }
            .sheet(item: $exerciseDetailPresentation) { presentation in
                ActiveWorkoutExerciseDetailSheet(
                    exercise: presentation.exercise,
                    exerciseId: presentation.exerciseId,
                    workoutExerciseId: presentation.workoutExerciseId,
                    displayName: presentation.displayName,
                    completedSessions: dataVM.completedSessions
                )
                .environment(formGuideService)
                .environment(dataVM)
                .environment(currentVM)
                .environment(entitlementStore)
                .environmentObject(aiService)
                .environmentObject(userPreferences)
                .environment(\.fitlogRootTabSelection, rootTabSelection)
                .environment(\.fitlogCoachDeepLink, coachDeepLink)
                .environment(\.dismissCurrentWorkoutSheet, dismissCurrentWorkoutSheet)
            }
            .sheet(item: $lastSessionDetailPresentation) { presentation in
                LastSessionExerciseReviewSheet(
                    performance: presentation.performance,
                    unit: userPreferences.weightDisplayUnit,
                    showsSetup: presentation.showsSetup,
                    onSelectSet: { set in
                        prefillInlineDraft(from: set, logId: presentation.logId)
                    }
                )
            }
            .sheet(isPresented: $showWorkoutNotesSheet) {
                ActiveWorkoutNotesSheet(
                    notes: Binding(
                        get: { currentVM.currentSession?.sessionNotes ?? "" },
                        set: { currentVM.setSessionNotes($0) }
                    )
                )
            }
            .sheet(item: $exerciseRestPresentation) { presentation in
                exerciseRestSheet(exerciseIndex: presentation.exerciseIndex)
            }
            .sheet(item: $exerciseOptionsPresentation) { presentation in
                exerciseOptionsSheet(exerciseIndex: presentation.exerciseIndex)
            }
    }

    private var pullUpLifecycle: some View {
        pullUpSheets
            .onAppear {
                firstRunGuidance?.setToastVisible(resolvedBottomToast != nil, source: .workout)
            }
            .onChange(of: resolvedBottomToast?.title) { _, title in
                firstRunGuidance?.setToastVisible(title != nil, source: .workout)
            }
            .onDisappear {
                firstRunGuidance?.setToastVisible(false, source: .workout)
            }
            .modifier(
                PullUpFinishGuardAlerts(
                    showFinishConfirmation: $showFinishConfirmation,
                    showFinishEmptyConfirm: $showFinishEmptyConfirm,
                    unresolvedExerciseNames: resolvedExercisesWithNoSets,
                    onProceedAfterUnresolved: proceedFinishAfterUnresolvedCheck,
                    onProceedAfterEmpty: proceedFinishAfterEmptyCheck
                )
            )
            .confirmationDialog(
                "Add a cardio finisher?",
                isPresented: $showCardioFinisherOffer,
                titleVisibility: .visible
            ) {
                Button("Quick 10 min") {
                    if let template = CardioQuickAddTemplate.all.first,
                       let exercise = template.resolveExercise(in: dataVM.globalExercises),
                       currentVM.appendCardioExerciseToSession(exercise: exercise, prescription: template.prescription) {
                        cardioFinisherOffered = true
                    } else {
                        showCardioResolveFailureAlert = true
                    }
                }
                .accessibilityLabel("Quick 10 minute cardio finisher")
                .accessibilityHint("Adds a 10 minute zone 2 cardio exercise to this workout.")
                Button("Choose exercise…") {
                    exerciseLogCountBeforeFinisherQuickAdd = currentVM.currentSession?.exerciseLogs.count
                    showQuickAddExercise = true
                }
                .accessibilityLabel("Choose cardio exercise")
                .accessibilityHint("Opens the exercise picker to add a cardio finisher.")
                Button("Skip", role: .cancel) {
                    cardioFinisherOffered = true
                    finishWorkout()
                }
                .accessibilityLabel("Skip cardio finisher")
                .accessibilityHint("Finishes the workout without adding cardio.")
            } message: {
                Text("Optional cardio after your main work. You can log it now or skip and finish.")
            }
            .alert(
                "No cardio exercises",
                isPresented: $showCardioResolveFailureAlert
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Add a cardio exercise to your library first, then try again.")
            }
            .confirmationDialog(
                "Discard workout?",
                isPresented: $showDiscardWorkoutConfirmation,
                titleVisibility: .visible
            ) {
                Button("Discard without saving", role: .destructive) {
                    currentVM.cancelWorkout()
                    dismiss()
                }
                Button("Keep working out", role: .cancel) {}
            } message: {
                Text("Nothing will be added to your history.")
            }
            .onChange(of: currentVM.recentPersonalRecordEvent) { _, newValue in
                guard let event = newValue else { return }
                celebratedPREvent = event
                celebratedPRSetId = loggedSetId(matching: event)
                AccessibilityNotification.Announcement(
                    PersonalRecordAnnouncement.message(title: event.title, detail: event.detail)
                ).post()
                scheduleCelebratedPRDismiss(for: event)
            }
            .onAppear {
                handlePullUpAppear()
            }
            .onChange(of: currentVM.pendingSwapExerciseIndex) { _, _ in
                consumePendingSwapIfNeeded()
            }
            .onChange(of: currentVM.coachApplyEpoch) { _, _ in
                refreshInlineDraftAfterCoachApply()
            }
            .onDisappear {
                pendingSwapRetryTask?.cancel()
                pendingSwapRetryTask = nil
                timeSetTimer.reset()
            }
            .onChange(of: currentVM.showRestCompleteAlert) { _, isShowing in
                guard isShowing else { return }
                handleRestCompleteAutoAdvance()
            }
            .modifier(
                PullUpV12ChromeModifier(
                    warmupPresentation: $warmupCalculatorPresentation,
                    pairingPresentation: $supersetPairingPresentation,
                    advanceNotice: currentVM.supersetAdvanceNotice,
                    toastMessage: supersetAdvanceToastMessage,
                    hapticTick: supersetAdvanceHapticTick,
                    onAdvance: applySupersetAdvanceNotice,
                    warmupSheet: { presentation in
                        AnyView(warmupCalculatorSheet(exerciseIndex: presentation.exerciseIndex))
                    },
                    pairingSheet: { presentation in
                        AnyView(supersetPairingSheet(exerciseIndex: presentation.exerciseIndex))
                    }
                )
            )
            .modifier(
                RestSkipAutoAdvanceModifier(epoch: currentVM.restSkipEpoch) {
                    guard pendingAutoAdvanceLogId != nil else { return }
                    applyPendingAutoAdvanceIfNeeded()
                }
            )
            .onChange(of: focusedWorkProgress) { oldValue, newValue in
                armAutoAdvanceIfWorkIncreased(from: oldValue, to: newValue)
            }
            .onChange(of: sheetDetent) { _, newDetent in
                handleDetentChange(newDetent)
            }
            .sensoryFeedback(.success, trigger: inlineLogSuccessTick)
            .sensoryFeedback(.selection, trigger: exerciseSwipeTick)
            // Solid background. The system sheet glass made this pull-up hard to read.
            .background(Color(.systemBackground).ignoresSafeArea())
            .presentationBackground(Color(.systemBackground))
    }

    private var swapSheetItem: Binding<SwapSheetIndex?> {
        Binding(
            get: {
                swapSheetExerciseIndex.map {
                    SwapSheetIndex(index: $0, generation: swapSheetGeneration)
                }
            },
            set: { newItem in
                if let newItem {
                    guard newItem.generation == swapSheetGeneration else { return }
                    swapSheetExerciseIndex = newItem.index
                } else {
                    handleSwapSheetBindingDismissed()
                }
            }
        )
    }

    private var trainingLimitationsSheet: some View {
        NavigationStack {
            TrainingLimitationsView(
                exerciseLibrary: dataVM.globalExercises,
                displayName: { dataVM.resolvedDisplayName(for: $0) }
            )
        }
        .environment(trainingLimitationsModel)
        .environment(easeBackInRampModel)
        .environment(conservativeTrainingPresetModel)
        .environment(dataVM)
    }

    private func skipReasonSheet(_ presentation: ExerciseSkipReasonPresentation) -> some View {
        ExerciseSkipReasonSheet(
            presentation: presentation,
            onSelect: { reason in
                if reason == .painLimitation {
                    pendingPainSkipConfirmation = true
                } else {
                    recordSkipReason(reason, presentation: presentation)
                    completePendingSkip()
                }
            },
            onSkipWithoutReason: {
                if pendingPainSkipConfirmation {
                    recordSkipReason(.painLimitation, presentation: presentation)
                    pendingPainSkipConfirmation = false
                }
                completePendingSkip()
            },
            onAddOrUpdateLimitation: {
                recordSkipReason(.painLimitation, presentation: presentation)
                pendingPainSkipConfirmation = false
                pendingShowLimitationsAfterSkip = true
                completePendingSkip()
            },
            onCancel: {
                pendingPainSkipConfirmation = false
                pendingSkipFinishLogId = nil
                skipReasonPresentation = nil
            }
        )
    }

    private func handleSkipReasonSheetDismissed() {
        // A later skip sheet can already be open when this callback arrives.
        // Ignore the stale dismiss so it cannot clear the new pending skip.
        guard skipReasonPresentation == nil else { return }
        if pendingShowLimitationsAfterSkip {
            pendingShowLimitationsAfterSkip = false
            pendingPainSkipConfirmation = false
            showTrainingLimitations = true
            return
        }
        pendingPainSkipConfirmation = false
        pendingSkipFinishLogId = nil
    }

    @ViewBuilder
    private var quickAddExerciseSheet: some View {
        if let w = activeSessionWorkout {
            SessionQuickAddExerciseSheet(
                workout: w,
                currentVM: currentVM,
                dataVM: dataVM,
                isFlexibleLibrarySession: isFlexibleLibrarySession,
                onRequestCustomSetsAndFields: {
                    showFullAddExercise = true
                },
                onAddTemplateSlot: {
                    currentVM.appendSlotToFlexibleLibrarySession()
                }
            )
            .environmentObject(aiService)
        }
    }

    @ViewBuilder
    private var fullAddExerciseSheet: some View {
        if let w = activeSessionWorkout {
            AddExerciseSheet(workout: w, currentVM: currentVM)
                .environment(dataVM)
                .environmentObject(aiService)
        }
    }

    @ViewBuilder
    private func inlineSwapSheetContent(_ sel: SwapSheetIndex) -> some View {
        Group {
            if let logs = currentVM.currentSession?.exerciseLogs,
               sel.index < logs.count {
                let log = logs[sel.index]
                InlineSwapSheet(
                    exerciseLog: log,
                    allExercises: dataVM.globalExercises,
                    displayNames: dataVM.exerciseLocalDisplayNames,
                    baselineExercise: libraryExercise(for: log),
                    setupFields: setupFields(for: log),
                    setupValues: inlineConfiguration(for: log),
                    onChangeSetup: { field, value in
                        var draft = draftStore.configurationByLogId[log.id] ?? [:]
                        draft[field] = value
                        draftStore.configurationByLogId[log.id] = draft
                    },
                    priorSubstitution: priorSubstitution(for: log, exerciseIndex: sel.index)
                ) { newExercise in
                    currentVM.swapExercise(atIndex: sel.index, to: newExercise)
                }
                .environment(dataVM)
                .environment(trainingLimitationsModel)
                .environment(easeBackInRampModel)
                .environment(conservativeTrainingPresetModel)
                .onAppear {
                    guard sel.generation == swapSheetGeneration,
                          swapSheetExerciseIndex == sel.index else { return }
                    swapSheetDidAppear = true
                    swapSheetAppearAttempts = 0
                    if currentVM.pendingSwapExerciseIndex == sel.index {
                        currentVM.pendingSwapExerciseIndex = nil
                    }
                }
            }
        }
        .onAppear {
            guard sel.generation == swapSheetGeneration else { return }
            let rowMissing = currentVM.currentSession?.exerciseLogs.indices.contains(sel.index) != true
            if rowMissing {
                dismissSwapSheet(generation: sel.generation)
            }
        }
        .onDisappear {
            handleSwapSheetContentDisappeared(generation: sel.generation)
        }
    }

    private func plateCalculatorSheet(_ pick: PlateCalculatorInlinePick) -> some View {
        let suggest: Double? = {
            let w = inlineNetDisplayWeight(for: pick.logId)
            return w > 0 ? w : nil
        }()
        return PlateCalculatorSheet(
            displayUnit: userPreferences.weightDisplayUnit,
            suggestedTargetDisplay: suggest,
            onApplyDisplayWeight: { w in
                applyPlateCalculatorWeight(w, logId: pick.logId)
            }
        )
    }

    private func applyPlateCalculatorWeight(_ weight: Double, logId: UUID) {
        let unit = userPreferences.weightDisplayUnit
        let clamped = WeightStoreConversion.clampNonNegativeDisplay(weight, unit: unit)
        if draftStore.bodyweightModeLogIds.contains(logId) {
            draftStore.bodyweightAddedByLogId[logId] = clamped
            draftStore.bodyweightAssistedByLogId[logId] = 0
            draftStore.bodyweightAddedTextByLogId[logId] = formattedInlineWeight(clamped)
            draftStore.bodyweightAssistedTextByLogId[logId] = ""
        } else {
            draftStore.weightByLogId[logId] = clamped
            draftStore.weightTextByLogId[logId] = formattedInlineWeight(clamped)
        }
    }

    private func handlePullUpAppear() {
        if resolveSlotSelection == nil,
           let first = currentVM.currentSession?.exerciseLogs.first(where: { $0.workoutExercise.isSlotPlaceholder }) {
            resolveSlotSelection = ResolveSlotWE(workoutExerciseId: first.workoutExercise.id, templateSlotId: first.workoutExercise.templateSlotId)
        } else if consumePendingPullUpFocusIfNeeded() {
            // Focus (and optionally log set) from deep link, e.g. workout plan row tap.
        } else {
            applyAutoExpandForPrimaryExercise()
        }
        consumePendingSwapIfNeeded()
        initializeInlineDraftIfNeeded(forExpandedIndex: expandedExerciseIndex)
        if currentVM.showRestCompleteAlert {
            handleRestCompleteAutoAdvance()
        }
    }

    private func handleDetentChange(_ newDetent: PresentationDetent) {
        if newDetent == FitlogWorkoutSheetDetent.expanded {
            if expandedExerciseIndex == nil {
                applyAutoExpandForPrimaryExercise()
            }
            if expandedExerciseIndex == nil,
               let logs = currentVM.currentSession?.exerciseLogs,
               !logs.isEmpty {
                expandedExerciseIndex = effectiveFocusedExerciseIndex(in: logs)
            }
            initializeInlineDraftIfNeeded(forExpandedIndex: expandedExerciseIndex)
        }
    }

    private func priorSubstitution(for log: ExerciseLog, exerciseIndex: Int) -> PriorWorkoutSubstitution? {
        guard let session = currentVM.currentSession else { return nil }
        let library = PriorWorkoutSubstitutionLookup.libraryWorkout(for: session) { dataVM.workout(id: $0) }
        return PriorWorkoutSubstitutionLookup.lastSubstitution(
            for: log,
            exerciseIndex: exerciseIndex,
            session: session,
            libraryWorkout: library,
            completedSessions: dataVM.completedSessions
        )
    }

    private func undoSnackBarTitle(_ kind: PendingUndoSet.Kind) -> String {
        switch kind {
        case .logged: return "Set logged"
        case .dropSegment: return "Drop logged"
        case .deleted: return "Set removed"
        }
    }

    private func undoSnackBarAccessibilityLabel(_ kind: PendingUndoSet.Kind) -> String {
        switch kind {
        case .logged: return "Undo log set"
        case .dropSegment: return "Undo drop"
        case .deleted: return "Undo delete set"
        }
    }

    private func undoSnackBarAccessibilityHint(_ kind: PendingUndoSet.Kind) -> String {
        switch kind {
        case .logged: return "Deletes the set you just logged"
        case .dropSegment: return "Removes the drop you just added"
        case .deleted: return "Restores the set you removed"
        }
    }

    private var bottomToastUndoAction: (() -> Void)? {
        if let pendingUndoSet {
            let undo = pendingUndoSet
            return { applyPendingUndo(undo) }
        }
        if pendingAutoDoneUndo != nil {
            return { applyPendingAutoDoneUndo() }
        }
        return nil
    }

    private func queueAutoDoneUndo(
        exerciseId: UUID,
        exerciseIndex: Int,
        triggeringLoggedSetId: UUID?
    ) {
        let toast = PendingAutoDoneUndo(
            exerciseId: exerciseId,
            exerciseIndex: exerciseIndex,
            expandedExerciseIndex: expandedExerciseIndex,
            triggeringLoggedSetId: triggeringLoggedSetId
        )
        if ActiveWorkoutAutoDoneUndoQueue.shouldDeferForActiveSetUndo(pendingSetUndoPresent: pendingUndoSet != nil) {
            deferredAutoDoneUndoQueue.append(toast)
            return
        }
        presentAutoDoneUndo(toast)
    }

    private func sessionContainsLoggedSet(id setId: UUID) -> Bool {
        currentVM.currentSession?.exerciseLogs.contains { log in
            log.loggedSets.contains { $0.id == setId }
        } ?? false
    }

    private func deferredAutoDoneIsStillValid(_ deferred: PendingAutoDoneUndo) -> Bool {
        let exerciseCompleted = currentVM.currentSession?.completedExerciseIds.contains(deferred.exerciseId) == true
        let triggerStillPresent: Bool = {
            guard let setId = deferred.triggeringLoggedSetId else { return true }
            return sessionContainsLoggedSet(id: setId)
        }()
        return ActiveWorkoutAutoDoneUndoQueue.shouldStillOfferDeferredAutoDoneUndo(
            exerciseIsCompleted: exerciseCompleted,
            triggeringLoggedSetStillPresent: triggerStillPresent
        )
    }

    private func discardStaleDeferredAutoDoneUndoIfNeeded() {
        deferredAutoDoneUndoQueue = deferredAutoDoneUndoQueue.filter { deferredAutoDoneIsStillValid($0) }
    }

    private func presentAutoDoneUndo(_ toast: PendingAutoDoneUndo) {
        guard deferredAutoDoneIsStillValid(toast) else { return }
        pendingAutoDoneUndo = toast
        let undoId = toast.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if pendingAutoDoneUndo?.id == undoId {
                pendingAutoDoneUndo = nil
                flushDeferredAutoDoneUndoIfNeeded()
            }
        }
    }

    private func flushDeferredAutoDoneUndoIfNeeded() {
        discardStaleDeferredAutoDoneUndoIfNeeded()
        while !deferredAutoDoneUndoQueue.isEmpty {
            let head = deferredAutoDoneUndoQueue[0]
            let stillApplies = deferredAutoDoneIsStillValid(head)
            switch ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                deferredQueueCount: deferredAutoDoneUndoQueue.count,
                pendingSetUndoPresent: pendingUndoSet != nil,
                pendingAutoDoneUndoPresent: pendingAutoDoneUndo != nil,
                headDeferredStillApplies: stillApplies
            ) {
            case .none, .wait:
                return
            case .discard:
                deferredAutoDoneUndoQueue.removeFirst()
                continue
            case .present:
                deferredAutoDoneUndoQueue.removeFirst()
                presentAutoDoneUndo(head)
                return
            }
        }
    }

    private func autoDoneReferencesTriggeringSet(exerciseId: UUID, setId: UUID) -> Bool {
        if pendingAutoDoneUndo?.exerciseId == exerciseId,
           pendingAutoDoneUndo?.triggeringLoggedSetId == setId {
            return true
        }
        return deferredAutoDoneUndoQueue.contains {
            $0.exerciseId == exerciseId && $0.triggeringLoggedSetId == setId
        }
    }

    private func clearAutoDoneUndoState(forExerciseId exerciseId: UUID) {
        if pendingAutoDoneUndo?.exerciseId == exerciseId {
            pendingAutoDoneUndo = nil
        }
        deferredAutoDoneUndoQueue.removeAll { $0.exerciseId == exerciseId }
    }

    @discardableResult
    private func reconcileAutoDoneAfterTriggeringSetDeleted(
        exerciseIndex: Int,
        deletedSetId: UUID
    ) -> UUID? {
        guard let session = currentVM.currentSession,
              session.exerciseLogs.indices.contains(exerciseIndex),
              let exerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId
        else { return nil }
        let wasCompleted = session.completedExerciseIds.contains(exerciseId)
        let deletedSetWasTrigger = autoDoneReferencesTriggeringSet(exerciseId: exerciseId, setId: deletedSetId)
        let log = session.exerciseLogs[exerciseIndex]
        let recommended = displayedRecommendedSets(for: log.workoutExercise)
        currentVM.reconcileAutoDoneAfterDeletingTriggeringSet(
            exerciseId: exerciseId,
            workingSetCount: log.workingSetCount,
            recommendedSets: recommended,
            deletedSetWasAutoDoneTrigger: deletedSetWasTrigger
        )
        if deletedSetWasTrigger {
            clearAutoDoneUndoState(forExerciseId: exerciseId)
        }
        discardStaleDeferredAutoDoneUndoIfNeeded()
        let stillCompleted = currentVM.currentSession?.completedExerciseIds.contains(exerciseId) == true
        if wasCompleted, !stillCompleted, deletedSetWasTrigger {
            return exerciseId
        }
        return nil
    }

    private func applyPendingAutoDoneUndo() {
        guard let undo = pendingAutoDoneUndo else { return }
        currentVM.markExerciseNotCompleted(exerciseId: undo.exerciseId)
        if let expanded = undo.expandedExerciseIndex {
            expandedExerciseIndex = expanded
        }
        pendingAutoDoneUndo = nil
        discardStaleDeferredAutoDoneUndoIfNeeded()
        flushDeferredAutoDoneUndoIfNeeded()
    }

    private func applyPendingUndo(_ undo: PendingUndoSet) {
        switch undo.kind {
        case .deleted:
            currentVM.insertLoggedSet(undo.set, exerciseIndex: undo.exerciseIndex, at: undo.insertAt)
            if let exerciseId = undo.autoDoneCompletionRevertedExerciseId,
               let session = currentVM.currentSession,
               session.exerciseLogs.indices.contains(undo.exerciseIndex) {
                let log = session.exerciseLogs[undo.exerciseIndex]
                currentVM.reconcileAutoDoneAfterRestoringDeletedTriggeringSet(
                    exerciseId: exerciseId,
                    workingSetCount: log.workingSetCount,
                    recommendedSets: displayedRecommendedSets(for: log.workoutExercise)
                )
                if let sessionAfter = currentVM.currentSession {
                    currentVM.restoreWorkoutRound(
                        activeExerciseIds: undo.activeExerciseIds,
                        completedExerciseIds: sessionAfter.completedExerciseIds,
                        supersetTagsByLogId: undo.supersetTagsByLogId
                    )
                }
            }
        case .logged:
            _ = currentVM.deleteSet(id: undo.set.id)
            currentVM.cancelRestTimer()
            currentVM.restoreWorkoutRound(
                activeExerciseIds: undo.activeExerciseIds,
                completedExerciseIds: undo.completedExerciseIds,
                supersetTagsByLogId: undo.supersetTagsByLogId
            )
            if let expanded = undo.expandedExerciseIndex {
                expandedExerciseIndex = expanded
            }
            supersetAdvanceToastMessage = nil
        case .dropSegment:
            if let dropIndex = undo.dropIndex {
                _ = currentVM.removeDropSegment(
                    setId: undo.set.id,
                    dropIndex: dropIndex,
                    restoringSetType: undo.previousSet?.setType ?? .working
                )
            }
            currentVM.cancelRestTimer()
        }
        if undo.kind == .logged,
           ActiveWorkoutPRUndoPolicy.shouldClearCelebration(
            undoSetId: undo.set.id,
            celebratedSetId: celebratedPRSetId
           ) {
            showPRCompareSheet = false
            celebratedPREvent = nil
            celebratedPRSetId = nil
        }
        pendingUndoSet = nil
        discardStaleDeferredAutoDoneUndoIfNeeded()
        flushDeferredAutoDoneUndoIfNeeded()
        let exerciseIndex = currentVM.currentSession.flatMap { session in
            LoggedSetUndoLookup.location(of: undo.set.id, in: session.exerciseLogs)?.exerciseIndex
        } ?? undo.exerciseIndex
        resyncInlineDraftAfterSetCountChange(exerciseIndex: exerciseIndex)
    }

    private func presentLoggedSetUndoIfPossible(
        exerciseIndex: Int,
        previousSetCount: Int,
        previousSet: LoggedSet? = nil,
        roundSnapshot: (
            active: [UUID],
            completed: [UUID],
            expanded: Int?,
            tags: [UUID: ExerciseSupersetTag?]
        )? = nil
    ) {
        guard let session = currentVM.currentSession,
              session.exerciseLogs.indices.contains(exerciseIndex)
        else { return }
        let logs = session.exerciseLogs
        let currentCount = logs[exerciseIndex].loggedSets.count
        if previousSet == nil {
            guard currentCount > previousSetCount,
                  let last = logs[exerciseIndex].loggedSets.last
            else { return }
            scheduleUndo(
                PendingUndoSet(
                    exerciseIndex: exerciseIndex,
                    insertAt: currentCount - 1,
                    set: last,
                    kind: .logged,
                    activeExerciseIds: roundSnapshot?.active ?? session.activeExerciseIds,
                    completedExerciseIds: roundSnapshot?.completed ?? session.completedExerciseIds,
                    expandedExerciseIndex: roundSnapshot?.expanded ?? expandedExerciseIndex,
                    supersetTagsByLogId: roundSnapshot?.tags ?? currentSupersetTags()
                )
            )
            return
        }
        guard let previousSet,
              let last = logs[exerciseIndex].loggedSets.last,
              last.id == previousSet.id,
              last.dropSegments.count > previousSet.dropSegments.count
        else { return }
        scheduleUndo(
            PendingUndoSet(
                exerciseIndex: exerciseIndex,
                insertAt: currentCount - 1,
                set: last,
                kind: .dropSegment,
                previousSet: previousSet,
                dropIndex: previousSet.dropSegments.count
            )
        )
    }

    private func scheduleUndo(_ undo: PendingUndoSet) {
        pendingUndoSet = undo
        let undoId = undo.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if pendingUndoSet?.id == undoId {
                pendingUndoSet = nil
                flushDeferredAutoDoneUndoIfNeeded()
            }
        }
    }

    private func currentRoundSnapshot() -> (
        active: [UUID],
        completed: [UUID],
        expanded: Int?,
        tags: [UUID: ExerciseSupersetTag?]
    ) {
        (
            currentVM.currentSession?.activeExerciseIds ?? [],
            currentVM.currentSession?.completedExerciseIds ?? [],
            expandedExerciseIndex,
            currentSupersetTags()
        )
    }

    private func currentSupersetTags() -> [UUID: ExerciseSupersetTag?] {
        Dictionary(
            uniqueKeysWithValues: (currentVM.currentSession?.exerciseLogs ?? []).map { ($0.id, $0.supersetTag) }
        )
    }

    private func isBarbellExercise(_ log: ExerciseLog) -> Bool {
        if let exercise = libraryExercise(for: log) {
            return EquipmentLoadIncrementResolver.profile(for: exercise) == .barbell
        }
        let name = dataVM.displayName(for: log.workoutExercise).lowercased()
        return name.contains("barbell") || name.contains("bench press") || name.contains("squat") || name.contains("deadlift")
    }

    private var keyboardAccessoryBar: some View {
        let focusKind = numericFieldFocus?.keyboardFocusKind ?? .other
        let log = focusedKeyboardLog
        let increment = keyboardWeightIncrement(for: log)
        let presentation = ActiveWorkoutKeyboardAccessoryPresentation.make(
            focusKind: focusKind,
            effortStyle: userPreferences.effortInputStyle,
            weightIncrement: increment,
            isBarbell: log.map(isBarbellExercise) ?? false,
            isEditing: editingSetId != nil
        )
        return ActiveWorkoutKeyboardAccessoryBar(
            presentation: presentation,
            onPlates: {
                guard let log else { return }
                fitlogDismissKeyboard()
                numericFieldFocus = nil
                plateCalculatorInlinePick = PlateCalculatorInlinePick(logId: log.id)
            },
            onAdjustWeight: { delta in
                adjustKeyboardWeight(delta: delta)
            },
            onNext: {
                advanceKeyboardFocusToReps()
            },
            onEffort: {
                guard let logId = log?.id else { return }
                if draftStore.rpeExpandedLogIds.contains(logId) {
                    draftStore.rpeExpandedLogIds.remove(logId)
                } else {
                    draftStore.rpeExpandedLogIds.insert(logId)
                }
            },
            onAdjustReps: { delta in
                adjustKeyboardReps(delta: delta)
            },
            onLogSet: {
                logFocusedKeyboardSet()
            }
        )
    }

    private var focusedKeyboardLog: ExerciseLog? {
        guard let logs = currentVM.currentSession?.exerciseLogs else { return nil }
        if let logId = numericFieldFocus?.logId {
            return logs.first { $0.id == logId }
        }
        if let index = expandedExerciseIndex, logs.indices.contains(index) {
            return logs[index]
        }
        return nil
    }

    private func keyboardWeightIncrement(for log: ExerciseLog?) -> Double {
        let unit = userPreferences.weightDisplayUnit
        guard let log, let exercise = libraryExercise(for: log) else {
            return InlineSetStepperMath.largeWeightStep(unit: unit)
        }
        return EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
            exercise: exercise,
            unit: unit,
            configuration: currentLoadIncrementConfiguration()
        )
    }

    private func adjustKeyboardWeight(delta: Double) {
        if editingSetId != nil {
            switch numericFieldFocus {
            case .editLeftWeight:
                editLeftWeightDisplay = clampSignedNetDisplayForUser(editLeftWeightDisplay + delta)
            case .editRightWeight:
                editRightWeightDisplay = clampSignedNetDisplayForUser(editRightWeightDisplay + delta)
            default:
                editWeightDisplay = clampSignedNetDisplayForUser(editWeightDisplay + delta)
            }
            return
        }
        guard let logId = numericFieldFocus?.logId ?? focusedKeyboardLog?.id else { return }
        switch numericFieldFocus {
        case .inlineLeftWeight:
            adjustUnilateralWeight(logId: logId, side: .left, delta: delta)
        case .inlineRightWeight:
            adjustUnilateralWeight(logId: logId, side: .right, delta: delta)
        case .inlineAdded:
            adjustInlineWeight(logId: logId, delta: delta, bodyweightAdded: true)
        case .inlineAssisted:
            adjustInlineAssisted(logId: logId, delta: delta)
        default:
            adjustInlineWeight(logId: logId, delta: delta)
        }
    }

    private func adjustKeyboardReps(delta: Int) {
        if editingSetId != nil {
            switch numericFieldFocus {
            case .editLeftReps:
                editLeftReps = max(0, editLeftReps + delta)
            case .editRightReps:
                editRightReps = max(0, editRightReps + delta)
            default:
                editReps = max(0, editReps + delta)
            }
            return
        }
        guard let logId = numericFieldFocus?.logId ?? focusedKeyboardLog?.id else { return }
        switch numericFieldFocus {
        case .inlineLeftReps:
            adjustUnilateralReps(logId: logId, side: .left, delta: delta)
        case .inlineRightReps:
            adjustUnilateralReps(logId: logId, side: .right, delta: delta)
        default:
            adjustInlineReps(logId: logId, delta: delta)
        }
    }

    private func advanceKeyboardFocusToReps() {
        switch numericFieldFocus {
        case .inlineWeight(let id), .inlineAdded(let id), .inlineAssisted(let id):
            numericFieldFocus = .inlineReps(id)
        case .inlineLeftWeight(let id):
            numericFieldFocus = .inlineLeftReps(id)
        case .inlineRightWeight(let id):
            numericFieldFocus = .inlineRightReps(id)
        case .editWeight:
            numericFieldFocus = .editReps
        case .editLeftWeight:
            numericFieldFocus = .editLeftReps
        case .editRightWeight:
            numericFieldFocus = .editRightReps
        default:
            break
        }
    }

    private func logFocusedKeyboardSet() {
        guard editingSetId == nil,
              let logs = currentVM.currentSession?.exerciseLogs,
              let log = focusedKeyboardLog,
              let index = logs.firstIndex(where: { $0.id == log.id })
        else { return }
        fitlogDismissKeyboard()
        numericFieldFocus = nil
        inlineQuickLog(exerciseIndex: index, logId: log.id)
    }

    private func advanceExpandedExercise(by delta: Int) {
        advanceFocusedExercise(by: delta)
    }

    private var resolvedExercisesWithNoSets: [String] {
        currentVM.resolvedExercisesWithNoSets()
    }

    private func handleFinishTap() {
        switch currentVM.nextFinishStep(cardioFinisherAlreadyOffered: cardioFinisherOffered) {
        case .confirmEmptyWorkout:
            showFinishEmptyConfirm = true
        case .confirmUnresolvedExercises:
            showFinishConfirmation = true
        case .offerCardioFinisher:
            showCardioFinisherOffer = true
        case .ready:
            finishWorkout()
        }
    }

    private func proceedFinishAfterEmptyCheck() {
        switch currentVM.nextFinishStep(cardioFinisherAlreadyOffered: cardioFinisherOffered) {
        case .confirmUnresolvedExercises:
            showFinishConfirmation = true
        case .offerCardioFinisher:
            showCardioFinisherOffer = true
        default:
            finishWorkout()
        }
    }

    private func proceedFinishAfterUnresolvedCheck() {
        switch currentVM.nextFinishStep(cardioFinisherAlreadyOffered: cardioFinisherOffered) {
        case .offerCardioFinisher:
            showCardioFinisherOffer = true
        default:
            finishWorkout()
        }
    }

    private func finishWorkout() {
        currentVM.finishWorkoutFromUI(showCompletionSummary: true)
        dismiss()
    }

    private func removeExerciseAtListIndex(_ index: Int, rowId: UUID) {
        if let session = currentVM.currentSession, session.exerciseLogs.indices.contains(index) {
            let lid = session.exerciseLogs[index].id
            clearInlineDraft(for: lid)
        }
        clearEditingSet()

        if resolveSlotSelection?.workoutExerciseId == rowId {
            resolveSlotSelection = nil
        }

        let oldLogSel = logSetSheetSelection
        if oldLogSel?.exerciseIndex == index {
            logSetSheetSelection = nil
        } else if let sel = oldLogSel, sel.exerciseIndex > index {
            logSetSheetSelection = LogSetSheetSelection(exerciseIndex: sel.exerciseIndex - 1)
        }

        currentVM.removeExerciseFromSession(exerciseLogIndex: index, undoManager: undoManager)

        if expandedExerciseIndex == index {
            expandedExerciseIndex = nil
        } else if let e = expandedExerciseIndex, e > index {
            expandedExerciseIndex = e - 1
        }
    }

    private func clearInlineDraft(for logId: UUID) {
        draftStore.clear(logId: logId)
    }

    /// Returns whether a pending focus was applied (so caller skips default auto-expand).
    @discardableResult
    private func consumePendingPullUpFocusIfNeeded() -> Bool {
        guard let pending = currentVM.pendingPullUpFocus else { return false }
        currentVM.pendingPullUpFocus = nil
        guard let logs = currentVM.currentSession?.exerciseLogs,
              logs.indices.contains(pending.exerciseLogIndex)
        else { return false }

        let idx = pending.exerciseLogIndex
        expandedExerciseIndex = idx

        if pending.presentLogSetSheet {
            let we = logs[idx].workoutExercise
            guard !we.isSlotPlaceholder else { return true }
            DispatchQueue.main.async {
                logSetSheetSelection = LogSetSheetSelection(exerciseIndex: idx)
            }
        }
        return true
    }

    private func applyAutoExpandForPrimaryExercise() {
        guard resolveSlotSelection == nil,
              let logs = currentVM.currentSession?.exerciseLogs, !logs.isEmpty,
              let primaryId = currentVM.primaryActiveExerciseId,
              let idx = logs.firstIndex(where: { $0.workoutExercise.exerciseId == primaryId })
        else { return }
        expandedExerciseIndex = idx
    }

    private var sessionLoggedSetCount: Int {
        currentVM.currentSession?.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count } ?? 0
    }

    private var primaryExerciseLogIndex: Int? {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              let primaryId = currentVM.primaryActiveExerciseId else { return nil }
        return logs.firstIndex(where: { $0.workoutExercise.exerciseId == primaryId })
    }

    private func expandedListNextExerciseBanner(
        log: ExerciseLog,
        exerciseIndex: Int,
        scrollProxy: ScrollViewProxy
    ) -> some View {
        Button {
            focusPrimaryExercise(at: exerciseIndex, scrollProxy: scrollProxy)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(FitlogPalette.success)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next: \(dataVM.displayName(for: log.workoutExercise))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Tap to log")
                        .carbideCaption()
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Expands the next exercise and scrolls to it")
    }

    private func focusPrimaryExercise(at index: Int, scrollProxy: ScrollViewProxy) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              logs.indices.contains(index) else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            expandedExerciseIndex = index
        }
        initializeInlineDraftIfNeeded(forExpandedIndex: index)
        let targetId = logs[index].id
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.25)) {
                scrollProxy.scrollTo(targetId, anchor: .top)
            }
        }
    }

    private func handleRestCompleteAutoAdvance() {
        let moved = applyPendingAutoAdvanceIfNeeded()
        if ActiveWorkoutAutoAdvancePlanner.shouldRunPrimaryExpansionFallback(
            appliedPendingAutoAdvance: moved,
            restEndLeaveHeld: restEndLeaveIsHeld()
        ) {
            advanceToNextExerciseAfterRestIfNeeded()
        }
        let name: String? = {
            guard let idx = expandedExerciseIndex,
                  let logs = currentVM.currentSession?.exerciseLogs,
                  idx < logs.count
            else { return nil }
            return dataVM.displayName(for: logs[idx].workoutExercise)
        }()
        let message = name.map { "Rest over — Next up: \($0)" } ?? "Rest over — time for your next set."
        restCompleteBannerMessage = message
        AccessibilityNotification.Announcement(message).post()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            restCompleteBannerMessage = nil
            currentVM.showRestCompleteAlert = false
        }
    }

    /// `"logId|workingSetCount"` for the focused row, so a set log can be told apart from switching exercises.
    private var focusedWorkProgress: String {
        guard let logs = currentVM.currentSession?.exerciseLogs else { return "" }
        let index = effectiveFocusedExerciseIndex(in: logs)
        guard logs.indices.contains(index) else { return "" }
        let log = logs[index]
        return "\(log.id.uuidString)|\(log.workingSetCount)"
    }

    private func armAutoAdvanceIfWorkIncreased(from oldValue: String, to newValue: String) {
        let oldParts = oldValue.split(separator: "|", maxSplits: 1).map(String.init)
        let newParts = newValue.split(separator: "|", maxSplits: 1).map(String.init)
        guard oldParts.count == 2, newParts.count == 2, oldParts[0] == newParts[0] else { return }
        guard let oldCount = Int(oldParts[1]), let newCount = Int(newParts[1]) else { return }
        guard let logId = UUID(uuidString: newParts[0]) else { return }
        guard let logs = currentVM.currentSession?.exerciseLogs,
              let index = logs.firstIndex(where: { $0.id == logId })
        else { return }
        applyAutoAdvancePlanner(
            exerciseIndex: index,
            logId: logId,
            oldWorkingSetCount: oldCount,
            newWorkingSetCount: newCount
        )
    }

    private func applyAutoAdvanceAfterLogging(exerciseIndex: Int, previousWorkingSetCount: Int) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              logs.indices.contains(exerciseIndex)
        else { return }
        let log = logs[exerciseIndex]
        applyAutoAdvancePlanner(
            exerciseIndex: exerciseIndex,
            logId: log.id,
            oldWorkingSetCount: previousWorkingSetCount,
            newWorkingSetCount: log.workingSetCount
        )
    }

    private func applyAutoAdvancePlanner(
        exerciseIndex: Int,
        logId: UUID,
        oldWorkingSetCount: Int,
        newWorkingSetCount: Int
    ) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              let index = logs.firstIndex(where: { $0.id == logId })
        else { return }
        let log = logs[index]
        let recommended = displayedRecommendedSets(for: log.workoutExercise)
        let effect = ActiveWorkoutAutoAdvancePlanner.effectAfterWorkingSetCountChange(
            logId: logId,
            oldCount: oldWorkingSetCount,
            newCount: newWorkingSetCount,
            recommendedSets: recommended,
            isAutoAdvanceHeld: autoAdvanceHeldLogIds.contains(logId),
            isSlotPlaceholder: log.workoutExercise.isSlotPlaceholder,
            isSupersetLoggingContext: isSupersetLoggingContext(exerciseIndex: index),
            isRestCountdownActive: currentVM.isRestCountdownActive,
            pendingAutoAdvanceLogId: pendingAutoAdvanceLogId
        )
        switch effect {
        case .none:
            break
        case .clearPending(let id):
            if pendingAutoAdvanceLogId == id {
                pendingAutoAdvanceLogId = nil
            }
        case .armPendingUntilRestEnds(let id):
            pendingAutoAdvanceLogId = id
        case .finishNow:
            moveOnFromExercise(
                at: index,
                markFinished: !isSupersetLoggingContext(exerciseIndex: index),
                offerAutoDoneUndo: true,
                triggeringLoggedSetId: log.lastProgressSetId
            )
        }
    }

    /// Stay blocks leaving that exercise when rest ends, including when another row is expanded.
    /// The fallback leaves `primaryActiveExerciseId`, which Stay does not change.
    private func restEndLeaveIsHeld() -> Bool {
        guard let logs = currentVM.currentSession?.exerciseLogs else { return false }
        let focusedIndex = effectiveFocusedExerciseIndex(in: logs)
        if logs.indices.contains(focusedIndex),
           autoAdvanceHeldLogIds.contains(logs[focusedIndex].id) {
            return true
        }
        if let primaryIndex = primaryExerciseLogIndex,
           logs.indices.contains(primaryIndex),
           autoAdvanceHeldLogIds.contains(logs[primaryIndex].id) {
            return true
        }
        return false
    }

    @discardableResult
    private func applyPendingAutoAdvanceIfNeeded() -> Bool {
        guard let pending = pendingAutoAdvanceLogId,
              let logs = currentVM.currentSession?.exerciseLogs,
              let index = logs.firstIndex(where: { $0.id == pending })
        else { return false }
        pendingAutoAdvanceLogId = nil
        let keepRound = isSupersetLoggingContext(exerciseIndex: index)
        let log = logs[index]
        moveOnFromExercise(
            at: index,
            markFinished: !keepRound,
            offerAutoDoneUndo: true,
            triggeringLoggedSetId: log.lastProgressSetId
        )
        return true
    }

    private func finishExerciseAndMoveOn(log: ExerciseLog) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              let index = logs.firstIndex(where: { $0.id == log.id })
        else { return }
        pendingAutoAdvanceLogId = nil
        moveOnFromExercise(at: index, markFinished: true, offerAutoDoneUndo: false)
    }

    private func requestSkipOrEarlyEnd(log: ExerciseLog, isSkip: Bool) {
        guard shouldOfferSkipReason(for: log, isSkip: isSkip) else {
            finishExerciseAndMoveOn(log: log)
            return
        }
        guard let logs = currentVM.currentSession?.exerciseLogs,
              let index = logs.firstIndex(where: { $0.id == log.id })
        else {
            finishExerciseAndMoveOn(log: log)
            return
        }
        pendingSkipFinishLogId = log.id
        pendingPainSkipConfirmation = false
        skipReasonPresentation = ExerciseSkipReasonPresentation(
            id: log.id,
            exerciseIndex: index,
            exerciseName: dataVM.displayName(for: log.workoutExercise),
            endedEarly: !isSkip || !log.loggedSets.isEmpty
        )
    }

    private func shouldOfferSkipReason(for log: ExerciseLog, isSkip: Bool) -> Bool {
        if isSkip { return true }
        let recommended = displayedRecommendedSets(for: log.workoutExercise)
        if log.loggedSets.isEmpty { return true }
        if recommended > 0, log.workingSetCount < recommended { return true }
        return false
    }

    private func recordSkipReason(_ reason: ExerciseSkipReason, presentation: ExerciseSkipReasonPresentation) {
        guard let session = currentVM.currentSession,
              session.exerciseLogs.indices.contains(presentation.exerciseIndex)
        else { return }
        let log = session.exerciseLogs[presentation.exerciseIndex]
        guard let exerciseID = log.workoutExercise.exerciseId ?? log.workoutExercise.snapshot?.exerciseId else {
            return
        }
        let record = ExerciseSkipRecord(
            sessionID: session.id,
            exerciseID: exerciseID,
            workoutExerciseRowID: log.workoutExercise.id,
            reason: reason,
            endedEarly: presentation.endedEarly,
            loggedSetCount: log.loggedSets.count
        )
        try? UserDefaultsExerciseSkipReasonStore().append(record)
    }

    private func completePendingSkip() {
        skipReasonPresentation = nil
        guard let logId = pendingSkipFinishLogId,
              let log = currentVM.currentSession?.exerciseLogs.first(where: { $0.id == logId })
        else {
            pendingSkipFinishLogId = nil
            return
        }
        pendingSkipFinishLogId = nil
        finishExerciseAndMoveOn(log: log)
    }

    /// Leaves the exercise. `markFinished` records it complete. Superset rounds stay intact until an explicit skip or Done.
    private func moveOnFromExercise(
        at index: Int,
        markFinished: Bool,
        offerAutoDoneUndo: Bool = false,
        triggeringLoggedSetId: UUID? = nil
    ) {
        guard let logs = currentVM.currentSession?.exerciseLogs, logs.indices.contains(index) else { return }
        let nextIndex = nextFocusIndex(after: index, logs: logs)
        if markFinished, let exerciseId = logs[index].workoutExercise.exerciseId {
            let wasCompleted = currentVM.currentSession?.completedExerciseIds.contains(exerciseId) == true
            currentVM.markExerciseCompleted(exerciseId: exerciseId)
            if offerAutoDoneUndo, !wasCompleted {
                queueAutoDoneUndo(
                    exerciseId: exerciseId,
                    exerciseIndex: index,
                    triggeringLoggedSetId: triggeringLoggedSetId ?? logs[index].lastProgressSetId
                )
            }
        }
        guard let nextIndex, logs.indices.contains(nextIndex) else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            expandedExerciseIndex = nextIndex
        }
        if let nextId = logs[nextIndex].workoutExercise.exerciseId {
            currentVM.setPrimaryExercise(exerciseId: nextId)
        }
    }

    private func priorPerformance(for log: ExerciseLog, exerciseIndex: Int) -> PriorWorkoutPerformance? {
        guard let session = currentVM.currentSession else { return nil }
        let library = PriorWorkoutSubstitutionLookup.libraryWorkout(for: session) { dataVM.workout(id: $0) }
        return PriorWorkoutSubstitutionLookup.lastPerformance(
            for: log,
            exerciseIndex: exerciseIndex,
            session: session,
            libraryWorkout: library,
            completedSessions: dataVM.completedSessions
        )
    }

    private func advanceToNextExerciseAfterRestIfNeeded() {
        guard let logs = currentVM.currentSession?.exerciseLogs, !logs.isEmpty else {
            applyAutoExpandForPrimaryExercise()
            return
        }
        guard let primaryId = currentVM.primaryActiveExerciseId,
              let primaryIndex = logs.firstIndex(where: { $0.workoutExercise.exerciseId == primaryId })
        else {
            applyAutoExpandForPrimaryExercise()
            return
        }

        let primaryLog = logs[primaryIndex]
        let we = primaryLog.workoutExercise
        let primaryTarget = displayedRecommendedSets(for: we)
        guard !we.isSlotPlaceholder, primaryTarget > 0,
              primaryLog.workingSetCount >= primaryTarget
        else {
            applyAutoExpandForPrimaryExercise()
            return
        }

        if let nextIndex = logs.indices.first(where: { i in
            guard i > primaryIndex else { return false }
            let log = logs[i]
            guard !log.workoutExercise.isSlotPlaceholder, let eid = log.workoutExercise.exerciseId else { return false }
            if currentVM.currentSession?.completedExerciseIds.contains(eid) == true { return false }
            let rec = displayedRecommendedSets(for: log.workoutExercise)
            return rec == 0 || log.workingSetCount < rec
        }) {
            expandedExerciseIndex = nextIndex
            if let nextEid = logs[nextIndex].workoutExercise.exerciseId {
                currentVM.setPrimaryExercise(exerciseId: nextEid)
            }
        } else {
            applyAutoExpandForPrimaryExercise()
        }
    }

    // MARK: - Inline quick log & edit

    private func refreshInlineDraftAfterCoachApply() {
        guard let logId = currentVM.lastCoachApplyLogId else { return }
        let previousSetType = draftStore.setTypeByLogId[logId] ?? .working
        let previousReps = draftStore.repsByLogId[logId] ?? 0
        let previousSideReps = max(
            draftStore.leftRepsByLogId[logId] ?? 0,
            draftStore.rightRepsByLogId[logId] ?? 0
        )
        let logAfterApply = currentVM.currentSession?.exerciseLogs.first(where: { $0.id == logId })
        let previousWeightLb = WeightStoreConversion.storedPounds(
            displayValue: inlineNetDisplayWeight(for: logId),
            unit: userPreferences.weightDisplayUnit
        )
        let draftIsSkippedWarmupTemplate = logAfterApply.map { log in
            InSessionCoachSessionMutator.draftMatchesSkippedWarmupTemplate(
                for: log,
                cursorBeforeApply: currentVM.lastCoachApplyPrefillCursorBefore ?? log.prefilledSetCursor,
                weightLb: previousWeightLb,
                reps: previousReps
            )
        } ?? false
        let dropSetWouldAttachToWarmup = previousSetType == .dropSet
            && logAfterApply?.loggedSets.last?.setType == .warmup
        let preserveWorkingDraft = currentVM.lastCoachApplyKind == .addWarmupSets
            && draftStore.initializedLogIds.contains(logId)
            && previousSetType != .warmup
            && (previousReps > 0 || previousSideReps > 0)
            && !draftIsSkippedWarmupTemplate
            && !dropSetWouldAttachToWarmup
        let workingDraft = preserveWorkingDraft ? draftStore.snapshot(logId: logId) : nil

        draftStore.clear(logId: logId)
        if let workingDraft {
            draftStore.restore(workingDraft)
            return
        }

        guard let expandedExerciseIndex,
              let logs = currentVM.currentSession?.exerciseLogs,
              logs.indices.contains(expandedExerciseIndex),
              logs[expandedExerciseIndex].id == logId
        else { return }
        initializeInlineDraftIfNeeded(forExpandedIndex: expandedExerciseIndex)
    }

    private func initializeInlineDraftIfNeeded(forExpandedIndex newValue: Int?) {
        guard let idx = newValue,
              let logs = currentVM.currentSession?.exerciseLogs,
              idx < logs.count else { return }
        let log = logs[idx]
        guard !log.workoutExercise.isSlotPlaceholder else { return }
        let lid = log.id
        guard !draftStore.initializedLogIds.contains(lid) else { return }
        let (w, r) = prefillInlineWeightReps(for: log)
        draftStore.repsByLogId[lid] = r
        let unit = userPreferences.weightDisplayUnit
        let template = log.prefilledSetForUpcomingLog()
        if let template {
            let draftType: ExerciseSetType = template.setType == .dropSet ? .working : template.setType
            if draftType != .working {
                draftStore.setTypeByLogId[lid] = draftType
                draftStore.explicitSetTypeLogIds.insert(lid)
            }
            if !template.configuration.isEmpty {
                draftStore.configurationByLogId[lid] = template.configuration
            }
            if let rpe = template.rpe {
                draftStore.rpeByLogId[lid] = rpe
            }
        }
        if let last = template ?? matchingPriorPrefillSet(for: log) ?? lastLoggedSetForInlinePrefill(for: log) {
            if let entry = last.unilateral {
                applyUnilateralEntryToDraft(entry, logId: lid)
            }
            let net = WeightStoreConversion.displayValue(storedPounds: last.weight, unit: unit)
            let netClamped = clampSignedNetDisplayForUser(net)
            if netClamped <= 0 && shouldSuggestBodyweightMode(for: log) {
                draftStore.bodyweightModeLogIds.insert(lid)
                draftStore.bodyweightAddedByLogId[lid] = 0
                draftStore.bodyweightAssistedByLogId[lid] = netClamped < 0
                    ? WeightStoreConversion.clampNonNegativeDisplay(-netClamped, unit: unit)
                    : 0
                draftStore.weightByLogId[lid] = 0
            } else {
                draftStore.weightByLogId[lid] = WeightStoreConversion.clampNonNegativeDisplay(netClamped, unit: unit)
            }
        } else {
            draftStore.weightByLogId[lid] = w
            let autoBodyweight = shouldSuggestBodyweightMode(for: log)
            if autoBodyweight {
                draftStore.bodyweightModeLogIds.insert(lid)
                draftStore.bodyweightAddedByLogId[lid] = w
                draftStore.bodyweightAssistedByLogId[lid] = 0
                draftStore.weightByLogId[lid] = 0
                draftStore.bodyweightAddedTextByLogId[lid] = formattedInlineWeight(w)
                draftStore.bodyweightAssistedTextByLogId[lid] = ""
                draftStore.weightTextByLogId[lid] = ""
            }
        }
        seedInlineText(for: lid)
        draftStore.initializedLogIds.insert(lid)
    }

    private func clampDisplayWeightForUser(_ w: Double) -> Double {
        WeightStoreConversion.clampNonNegativeDisplay(w, unit: userPreferences.weightDisplayUnit)
    }

    private func clampSignedNetDisplayForUser(_ w: Double) -> Double {
        WeightStoreConversion.clampSignedNetDisplay(w, unit: userPreferences.weightDisplayUnit)
    }

    private func inlineNetDisplayWeight(for logId: UUID) -> Double {
        if draftStore.bodyweightModeLogIds.contains(logId) {
            let added = WeightStoreConversion.clampNonNegativeDisplay(
                draftStore.bodyweightAddedByLogId[logId] ?? 0,
                unit: userPreferences.weightDisplayUnit
            )
            let assisted = WeightStoreConversion.clampNonNegativeDisplay(
                draftStore.bodyweightAssistedByLogId[logId] ?? 0,
                unit: userPreferences.weightDisplayUnit
            )
            return clampSignedNetDisplayForUser(added - assisted)
        }
        return clampDisplayWeightForUser(draftStore.weightByLogId[logId] ?? 0)
    }

    private func inlineBodyweightNetCaption(logId: UUID, unitLabel: String) -> String? {
        let net = inlineNetDisplayWeight(for: logId)
        guard net != 0 else { return nil }
        if net > 0 {
            return "Net: +\(WeightStoreConversion.formatDisplay(net)) \(unitLabel)"
        }
        return "Net: −\(WeightStoreConversion.formatDisplay(-net)) \(unitLabel) (assisted)"
    }

    private func formattedInlineWeight(_ value: Double) -> String {
        value == 0 ? "" : WeightStoreConversion.formatPlateDisplay(value)
    }

    private func currentInlineCompletionDraft(log: ExerciseLog, logId: UUID) -> InlineSetCompletionDraft {
        InlineSetDraftMutations.snapshot(
            store: draftStore,
            logId: logId,
            isUnilateral: UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises),
            netDisplayWeight: inlineNetDisplayWeight(for: logId)
        )
    }

    private func upcomingPrevFallback(exerciseIndex: Int, log: ExerciseLog, logId: UUID) -> InlineSetPrevFallback? {
        let previous = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: log.loggedSets.count,
            currentSets: log.loggedSets,
            previousSets: previousSessionSets(for: log, exerciseIndex: exerciseIndex),
            upcomingSetType: draftStore.setTypeByLogId[logId] ?? .working
        )
        return InlineSetCompletionPolicy.previousFallback(from: previous)
    }

    private func canCompleteInlineSet(exerciseIndex: Int, log: ExerciseLog, logId: UUID) -> Bool {
        if (draftStore.setTypeByLogId[logId] ?? .working) == .timed,
           timeSetTimer.logId == logId,
           timeSetTimer.hasHoldProgress(at: Date()) {
            return true
        }
        return InlineSetCompletionPolicy.canComplete(
            draft: currentInlineCompletionDraft(log: log, logId: logId),
            previous: upcomingPrevFallback(exerciseIndex: exerciseIndex, log: log, logId: logId)
        )
    }

    private func applyInlinePrevFallbackIfNeeded(exerciseIndex: Int, logId: UUID) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              exerciseIndex < logs.count,
              logs[exerciseIndex].id == logId
        else { return }
        let log = logs[exerciseIndex]
        guard let resolution = InlineSetCompletionPolicy.resolve(
            draft: currentInlineCompletionDraft(log: log, logId: logId),
            previous: upcomingPrevFallback(exerciseIndex: exerciseIndex, log: log, logId: logId),
            unit: userPreferences.weightDisplayUnit
        ), resolution.source == .previous else { return }
        InlineSetDraftMutations.apply(
            resolution: resolution,
            to: draftStore,
            logId: logId,
            formatWeight: formattedInlineWeight,
            formatReps: formattedInlineReps
        )
    }

    private func adjustInlineWeight(logId: UUID, delta: Double, bodyweightAdded: Bool = false) {
        InlineSetDraftMutations.adjustWeight(
            store: draftStore,
            logId: logId,
            delta: delta,
            unit: userPreferences.weightDisplayUnit,
            bodyweightAdded: bodyweightAdded,
            formatWeight: formattedInlineWeight
        )
    }

    private func adjustInlineAssisted(logId: UUID, delta: Double) {
        InlineSetDraftMutations.adjustAssisted(
            store: draftStore,
            logId: logId,
            delta: delta,
            unit: userPreferences.weightDisplayUnit,
            formatWeight: formattedInlineWeight
        )
    }

    private func adjustInlineReps(logId: UUID, delta: Int) {
        if (draftStore.setTypeByLogId[logId] ?? .working) == .timed,
           timeSetTimer.logId == logId,
           !timeSetTimer.isManualEditing,
           timeSetTimer.hasHoldProgress(at: Date()) {
            let seconds = timeSetTimer.elapsedSeconds(at: Date())
            draftStore.repsByLogId[logId] = seconds
            draftStore.repsTextByLogId[logId] = formattedInlineReps(seconds)
        }
        InlineSetDraftMutations.adjustReps(
            store: draftStore,
            logId: logId,
            delta: delta,
            formatReps: formattedInlineReps
        )
        if (draftStore.setTypeByLogId[logId] ?? .working) == .timed {
            timeSetTimer.applyStepperSeconds(draftStore.repsByLogId[logId] ?? 0, logId: logId)
        }
    }

    private func adjustUnilateralWeight(logId: UUID, side: ExerciseSide, delta: Double) {
        InlineSetDraftMutations.adjustUnilateralWeight(
            store: draftStore,
            logId: logId,
            side: side,
            delta: delta,
            unit: userPreferences.weightDisplayUnit,
            formatWeight: formattedInlineWeight,
            allowsNegative: allowsNegativeUnilateralLoad(logId: logId, side: side)
        )
    }

    private func allowsNegativeUnilateralLoad(logId: UUID, side: ExerciseSide) -> Bool {
        if draftStore.bodyweightModeLogIds.contains(logId) { return true }
        let current = side == .left
            ? (draftStore.leftWeightByLogId[logId] ?? 0)
            : (draftStore.rightWeightByLogId[logId] ?? 0)
        if current < 0 { return true }
        guard let log = currentVM.currentSession?.exerciseLogs.first(where: { $0.id == logId }) else {
            return false
        }
        return shouldSuggestBodyweightMode(for: log) || upcomingSetAllowsAssistedSide(log, side: side)
    }

    private func upcomingSetAllowsAssistedSide(_ log: ExerciseLog, side: ExerciseSide) -> Bool {
        if let template = log.prefilledSetForUpcomingLog() {
            return sideHasAssistedLoad(template, side: side)
        }
        if let prior = matchingPriorPrefillSet(for: log) {
            return sideHasAssistedLoad(prior, side: side)
        }
        if let last = log.loggedSets.last {
            return sideHasAssistedLoad(last, side: side)
        }
        return false
    }

    private func sideHasAssistedLoad(_ set: LoggedSet, side: ExerciseSide) -> Bool {
        if let entry = set.unilateral {
            return side == .left ? entry.leftWeight < 0 : entry.rightWeight < 0
        }
        return set.weight < 0
    }

    private func clampUnilateralDisplayWeight(_ value: Double, logId: UUID, log: ExerciseLog, side: ExerciseSide) -> Double {
        if allowsNegativeUnilateralLoad(logId: logId, side: side) {
            return clampSignedNetDisplayForUser(value)
        }
        return clampDisplayWeightForUser(value)
    }

    private func adjustUnilateralReps(logId: UUID, side: ExerciseSide, delta: Int) {
        InlineSetDraftMutations.adjustUnilateralReps(
            store: draftStore,
            logId: logId,
            side: side,
            delta: delta,
            formatReps: formattedInlineReps
        )
    }

    private func formattedInlineReps(_ value: Int) -> String {
        value == 0 ? "" : "\(value)"
    }

    private func parseInlineDouble(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Double(trimmed)
    }

    private func parseInlineInt(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Int(trimmed)
    }

    private func seedInlineText(for logId: UUID) {
        draftStore.weightTextByLogId[logId] = formattedInlineWeight(draftStore.weightByLogId[logId] ?? 0)
        draftStore.repsTextByLogId[logId] = formattedInlineReps(draftStore.repsByLogId[logId] ?? 0)
        draftStore.bodyweightAddedTextByLogId[logId] = formattedInlineWeight(draftStore.bodyweightAddedByLogId[logId] ?? 0)
        draftStore.bodyweightAssistedTextByLogId[logId] = formattedInlineWeight(draftStore.bodyweightAssistedByLogId[logId] ?? 0)
    }

    private func inlineWeightTextBinding(logId: UUID) -> Binding<String> {
        Binding(
            get: { draftStore.weightTextByLogId[logId] ?? "" },
            set: { raw in
                draftStore.weightTextByLogId[logId] = raw
                if let value = parseInlineDouble(raw) {
                    draftStore.weightByLogId[logId] = clampDisplayWeightForUser(value)
                } else if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    draftStore.weightByLogId[logId] = 0
                }
            }
        )
    }

    private func resetTimeSetTimerForExerciseSwitch(expandedIndex: Int?) {
        let nextLogId: UUID? = {
            guard let expandedIndex,
                  let logs = currentVM.currentSession?.exerciseLogs,
                  logs.indices.contains(expandedIndex)
            else { return nil }
            return logs[expandedIndex].id
        }()
        timeSetTimer.resetIfSwitching(to: nextLogId)
    }

    private func applyTimedHoldSecondsIfNeeded(logId: UUID) {
        guard (draftStore.setTypeByLogId[logId] ?? .working) == .timed else { return }
        guard timeSetTimer.owns(logId) else { return }
        let seconds = timeSetTimer.loggedSeconds(
            at: Date(),
            manualDraftSeconds: draftStore.repsByLogId[logId] ?? 0
        )
        guard seconds > 0 else { return }
        draftStore.repsByLogId[logId] = seconds
        draftStore.repsTextByLogId[logId] = formattedInlineReps(seconds)
    }

    @ViewBuilder
    private func inlineRepsOrTimedHoldControl(
        logId: UUID,
        repsTextBinding: Binding<String>,
        fieldPadding: EdgeInsets,
        minWidth: CGFloat,
        showsRepsCaption: Bool
    ) -> some View {
        let isTimed = (draftStore.setTypeByLogId[logId] ?? .working) == .timed
        if isTimed, timeSetTimer.isManualEditing, timeSetTimer.logId == logId || timeSetTimer.logId == nil {
            TextField("Sec", text: repsTextBinding)
                .keyboardType(.numberPad)
                .focused($numericFieldFocus, equals: .inlineReps(logId))
                .multilineTextAlignment(.center)
                .carbideTabularNumericPill()
                .frame(minWidth: minWidth, minHeight: 36)
                .padding(fieldPadding)
                .background(FitlogPalette.subtleFill)
                .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                .accessibilityLabel("Hold seconds")
                .inlineNumericPillHitTarget {
                    numericFieldFocus = .inlineReps(logId)
                }
        } else if isTimed {
            IsolatedInlineTimeSetTimerButton(
                snapshot: timeSetTimer.logId == logId || timeSetTimer.logId == nil
                    ? timeSetTimer.snapshot()
                    : InlineTimeSetTimerSnapshot(accumulatedSeconds: 0, runningSince: nil),
                onToggle: {
                    timeSetTimer.toggle(at: Date(), logId: logId)
                },
                onEditSeconds: {
                    let now = Date()
                    timeSetTimer.beginManualEditing(at: now)
                    let seconds = timeSetTimer.manualEditSeconds(
                        at: now,
                        logId: logId,
                        draftSeconds: draftStore.repsByLogId[logId] ?? 0
                    )
                    timeSetTimer.applyManualSeconds(seconds, logId: logId)
                    draftStore.repsByLogId[logId] = seconds
                    draftStore.repsTextByLogId[logId] = formattedInlineReps(seconds)
                    numericFieldFocus = .inlineReps(logId)
                }
            )
        } else {
            TextField("Reps", text: repsTextBinding)
                .keyboardType(.numberPad)
                .focused($numericFieldFocus, equals: .inlineReps(logId))
                .multilineTextAlignment(.center)
                .carbideTabularNumericPill()
                .frame(minWidth: minWidth, minHeight: 36)
                .padding(fieldPadding)
                .background(FitlogPalette.subtleFill)
                .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                .accessibilityLabel("Reps")
                .inlineNumericPillHitTarget {
                    numericFieldFocus = .inlineReps(logId)
                }
            if showsRepsCaption {
                Text("reps")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
        }
    }

    private func inlineRepsTextBinding(logId: UUID) -> Binding<String> {
        Binding(
            get: { draftStore.repsTextByLogId[logId] ?? "" },
            set: { raw in
                draftStore.repsTextByLogId[logId] = raw
                if let value = parseInlineInt(raw) {
                    let cap = InlineSetStepperMath.maxCount(for: draftStore.setTypeByLogId[logId] ?? .working)
                    draftStore.repsByLogId[logId] = min(cap, max(0, value))
                    if (draftStore.setTypeByLogId[logId] ?? .working) == .timed {
                        timeSetTimer.applyManualSeconds(draftStore.repsByLogId[logId] ?? 0, logId: logId)
                    }
                } else if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    draftStore.repsByLogId[logId] = 0
                }
            }
        )
    }

    private func inlineBodyweightAddedTextBinding(logId: UUID, unit: WeightDisplayUnit) -> Binding<String> {
        Binding(
            get: { draftStore.bodyweightAddedTextByLogId[logId] ?? "" },
            set: { raw in
                draftStore.bodyweightAddedTextByLogId[logId] = raw
                if let value = parseInlineDouble(raw) {
                    draftStore.bodyweightAddedByLogId[logId] = WeightStoreConversion.clampNonNegativeDisplay(value, unit: unit)
                } else if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    draftStore.bodyweightAddedByLogId[logId] = 0
                }
            }
        )
    }

    private func inlineBodyweightAssistedTextBinding(logId: UUID, unit: WeightDisplayUnit) -> Binding<String> {
        Binding(
            get: { draftStore.bodyweightAssistedTextByLogId[logId] ?? "" },
            set: { raw in
                draftStore.bodyweightAssistedTextByLogId[logId] = raw
                if let value = parseInlineDouble(raw) {
                    draftStore.bodyweightAssistedByLogId[logId] = WeightStoreConversion.clampNonNegativeDisplay(value, unit: unit)
                } else if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    draftStore.bodyweightAssistedByLogId[logId] = 0
                }
            }
        )
    }

    private func matchingPriorPrefillSet(for exerciseLog: ExerciseLog) -> LoggedSet? {
        let exerciseIndex = currentVM.currentSession?.exerciseLogs.firstIndex(where: { $0.id == exerciseLog.id }) ?? 0
        return InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: exerciseLog.loggedSets.count,
            priorSessionSets: previousSessionSets(for: exerciseLog, exerciseIndex: exerciseIndex),
            currentSets: exerciseLog.loggedSets,
            upcomingSetType: draftStore.setTypeByLogId[exerciseLog.id] ?? .working
        )
    }

    private func prefillInlineWeightReps(for exerciseLog: ExerciseLog) -> (weight: Double, reps: Int) {
        let unit = userPreferences.weightDisplayUnit
        if let template = exerciseLog.prefilledSetForUpcomingLog() {
            let w = WeightStoreConversion.displayValue(storedPounds: template.weight, unit: unit)
            return (clampDisplayWeightForUser(w), template.reps)
        }
        if let prior = matchingPriorPrefillSet(for: exerciseLog) {
            let w = WeightStoreConversion.displayValue(storedPounds: prior.weight, unit: unit)
            return (clampDisplayWeightForUser(w), prior.reps)
        }
        if let last = lastLoggedSetForInlinePrefill(for: exerciseLog) {
            let w = WeightStoreConversion.displayValue(storedPounds: last.weight, unit: unit)
            return (clampDisplayWeightForUser(w), last.reps)
        }
        return (0, 0)
    }

    /// Last in-session row that can seed the upcoming inline draft.
    /// Working drafts skip warm-ups so a Coach ramp cannot become the next working load
    /// when there is no repeat template and no prior session.
    private func lastLoggedSetForInlinePrefill(for log: ExerciseLog) -> LoggedSet? {
        let upcomingType = draftStore.setTypeByLogId[log.id] ?? .working
        if upcomingType == .warmup {
            return log.loggedSets.last(where: { $0.setType == .warmup })
        }
        return log.loggedSets.last(where: { $0.setType != .warmup })
    }

    private func suggestedRestSecondsForNextSet(exerciseLog: ExerciseLog, exerciseIndex: Int) -> Int {
        if let template = exerciseLog.prefilledSetForUpcomingLog() {
            return template.restTime
        }
        if let last = exerciseLog.loggedSets.last {
            return last.restTime
        }
        guard let targetExerciseId = exerciseLog.workoutExercise.exerciseId
            ?? exerciseLog.workoutExercise.snapshot?.exerciseId else { return exerciseLog.workoutExercise.defaultRestTime }
        var latestSet: LoggedSet?
        for pastSession in dataVM.completedSessions {
            for log in pastSession.exerciseLogs
                where log.workoutExercise.exerciseId == targetExerciseId
                || log.workoutExercise.snapshot?.exerciseId == targetExerciseId {
                for set in log.loggedSets {
                    if let existing = latestSet {
                        if set.timestamp > existing.timestamp { latestSet = set }
                    } else {
                        latestSet = set
                    }
                }
            }
        }
        if let recent = latestSet {
            return recent.restTime
        }
        if let override = exerciseLog.sessionRestOverrideSeconds {
            return override
        }
        return exerciseLog.workoutExercise.defaultRestTime
    }

    private func supersetRestAppliesAfterThisSet(exerciseIndex: Int) -> Bool {
        guard let session = currentVM.currentSession,
              exerciseIndex < session.exerciseLogs.count
        else { return true }
        return SupersetPairing.isLastMember(session.exerciseLogs[exerciseIndex], in: session)
    }

    private func inlineConfiguration(for exerciseLog: ExerciseLog) -> [String: String] {
        ExerciseSetupResolver.values(
            setIndex: exerciseLog.loggedSets.count,
            recommendedConfigBySet: exerciseLog.workoutExercise.recommendedConfigBySet,
            lastLoggedConfiguration: exerciseLog.prefilledSetForUpcomingLog()?.configuration
            ?? exerciseLog.loggedSets.last?.configuration,
            draft: draftStore.configurationByLogId[exerciseLog.id] ?? [:]
        )
    }

    private func inlineQuickLog(exerciseIndex: Int, logId: UUID) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              exerciseIndex < logs.count,
              logs[exerciseIndex].id == logId
        else { return }
        applyTimedHoldSecondsIfNeeded(logId: logId)
        applyInlinePrevFallbackIfNeeded(exerciseIndex: exerciseIndex, logId: logId)
        let exerciseLog = logs[exerciseIndex]
        let isUnilateral = UnilateralLogging.isUnilateral(log: exerciseLog, exercises: dataVM.globalExercises)
        let r = isUnilateral
            ? max(draftStore.leftRepsByLogId[logId] ?? 0, draftStore.rightRepsByLogId[logId] ?? 0)
            : (draftStore.repsByLogId[logId] ?? 0)
        guard r > 0 else { return }

        let restBase = suggestedRestSecondsForNextSet(exerciseLog: exerciseLog, exerciseIndex: exerciseIndex)
        let effectiveRest = supersetRestAppliesAfterThisSet(exerciseIndex: exerciseIndex) ? restBase : 0

        let unit = userPreferences.weightDisplayUnit
        let wDisplay = inlineNetDisplayWeight(for: logId)
        let stored = WeightStoreConversion.storedPounds(
            displayValue: wDisplay,
            unit: unit
        )
        let rpeVal: Double? = draftStore.rpeByLogId[logId]
        let chosenType = draftStore.setTypeByLogId[logId] ?? .working
        let bodyweightMode = draftStore.bodyweightModeLogIds.contains(logId)
        let unitLabel = unit.shortLabel
        let exerciseName = dataVM.displayName(for: exerciseLog.workoutExercise)
        if chosenType == .dropSet, !exerciseLog.loggedSets.isEmpty {
            let lastIndex = exerciseLog.loggedSets.count - 1
            let previousSet = exerciseLog.loggedSets[lastIndex]
            let previousCount = exerciseLog.loggedSets.count
            let dropEntry = isUnilateral ? currentUnilateralDraft(logId: logId) : nil
            let didAppend = currentVM.appendDropSegment(
                exerciseIndex: exerciseIndex,
                setIndex: lastIndex,
                weight: dropEntry?.representativeWeight ?? stored,
                reps: dropEntry?.representativeReps ?? r
            )
            guard didAppend else { return }
            syncInlineDraftAfterLog(for: logId, exerciseIndex: exerciseIndex)
            triggerHighlightForLastSet(exerciseIndex: exerciseIndex)
            presentLoggedSetUndoIfPossible(
                exerciseIndex: exerciseIndex,
                previousSetCount: previousCount,
                previousSet: previousSet
            )
            inlineLogSuccessTick += 1
            announceInlineLogSuccess(
                exerciseName: exerciseName,
                bodyweightMode: bodyweightMode,
                displayWeight: wDisplay,
                reps: r,
                unitLabel: unitLabel,
                isDropSegment: true
            )
            draftStore.setTypeByLogId[logId] = .working
            draftStore.explicitSetTypeLogIds.remove(logId)
            timeSetTimer.reset()
            return
        }

        let resolvedSetType: ExerciseSetType = chosenType == .dropSet ? .working : chosenType
        let templateDrops = repeatTemplateDropSegments(
            for: exerciseLog,
            loggedWeight: stored,
            loggedReps: r,
            chosenType: chosenType
        )

        let unilateralEntry: UnilateralSetEntry? = isUnilateral
            ? currentUnilateralDraft(logId: logId)
            : nil
        let previousSetCount = exerciseLog.loggedSets.count
        let previousWorkingSetCount = exerciseLog.workingSetCount
        let roundSnapshot = currentRoundSnapshot()
        let didLog = currentVM.logSet(
            exerciseIndex: exerciseIndex,
            weight: stored,
            reps: r,
            restTime: effectiveRest,
            setType: resolvedSetType,
            configuration: inlineConfiguration(for: exerciseLog),
            dropSegments: templateDrops,
            rpe: rpeVal,
            unilateral: unilateralEntry
        )
        guard didLog else { return }
        presentLoggedSetUndoIfPossible(
            exerciseIndex: exerciseIndex,
            previousSetCount: previousSetCount,
            roundSnapshot: roundSnapshot
        )
        if resolvedSetType != .warmup {
            applyAutoAdvanceAfterLogging(
                exerciseIndex: exerciseIndex,
                previousWorkingSetCount: previousWorkingSetCount
            )
        }
        // Warm-up, AMRAP, failure and timed are exceptions, not defaults: the chip returns to
        // Work so the next quick-log does not silently repeat the exception.
        draftStore.setTypeByLogId[logId] = .working
        draftStore.explicitSetTypeLogIds.remove(logId)
        timeSetTimer.reset()
        syncInlineDraftAfterLog(for: logId, exerciseIndex: exerciseIndex)
        triggerHighlightForLastSet(exerciseIndex: exerciseIndex)
        inlineLogSuccessTick += 1
        announceInlineLogSuccess(
            exerciseName: exerciseName,
            bodyweightMode: bodyweightMode,
            displayWeight: wDisplay,
            reps: r,
            unitLabel: unitLabel,
            isDropSegment: false
        )
    }

    private func announceInlineLogSuccess(
        exerciseName: String,
        bodyweightMode: Bool,
        displayWeight: Double,
        reps: Int,
        unitLabel: String,
        isDropSegment: Bool
    ) {
        let message = InlineLogSetAccessibility.loggedSetAnnouncement(
            exerciseName: exerciseName,
            bodyweightMode: bodyweightMode,
            displayWeight: displayWeight,
            reps: reps,
            unitLabel: unitLabel,
            isDropSegment: isDropSegment
        )
        AccessibilityNotification.Announcement(message).post()
    }

    private func syncInlineDraftAfterLog(for logId: UUID, exerciseIndex: Int) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              exerciseIndex < logs.count,
              logs[exerciseIndex].id == logId
        else { return }
        let log = logs[exerciseIndex]
        if let template = log.prefilledSetForUpcomingLog() {
            applyRepeatTemplateToInlineDraft(template, log: log)
        } else if let prior = matchingPriorPrefillSet(for: log) {
            applyLoggedSetToInlineDraft(prior, logId: logId)
            seedInlineText(for: logId)
        } else if let last = log.loggedSets.last {
            applyLoggedSetToInlineDraft(last, logId: logId)
            seedInlineText(for: logId)
        } else {
            let (weight, reps) = prefillInlineWeightReps(for: log)
            draftStore.repsByLogId[logId] = reps
            if draftStore.bodyweightModeLogIds.contains(logId) {
                draftStore.bodyweightAddedByLogId[logId] = weight
                draftStore.bodyweightAssistedByLogId[logId] = 0
                draftStore.weightByLogId[logId] = 0
            } else {
                draftStore.weightByLogId[logId] = weight
            }
            seedInlineText(for: logId)
            if UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises) {
                mirrorSharedLoadOntoUnilateralDraft(logId: logId)
            }
        }
    }

    private func resyncInlineDraftAfterSetCountChange(exerciseIndex: Int) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              logs.indices.contains(exerciseIndex)
        else { return }
        syncInlineDraftAfterLog(for: logs[exerciseIndex].id, exerciseIndex: exerciseIndex)
    }

    /// Realigns the upcoming draft with Prev after a warm-up / working switch.
    /// Leaves the draft alone when there is no matching previous-session set, and
    /// does not reapply a repeat template that would overwrite the chosen type.
    private func resyncInlineDraftAfterSetTypeChange(logId: UUID) {
        guard let log = currentVM.currentSession?.exerciseLogs.first(where: { $0.id == logId })
        else { return }
        if log.prefilledSetForUpcomingLog() != nil {
            return
        }
        guard let prior = matchingPriorPrefillSet(for: log) else { return }
        applyLoggedSetToInlineDraft(prior, logId: logId)
        seedInlineText(for: logId)
    }

    /// Applies the next repeat template, including bodyweight mode, RPE, and setup.
    private func applyRepeatTemplateToInlineDraft(_ template: LoggedSet, log: ExerciseLog) {
        let logId = log.id
        let unit = userPreferences.weightDisplayUnit
        let net = WeightStoreConversion.displayValue(storedPounds: template.weight, unit: unit)
        let netClamped = clampSignedNetDisplayForUser(net)
        let wantsBodyweight = netClamped <= 0 && (shouldSuggestBodyweightMode(for: log) || netClamped < 0)
        if wantsBodyweight {
            draftStore.bodyweightModeLogIds.insert(logId)
            draftStore.bodyweightAddedByLogId[logId] = 0
            draftStore.bodyweightAssistedByLogId[logId] = netClamped < 0
                ? WeightStoreConversion.clampNonNegativeDisplay(-netClamped, unit: unit)
                : 0
            draftStore.weightByLogId[logId] = 0
        } else {
            draftStore.bodyweightModeLogIds.remove(logId)
            draftStore.bodyweightAddedByLogId.removeValue(forKey: logId)
            draftStore.bodyweightAssistedByLogId.removeValue(forKey: logId)
            draftStore.weightByLogId[logId] = WeightStoreConversion.clampNonNegativeDisplay(netClamped, unit: unit)
        }
        draftStore.repsByLogId[logId] = template.reps
        if let entry = template.unilateral {
            applyUnilateralEntryToDraft(entry, logId: logId)
        } else if UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises) {
            mirrorSharedLoadOntoUnilateralDraft(logId: logId)
        }
        let draftType: ExerciseSetType = template.setType == .dropSet ? .working : template.setType
        draftStore.setTypeByLogId[logId] = draftType
        if draftType != .working {
            draftStore.explicitSetTypeLogIds.insert(logId)
        } else {
            draftStore.explicitSetTypeLogIds.remove(logId)
        }
        if template.configuration.isEmpty {
            draftStore.configurationByLogId.removeValue(forKey: logId)
        } else {
            draftStore.configurationByLogId[logId] = template.configuration
        }
        if let rpe = template.rpe {
            draftStore.rpeByLogId[logId] = rpe
            draftStore.rpeExpandedLogIds.insert(logId)
        } else {
            draftStore.rpeByLogId.removeValue(forKey: logId)
            draftStore.rpeExpandedLogIds.remove(logId)
        }
        seedInlineText(for: logId)
    }

    /// Keeps copied drop segments when the user logs the prefilled top set unchanged.
    /// An explicit warmup, AMRAP, failure, or timed choice is kept, and those sets do not take the copied drops.
    private func repeatTemplateDropSegments(
        for log: ExerciseLog,
        loggedWeight: Double,
        loggedReps: Int,
        chosenType: ExerciseSetType
    ) -> [DropSetSegment] {
        guard chosenType == .working || chosenType == .dropSet,
              let template = log.prefilledSetForUpcomingLog(),
              !template.dropSegments.isEmpty,
              loggedReps == template.reps,
              abs(loggedWeight - template.weight) < 0.05
        else { return [] }
        return template.dropSegments
    }

    /// Prefills the inline draft from a previous-session set.
    private func prefillInlineDraft(from set: LoggedSet, logId: UUID) {
        applyLoggedSetToInlineDraft(set, logId: logId)
        seedInlineText(for: logId)
    }

    private func applyLoggedSetToInlineDraft(_ set: LoggedSet, logId: UUID) {
        let unit = userPreferences.weightDisplayUnit
        let netDisplay = WeightStoreConversion.displayValue(storedPounds: set.weight, unit: unit)
        let clampedNet = clampSignedNetDisplayForUser(netDisplay)
        let log = currentVM.currentSession?.exerciseLogs.first(where: { $0.id == logId })
        if let entry = set.unilateral {
            applyUnilateralEntryToDraft(entry, logId: logId)
        } else if let log, UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises) {
            let display = clampSignedNetDisplayForUser(netDisplay)
            draftStore.leftWeightByLogId[logId] = display
            draftStore.rightWeightByLogId[logId] = display
            draftStore.leftRepsByLogId[logId] = set.reps
            draftStore.rightRepsByLogId[logId] = set.reps
            draftStore.leftWeightTextByLogId[logId] = formattedInlineWeight(display)
            draftStore.rightWeightTextByLogId[logId] = formattedInlineWeight(display)
            draftStore.leftRepsTextByLogId[logId] = formattedInlineReps(set.reps)
            draftStore.rightRepsTextByLogId[logId] = formattedInlineReps(set.reps)
        }
        let wantsBodyweight = draftStore.bodyweightModeLogIds.contains(logId)
            || clampedNet < 0
            || (clampedNet <= 0 && (log.map(shouldSuggestBodyweightMode(for:)) ?? false))
        if wantsBodyweight {
            draftStore.bodyweightModeLogIds.insert(logId)
            if clampedNet >= 0 {
                draftStore.bodyweightAddedByLogId[logId] = WeightStoreConversion.clampNonNegativeDisplay(clampedNet, unit: unit)
                draftStore.bodyweightAssistedByLogId[logId] = 0
            } else {
                draftStore.bodyweightAddedByLogId[logId] = 0
                draftStore.bodyweightAssistedByLogId[logId] = WeightStoreConversion.clampNonNegativeDisplay(-clampedNet, unit: unit)
            }
            draftStore.weightByLogId[logId] = WeightStoreConversion.clampNonNegativeDisplay(max(0, clampedNet), unit: unit)
        } else {
            draftStore.bodyweightModeLogIds.remove(logId)
            draftStore.bodyweightAddedByLogId.removeValue(forKey: logId)
            draftStore.bodyweightAssistedByLogId.removeValue(forKey: logId)
            draftStore.weightByLogId[logId] = clampDisplayWeightForUser(netDisplay)
        }
        draftStore.repsByLogId[logId] = set.reps
    }

    private func toggleUnilateral(for log: ExerciseLog, exerciseIndex: Int) {
        let currentlyOn = UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises)
        currentVM.setUnilateral(exerciseIndex: exerciseIndex, enabled: !currentlyOn)
        if let exerciseId = log.workoutExercise.exerciseId,
           var exercise = dataVM.globalExercises.first(where: { $0.id == exerciseId }) {
            exercise.isUnilateral = !currentlyOn
            dataVM.updateExercise(exercise)
        }
        if !currentlyOn {
            seedUnilateralDraftIfNeeded(log: log)
        }
    }

    private func seedUnilateralDraftIfNeeded(log: ExerciseLog) {
        let logId = log.id
        if draftStore.leftRepsByLogId[logId] == nil {
            if let entry = log.prefilledSetForUpcomingLog()?.unilateral
                ?? matchingPriorPrefillSet(for: log)?.unilateral
                ?? log.loggedSets.last?.unilateral {
                applyUnilateralEntryToDraft(entry, logId: logId)
            } else {
                mirrorSharedLoadOntoUnilateralDraft(logId: logId)
            }
        }
        draftStore.leftWeightTextByLogId[logId] = formattedInlineWeight(draftStore.leftWeightByLogId[logId] ?? 0)
        draftStore.rightWeightTextByLogId[logId] = formattedInlineWeight(draftStore.rightWeightByLogId[logId] ?? 0)
        draftStore.leftRepsTextByLogId[logId] = formattedInlineReps(draftStore.leftRepsByLogId[logId] ?? 0)
        draftStore.rightRepsTextByLogId[logId] = formattedInlineReps(draftStore.rightRepsByLogId[logId] ?? 0)
    }

    private func mirrorSharedLoadOntoUnilateralDraft(logId: UUID) {
        let weight = draftStore.bodyweightModeLogIds.contains(logId)
            ? inlineNetDisplayWeight(for: logId)
            : (draftStore.weightByLogId[logId] ?? 0)
        let reps = draftStore.repsByLogId[logId] ?? 0
        draftStore.leftWeightByLogId[logId] = weight
        draftStore.rightWeightByLogId[logId] = weight
        draftStore.leftRepsByLogId[logId] = reps
        draftStore.rightRepsByLogId[logId] = reps
        draftStore.leftWeightTextByLogId[logId] = formattedInlineWeight(weight)
        draftStore.rightWeightTextByLogId[logId] = formattedInlineWeight(weight)
        draftStore.leftRepsTextByLogId[logId] = formattedInlineReps(reps)
        draftStore.rightRepsTextByLogId[logId] = formattedInlineReps(reps)
    }

    private func applyUnilateralEntryToDraft(_ entry: UnilateralSetEntry, logId: UUID) {
        let unit = userPreferences.weightDisplayUnit
        draftStore.leftWeightByLogId[logId] = WeightStoreConversion.displayValue(storedPounds: entry.leftWeight, unit: unit)
        draftStore.rightWeightByLogId[logId] = WeightStoreConversion.displayValue(storedPounds: entry.rightWeight, unit: unit)
        draftStore.leftRepsByLogId[logId] = entry.leftReps
        draftStore.rightRepsByLogId[logId] = entry.rightReps
        draftStore.leftWeightTextByLogId[logId] = formattedInlineWeight(draftStore.leftWeightByLogId[logId] ?? 0)
        draftStore.rightWeightTextByLogId[logId] = formattedInlineWeight(draftStore.rightWeightByLogId[logId] ?? 0)
        draftStore.leftRepsTextByLogId[logId] = formattedInlineReps(entry.leftReps)
        draftStore.rightRepsTextByLogId[logId] = formattedInlineReps(entry.rightReps)
    }

    private func currentUnilateralDraft(logId: UUID) -> UnilateralSetEntry {
        let unit = userPreferences.weightDisplayUnit
        return UnilateralSetEntry(
            leftWeight: WeightStoreConversion.storedPounds(
                displayValue: draftStore.leftWeightByLogId[logId] ?? 0,
                unit: unit
            ),
            leftReps: draftStore.leftRepsByLogId[logId] ?? 0,
            rightWeight: WeightStoreConversion.storedPounds(
                displayValue: draftStore.rightWeightByLogId[logId] ?? 0,
                unit: unit
            ),
            rightReps: draftStore.rightRepsByLogId[logId] ?? 0
        )
    }

    @ViewBuilder
    private func unilateralInlineEntryRow(
        exerciseIndex: Int,
        log: ExerciseLog,
        logId: UUID,
        unit: WeightDisplayUnit,
        unitLabel: String
    ) -> some View {
        let canLog = canCompleteInlineSet(exerciseIndex: exerciseIndex, log: log, logId: logId)
        let usedPrev = !((draftStore.leftRepsByLogId[logId] ?? 0) > 0 || (draftStore.rightRepsByLogId[logId] ?? 0) > 0) && canLog
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                upcomingSetIndexLabel(for: log)
                InlineSetTypeBadge(
                    selection: inlineSetTypeBinding(logId: logId),
                    dropSetEnabled: !log.loggedSets.isEmpty,
                    setNumber: log.loggedSets.count + 1
                )
                upcomingPreviousSetCell(
                    exerciseIndex: exerciseIndex,
                    log: log,
                    logId: logId,
                    unit: unit
                )
                Spacer(minLength: 0)
                inlineEffortColumn(logId: logId)
                Button {
                    fitlogDismissKeyboard()
                    numericFieldFocus = nil
                    inlineQuickLog(exerciseIndex: exerciseIndex, logId: logId)
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(FitlogPalette.emerald)
                        .carbideTapTarget()
                }
                .buttonStyle(.plain)
                .disabled(!canLog)
                .accessibilityLabel("Log left and right set for \(dataVM.displayName(for: log.workoutExercise))")
                .accessibilityHint(
                    InlineSetLoggingAccessibility.completeHint(
                        canComplete: canLog,
                        usedPreviousFallback: usedPrev
                    )
                )
                .accessibilityIdentifier(FitLogA11yID.inlineCompleteSet)
            }
            UnilateralSetEntryFields(
                unitLabel: unitLabel,
                leftWeightText: Binding(
                    get: { draftStore.leftWeightTextByLogId[logId] ?? "" },
                    set: { draftStore.leftWeightTextByLogId[logId] = $0 }
                ),
                leftRepsText: Binding(
                    get: { draftStore.leftRepsTextByLogId[logId] ?? "" },
                    set: { draftStore.leftRepsTextByLogId[logId] = $0 }
                ),
                rightWeightText: Binding(
                    get: { draftStore.rightWeightTextByLogId[logId] ?? "" },
                    set: { draftStore.rightWeightTextByLogId[logId] = $0 }
                ),
                rightRepsText: Binding(
                    get: { draftStore.rightRepsTextByLogId[logId] ?? "" },
                    set: { draftStore.rightRepsTextByLogId[logId] = $0 }
                ),
                onLeftWeightChange: { raw in
                    if let value = parseInlineDouble(raw) {
                        draftStore.leftWeightByLogId[logId] = clampUnilateralDisplayWeight(
                            value,
                            logId: logId,
                            log: log,
                            side: .left
                        )
                    } else if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        draftStore.leftWeightByLogId[logId] = 0
                    }
                },
                onLeftRepsChange: { raw in
                    if let value = parseInlineInt(raw) {
                        draftStore.leftRepsByLogId[logId] = min(50, max(0, value))
                    } else if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        draftStore.leftRepsByLogId[logId] = 0
                    }
                },
                onRightWeightChange: { raw in
                    if let value = parseInlineDouble(raw) {
                        draftStore.rightWeightByLogId[logId] = clampUnilateralDisplayWeight(
                            value,
                            logId: logId,
                            log: log,
                            side: .right
                        )
                    } else if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        draftStore.rightWeightByLogId[logId] = 0
                    }
                },
                onRightRepsChange: { raw in
                    if let value = parseInlineInt(raw) {
                        draftStore.rightRepsByLogId[logId] = min(50, max(0, value))
                    } else if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        draftStore.rightRepsByLogId[logId] = 0
                    }
                },
                leftWarning: limitationSideWarning(for: log, side: .left),
                rightWarning: limitationSideWarning(for: log, side: .right),
                onFieldFocus: {
                    revealedStepperLogId = logId
                },
                onFocusedFieldChange: { field in
                    unilateralFocusedField = field
                    if let field {
                        unilateralLastSideByLogId[logId] = field.side
                        switch field {
                        case .leftWeight: numericFieldFocus = .inlineLeftWeight(logId)
                        case .leftReps: numericFieldFocus = .inlineLeftReps(logId)
                        case .rightWeight: numericFieldFocus = .inlineRightWeight(logId)
                        case .rightReps: numericFieldFocus = .inlineRightReps(logId)
                        }
                    } else {
                        clearUnilateralNumericFocusIfNeeded(logId: logId)
                    }
                },
                focusRequest: unilateralRequestedFocus(for: logId)
            )
            .simultaneousGesture(
                TapGesture().onEnded {
                    revealedStepperLogId = logId
                }
            )
            if showsInlineSteppers(for: logId) {
                let side = unilateralStepperSide(for: logId)
                Text(side.shortLabel)
                    .carbideCaption()
                    .fontWeight(.bold)
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityLabel("\(side.displayName) steppers")
                InlineSetStepperBar(
                    unit: unit,
                    displayWeight: side == .left
                        ? (draftStore.leftWeightByLogId[logId] ?? 0)
                        : (draftStore.rightWeightByLogId[logId] ?? 0),
                    reps: side == .left
                        ? (draftStore.leftRepsByLogId[logId] ?? 0)
                        : (draftStore.rightRepsByLogId[logId] ?? 0),
                    repsCaption: (draftStore.setTypeByLogId[logId] ?? .working) == .timed ? "seconds" : "reps",
                    identifierPrefix: "fitlog.workout.inline.\(side.rawValue)",
                    onAdjustWeight: { delta in
                        adjustUnilateralWeight(logId: logId, side: side, delta: delta)
                    },
                    onAdjustReps: { delta in
                        adjustUnilateralReps(logId: logId, side: side, delta: delta)
                    }
                )
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            revealedStepperLogId = logId
        }
        .onAppear {
            seedUnilateralDraftIfNeeded(log: log)
        }
    }


    private func isSupersetLoggingContext(exerciseIndex: Int) -> Bool {
        guard let session = currentVM.currentSession,
              exerciseIndex < session.exerciseLogs.count
        else { return false }
        let log = session.exerciseLogs[exerciseIndex]
        if SupersetPairing.members(containing: log, in: session).count >= 2 {
            return true
        }
        guard session.activeExerciseIds.count > 1,
              let id = log.workoutExercise.exerciseId
        else { return false }
        return session.activeExerciseIds.contains(id)
    }

    private func supersetInlineHint(exerciseIndex: Int) -> String {
        guard let session = currentVM.currentSession,
              exerciseIndex < session.exerciseLogs.count
        else { return "" }
        let log = session.exerciseLogs[exerciseIndex]
        guard SupersetPairing.members(containing: log, in: session).count >= 2 else { return "" }
        if SupersetPairing.isLastMember(log, in: session) {
            return "Superset: rest starts after this set."
        }
        return "Superset: no rest after this set — next exercise in the round."
    }

    @ViewBuilder
    private func exerciseCollapsedHeader(log: ExerciseLog, exerciseIndex: Int, isExpanded: Bool) -> some View {
        let rec = displayedRecommendedSets(for: log.workoutExercise)
        let done = log.workingSetCount
        let progress: Double = {
            guard rec > 0 else { return done == 0 ? 0 : 1 }
            return min(1, Double(done) / Double(rec))
        }()
        let exerciseName = dataVM.displayName(for: log.workoutExercise)

        HStack(alignment: .center, spacing: CarbideSpacing.sm) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: CarbideSpacing.xs) {
                    Button {
                        exerciseDetailPresentation = ActiveWorkoutExerciseDetailPresentation(
                            exercise: libraryExercise(for: log),
                            exerciseId: log.workoutExercise.exerciseId ?? libraryExercise(for: log)?.id,
                            workoutExerciseId: log.workoutExercise.id,
                            displayName: exerciseName
                        )
                    } label: {
                        HStack(spacing: CarbideSpacing.xxs) {
                            Text(exerciseName)
                                .carbideSectionHeader()
                                .foregroundStyle(FitlogPalette.primaryText)
                                .multilineTextAlignment(.leading)
                            Image(systemName: "chevron.right")
                                .carbideCaption()
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .accessibilityHidden(true)
                        }
                        .carbideTapTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(exerciseName), form guide and history")
                    .accessibilityHint("Opens form guide and history")
                    .accessibilityAddTraits(.isButton)
                    if let letter = supersetLetter(for: log) {
                        let accent = currentVM.currentSession.flatMap { SupersetAccent.color(for: log, in: $0) } ?? Color.blue
                        HStack(spacing: 3) {
                            Image(systemName: "link")
                                .font(.caption2.weight(.bold))
                            Text(letter)
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .frame(minHeight: 20)
                        .background(Capsule().fill(accent.gradient))
                        .accessibilityLabel(
                            "Superset \(letter), \(dataVM.displayName(for: log.workoutExercise)). Part of a round; rest comes after the last exercise."
                        )
                    }
                    focusedExerciseActionsBar(log: log, exerciseIndex: exerciseIndex)
                }
                if let cue = progressionTargetCue(for: log) {
                    ProgressionTargetCueView(cue: cue)
                } else if let target = planTargetText(for: log) {
                    Text(target)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Plan target, \(target)")
                }
                if log.workoutExercise.effectiveCardioPrescription == nil,
                   let hint = ReadinessDailyPlanTargets.activeIntensityHint(appliesToSession: todayOverlayApplies) {
                    Text(hint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(hint)
                }
                ProgressView(value: progress)
                    .tint(exerciseProgressTint(for: log))
            }
            Spacer(minLength: CarbideSpacing.xs)
            VStack(alignment: .trailing, spacing: CarbideSpacing.xxs) {
                let countStr = rec > 0 ? "\(done)/\(rec)" : "\(done)"
                Text(countStr)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, CarbideSpacing.xs)
                    .padding(.vertical, CarbideSpacing.xxs)
                    .background(Color.secondary.opacity(0.12))
                    .clipShape(Capsule())
                    .accessibilityLabel(
                        WorkoutSetProgressCopy.workSetProgressLabel(
                            done: done,
                            target: rec,
                            warmups: log.warmupSetCount
                        )
                    )
                if log.warmupSetCount > 0 {
                    Text(WorkoutSetProgressCopy.warmupMarker(count: log.warmupSetCount))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                statusDot(for: log)
            }
            if !isExpanded {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func focusedExerciseActionsBar(log: ExerciseLog, exerciseIndex: Int) -> some View {
        let warmupAvailability = warmupButtonAvailability(for: log)
        WorkoutExerciseActionsBar(
            exerciseName: dataVM.displayName(for: log.workoutExercise),
            canRepeatLastSet: !log.loggedSets.isEmpty,
            showsWarmupButton: warmupAvailability.shows,
            warmupEnabled: warmupAvailability.enabled,
            warmupDisabledHint: warmupAvailability.hint,
            showsSupersetButton: log.workoutExercise.exerciseId != nil,
            isPairedInSuperset: log.supersetTag != nil,
            onSwap: { presentSwapSheet(at: exerciseIndex) },
            onSkip: { requestSkipOrEarlyEnd(log: log, isSkip: true) },
            onRepeatLastSet: {
                let previousSetCount = log.loggedSets.count
                let roundSnapshot = currentRoundSnapshot()
                currentVM.repeatLastSet(exerciseIndex: exerciseIndex)
                syncInlineDraftAfterLog(for: log.id, exerciseIndex: exerciseIndex)
                triggerHighlightForLastSet(exerciseIndex: exerciseIndex)
                presentLoggedSetUndoIfPossible(
                    exerciseIndex: exerciseIndex,
                    previousSetCount: previousSetCount,
                    roundSnapshot: roundSnapshot
                )
            },
            onWarmup: {
                warmupCalculatorPresentation = WarmupCalculatorPresentationToken(exerciseIndex: exerciseIndex)
            },
            onOpenSuperset: {
                supersetPairingPresentation = SupersetPairingPresentationToken(exerciseIndex: exerciseIndex)
            },
            onOpenRest: {
                exerciseRestPresentation = ExerciseRestPresentation(exerciseIndex: exerciseIndex)
            },
            onExerciseOptions: {
                exerciseOptionsPresentation = ActiveWorkoutExerciseOptionsPresentation(exerciseIndex: exerciseIndex)
            }
        )
    }

    @ViewBuilder
    private func exerciseOptionsSheet(exerciseIndex: Int) -> some View {
        if let logs = currentVM.currentSession?.exerciseLogs,
           logs.indices.contains(exerciseIndex) {
            let log = logs[exerciseIndex]
            let slotId = currentVM.currentSession?.workout
                .templateSlotId(forWorkoutExerciseRow: log.workoutExercise.id)
            ActiveWorkoutExerciseOptionsSheet(
                exerciseName: dataVM.displayName(for: log.workoutExercise),
                isCompleted: isExerciseCompleted(log),
                isUnilateral: UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises),
                bodyweightMode: draftStore.bodyweightModeLogIds.contains(log.id),
                showsBodyweight: true,
                showsPlates: isBarbellExercise(log),
                showsPlanSlot: slotId != nil,
                showsEndSupersetRound: isSupersetRoundActive,
                showsFocus: log.workoutExercise.exerciseId != nil,
                onDone: { requestSkipOrEarlyEnd(log: log, isSkip: false) },
                onUndoDone: {
                    guard let exId = log.workoutExercise.exerciseId else { return }
                    currentVM.markExerciseNotCompleted(exerciseId: exId)
                },
                onRest: {
                    exerciseRestPresentation = ExerciseRestPresentation(exerciseIndex: exerciseIndex)
                },
                onToggleBodyweight: {
                    setInlineBodyweightMode(
                        logId: log.id,
                        enabled: !draftStore.bodyweightModeLogIds.contains(log.id)
                    )
                },
                onPlates: {
                    fitlogDismissKeyboard()
                    numericFieldFocus = nil
                    plateCalculatorInlinePick = PlateCalculatorInlinePick(logId: log.id)
                },
                onNotes: {
                    exerciseDetailMoreExpandedLogId = log.id
                },
                onFullLog: {
                    let bwMode = draftStore.bodyweightModeLogIds.contains(log.id)
                    fitlogDismissKeyboard()
                    numericFieldFocus = nil
                    logSetSheetSelection = LogSetSheetSelection(
                        exerciseIndex: exerciseIndex,
                        prefillDisplayWeight: bwMode ? inlineNetDisplayWeight(for: log.id) : draftStore.weightByLogId[log.id],
                        prefillReps: draftStore.repsByLogId[log.id],
                        prefillBodyweightMode: bwMode,
                        prefillUnilateral: {
                            guard UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises) else { return nil }
                            seedUnilateralDraftIfNeeded(log: log)
                            return currentUnilateralDraft(logId: log.id)
                        }()
                    )
                },
                onFocus: {
                    guard let exId = log.workoutExercise.exerciseId else { return }
                    currentVM.setPrimaryExercise(exerciseId: exId)
                },
                onToggleUnilateral: {
                    toggleUnilateral(for: log, exerciseIndex: exerciseIndex)
                },
                onChangePlanSlot: {
                    guard let slotId else { return }
                    resolveSlotSelection = ResolveSlotWE(
                        workoutExerciseId: log.workoutExercise.id,
                        templateSlotId: slotId,
                        isSwapExercise: true
                    )
                },
                onEndSupersetRound: { currentVM.endSupersetRound() },
                onRemove: {
                    removeExerciseAtListIndex(exerciseIndex, rowId: log.workoutExercise.id)
                }
            )
        }
    }

    private func setupFields(for log: ExerciseLog) -> [ExerciseSetupField] {
        ExerciseSetupResolver.fields(
            planFields: log.workoutExercise.configurationFields.filter {
                !RoutineSharingExportService.isImportedTargetField($0, in: log.workoutExercise)
            },
            libraryOptions: libraryExercise(for: log)?.configurationOptions ?? []
        )
    }

    @ViewBuilder
    private func setupPickerRow(log: ExerciseLog, exerciseIndex: Int) -> some View {
        let fields = setupFields(for: log)
        if !fields.isEmpty {
            WorkoutSetupPickerRow(
                fields: fields,
                values: inlineConfiguration(for: log),
                onSelect: { field, value in
                    var draft = draftStore.configurationByLogId[log.id] ?? [:]
                    if value.isEmpty {
                        draft[field] = ""
                    } else {
                        draft[field] = value
                    }
                    draftStore.configurationByLogId[log.id] = draft
                }
            )
        }
    }

    @ViewBuilder
    private func notesAndRestExpansionRow(log: ExerciseLog, exerciseIndex: Int) -> some View {
        let isExpanded = exerciseDetailMoreExpandedLogId == log.id
        let isCardio = CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: dataVM.globalExercises
        )
        let title = isCardio ? "Notes" : "Notes and rest"
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    exerciseDetailMoreExpandedLogId = isExpanded ? nil : log.id
                }
            } label: {
                HStack(spacing: CarbideSpacing.xs) {
                    Label(title, systemImage: "text.alignleft")
                        .font(.subheadline.weight(.medium))
                    Spacer(minLength: CarbideSpacing.xs)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityHint(isExpanded ? "Collapses \(title.lowercased())" : "Expands \(title.lowercased())")
            .accessibilityAddTraits(.isButton)

            if isExpanded {
                exerciseNotesAndRestSection(log: log, exerciseIndex: exerciseIndex, isCardio: isCardio)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func exerciseNotesAndRestSection(log: ExerciseLog, exerciseIndex: Int, isCardio: Bool) -> some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            TextField("Notes for this exercise", text: Binding(
                get: {
                    guard let logs = currentVM.currentSession?.exerciseLogs,
                          logs.indices.contains(exerciseIndex)
                    else { return "" }
                    return logs[exerciseIndex].notes
                },
                set: { newText in
                    guard let logs = currentVM.currentSession?.exerciseLogs,
                          logs.indices.contains(exerciseIndex)
                    else { return }
                    currentVM.setExerciseLogNotes(at: exerciseIndex, notes: newText)
                }
            ), axis: .vertical)
            .lineLimit(2...4)
            .textFieldStyle(.roundedBorder)
            .font(.subheadline)
            .textInputAutocapitalization(.sentences)

            Text("Use the microphone key on the keyboard to dictate notes.")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            if isCardio {
                Text("Between cardio segments, use the timer controls above. Rest between strength sets is unchanged.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                sessionRestOverrideEditor(exerciseIndex: exerciseIndex, log: log)
            }

            if !log.workoutExercise.recommendedConfigBySet.isEmpty {
                recommendedConfigurationRow(for: log.workoutExercise, includeListRowInsets: false)
            }
        }
        .padding(.vertical, CarbideSpacing.xxs)
    }

    @ViewBuilder
    private func exerciseRestSheet(exerciseIndex: Int) -> some View {
        NavigationStack {
            ScrollView {
                if let logs = currentVM.currentSession?.exerciseLogs,
                   logs.indices.contains(exerciseIndex) {
                    let log = logs[exerciseIndex]
                    let isCardio = CardioWorkoutExerciseHelpers.isCardioLoggingRow(
                        log.workoutExercise,
                        exercises: dataVM.globalExercises
                    )
                    exerciseNotesAndRestSection(
                        log: log,
                        exerciseIndex: exerciseIndex,
                        isCardio: isCardio
                    )
                    .padding(CarbideSpacing.screenHorizontalMargin)
                } else {
                    ContentUnavailableView(
                        "Exercise unavailable",
                        systemImage: "timer",
                        description: Text("This exercise is no longer in the current workout.")
                    )
                }
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Notes and rest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        exerciseRestPresentation = nil
                    } label: {
                        Text("Done")
                            .carbideTapTarget()
                    }
                    .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// Prescribed reps for a strength row. Cardio rows describe themselves through their
    /// prescription summary instead.
    private func repGoalText(for log: ExerciseLog) -> String? {
        guard !CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: dataVM.globalExercises
        ) else { return nil }
        let reps = log.workoutExercise.recommendedReps.trimmingCharacters(in: .whitespacesAndNewlines)
        return reps.isEmpty ? nil : reps
    }

    /// "Target 4 × 8-12" for the focused exercise header.
    private var todayOverlayApplies: Bool {
        ReadinessDailyPlanTargets.appliesToSession(
            origin: currentVM.currentSession?.sessionPlanOrigin,
            plannedWorkoutID: ReadinessDailyPlanTargets.plannedWorkoutID(from: dataVM.resolvedScheduleDay(for: Date()))
        )
    }

    private func displayedRecommendedSets(for exercise: WorkoutExercise) -> Int {
        ReadinessDailyPlanTargets.displayedSetCount(
            planned: exercise.recommendedSets,
            isCardio: exercise.effectiveCardioPrescription != nil,
            appliesToSession: todayOverlayApplies
        )
    }

    private func planTargetText(for log: ExerciseLog) -> String? {
        guard let reps = repGoalText(for: log) else { return nil }
        let planned = log.workoutExercise.recommendedSets
        let sets = displayedRecommendedSets(for: log.workoutExercise)
        guard planned > 0 else { return "Target \(reps) reps" }
        if sets != planned {
            return "\(planned) sets → \(sets) sets · \(reps)"
        }
        return "Target \(sets) × \(reps)"
    }

    private func progressionTargetCue(for log: ExerciseLog) -> ProgressionTargetCue? {
        let isCardio = CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: dataVM.globalExercises
        )
        let sibling = siblingSuggestion(for: log)
        let lastWorking = sibling.lastWorkingSets.first
        let lastPerformed = siblingComebackContext(for: log).days.flatMap { days in
            Calendar.current.date(byAdding: .day, value: -days, to: Date())
        }
        let lockProtection = ConsistencyLockRuntime.liveProgressionProtection(
            completedWorkouts: ConsistencyLockRuntime.completedWorkoutTimes(from: dataVM.completedSessions),
            lastPerformed: lastPerformed,
            now: Date(),
            calendar: .current
        )
        return ProgressionTargetCuePresentation.cue(
            recommendedSets: displayedRecommendedSets(for: log.workoutExercise),
            recommendedReps: log.workoutExercise.recommendedReps,
            suggestion: sibling.suggestion,
            lastWorkingWeightLb: sibling.chipLastWeightLb ?? lastWorking?.weight,
            lastWorkingReps: sibling.chipLastReps ?? lastWorking?.reps,
            unit: userPreferences.weightDisplayUnit,
            limitationMatch: limitationMatch(for: log),
            consistencyLockPaused: lockProtection.lockActive,
            isCardio: isCardio
        )
    }

    private func exerciseProgressTint(for log: ExerciseLog) -> Color {
        if isExerciseCompleted(log) { return FitlogPalette.success }
        if isPrimaryExercise(log) { return FitlogPalette.ice }
        if isExerciseActive(log) { return FitlogPalette.ice }
        if !log.loggedSets.isEmpty { return FitlogPalette.steel }
        return .secondary
    }

    private func currentLoadIncrementConfiguration() -> LoadIncrementConfiguration {
        UserDefaultsLoadIncrementStore().currentConfiguration()
    }

    private func libraryExercise(for log: ExerciseLog) -> Exercise? {
        if let snapshot = log.workoutExercise.snapshot {
            return dataVM.resolveExercise(for: snapshot)
        }
        if let exerciseId = log.workoutExercise.exerciseId {
            return dataVM.globalExercises.first { $0.id == exerciseId }
        }
        return nil
    }

    private func limitationMatch(
        for log: ExerciseLog,
        loggedSide: ExerciseSide? = nil
    ) -> LimitationMatch {
        let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log)
        return LimitationActiveLookup.match(
            exercise: exercise,
            displayName: dataVM.displayName(for: log.workoutExercise),
            limitations: trainingLimitationsModel.active,
            loggedSide: loggedSide,
            isUnilateral: UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises)
        )
    }

    private func limitationSideWarning(for log: ExerciseLog, side: ExerciseSide) -> String? {
        guard UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises) else { return nil }
        let match = limitationMatch(for: log, loggedSide: side)
        guard LimitationActiveLookup.isConstrained(match) else { return nil }
        guard let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log) else { return nil }
        let matched = LimitationExerciseMatcher.matchingLimitations(
            exercise: exercise,
            displayName: dataVM.displayName(for: log.workoutExercise),
            limitations: trainingLimitationsModel.active,
            loggedSide: side,
            isUnilateral: true
        )
        let titles = LimitationCopy.joinedFlaggedTitles(from: matched)
        return "\(side.displayName): \(LimitationCopy.matchesSavedLimitation) (\(titles))"
    }

    private func limitationOutcome(for log: ExerciseLog, recommendation: AdaptiveOverloadRecommendation) -> LimitationOverloadAdjuster.Outcome {
        let match = limitationMatch(for: log)
        let exerciseId = log.workoutExercise.exerciseId ?? log.workoutExercise.snapshot?.exerciseId
        let lastTop = exerciseId.flatMap {
            AdaptiveOverloadSessionLookup.latestUsableTopWeightLb(
                exerciseId: $0,
                completedSessions: dataVM.completedSessions,
                currentSession: currentVM.currentSession
            )
        } ?? recommendation.targetWeightLb
        let snapshot = exerciseId.flatMap {
            AdaptiveOverloadSessionLookup.recentSnapshots(
                exerciseId: $0,
                completedSessions: dataVM.completedSessions,
                currentSession: currentVM.currentSession
            ).first(where: { !$0.workingSets.isEmpty })
        }
        let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log)
        let matched: [TrainingLimitation]
        if let exercise {
            matched = LimitationExerciseMatcher.matchingLimitations(
                exercise: exercise,
                displayName: dataVM.displayName(for: log.workoutExercise),
                limitations: trainingLimitationsModel.active,
                isUnilateral: UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises)
            )
        } else {
            matched = []
        }
        let limitation = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: match,
            lastTopWeightLb: lastTop,
            lastReps: snapshot?.lastReps ?? recommendation.targetReps,
            lastSets: snapshot?.workingSets.count,
            displayUnit: userPreferences.weightDisplayUnit,
            exercise: exercise,
            incrementConfiguration: currentLoadIncrementConfiguration(),
            matchedLimitations: matched
        )
        let afterRamp: LimitationOverloadAdjuster.Outcome
        if LimitationActiveLookup.isConstrained(match) {
            afterRamp = limitation
        } else {
            let rampOutcome = EaseBackInOverloadAdjuster.apply(
                recommendation: limitation.recommendation,
                ramp: matchingEaseBackInRamp(for: log),
                lastTopWeightLb: lastTop,
                lastReps: snapshot?.lastReps ?? recommendation.targetReps,
                lastSets: snapshot?.workingSets.count,
                displayUnit: userPreferences.weightDisplayUnit,
                exercise: exercise,
                incrementConfiguration: currentLoadIncrementConfiguration()
            )
            if rampOutcome.notice != nil {
                afterRamp = LimitationOverloadAdjuster.Outcome(
                    recommendation: rampOutcome.recommendation,
                    notice: limitation.notice,
                    suppressBeatPrevious: rampOutcome.suppressBeatPrevious,
                    suppressIncreaseSuggestions: rampOutcome.suppressIncreaseSuggestions,
                    offerSwap: false
                )
            } else {
                afterRamp = limitation
            }
        }
        if CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: dataVM.globalExercises
        ) {
            return applyConservativePreset(
                to: afterRamp,
                log: log,
                lastTop: lastTop,
                lastReps: snapshot?.lastReps ?? recommendation.targetReps,
                lastSets: snapshot?.workingSets.count,
                exercise: exercise
            )
        }
        return applyRampIn(
            to: applyConservativePreset(
                to: afterRamp,
                log: log,
                lastTop: lastTop,
                lastReps: snapshot?.lastReps ?? recommendation.targetReps,
                lastSets: snapshot?.workingSets.count,
                exercise: exercise
            ),
            lastTop: lastTop,
            lastReps: snapshot?.lastReps ?? recommendation.targetReps,
            lastSets: snapshot?.workingSets.count,
            exercise: exercise
        )
    }

    private func applyRampIn(
        to outcome: LimitationOverloadAdjuster.Outcome,
        lastTop: Double,
        lastReps: Int,
        lastSets: Int?,
        exercise: Exercise?
    ) -> LimitationOverloadAdjuster.Outcome {
        let ramp = RampInOverloadAdjuster.apply(
            recommendation: outcome.recommendation,
            envelope: rampInModel.envelope,
            lastTopWeightLb: lastTop,
            lastReps: lastReps,
            lastSets: lastSets,
            displayUnit: userPreferences.weightDisplayUnit,
            exercise: exercise,
            incrementConfiguration: currentLoadIncrementConfiguration()
        )
        guard rampInModel.isActive else { return outcome }
        return LimitationOverloadAdjuster.Outcome(
            recommendation: ramp.recommendation,
            notice: outcome.notice,
            suppressBeatPrevious: outcome.suppressBeatPrevious || ramp.suppressBeatPrevious,
            suppressIncreaseSuggestions: outcome.suppressIncreaseSuggestions || ramp.suppressIncreaseSuggestions,
            offerSwap: outcome.offerSwap
        )
    }

    private func rampInNotice(for log: ExerciseLog) -> RampInNotice? {
        guard rampInModel.isActive else { return nil }
        guard !CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: dataVM.globalExercises
        ) else { return nil }
        guard let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log) else { return nil }
        let now = Date()
        let dayKey = TrainingProgramState.dayKey(for: now)
        let readiness = storedReadiness(dayKey: dayKey)
        let input = AdaptiveOverloadSessionLookup.makeInput(
            exercise: exercise,
            recommendedReps: log.workoutExercise.recommendedReps,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession,
            readiness: readiness,
            readinessAdjustment: nil,
            blockContext: dataVM.activeBlockContext(),
            displayUnit: userPreferences.weightDisplayUnit,
            now: now
        )
        let engineRecommendation = AdaptiveOverloadEngine.recommend(
            input,
            incrementConfiguration: currentLoadIncrementConfiguration()
        )
        let lastTop = AdaptiveOverloadSessionLookup.latestUsableTopWeightLb(
            exerciseId: exercise.id,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession
        ) ?? engineRecommendation.targetWeightLb
        let snapshot = AdaptiveOverloadSessionLookup.recentSnapshots(
            exerciseId: exercise.id,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession
        ).first(where: { !$0.workingSets.isEmpty })
        return RampInOverloadAdjuster.apply(
            recommendation: engineRecommendation,
            envelope: rampInModel.envelope,
            lastTopWeightLb: lastTop,
            lastReps: snapshot?.lastReps ?? engineRecommendation.targetReps,
            lastSets: snapshot?.workingSets.count,
            displayUnit: userPreferences.weightDisplayUnit,
            exercise: exercise,
            incrementConfiguration: currentLoadIncrementConfiguration()
        ).notice
    }

    private func applyConservativePreset(
        to outcome: LimitationOverloadAdjuster.Outcome,
        log: ExerciseLog,
        lastTop: Double,
        lastReps: Int,
        lastSets: Int?,
        exercise: Exercise?
    ) -> LimitationOverloadAdjuster.Outcome {
        let preset = ConservativeTrainingPresetOverloadAdjuster.apply(
            recommendation: outcome.recommendation,
            kind: conservativeTrainingPresetModel.kind,
            lastTopWeightLb: lastTop,
            lastReps: lastReps,
            lastSets: lastSets,
            displayUnit: userPreferences.weightDisplayUnit,
            exercise: exercise,
            displayName: dataVM.displayName(for: log.workoutExercise),
            library: dataVM.globalExercises,
            incrementConfiguration: currentLoadIncrementConfiguration(),
            limitations: trainingLimitationsModel.active
        )
        guard conservativeTrainingPresetModel.isActive else { return outcome }
        return LimitationOverloadAdjuster.Outcome(
            recommendation: preset.recommendation,
            notice: outcome.notice,
            suppressBeatPrevious: outcome.suppressBeatPrevious || preset.suppressBeatPrevious,
            suppressIncreaseSuggestions: outcome.suppressIncreaseSuggestions || preset.suppressIncreaseSuggestions,
            offerSwap: outcome.offerSwap
        )
    }

    private func matchingEaseBackInRamp(for log: ExerciseLog) -> EaseBackInRamp? {
        guard let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log) else {
            return nil
        }
        return easeBackInRampModel.matchingRamp(
            exercise: exercise,
            displayName: dataVM.displayName(for: log.workoutExercise),
            isUnilateral: UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises)
        )
    }

    private func easeBackInNotice(for log: ExerciseLog) -> EaseBackInNotice? {
        guard !LimitationActiveLookup.isConstrained(limitationMatch(for: log)) else { return nil }
        guard matchingEaseBackInRamp(for: log) != nil else { return nil }
        guard let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log) else { return nil }
        let now = Date()
        let dayKey = TrainingProgramState.dayKey(for: now)
        let readiness = storedReadiness(dayKey: dayKey)
        let input = AdaptiveOverloadSessionLookup.makeInput(
            exercise: exercise,
            recommendedReps: log.workoutExercise.recommendedReps,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession,
            readiness: readiness,
            readinessAdjustment: nil,
            blockContext: dataVM.activeBlockContext(),
            displayUnit: userPreferences.weightDisplayUnit,
            now: now
        )
        let engineRecommendation = AdaptiveOverloadEngine.recommend(
            input,
            incrementConfiguration: currentLoadIncrementConfiguration()
        )
        let lastTop = AdaptiveOverloadSessionLookup.latestUsableTopWeightLb(
            exerciseId: exercise.id,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession
        ) ?? engineRecommendation.targetWeightLb
        let snapshot = AdaptiveOverloadSessionLookup.recentSnapshots(
            exerciseId: exercise.id,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession
        ).first(where: { !$0.workingSets.isEmpty })
        return EaseBackInOverloadAdjuster.apply(
            recommendation: engineRecommendation,
            ramp: matchingEaseBackInRamp(for: log),
            lastTopWeightLb: lastTop,
            lastReps: snapshot?.lastReps ?? engineRecommendation.targetReps,
            lastSets: snapshot?.workingSets.count,
            displayUnit: userPreferences.weightDisplayUnit,
            exercise: exercise,
            incrementConfiguration: currentLoadIncrementConfiguration()
        ).notice
    }

    private func storedReadiness(dayKey: String) -> ReadinessScore? {
        dataVM.readinessStore.load(dayKey: dayKey)
    }

    private func conservativePresetNotice(for log: ExerciseLog) -> ConservativeTrainingPresetNotice? {
        guard conservativeTrainingPresetModel.isActive else { return nil }
        guard let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log) else { return nil }
        return ConservativeTrainingPresetMatcher.notice(
            for: exercise,
            displayName: dataVM.displayName(for: log.workoutExercise),
            library: dataVM.globalExercises,
            kind: conservativeTrainingPresetModel.kind,
            limitations: trainingLimitationsModel.active,
            candidateDisplayName: { dataVM.resolvedDisplayName(for: $0) }
        )
    }

    private func limitationNotice(for log: ExerciseLog) -> LimitationNotice? {
        guard LimitationActiveLookup.isConstrained(limitationMatch(for: log)) else { return nil }
        guard let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log) else { return nil }
        let now = Date()
        let dayKey = TrainingProgramState.dayKey(for: now)
        let readiness = storedReadiness(dayKey: dayKey)
        let input = AdaptiveOverloadSessionLookup.makeInput(
            exercise: exercise,
            recommendedReps: log.workoutExercise.recommendedReps,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession,
            readiness: readiness,
            readinessAdjustment: nil,
            blockContext: dataVM.activeBlockContext(),
            displayUnit: userPreferences.weightDisplayUnit,
            now: now
        )
        let engineRecommendation = AdaptiveOverloadEngine.recommend(
            input,
            incrementConfiguration: currentLoadIncrementConfiguration()
        )
        return limitationOutcome(for: log, recommendation: engineRecommendation).notice
    }

    @ViewBuilder
    private func limitationNoticeRow(notice: LimitationNotice, log: ExerciseLog, exerciseIndex: Int) -> some View {
        switch notice.mode {
        case .avoid:
            LimitationAvoidNoticeView(
                notice: notice,
                onSwap: { presentSwapSheet(at: exerciseIndex) },
                onManage: { showTrainingLimitations = true }
            )
        case .modifyCapLoad:
            LimitationModifyNoticeView(notice: notice)
        }
    }

    private func schedulePendingSwapRetry() {
        pendingSwapRetryTask?.cancel()
        pendingSwapRetryTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            consumePendingSwapIfNeeded()
        }
    }

    private func presentSwapSheet(at index: Int) {
        swapSheetGeneration += 1
        swapSheetDidAppear = false
        swapSheetAppearAttempts = 0
        intendedSwapSheetIndex = index
        swapSheetExerciseIndex = index
    }

    private func dismissSwapSheet(generation: Int) {
        guard generation == swapSheetGeneration else { return }
        swapSheetDidAppear = false
        swapSheetAppearAttempts = 0
        intendedSwapSheetIndex = nil
        swapSheetExerciseIndex = nil
    }

    private func handleSwapSheetBindingDismissed() {
        // SwiftUI closes sheet(item:) by writing nil. Honor that so Cancel and swipe dismiss.
        swapSheetDidAppear = false
        swapSheetExerciseIndex = nil
    }

    private func handleSwapSheetContentDisappeared(generation: Int) {
        lastDisappearedSwapGeneration = generation
        if generation == swapSheetGeneration {
            dismissSwapSheet(generation: generation)
            return
        }
        restoreIntendedSwapSheetIfNeeded()
    }

    private func handleSwapSheetDismissed() {
        if lastDisappearedSwapGeneration == swapSheetGeneration {
            dismissSwapSheet(generation: swapSheetGeneration)
        }
        schedulePendingSwapRetry()
    }

    private func restoreIntendedSwapSheetIfNeeded() {
        guard swapSheetExerciseIndex == nil, let intendedSwapSheetIndex else { return }
        swapSheetExerciseIndex = intendedSwapSheetIndex
        swapSheetDidAppear = false
    }

    private func consumePendingSwapIfNeeded() {
        guard let index = currentVM.pendingSwapExerciseIndex else { return }
        if resolveSlotSelection != nil || showTrainingLimitations { return }
        if let openIndex = swapSheetExerciseIndex {
            let logs = currentVM.currentSession?.exerciseLogs
            let rowMissing = logs?.indices.contains(openIndex) != true
            if !swapSheetDidAppear, rowMissing {
                dismissSwapSheet(generation: swapSheetGeneration)
            } else {
                if openIndex != index {
                    // Keep a picker the user already opened, including the window before onAppear.
                    schedulePendingSwapRetry()
                    return
                }
                if swapSheetDidAppear {
                    currentVM.pendingSwapExerciseIndex = nil
                    return
                }
                swapSheetAppearAttempts += 1
                if swapSheetAppearAttempts >= 20 {
                    // The requested picker never appeared; present it again with a new generation.
                    presentSwapSheet(at: openIndex)
                }
                schedulePendingSwapRetry()
                return
            }
        }
        guard let logs = currentVM.currentSession?.exerciseLogs, logs.indices.contains(index) else {
            currentVM.pendingSwapExerciseIndex = nil
            return
        }
        expandedExerciseIndex = index
        presentSwapSheet(at: index)
        schedulePendingSwapRetry()
    }

    private func adaptiveOverloadChipModel(for log: ExerciseLog) -> AdaptiveOverloadChipModel? {
        guard !CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: dataVM.globalExercises
        ) else { return nil }
        guard let exercise = libraryExercise(for: log) else { return nil }

        let dayKey = TrainingProgramState.dayKey(for: Date())
        let readiness = storedReadiness(dayKey: dayKey)
        let input = AdaptiveOverloadSessionLookup.makeInput(
            exercise: exercise,
            recommendedReps: log.workoutExercise.recommendedReps,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession,
            readiness: readiness,
            readinessAdjustment: nil,
            blockContext: dataVM.activeBlockContext(),
            displayUnit: userPreferences.weightDisplayUnit,
            now: Date()
        )
        let recommendation = AdaptiveOverloadEngine.recommend(
            input,
            incrementConfiguration: currentLoadIncrementConfiguration()
        )
        let outcome = limitationOutcome(for: log, recommendation: recommendation)
        if outcome.offerSwap {
            return nil
        }
        let latestUsableTopWeightLb = AdaptiveOverloadSessionLookup.latestUsableTopWeightLb(
            exerciseId: exercise.id,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession
        )
        return AdaptiveOverloadChipPresentation.chip(
            from: outcome.recommendation,
            displayUnit: userPreferences.weightDisplayUnit,
            lastWorkingWeightLb: latestUsableTopWeightLb
        )
    }

    private func applyAdaptiveOverloadChip(_ model: AdaptiveOverloadChipModel, log: ExerciseLog) {
        let logId = log.id
        let unit = userPreferences.weightDisplayUnit
        let displayW = WeightStoreConversion.clampNonNegativeDisplay(model.displayWeight, unit: unit)
        if draftStore.bodyweightModeLogIds.contains(logId) {
            if model.targetWeightLb < -0.000_1 {
                let assisted = WeightStoreConversion.clampNonNegativeDisplay(-displayW, unit: unit)
                draftStore.bodyweightAddedByLogId[logId] = 0
                draftStore.bodyweightAssistedByLogId[logId] = assisted
                draftStore.bodyweightAddedTextByLogId[logId] = ""
                draftStore.bodyweightAssistedTextByLogId[logId] = formattedInlineWeight(assisted)
                draftStore.weightByLogId[logId] = 0
            } else {
                draftStore.bodyweightAddedByLogId[logId] = displayW
                draftStore.bodyweightAssistedByLogId[logId] = 0
                draftStore.bodyweightAddedTextByLogId[logId] = formattedInlineWeight(displayW)
                draftStore.bodyweightAssistedTextByLogId[logId] = ""
                draftStore.weightByLogId[logId] = displayW
            }
        } else {
            draftStore.weightByLogId[logId] = displayW
            draftStore.weightTextByLogId[logId] = WeightStoreConversion.formatDisplay(displayW)
        }
        draftStore.repsByLogId[logId] = model.targetReps
        draftStore.repsTextByLogId[logId] = "\(model.targetReps)"
        draftStore.initializedLogIds.insert(logId)
    }

    private func sessionRestSeconds(exerciseIndex: Int, planDefault: Int) -> Int {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              logs.indices.contains(exerciseIndex)
        else { return planDefault }
        return logs[exerciseIndex].sessionRestOverrideSeconds ?? planDefault
    }

    @ViewBuilder
    private func sessionRestOverrideEditor(exerciseIndex: Int, log: ExerciseLog) -> some View {
        let planDefaultRaw = log.workoutExercise.defaultRestTime
        let shown = sessionRestSeconds(exerciseIndex: exerciseIndex, planDefault: planDefaultRaw)
        let decreased = SessionRestOverrideBounds.stepped(shown, by: -1)
        let increased = SessionRestOverrideBounds.stepped(shown, by: 1)
        VStack(alignment: .leading, spacing: 6) {
            Text("Default rest (this session)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: CarbideSpacing.sm) {
                Button {
                    guard decreased < shown else { return }
                    currentVM.setExerciseLogSessionRestOverride(at: exerciseIndex, seconds: decreased)
                } label: {
                    Image(systemName: "minus")
                        .carbideTapTarget()
                }
                .buttonStyle(.bordered)
                .disabled(decreased >= shown)
                .accessibilityLabel("Decrease rest")
                .accessibilityHint(
                    decreased < shown
                        ? "Shortens the next-set rest by \(shown - decreased) seconds"
                        : "Rest is already at the minimum"
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Next set rest: \(shown)s")
                        .font(.subheadline)
                    Text("Plan default: \(planDefaultRaw)s")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)

                Button {
                    guard increased > shown else { return }
                    currentVM.setExerciseLogSessionRestOverride(at: exerciseIndex, seconds: increased)
                } label: {
                    Image(systemName: "plus")
                        .carbideTapTarget()
                }
                .buttonStyle(.bordered)
                .disabled(increased <= shown)
                .accessibilityLabel("Increase rest")
                .accessibilityHint(
                    increased > shown
                        ? "Lengthens the next-set rest by \(increased - shown) seconds"
                        : "Rest is already at the maximum"
                )
            }
            if log.sessionRestOverrideSeconds != nil {
                Button("Reset to plan default") {
                    currentVM.clearExerciseLogSessionRestOverride(at: exerciseIndex)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .carbideCaption()
            }
            Text(
                log.loggedSets.isEmpty
                    ? "Used for your first set and inline quick-log until you log a set."
                    : "After the first set, rest follows each logged set. Change rest in full log for new sets."
            )
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func sessionRunningStatsStrip(session: WorkoutSession) -> some View {
        let allSets = session.exerciseLogs.flatMap(\.loggedSets)
        let workingSets = allSets.filter { $0.countsTowardVolumeTotals }
        let setCount = workingSets.count
        let volLb = workingSets.reduce(0.0) { total, set in
            total + max(0, set.weight) * Double(set.reps)
        }
        let volDisplay = WeightStoreConversion.displayValue(storedPounds: volLb, unit: userPreferences.weightDisplayUnit)
        let volumeUnit = userPreferences.weightDisplayUnit == .kilograms ? "kg·rep" : "lb·rep"

        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Sets")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("\(setCount)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)

            Divider()
                .frame(height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text("Vol")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(volDisplay == floor(volDisplay) ? "\(Int(volDisplay)) \(volumeUnit)" : String(format: "%.1f %@", volDisplay, volumeUnit))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal)
        .padding(.top, 6)
    }

    private func inlineSetTypeBinding(logId: UUID) -> Binding<ExerciseSetType> {
        Binding(
            get: { draftStore.setTypeByLogId[logId] ?? .working },
            set: { newType in
                let previousType = draftStore.setTypeByLogId[logId] ?? .working
                draftStore.setTypeByLogId[logId] = newType
                draftStore.explicitSetTypeLogIds.insert(logId)
                if previousType == .timed || newType == .timed {
                    timeSetTimer.reset()
                }
                if (previousType == .warmup) != (newType == .warmup) {
                    resyncInlineDraftAfterSetTypeChange(logId: logId)
                }
            }
        )
    }

    private func inlineProgressionSuggestion(for log: ExerciseLog) -> InlineProgressionTarget? {
        siblingSuggestion(for: log).suggestion
    }

    /// Comeback / deload state for sibling logger surfaces. Thresholds come from
    /// `AdaptiveOverloadEngine` via `AdaptiveOverloadSessionLookup.makeInput`.
    private func siblingComebackContext(for log: ExerciseLog) -> (
        tier: AdaptiveOverloadEngine.ComebackTier,
        days: Int?,
        lastWorkingWeightLb: Double?,
        recommendation: AdaptiveOverloadRecommendation?,
        isScheduledDeload: Bool,
        limitationMatch: LimitationMatch
    ) {
        let now = Date()
        let calendar = Calendar.current
        let blockContext = dataVM.activeBlockContext()
        let isScheduledDeload = blockContext?.isDeloadWeek == true
        let exerciseId = log.workoutExercise.exerciseId ?? log.workoutExercise.snapshot?.exerciseId
        let sessions: [ExerciseSessionSnapshot]
        if let exerciseId {
            sessions = AdaptiveOverloadSessionLookup.recentSnapshots(
                exerciseId: exerciseId,
                completedSessions: dataVM.completedSessions,
                currentSession: currentVM.currentSession
            )
        } else {
            sessions = []
        }
        let tier = AdaptiveOverloadEngine.comebackTier(
            recentSessions: sessions,
            now: now,
            calendar: calendar
        )
        let days = AdaptiveOverloadEngine.comebackDays(
            recentSessions: sessions,
            now: now,
            calendar: calendar
        )
        let lastWorkingWeightLb = exerciseId.flatMap {
            AdaptiveOverloadSessionLookup.latestUsableTopWeightLb(
                exerciseId: $0,
                completedSessions: dataVM.completedSessions,
                currentSession: currentVM.currentSession
            )
        }
        let recommendation: AdaptiveOverloadRecommendation?
        if let exercise = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log) {
            let dayKey = TrainingProgramState.dayKey(for: now, calendar: calendar)
            let readiness = storedReadiness(dayKey: dayKey)
            let input = AdaptiveOverloadSessionLookup.makeInput(
                exercise: exercise,
                recommendedReps: log.workoutExercise.recommendedReps,
                completedSessions: dataVM.completedSessions,
                currentSession: currentVM.currentSession,
                readiness: readiness,
                readinessAdjustment: nil,
                blockContext: blockContext,
                displayUnit: userPreferences.weightDisplayUnit,
                now: now
            )
            let engineRecommendation = AdaptiveOverloadEngine.recommend(
                input,
                calendar: calendar,
                incrementConfiguration: currentLoadIncrementConfiguration()
            )
            recommendation = limitationOutcome(for: log, recommendation: engineRecommendation).recommendation
        } else {
            recommendation = nil
        }
        let match = limitationMatch(for: log)
        let presentationMatch: LimitationMatch
        if LimitationActiveLookup.isConstrained(match) {
            presentationMatch = match
        } else if let ramp = matchingEaseBackInRamp(for: log) {
            presentationMatch = .modifyCapLoad(regions: [ramp.snapshot.region])
        } else {
            presentationMatch = .none
        }
        return (tier, days, lastWorkingWeightLb, recommendation, isScheduledDeload, presentationMatch)
    }

    /// Keep engine recommendations available when a logged exercise is missing from the library.
    private func fallbackOverloadExercise(for log: ExerciseLog) -> Exercise? {
        guard let exerciseId = log.workoutExercise.exerciseId
            ?? log.workoutExercise.snapshot?.exerciseId else { return nil }
        return Exercise(
            id: exerciseId,
            name: dataVM.displayName(for: log.workoutExercise),
            description: "",
            targetedMuscles: []
        )
    }

    private func siblingSuggestion(for log: ExerciseLog) -> (
        lastWorkingSets: [LoggedSet],
        suggestion: InlineProgressionTarget?,
        chipLastWeightLb: Double?,
        chipLastReps: Int?
    ) {
        guard let exId = log.workoutExercise.exerciseId else {
            return ([], nil, nil, nil)
        }
        let lastWorkingSets = ProgressionAdvisor.lastWorkingSets(
            forExerciseId: exId,
            from: dataVM.completedSessions,
            limit: 5
        )
        let context = siblingComebackContext(for: log)
        let library = libraryExercise(for: log) ?? fallbackOverloadExercise(for: log)
        let lastPerformed = context.days.flatMap { days in
            Calendar.current.date(byAdding: .day, value: -days, to: Date())
        }
        let lockProtection = ConsistencyLockRuntime.liveProgressionProtection(
            completedWorkouts: ConsistencyLockRuntime.completedWorkoutTimes(from: dataVM.completedSessions),
            lastPerformed: lastPerformed,
            now: Date(),
            calendar: .current
        )
        let advisor = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: lastWorkingSets,
            exerciseRole: library?.exerciseRole ?? .accessory,
            blockContext: dataVM.activeBlockContext(),
            daysSinceLastPerformed: context.days,
            limitationMatch: context.limitationMatch,
            displayUnit: userPreferences.weightDisplayUnit,
            incrementConfiguration: currentLoadIncrementConfiguration(),
            exercise: library,
            consistencyLockActive: lockProtection.lockActive,
            shortPlannedBreak: lockProtection.shortPlannedBreak
        )
        let latestUsableSnapshot = AdaptiveOverloadSessionLookup.recentSnapshots(
            exerciseId: exId,
            completedSessions: dataVM.completedSessions,
            currentSession: currentVM.currentSession
        ).first(where: { !$0.workingSets.isEmpty })
        let topWorkingWeightLb = context.lastWorkingWeightLb
            ?? latestUsableSnapshot?.topWeightLb
            ?? lastWorkingSets.map(\.weight).max()
        let suggestion = ComebackSuggestionPresentation.adjustedSuggestion(
            advisorSuggestion: advisor,
            comebackTier: context.tier,
            daysSinceLastPerformed: context.days,
            lastWorkingWeightLb: topWorkingWeightLb ?? lastWorkingSets.first?.weight,
            recommendation: context.recommendation,
            isScheduledDeload: context.isScheduledDeload,
            limitationMatch: context.limitationMatch,
            consistencyLockActive: lockProtection.lockActive
        )
        // Only relabel Last from the top set when the engine target is actually applied.
        let usesTopSetBaseline = context.recommendation != nil
            && (
                (!lockProtection.lockActive && context.tier != .none)
                    || context.isScheduledDeload
                    || LimitationActiveLookup.isConstrained(context.limitationMatch)
            )
        let chipLastWeightLb = ComebackSuggestionPresentation.chipLastWeightLb(
            displayedFirstSetWeightLb: lastWorkingSets.first?.weight,
            topWorkingWeightLb: topWorkingWeightLb,
            comebackTier: usesTopSetBaseline ? context.tier : .none,
            isScheduledDeload: usesTopSetBaseline && context.isScheduledDeload,
            limitationMatch: context.limitationMatch
        )
        let chipLastReps = ComebackSuggestionPresentation.chipLastReps(
            displayedFirstSetReps: lastWorkingSets.first?.reps,
            topSetReps: latestUsableSnapshot?.lastReps,
            comebackTier: usesTopSetBaseline ? context.tier : .none,
            isScheduledDeload: usesTopSetBaseline && context.isScheduledDeload,
            limitationMatch: context.limitationMatch
        )
        return (lastWorkingSets, suggestion, chipLastWeightLb, chipLastReps)
    }

    private func shouldSuggestBodyweightMode(for log: ExerciseLog) -> Bool {
        let name = dataVM.displayName(for: log.workoutExercise).lowercased()
        let patterns = [
            "pull-up", "pull up", "pullup",
            "chin-up", "chin up", "chinup",
            "push-up", "push up", "pushup",
            "dip",
            "muscle-up", "muscle up",
            "bodyweight",
            "plank",
            "hanging",
            "leg raise",
            "burpee",
            "inverted row",
            "pistol squat",
            "l-sit", "l sit",
            "human flag",
            "toes to bar", "toes-to-bar",
            "ring row",
            "body row",
        ]
        let nameMatch = patterns.contains { name.contains($0) }
        guard nameMatch else { return false }

        guard let exId = log.workoutExercise.exerciseId
            ?? log.workoutExercise.snapshot?.exerciseId else { return true }
        for session in dataVM.completedSessions {
            for pastLog in session.exerciseLogs
                where pastLog.workoutExercise.exerciseId == exId
                || pastLog.workoutExercise.snapshot?.exerciseId == exId {
                if pastLog.loggedSets.contains(where: { $0.weight > 0 }) {
                    return false
                }
            }
        }
        return true
    }

    private func setInlineBodyweightMode(logId: UUID, enabled: Bool) {
        if enabled {
            draftStore.bodyweightModeLogIds.insert(logId)
            let w = draftStore.weightByLogId[logId] ?? 0
            draftStore.bodyweightAddedByLogId[logId] = w
            draftStore.bodyweightAssistedByLogId[logId] = 0
            draftStore.weightByLogId[logId] = 0
            draftStore.bodyweightAddedTextByLogId[logId] = formattedInlineWeight(w)
            draftStore.bodyweightAssistedTextByLogId[logId] = ""
            draftStore.weightTextByLogId[logId] = ""
        } else {
            draftStore.bodyweightModeLogIds.remove(logId)
            let added = draftStore.bodyweightAddedByLogId[logId] ?? 0
            let assisted = draftStore.bodyweightAssistedByLogId[logId] ?? 0
            draftStore.weightByLogId[logId] = clampDisplayWeightForUser(max(0, added - assisted))
            draftStore.bodyweightAddedByLogId.removeValue(forKey: logId)
            draftStore.bodyweightAssistedByLogId.removeValue(forKey: logId)
            draftStore.weightTextByLogId[logId] = formattedInlineWeight(draftStore.weightByLogId[logId] ?? 0)
            draftStore.bodyweightAddedTextByLogId.removeValue(forKey: logId)
            draftStore.bodyweightAssistedTextByLogId.removeValue(forKey: logId)
        }
    }

    @ViewBuilder
    private func inlineSetEntryRow(exerciseIndex: Int, log: ExerciseLog) -> some View {
        if CardioWorkoutExerciseHelpers.isCardioLoggingRow(log.workoutExercise, exercises: dataVM.globalExercises) {
            CardioLogView(exerciseIndex: exerciseIndex, sessionVM: currentVM)
                .environment(dataVM)
                .padding(.vertical, CarbideSpacing.xxs)
        } else {
            inlineStrengthSetEntryRow(exerciseIndex: exerciseIndex, log: log)
            if sessionLoggedSetCount == 0 {
                FirstRunInlineTipView(tip: FirstRunLogSetTip(), tipID: .logFirstSet)
            }
        }
    }

    @ViewBuilder
    private func inlineStrengthSetEntryRow(exerciseIndex: Int, log: ExerciseLog) -> some View {
        let logId = log.id
        let unit = userPreferences.weightDisplayUnit
        let unitLabel = unit.shortLabel
        let bwMode = draftStore.bodyweightModeLogIds.contains(logId)
        let weightTextBinding = inlineWeightTextBinding(logId: logId)
        let addedTextBinding = inlineBodyweightAddedTextBinding(logId: logId, unit: unit)
        let assistedTextBinding = inlineBodyweightAssistedTextBinding(logId: logId, unit: unit)
        let repsTextBinding = inlineRepsTextBinding(logId: logId)
        /// Single compact row: ~44pt tall fields without stacking actions underneath.
        let fieldPadding = EdgeInsets(
            top: CarbideSpacing.pillVerticalPadding,
            leading: CarbideSpacing.pillHorizontalPadding,
            bottom: CarbideSpacing.pillVerticalPadding,
            trailing: CarbideSpacing.pillHorizontalPadding
        )

        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            if let drops = log.prefilledSetForUpcomingLog()?.dropSegments, !drops.isEmpty {
                Text(drops.count == 1 ? "1 drop from last time" : "\(drops.count) drops from last time")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .accessibilityLabel(
                        drops.count == 1
                            ? "This set includes 1 drop from the workout you repeated"
                            : "This set includes \(drops.count) drops from the workout you repeated"
                    )
            }
            ActiveWorkoutSetTableHeader()
            if UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises) {
                unilateralInlineEntryRow(
                    exerciseIndex: exerciseIndex,
                    log: log,
                    logId: logId,
                    unit: unit,
                    unitLabel: unitLabel
                )
            } else if bwMode {
                let canComplete = canCompleteInlineSet(exerciseIndex: exerciseIndex, log: log, logId: logId)
                let usedPrev = (draftStore.repsByLogId[logId] ?? 0) <= 0 && canComplete
                HStack(alignment: .center, spacing: 6) {
                    upcomingSetIndexLabel(for: log)
                    InlineSetTypeBadge(
                        selection: inlineSetTypeBinding(logId: logId),
                        dropSetEnabled: !log.loggedSets.isEmpty,
                        setNumber: log.loggedSets.count + 1
                    )
                    upcomingPreviousSetCell(
                        exerciseIndex: exerciseIndex,
                        log: log,
                        logId: logId,
                        unit: unit
                    )
                    inlineRepsOrTimedHoldControl(
                        logId: logId,
                        repsTextBinding: repsTextBinding,
                        fieldPadding: fieldPadding,
                        minWidth: 52,
                        showsRepsCaption: true
                    )
                    inlineEffortColumn(logId: logId)
                    Button {
                        fitlogDismissKeyboard()
                        numericFieldFocus = nil
                        inlineQuickLog(exerciseIndex: exerciseIndex, logId: logId)
                    } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(FitlogPalette.emerald)
                            .carbideTapTarget()
                    }
                    .buttonStyle(.plain)
                    .disabled(!canComplete)
                    .accessibilityLabel(
                        InlineLogSetAccessibility.logSetLabel(
                            exerciseName: dataVM.displayName(for: log.workoutExercise),
                            bodyweightMode: true,
                            displayWeight: inlineNetDisplayWeight(for: logId),
                            reps: draftStore.repsByLogId[logId] ?? 0,
                            unitLabel: unitLabel
                        )
                    )
                    .accessibilityHint(
                        InlineSetLoggingAccessibility.completeHint(
                            canComplete: canComplete,
                            usedPreviousFallback: usedPrev
                        )
                    )
                    .accessibilityIdentifier(FitLogA11yID.inlineCompleteSet)
                }
                if showsInlineSteppers(for: logId) {
                    InlineSetStepperBar(
                        unit: unit,
                        displayWeight: draftStore.bodyweightAddedByLogId[logId] ?? 0,
                        reps: draftStore.repsByLogId[logId] ?? 0,
                        weightCaption: "+\(WeightStoreConversion.formatPlateDisplay(draftStore.bodyweightAddedByLogId[logId] ?? 0))",
                        repsCaption: (draftStore.setTypeByLogId[logId] ?? .working) == .timed ? "seconds" : "reps",
                        onAdjustWeight: { delta in
                            adjustInlineWeight(logId: logId, delta: delta, bodyweightAdded: true)
                        },
                        onAdjustReps: { delta in
                            adjustInlineReps(logId: logId, delta: delta)
                        }
                    )
                }
                HStack(alignment: .center, spacing: 6) {
                    Text("+")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("Added", text: addedTextBinding)
                        .keyboardType(.decimalPad)
                        .focused($numericFieldFocus, equals: .inlineAdded(logId))
                        .multilineTextAlignment(.trailing)
                        .carbideTabularNumericPill()
                        .frame(minWidth: 48, minHeight: 32)
                        .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                        .background(FitlogPalette.subtleFill)
                        .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                        .inlineNumericPillHitTarget {
                            numericFieldFocus = .inlineAdded(logId)
                        }
                    Text("−")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("Assist", text: assistedTextBinding)
                        .keyboardType(.decimalPad)
                        .focused($numericFieldFocus, equals: .inlineAssisted(logId))
                        .multilineTextAlignment(.trailing)
                        .carbideTabularNumericPill()
                        .frame(minWidth: 48, minHeight: 32)
                        .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                        .background(FitlogPalette.subtleFill)
                        .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                        .inlineNumericPillHitTarget {
                            numericFieldFocus = .inlineAssisted(logId)
                        }
                    Text(unitLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let netCaption = inlineBodyweightNetCaption(logId: logId, unitLabel: unitLabel) {
                    Text(netCaption)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                let canComplete = canCompleteInlineSet(exerciseIndex: exerciseIndex, log: log, logId: logId)
                let usedPrev = (draftStore.repsByLogId[logId] ?? 0) <= 0 && canComplete
                HStack(alignment: .center, spacing: 6) {
                    upcomingSetIndexLabel(for: log)
                    InlineSetTypeBadge(
                        selection: inlineSetTypeBinding(logId: logId),
                        dropSetEnabled: !log.loggedSets.isEmpty,
                        setNumber: log.loggedSets.count + 1
                    )
                    upcomingPreviousSetCell(
                        exerciseIndex: exerciseIndex,
                        log: log,
                        logId: logId,
                        unit: unit
                    )
                    TextField("Wt", text: weightTextBinding)
                        .keyboardType(.decimalPad)
                        .focused($numericFieldFocus, equals: .inlineWeight(logId))
                        .multilineTextAlignment(.trailing)
                        .carbideTabularNumericPill()
                        .frame(minWidth: 44, minHeight: 36)
                        .padding(fieldPadding)
                        .background(FitlogPalette.subtleFill)
                        .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                        .accessibilityLabel("Weight, \(unitLabel)")
                        .inlineNumericPillHitTarget {
                            numericFieldFocus = .inlineWeight(logId)
                        }
                    inlineRepsOrTimedHoldControl(
                        logId: logId,
                        repsTextBinding: repsTextBinding,
                        fieldPadding: fieldPadding,
                        minWidth: 36,
                        showsRepsCaption: false
                    )
                    inlineEffortColumn(logId: logId)
                    Button {
                        fitlogDismissKeyboard()
                        numericFieldFocus = nil
                        inlineQuickLog(exerciseIndex: exerciseIndex, logId: logId)
                    } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(FitlogPalette.emerald)
                            .carbideTapTarget()
                    }
                    .buttonStyle(.plain)
                    .disabled(!canComplete)
                    .accessibilityLabel(
                        InlineLogSetAccessibility.logSetLabel(
                            exerciseName: dataVM.displayName(for: log.workoutExercise),
                            bodyweightMode: false,
                            displayWeight: draftStore.weightByLogId[logId] ?? 0,
                            reps: draftStore.repsByLogId[logId] ?? 0,
                            unitLabel: unitLabel
                        )
                    )
                    .accessibilityHint(
                        InlineSetLoggingAccessibility.completeHint(
                            canComplete: canComplete,
                            usedPreviousFallback: usedPrev
                        )
                    )
                    .accessibilityIdentifier(FitLogA11yID.inlineCompleteSet)
                }
                if case .inlineWeight(let focusedId) = numericFieldFocus, focusedId == logId,
                   let plateLine = InlineBarbellPlateBreakdown.line(
                    isBarbell: isBarbellExercise(log),
                    enteredWeight: draftStore.weightByLogId[logId] ?? 0,
                    unit: unit
                   ) {
                    Text(plateLine)
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityLabel(plateLine)
                }
                if showsInlineSteppers(for: logId) {
                    InlineSetStepperBar(
                        unit: unit,
                        displayWeight: draftStore.weightByLogId[logId] ?? 0,
                        reps: draftStore.repsByLogId[logId] ?? 0,
                        repsCaption: (draftStore.setTypeByLogId[logId] ?? .working) == .timed ? "seconds" : "reps",
                        onAdjustWeight: { delta in
                            adjustInlineWeight(logId: logId, delta: delta)
                        },
                        onAdjustReps: { delta in
                            adjustInlineReps(logId: logId, delta: delta)
                        }
                    )
                }
            }
            // RPE / RIR quick chip row (respects effortInputStyle)
            if draftStore.rpeExpandedLogIds.contains(logId) {
                let effortLabel = userPreferences.effortInputStyle.label
                let clearLabel = "Clear \(effortLabel)"
                HStack(spacing: 6) {
                    Button(clearLabel) {
                        var next = draftStore.rpeByLogId
                        next.removeValue(forKey: logId)
                        draftStore.rpeByLogId = next
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .font(.caption2)
                    .accessibilityLabel(clearLabel)
                    .accessibilityHint("Removes the selected effort value for this set")
                    // Show 10 down to 6 — for RIR these map to 0..4 RIR (displayed inverted)
                    ForEach((6...10).reversed(), id: \.self) { n in
                        let rpeVal = Double(n)
                        let displayVal = userPreferences.effortInputStyle.displayValue(fromRPE: rpeVal)
                        let selected = draftStore.rpeByLogId[logId] == rpeVal
                        let chipTint: Color = selected ? Color.blue : Color.secondary
                        Button {
                            var next = draftStore.rpeByLogId
                            if selected { next.removeValue(forKey: logId) } else { next[logId] = rpeVal }
                            draftStore.rpeByLogId = next
                        } label: {
                            Text("\(Int(displayVal))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(chipTint)
                                .padding(.horizontal, CarbideSpacing.xs)
                                .padding(.vertical, CarbideSpacing.xxs)
                                .background(
                                    chipTint.opacity(0.15),
                                    in: RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous)
                                )
                                .carbideTapTarget()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(effortLabel) \(Int(displayVal))")
                        .accessibilityHint(selected ? "Selected. Double tap to clear." : "Sets effort for the next logged set")
                    }
                }
            }
            if isSupersetLoggingContext(exerciseIndex: exerciseIndex) {
                Text(supersetInlineHint(exerciseIndex: exerciseIndex))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            revealedStepperLogId = logId
            switch numericFieldFocus {
            case .inlineWeight(let id) where id == logId,
                 .inlineAdded(let id) where id == logId,
                 .inlineAssisted(let id) where id == logId,
                 .inlineReps(let id) where id == logId:
                fitlogDismissKeyboard()
                numericFieldFocus = nil
            default:
                break
            }
        }
        .background(Color(.systemBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor.opacity(0.3), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private func cardioLoggedSetsSection(exerciseIndex: Int, log: ExerciseLog) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Logged segments")
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if log.loggedSets.isEmpty {
                if log.prefilledSets.isEmpty {
                    Text("No segments logged yet")
                        .foregroundStyle(.secondary)
                        .italic()
                } else {
                    Text("Last time — log a new segment when you’re ready")
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                    VStack(spacing: 6) {
                        ForEach(Array(log.prefilledSets.enumerated()), id: \.element.id) { index, set in
                            Text("Segment \(index + 1) · \(set.cardioDisplaySummary)")
                                .font(.subheadline)
                                .foregroundStyle(FitlogPalette.primaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityLabel("Last time segment \(index + 1), \(set.cardioDisplaySummary). Not logged yet.")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cardioLoggedSetRows(exerciseIndex: Int, log: ExerciseLog) -> some View {
        ForEach(Array(log.loggedSets.enumerated()), id: \.element.id) { setIndex, set in
            readOnlyCardioLoggedSetRow(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                chronologicalSetNumber: setIndex + 1,
                set: set,
                isHighlighted: set.id == highlightedLoggedSetId,
                onDelete: {
                    deleteLoggedSet(
                        exerciseIndex: exerciseIndex,
                        setIndex: setIndex,
                        set: set
                    )
                }
            )
            .loggedSetSwipeToDelete(label: "Delete segment \(setIndex + 1)") {
                deleteLoggedSet(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    set: set
                )
            }
            .moveDisabled(true)
            .listRowInsets(EdgeInsets(top: CarbideSpacing.xxs, leading: CarbideSpacing.screenHorizontalMargin, bottom: 6, trailing: CarbideSpacing.screenHorizontalMargin))
            .listRowBackground(FitlogPalette.canvas)
        }
    }

    private func readOnlyCardioLoggedSetRow(
        exerciseIndex: Int,
        setIndex: Int,
        chronologicalSetNumber: Int,
        set: LoggedSet,
        isHighlighted: Bool,
        onDelete: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Text("Segment \(chronologicalSetNumber)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tertiary)
                Text(set.cardioDisplaySummary)
                    .carbideBody()
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(CarbideSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(FitlogPalette.emerald.opacity(isHighlighted ? 0.22 : 0.08))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Segment \(chronologicalSetNumber), \(set.cardioDisplaySummary)")
        .animation(.easeOut(duration: 0.45), value: isHighlighted)
    }

    private func deleteLoggedSet(exerciseIndex: Int, setIndex: Int, set: LoggedSet) {
        clearEditingSetIfNeeded(setId: set.id)
        let deletedSetId = set.id
        let activeSnapshot = currentVM.currentSession?.activeExerciseIds ?? []
        let completedSnapshot = currentVM.currentSession?.completedExerciseIds ?? []
        let supersetSnapshot = currentSupersetTags()
        currentVM.deleteSet(exerciseIndex: exerciseIndex, setIndex: setIndex)
        let revertedExerciseId = reconcileAutoDoneAfterTriggeringSetDeleted(
            exerciseIndex: exerciseIndex,
            deletedSetId: deletedSetId
        )
        let undo = PendingUndoSet(
            exerciseIndex: exerciseIndex,
            insertAt: setIndex,
            set: set,
            activeExerciseIds: activeSnapshot,
            completedExerciseIds: completedSnapshot,
            supersetTagsByLogId: supersetSnapshot,
            autoDoneCompletionRevertedExerciseId: revertedExerciseId
        )
        pendingUndoSet = undo
        resyncInlineDraftAfterSetCountChange(exerciseIndex: exerciseIndex)
        let undoId = undo.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if pendingUndoSet?.id == undoId {
                pendingUndoSet = nil
                flushDeferredAutoDoneUndoIfNeeded()
            }
        }
    }

    @ViewBuilder
    private func interactiveLoggedSetRow(
        exerciseIndex: Int,
        setIndex: Int,
        chronologicalSetNumber: Int,
        set: LoggedSet,
        previousSets: [LoggedSet],
        currentSets: [LoggedSet],
        isHighlighted: Bool,
        onDelete: @escaping () -> Void
    ) -> some View {
        if set.isCardioEntry || set.countsTowardCardioTotals {
            readOnlyCardioLoggedSetRow(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                chronologicalSetNumber: chronologicalSetNumber,
                set: set,
                isHighlighted: isHighlighted,
                onDelete: onDelete
            )
        } else if editingSetId == set.id,
           editingSetExerciseIndex == exerciseIndex,
           editingSetIndex == setIndex {
            let fieldPadding = EdgeInsets(
            top: CarbideSpacing.pillVerticalPadding,
            leading: CarbideSpacing.pillHorizontalPadding,
            bottom: CarbideSpacing.pillVerticalPadding,
            trailing: CarbideSpacing.pillHorizontalPadding
        )
            VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
                // Fields sit in their own container so the keyboard-dismiss tap gesture never
                // competes with the Cancel and Confirm targets below it.
                VStack(alignment: .leading, spacing: 6) {
                    Text("Edit set \(chronologicalSetNumber)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if set.dropSegments.isEmpty {
                        Picker("Type", selection: $editSetType) {
                            Text(ExerciseSetType.working.logPickerLabel).tag(ExerciseSetType.working)
                            Text(ExerciseSetType.warmup.logPickerLabel).tag(ExerciseSetType.warmup)
                            Text(ExerciseSetType.amrap.logPickerLabel).tag(ExerciseSetType.amrap)
                            Text(ExerciseSetType.failure.logPickerLabel).tag(ExerciseSetType.failure)
                            Text(ExerciseSetType.timed.logPickerLabel).tag(ExerciseSetType.timed)
                        }
                        .pickerStyle(.segmented)
                        if editSetType == .timed {
                            Text("Reps = hold seconds. Weight = optional added load (display units).")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Drop set — type stays Drop; edit loads in full log if needed.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if set.unilateral != nil,
                       let session = currentVM.currentSession,
                       exerciseIndex < session.exerciseLogs.count,
                       UnilateralLogging.isUnilateral(
                        log: session.exerciseLogs[exerciseIndex],
                        exercises: dataVM.globalExercises
                       ) {
                        unilateralEditFields(fieldPadding: fieldPadding)
                    } else {
                        HStack(spacing: CarbideSpacing.xs) {
                            TextField("Wt", value: Binding(
                                get: { editWeightDisplay },
                                set: { editWeightDisplay = clampSignedNetDisplayForUser($0) }
                            ), format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .focused($numericFieldFocus, equals: .editWeight)
                            .multilineTextAlignment(.trailing)
                            .carbideTabularNumericPill()
                            .frame(minWidth: 52, minHeight: 36)
                            .padding(fieldPadding)
                            .background(FitlogPalette.subtleFill)
                            .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                            Text(userPreferences.weightDisplayUnit.shortLabel)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text("×")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                            TextField("Reps", value: $editReps, format: .number)
                                .keyboardType(.numberPad)
                                .focused($numericFieldFocus, equals: .editReps)
                                .multilineTextAlignment(.center)
                                .carbideTabularNumericPill()
                                .frame(minWidth: 44, minHeight: 36)
                                .padding(fieldPadding)
                                .background(FitlogPalette.subtleFill)
                                .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                            Spacer(minLength: 0)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    switch numericFieldFocus {
                    case .editWeight, .editReps:
                        fitlogDismissKeyboard()
                        numericFieldFocus = nil
                    default:
                        break
                    }
                }

                HStack(spacing: CarbideSpacing.md) {
                    Button(role: .cancel) {
                        cancelEditingSet()
                    } label: {
                        Label("Cancel", systemImage: "xmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: CarbideHitTarget.minimum)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(
                        InlineLogSetAccessibility.cancelEditSetLabel(setNumber: chronologicalSetNumber)
                    )
                    .accessibilityHint(InlineLogSetAccessibility.cancelEditSetHint)
                    Spacer(minLength: CarbideSpacing.xs)
                    Button {
                        fitlogDismissKeyboard()
                        numericFieldFocus = nil
                        confirmEditingSet()
                    } label: {
                        Label("Save", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: CarbideHitTarget.minimum)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(editSaveDisabled ? Color.secondary : FitlogPalette.emerald)
                    .disabled(editSaveDisabled)
                    .accessibilityLabel(
                        InlineLogSetAccessibility.confirmEditSetLabel(setNumber: chronologicalSetNumber)
                    )
                    .accessibilityHint(
                        editSaveDisabled
                            ? InlineLogSetAccessibility.confirmDisabledHint
                            : InlineLogSetAccessibility.confirmEditSetHint
                    )
                }
            }
            .padding(CarbideSpacing.xs)
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            VStack(alignment: .leading, spacing: 0) {
                strengthLoggedSetTableRow(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    chronologicalSetNumber: chronologicalSetNumber,
                    set: set,
                    previousSets: previousSets,
                    currentSets: currentSets
                )
                ForEach(Array(set.dropSegments.enumerated()), id: \.offset) { dropIndex, segment in
                    NestedDropSetSubRow(
                        segment: segment,
                        dropIndex: dropIndex + 1,
                        unit: userPreferences.weightDisplayUnit
                    )
                }
            }
            .background(isHighlighted ? FitlogPalette.ice.opacity(0.08) : Color.clear)
            .animation(.easeOut(duration: 0.45), value: isHighlighted)
        }
    }

    private func focusedExerciseAccent(for log: ExerciseLog) -> Color {
        if let session = currentVM.currentSession,
           let accent = SupersetAccent.color(for: log, in: session) {
            return accent
        }
        return FitlogPalette.success
    }

    private func warmupButtonAvailability(for log: ExerciseLog) -> (shows: Bool, enabled: Bool, hint: String) {
        let isCardio = CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: dataVM.globalExercises
        )
        guard !isCardio else {
            return (true, false, "Warm-up sets are for loaded strength exercises")
        }
        let library = libraryExercise(for: log)
        let resolved = resolvedWarmupWorkingWeight(for: log)
        let kind = library.map {
            WarmupSetCalculator.equipmentKind(for: $0, workingWeightLb: resolved.storedPounds)
        }
        if kind == .bodyweight || draftStore.bodyweightModeLogIds.contains(log.id) {
            return (true, false, "Warm-up sets need a loaded working weight")
        }
        return (true, true, "Opens a warm-up ramp from the working weight")
    }

    private func resolvedWarmupWorkingWeight(for log: ExerciseLog) -> WarmupWorkingWeightResolution {
        let unit = userPreferences.weightDisplayUnit
        let draft = inlineNetDisplayWeight(for: log.id)
        let exId = log.workoutExercise.exerciseId
        let lastWorking = exId.map {
            ProgressionAdvisor.lastWorkingSets(forExerciseId: $0, from: dataVM.completedSessions, limit: 1)
        } ?? []
        let suggestion = inlineProgressionSuggestion(for: log)
        return WarmupWorkingWeightResolver.resolve(
            draftDisplayWeight: draft > 0 ? draft : nil,
            displayUnit: unit,
            sessionLog: log,
            lastSessionWorkingWeightLb: lastWorking.first?.weight,
            progressionTargetLb: suggestion?.weight
        )
    }

    private func fallbackWarmupExercise(for log: ExerciseLog) -> Exercise? {
        guard let exerciseId = log.workoutExercise.exerciseId else { return nil }
        return Exercise(
            id: exerciseId,
            name: dataVM.displayName(for: log.workoutExercise),
            description: "",
            targetedMuscles: []
        )
    }

    @ViewBuilder
    private func warmupCalculatorSheet(exerciseIndex: Int) -> some View {
        if let logs = currentVM.currentSession?.exerciseLogs,
           logs.indices.contains(exerciseIndex),
           let exercise = libraryExercise(for: logs[exerciseIndex])
            ?? fallbackWarmupExercise(for: logs[exerciseIndex]) {
            let log = logs[exerciseIndex]
            let resolved = resolvedWarmupWorkingWeight(for: log)
            WarmupSetCalculatorSheet(
                exercise: exercise,
                displayUnit: userPreferences.weightDisplayUnit,
                initialWorkingWeightLb: resolved.storedPounds,
                needsManualTarget: resolved.storedPounds == nil,
                replaceExisting: WarmupWorkingWeightResolver.leadingWarmupCount(in: log) > 0,
                onInsert: { sets, replace in
                    currentVM.insertWarmupSets(
                        exerciseIndex: exerciseIndex,
                        sets: sets,
                        replaceExisting: replace
                    )
                }
            )
        } else {
            Text("Warm-up calculator unavailable")
                .padding()
        }
    }

    @ViewBuilder
    private func supersetPairingSheet(exerciseIndex: Int) -> some View {
        if let logs = currentVM.currentSession?.exerciseLogs,
           logs.indices.contains(exerciseIndex) {
            let source = logs[exerciseIndex]
            let nextIndex = exerciseIndex + 1
            let candidates: [SupersetPairingCandidate] = logs.enumerated().compactMap { index, log in
                guard index != exerciseIndex,
                      !log.workoutExercise.isSlotPlaceholder,
                      log.workoutExercise.exerciseId != nil
                else { return nil }
                return SupersetPairingCandidate(
                    index: index,
                    name: dataVM.displayName(for: log.workoutExercise),
                    isNext: index == nextIndex,
                    isPaired: log.supersetTag != nil
                )
            }
            SupersetPairingSheet(
                sourceName: dataVM.displayName(for: source.workoutExercise),
                sourceIsPaired: source.supersetTag != nil,
                candidates: candidates,
                onPair: { partnerIndex in
                    currentVM.pairSuperset(sourceIndex: exerciseIndex, partnerIndex: partnerIndex)
                },
                onUnlink: {
                    currentVM.unlinkSuperset(exerciseIndex: exerciseIndex)
                }
            )
        } else {
            Text("No exercises to pair")
                .padding()
        }
    }

    private func applySupersetAdvanceNotice(_ notice: SupersetAdvanceNotice) {
        withAnimation(.easeInOut(duration: 0.2)) {
            expandedExerciseIndex = notice.nextExerciseIndex
            supersetAdvanceToastMessage = notice.message
        }
        supersetAdvanceHapticTick += 1
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        AccessibilityNotification.Announcement(notice.message).post()
        _ = currentVM.consumeSupersetAdvanceNotice()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if supersetAdvanceToastMessage == notice.message {
                supersetAdvanceToastMessage = nil
            }
        }
    }

    private func beginEditingSet(exerciseIndex: Int, setIndex: Int) {
        guard let session = currentVM.currentSession,
              exerciseIndex < session.exerciseLogs.count,
              setIndex < session.exerciseLogs[exerciseIndex].loggedSets.count
        else { return }
        let set = session.exerciseLogs[exerciseIndex].loggedSets[setIndex]
        editingSetExerciseIndex = exerciseIndex
        editingSetIndex = setIndex
        editingSetId = set.id
        let unit = userPreferences.weightDisplayUnit
        editWeightDisplay = clampSignedNetDisplayForUser(
            WeightStoreConversion.displayValue(storedPounds: set.weight, unit: unit)
        )
        editReps = set.reps
        if let entry = set.unilateral {
            editLeftWeightDisplay = clampSignedNetDisplayForUser(
                WeightStoreConversion.displayValue(storedPounds: entry.leftWeight, unit: unit)
            )
            editRightWeightDisplay = clampSignedNetDisplayForUser(
                WeightStoreConversion.displayValue(storedPounds: entry.rightWeight, unit: unit)
            )
            editLeftReps = entry.leftReps
            editRightReps = entry.rightReps
        }
        if set.dropSegments.isEmpty {
            editSetType = set.setType == .dropSet ? .working : set.setType
        } else {
            editSetType = .working
        }
        DispatchQueue.main.async {
            if set.unilateral != nil {
                numericFieldFocus = .editLeftWeight
            } else if set.weight == 0 {
                numericFieldFocus = .editReps
            } else {
                numericFieldFocus = .editWeight
            }
        }
    }

    private var editSaveDisabled: Bool {
        if editingSetHasUnilateral {
            return editLeftReps <= 0 && editRightReps <= 0
        }
        return editReps <= 0
    }

    private var editingSetHasUnilateral: Bool {
        guard let exIdx = editingSetExerciseIndex,
              let sIdx = editingSetIndex,
              let session = currentVM.currentSession,
              exIdx < session.exerciseLogs.count,
              sIdx < session.exerciseLogs[exIdx].loggedSets.count
        else { return false }
        return UnilateralLogging.isUnilateral(
            log: session.exerciseLogs[exIdx],
            exercises: dataVM.globalExercises
        ) && session.exerciseLogs[exIdx].loggedSets[sIdx].unilateral != nil
    }

    private func confirmEditingSet() {
        guard let exIdx = editingSetExerciseIndex, let sIdx = editingSetIndex else { return }
        let typeArg: ExerciseSetType? = {
            guard let session = currentVM.currentSession,
                  exIdx < session.exerciseLogs.count,
                  sIdx < session.exerciseLogs[exIdx].loggedSets.count
            else { return nil }
            return session.exerciseLogs[exIdx].loggedSets[sIdx].dropSegments.isEmpty ? editSetType : nil
        }()
        if editingSetHasUnilateral {
            guard editLeftReps > 0 || editRightReps > 0 else { return }
            let unit = userPreferences.weightDisplayUnit
            let entry = UnilateralSetEntry(
                leftWeight: WeightStoreConversion.storedPounds(
                    displayValue: clampSignedNetDisplayForUser(editLeftWeightDisplay),
                    unit: unit
                ),
                leftReps: editLeftReps,
                rightWeight: WeightStoreConversion.storedPounds(
                    displayValue: clampSignedNetDisplayForUser(editRightWeightDisplay),
                    unit: unit
                ),
                rightReps: editRightReps
            )
            currentVM.updateUnilateralSet(exerciseIndex: exIdx, setIndex: sIdx, entry: entry, setType: typeArg)
            clearEditingSet()
            return
        }
        guard editReps > 0 else { return }
        let unit = userPreferences.weightDisplayUnit
        let stored = WeightStoreConversion.storedPounds(
            displayValue: clampSignedNetDisplayForUser(editWeightDisplay),
            unit: unit
        )
        currentVM.updateSet(exerciseIndex: exIdx, setIndex: sIdx, weight: stored, reps: editReps, setType: typeArg)
        clearEditingSet()
    }

    @ViewBuilder
    private func unilateralEditFields(fieldPadding: EdgeInsets) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: CarbideSpacing.xs) {
                Text("L")
                    .font(.caption.weight(.bold))
                    .frame(width: 16, alignment: .leading)
                TextField("Wt", value: $editLeftWeightDisplay, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad)
                    .focused($numericFieldFocus, equals: .editLeftWeight)
                    .multilineTextAlignment(.trailing)
                    .carbideTabularNumericPill()
                    .frame(minWidth: CarbideHitTarget.minimum, minHeight: CarbideHitTarget.minimum)
                    .padding(fieldPadding)
                    .background(FitlogPalette.subtleFill)
                    .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                    .carbideTapTarget()
                    .accessibilityLabel("Left weight")
                TextField("Reps", value: $editLeftReps, format: .number)
                    .keyboardType(.numberPad)
                    .focused($numericFieldFocus, equals: .editLeftReps)
                    .multilineTextAlignment(.center)
                    .carbideTabularNumericPill()
                    .frame(minWidth: CarbideHitTarget.minimum, minHeight: CarbideHitTarget.minimum)
                    .padding(fieldPadding)
                    .background(FitlogPalette.subtleFill)
                    .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                    .carbideTapTarget()
                    .accessibilityLabel("Left reps")
            }
            HStack(spacing: CarbideSpacing.xs) {
                Text("R")
                    .font(.caption.weight(.bold))
                    .frame(width: 16, alignment: .leading)
                TextField("Wt", value: $editRightWeightDisplay, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad)
                    .focused($numericFieldFocus, equals: .editRightWeight)
                    .multilineTextAlignment(.trailing)
                    .carbideTabularNumericPill()
                    .frame(minWidth: CarbideHitTarget.minimum, minHeight: CarbideHitTarget.minimum)
                    .padding(fieldPadding)
                    .background(FitlogPalette.subtleFill)
                    .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                    .carbideTapTarget()
                    .accessibilityLabel("Right weight")
                TextField("Reps", value: $editRightReps, format: .number)
                    .keyboardType(.numberPad)
                    .focused($numericFieldFocus, equals: .editRightReps)
                    .multilineTextAlignment(.center)
                    .carbideTabularNumericPill()
                    .frame(minWidth: CarbideHitTarget.minimum, minHeight: CarbideHitTarget.minimum)
                    .padding(fieldPadding)
                    .background(FitlogPalette.subtleFill)
                    .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                    .carbideTapTarget()
                    .accessibilityLabel("Right reps")
            }
        }
    }

    /// Leaves edit mode even with dirty fields — Cancel must always be an exit.
    private func cancelEditingSet() {
        fitlogDismissKeyboard()
        numericFieldFocus = nil
        clearEditingSet()
    }

    private func clearEditingSet() {
        editingSetExerciseIndex = nil
        editingSetIndex = nil
        editingSetId = nil
        editWeightDisplay = 0
        editReps = 0
        editSetType = .working
        editLeftWeightDisplay = 0
        editLeftReps = 0
        editRightWeightDisplay = 0
        editRightReps = 0
    }

    private func clearEditingSetIfNeeded(setId: UUID) {
        if editingSetId == setId {
            clearEditingSet()
        }
    }

    // MARK: - Contextual banners

    private var unresolvedSlotCount: Int {
        currentVM.currentSession?.exerciseLogs.filter { $0.workoutExercise.isSlotPlaceholder }.count ?? 0
    }

    private var visibleContextualBanner: ActiveWorkoutContextualBanner? {
        ActiveWorkoutBannerArbitration.visibleBanner(
            unresolvedCount: unresolvedSlotCount,
            restCompleteMessage: restCompleteBannerMessage,
            restTimerActive: currentVM.isRestCountdownActive,
            sessionLoggedSetCount: sessionLoggedSetCount,
            hasPrimaryExercise: primaryExerciseLogIndex != nil
        )
    }

    private var showsInListCoachingBanner: Bool {
        switch visibleContextualBanner {
        case .firstSet, .nextExercise:
            return true
        case .unresolvedSlots, .restComplete, .none:
            return false
        }
    }

    @ViewBuilder
    private var contextualBannerAboveExercise: some View {
        switch visibleContextualBanner {
        case .unresolvedSlots:
            unresolvedSlotsBanner
        case .restComplete:
            restCompleteNextUpBanner
        case .firstSet, .nextExercise, .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private var unresolvedSlotsBanner: some View {
        if let session = currentVM.currentSession, unresolvedSlotCount > 0 {
            HStack(spacing: CarbideSpacing.sm) {
                Image(systemName: "exclamationmark.circle")
                    .foregroundStyle(FitlogPalette.caution)
                    .accessibilityHidden(true)
                Text(ActiveWorkoutBannerArbitration.unresolvedSlotsCopy(count: unresolvedSlotCount))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FitlogPalette.primaryText)
                Spacer(minLength: CarbideSpacing.xs)
                Button("Choose") {
                    if let first = session.exerciseLogs.first(where: { $0.workoutExercise.isSlotPlaceholder }) {
                        resolveSlotSelection = ResolveSlotWE(workoutExerciseId: first.workoutExercise.id, templateSlotId: first.workoutExercise.templateSlotId)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityLabel("Choose exercise for open row")
                .accessibilityHint("Opens the exercise picker for the next open exercise")
            }
            .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(FitlogPalette.cardBorder)
                    .frame(height: CarbideSpacing.hairlineDividerHeight)
            }
            .accessibilityElement(children: .contain)
        }
    }

    @ViewBuilder
    private var restCompleteNextUpBanner: some View {
        if let msg = restCompleteBannerMessage {
            HStack(spacing: 10) {
                Image(systemName: "bell")
                    .foregroundStyle(FitlogPalette.accent)
                    .accessibilityHidden(true)
                Text(msg)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: CarbideSpacing.xs)
            }
            .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(FitlogPalette.cardBorder)
                    .frame(height: CarbideSpacing.hairlineDividerHeight)
            }
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(msg)
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func supersetLetter(for log: ExerciseLog) -> String? {
        guard let session = currentVM.currentSession else { return nil }
        return SupersetPairing.letter(for: log, in: session)
    }

    @ViewBuilder
    private func autoAdvanceStayRow(log: ExerciseLog) -> some View {
        if pendingAutoAdvanceLogId == log.id {
            VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
                Text("Last set logged. Next exercise starts when rest ends.")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                Button("Stay for another set") {
                    autoAdvanceHeldLogIds.insert(log.id)
                    pendingAutoAdvanceLogId = nil
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .carbideTapTarget()
                .accessibilityHint("Keeps you on this exercise so you can log more than the plan")
            }
        }
    }

    @ViewBuilder
    private func currentAndPreviousSetsSection(
        exerciseIndex: Int,
        log: ExerciseLog
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sets")
                .font(.subheadline.weight(.semibold))

            if !log.loggedSets.isEmpty,
               !CardioWorkoutExerciseHelpers.isCardioLoggingRow(
                log.workoutExercise,
                exercises: dataVM.globalExercises
               ) {
                ActiveWorkoutSetTableHeader()
                    .padding(.horizontal, CarbideSpacing.xxs)
            }

            if UnilateralLogging.isUnilateral(log: log, exercises: dataVM.globalExercises),
               let exerciseId = log.workoutExercise.exerciseId,
               let caption = UnilateralPersonalRecordDetector.compactPRCaption(
                records: UnilateralPersonalRecordDetector.records(
                    exerciseId: exerciseId,
                    sessions: dataVM.completedSessions
                ),
                unit: userPreferences.weightDisplayUnit
               ) {
                UnilateralPRCaption(caption: caption)
            }

            if log.loggedSets.isEmpty {
                Text("No sets logged yet")
                    .foregroundStyle(.secondary)
                    .italic()
            }
        }
    }

    @ViewBuilder
    private func loggedSetListRows(
        exerciseIndex: Int,
        log: ExerciseLog,
        previousSets: [LoggedSet]
    ) -> some View {
        ForEach(Array(log.loggedSets.enumerated()), id: \.element.id) { setIndex, set in
            interactiveLoggedSetRow(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                chronologicalSetNumber: setIndex + 1,
                set: set,
                previousSets: previousSets,
                currentSets: log.loggedSets,
                isHighlighted: set.id == highlightedLoggedSetId,
                onDelete: {
                    deleteLoggedSet(
                        exerciseIndex: exerciseIndex,
                        setIndex: setIndex,
                        set: set
                    )
                }
            )
            .loggedSetSwipeToDelete(label: "Delete set \(setIndex + 1)") {
                deleteLoggedSet(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    set: set
                )
            }
            .moveDisabled(true)
            .listRowInsets(EdgeInsets(top: 0, leading: CarbideSpacing.screenHorizontalMargin, bottom: 0, trailing: CarbideSpacing.screenHorizontalMargin))
            .listRowBackground(FitlogPalette.canvas)
        }
    }

    private func setsChartRow(log: ExerciseLog) -> some View {
        ExercisePerformanceChart(
            loggedSets: log.loggedSets,
            unit: userPreferences.weightDisplayUnit,
            suggestion: inlineProgressionSuggestion(for: log)
        )
        .moveDisabled(true)
        .listRowInsets(EdgeInsets(top: CarbideSpacing.xxs, leading: CarbideSpacing.screenHorizontalMargin, bottom: 6, trailing: CarbideSpacing.screenHorizontalMargin))
        .listRowBackground(FitlogPalette.canvas)
    }

    private func triggerHighlightForLastSet(exerciseIndex: Int) {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              exerciseIndex < logs.count,
              let id = logs[exerciseIndex].loggedSets.last?.id
        else { return }
        highlightedLoggedSetId = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) {
            if highlightedLoggedSetId == id {
                highlightedLoggedSetId = nil
            }
        }
    }

    private func previousSessionSets(for log: ExerciseLog, exerciseIndex: Int) -> [LoggedSet] {
        priorPerformance(for: log, exerciseIndex: exerciseIndex)?.sets
            ?? lastCompletedLog(for: log)?.loggedSets
            ?? []
    }

    private func upcomingSetIndexLabel(for log: ExerciseLog) -> some View {
        Text("\(log.loggedSets.count + 1)")
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(FitlogPalette.secondaryText)
            .frame(width: 28, alignment: .leading)
            .accessibilityLabel("Set \(log.loggedSets.count + 1)")
    }

    private func unilateralStepperSide(for logId: UUID) -> ExerciseSide {
        switch numericFieldFocus {
        case .inlineLeftWeight(let id) where id == logId,
             .inlineLeftReps(let id) where id == logId:
            return .left
        case .inlineRightWeight(let id) where id == logId,
             .inlineRightReps(let id) where id == logId:
            return .right
        default:
            return unilateralLastSideByLogId[logId] ?? .left
        }
    }

    private func clearUnilateralNumericFocusIfNeeded(logId: UUID) {
        switch numericFieldFocus {
        case .inlineLeftWeight(let id), .inlineLeftReps(let id), .inlineRightWeight(let id), .inlineRightReps(let id):
            if id == logId {
                numericFieldFocus = nil
            }
        default:
            break
        }
    }

    private func unilateralRequestedFocus(for logId: UUID) -> UnilateralSetEntryField? {
        switch numericFieldFocus {
        case .inlineLeftWeight(let id) where id == logId: return .leftWeight
        case .inlineLeftReps(let id) where id == logId: return .leftReps
        case .inlineRightWeight(let id) where id == logId: return .rightWeight
        case .inlineRightReps(let id) where id == logId: return .rightReps
        default: return nil
        }
    }

    private func showsInlineSteppers(for logId: UUID) -> Bool {
        if revealedStepperLogId == logId { return true }
        switch numericFieldFocus {
        case .inlineWeight(let id), .inlineReps(let id), .inlineAdded(let id), .inlineAssisted(let id),
             .inlineLeftWeight(let id), .inlineLeftReps(let id), .inlineRightWeight(let id), .inlineRightReps(let id):
            return id == logId
        default:
            return false
        }
    }

    private func inlineEffortColumn(logId: UUID) -> some View {
        let effortLabel = userPreferences.effortInputStyle.label
        let summary: String = {
            guard let rpeVal = draftStore.rpeByLogId[logId] else { return effortLabel }
            let display = userPreferences.effortInputStyle.displayValue(fromRPE: rpeVal)
            if abs(display - Double(Int(display))) < 0.001 {
                return "\(effortLabel) \(Int(display))"
            }
            return String(format: "%@ %.1f", effortLabel, display)
        }()
        return Button {
            if draftStore.rpeExpandedLogIds.contains(logId) {
                draftStore.rpeExpandedLogIds.remove(logId)
            } else {
                draftStore.rpeExpandedLogIds.insert(logId)
            }
        } label: {
            Text(summary)
                .carbideCaption()
                .fontWeight(.semibold)
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(summary)
        .accessibilityHint("Shows or hides the optional \(effortLabel) picker")
    }

    private func upcomingPreviousSetCell(
        exerciseIndex: Int,
        log: ExerciseLog,
        logId: UUID,
        unit: WeightDisplayUnit
    ) -> some View {
        let previous = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: log.loggedSets.count,
            currentSets: log.loggedSets,
            previousSets: previousSessionSets(for: log, exerciseIndex: exerciseIndex),
            upcomingSetType: draftStore.setTypeByLogId[logId] ?? .working
        )
        return PreviousSetColumnCell(
            setNumber: log.loggedSets.count + 1,
            previousSet: previous,
            unit: unit,
            onFill: { set in
                applyPreviousSetFillToUpcomingDraft(set, log: log)
            }
        )
    }

    @ViewBuilder
    private func strengthLoggedSetTableRow(
        exerciseIndex: Int,
        setIndex: Int,
        chronologicalSetNumber: Int,
        set: LoggedSet,
        previousSets: [LoggedSet],
        currentSets: [LoggedSet]
    ) -> some View {
        let unit = userPreferences.weightDisplayUnit
        let previous = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: setIndex,
            currentSets: currentSets,
            previousSets: previousSets
        )
        let displayWeight = WeightStoreConversion.displayValue(storedPounds: set.weight, unit: unit)

        HStack(alignment: .center, spacing: 6) {
            Text("\(chronologicalSetNumber)")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.secondaryText)
                .frame(width: 28, alignment: .leading)
            PreviousSetColumnCell(
                setNumber: chronologicalSetNumber,
                previousSet: previous,
                unit: unit,
                onFill: { previousSet in
                    applyPreviousSetFillToLoggedSet(
                        previousSet,
                        exerciseIndex: exerciseIndex,
                        setIndex: setIndex
                    )
                }
            )
            Button {
                beginEditingSet(exerciseIndex: exerciseIndex, setIndex: setIndex)
            } label: {
                HStack(spacing: 6) {
                    if let entry = set.unilateral {
                        UnilateralLoggedSetSummary(entry: entry, unit: unit)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(WeightStoreConversion.formatDisplay(displayWeight))
                            .font(.caption.weight(.medium).monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(minWidth: 44, maxWidth: .infinity, alignment: .trailing)
                        Text(PreviousSetColumnLookup.repsColumnLabel(for: set))
                            .font(.caption.weight(.medium).monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(width: set.setType == .timed ? 44 : 36, alignment: .center)
                    }
                    if let badge = WorkoutSetTypeCycle.compactBadge(for: set.setType) ?? set.setTypeBadgeLabel {
                        Text(badge)
                            .carbideCaption()
                            .fontWeight(.bold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(chipColor(for: set.setType).opacity(InlineSetTypeBadgeContrast.badgeTintOpacity))
                            .foregroundStyle(FitlogPalette.primaryText)
                            .clipShape(Capsule())
                            .accessibilityLabel(set.setType.logPickerLabel)
                    }
                    if let rpeLabel = loggedSetRpeLabel(set) {
                        Text(rpeLabel)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .lineLimit(1)
                    }
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FitlogPalette.emerald)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: CarbideHitTarget.minimum, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                loggedSetRowAccessibilityLabel(
                    chronologicalSetNumber: chronologicalSetNumber,
                    set: set,
                    unit: unit
                )
            )
            .accessibilityHint("Edits this logged set")
        }
        .frame(minHeight: CarbideHitTarget.minimum)
    }

    private func applyPreviousSetFillToUpcomingDraft(_ previous: LoggedSet, log: ExerciseLog) {
        guard let fill = PreviousSetColumnLookup.fillValues(from: previous) else { return }
        let logId = log.id
        let unit = userPreferences.weightDisplayUnit
        let netDisplay = clampSignedNetDisplayForUser(
            WeightStoreConversion.displayValue(storedPounds: fill.storedPounds, unit: unit)
        )
        let alreadyBodyweight = draftStore.bodyweightModeLogIds.contains(logId)
        let wantsBodyweight = alreadyBodyweight
            || netDisplay < 0
            || (netDisplay <= 0 && shouldSuggestBodyweightMode(for: log))
        if wantsBodyweight {
            draftStore.bodyweightModeLogIds.insert(logId)
            applyLoggedSetToInlineDraft(previous, logId: logId)
        } else {
            draftStore.bodyweightModeLogIds.remove(logId)
            draftStore.bodyweightAddedByLogId.removeValue(forKey: logId)
            draftStore.bodyweightAssistedByLogId.removeValue(forKey: logId)
            draftStore.weightByLogId[logId] = WeightStoreConversion.clampNonNegativeDisplay(netDisplay, unit: unit)
        }
        draftStore.repsByLogId[logId] = fill.reps
        if let entry = previous.unilateral {
            applyUnilateralEntryToDraft(entry, logId: logId)
        }
        let currentType = draftStore.setTypeByLogId[logId] ?? .working
        draftStore.setTypeByLogId[logId] = PreviousSetColumnLookup.resolvedFillSetType(
            current: currentType,
            previous: fill.setType
        )
        seedInlineText(for: logId)
        draftStore.initializedLogIds.insert(logId)
    }

    private func applyPreviousSetFillToLoggedSet(
        _ previous: LoggedSet,
        exerciseIndex: Int,
        setIndex: Int
    ) {
        guard let fill = PreviousSetColumnLookup.fillValues(from: previous) else { return }
        let currentType: ExerciseSetType = {
            guard let session = currentVM.currentSession,
                  exerciseIndex < session.exerciseLogs.count,
                  setIndex < session.exerciseLogs[exerciseIndex].loggedSets.count
            else { return .working }
            return session.exerciseLogs[exerciseIndex].loggedSets[setIndex].setType
        }()
        let resolvedType = PreviousSetColumnLookup.resolvedFillSetType(
            current: currentType,
            previous: fill.setType
        )
        let logIsUnilateral = currentVM.currentSession.map { session in
            exerciseIndex < session.exerciseLogs.count
                && UnilateralLogging.isUnilateral(
                    log: session.exerciseLogs[exerciseIndex],
                    exercises: dataVM.globalExercises
                )
        } ?? false
        if logIsUnilateral {
            currentVM.updateUnilateralSet(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                entry: previous.unilateral ?? UnilateralSetEntry.mirroring(previous),
                setType: resolvedType
            )
        } else {
            currentVM.updateSet(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                weight: fill.storedPounds,
                reps: fill.reps,
                setType: resolvedType
            )
        }
        if editingSetExerciseIndex == exerciseIndex, editingSetIndex == setIndex {
            let unit = userPreferences.weightDisplayUnit
            editWeightDisplay = clampSignedNetDisplayForUser(
                WeightStoreConversion.displayValue(storedPounds: fill.storedPounds, unit: unit)
            )
            editReps = fill.reps
            editSetType = resolvedType == .dropSet ? .working : resolvedType
        }
    }

    /// Returns the most recent completed `ExerciseLog` for this exercise:
    /// - Prefer sessions from the same workout as the current session.
    /// - If none exist, fall back to any workout that includes the exercise.
    private func lastCompletedLog(for currentLog: ExerciseLog) -> ExerciseLog? {
        guard let currentWorkoutId = currentVM.currentSession?.workout.id else {
            return nil
        }
        let allSessions = dataVM.completedSessions

        let matchIds: Set<UUID> = {
            var s = Set<UUID>()
            if let eid = currentLog.workoutExercise.exerciseId { s.insert(eid) }
            if let sid = currentLog.workoutExercise.snapshot?.exerciseId { s.insert(sid) }
            return s
        }()
        guard !matchIds.isEmpty else { return nil }

        func logMatchesPastEntry(_ log: ExerciseLog) -> Bool {
            if let eid = log.workoutExercise.exerciseId, matchIds.contains(eid) { return true }
            if let sid = log.workoutExercise.snapshot?.exerciseId, matchIds.contains(sid) { return true }
            return false
        }

        func latestLog(in sessions: [WorkoutSession]) -> ExerciseLog? {
            var latest: (ExerciseLog, Date)?

            for session in sessions {
                for log in session.exerciseLogs where logMatchesPastEntry(log) {
                    // Only consider logs that actually have sets logged.
                    guard let lastSetTime = log.loggedSets.max(by: { $0.timestamp < $1.timestamp })?.timestamp else {
                        continue
                    }

                    if let existing = latest {
                        if lastSetTime > existing.1 {
                            latest = (log, lastSetTime)
                        }
                    } else {
                        latest = (log, lastSetTime)
                    }
                }
            }

            return latest?.0
        }

        // 1. Prefer sessions from the same workout template.
        let sameWorkoutSessions = allSessions.filter { $0.workout.id == currentWorkoutId }
        if let log = latestLog(in: sameWorkoutSessions) {
            return log
        }

        // 2. Fall back to any workout that includes this exercise.
        return latestLog(in: allSessions)
    }

    private func loggedSetRpeLabel(_ set: LoggedSet) -> String? {
        LoggedSetEffortLabel.text(storedRPE: set.rpe, style: userPreferences.effortInputStyle)
    }

    private func loggedSetRowAccessibilityLabel(
        chronologicalSetNumber: Int,
        set: LoggedSet,
        unit: WeightDisplayUnit
    ) -> String {
        var parts = [
            "Set \(chronologicalSetNumber)",
            set.weightRepsDisplaySummary(displayUnit: unit),
        ]
        if WorkoutSetTypeCycle.compactBadge(for: set.setType) != nil || set.setTypeBadgeLabel != nil {
            parts.append(set.setType.logPickerLabel)
        }
        if let effort = loggedSetRpeLabel(set) {
            parts.append(effort)
        }
        return parts.joined(separator: ", ")
    }

    private func scheduleCelebratedPRDismiss(for event: PersonalRecordEvent) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
            if celebratedPREvent?.id == event.id, !showPRCompareSheet {
                celebratedPREvent = nil
                celebratedPRSetId = nil
            }
        }
    }

    private func loggedSetId(matching event: PersonalRecordEvent) -> UUID? {
        guard let logs = currentVM.currentSession?.exerciseLogs else { return nil }
        var latest: LoggedSet?
        for log in logs {
            let exerciseId = log.workoutExercise.exerciseId ?? log.workoutExercise.snapshot?.exerciseId
            guard exerciseId == event.exerciseId else { continue }
            for set in log.loggedSets {
                if set.timestamp == event.timestamp {
                    return set.id
                }
                if latest == nil || set.timestamp >= latest!.timestamp {
                    latest = set
                }
            }
        }
        return latest?.id
    }

    /// Shows the recommended configuration for each set in this workout, if any.
    private func recommendedConfigurationRow(for workoutExercise: WorkoutExercise, includeListRowInsets: Bool = true) -> some View {
        let body = VStack(alignment: .leading, spacing: 6) {
            Text("Recommended configuration for this workout")
                .font(.subheadline)
                .fontWeight(.semibold)
            ForEach(Array(0..<workoutExercise.recommendedSets), id: \.self) { setIndex in
                let summary = configurationSummaryForSet(workoutExercise: workoutExercise, setIndex: setIndex)
                HStack(alignment: .top, spacing: CarbideSpacing.xs) {
                    Text("Set \(setIndex + 1)")
                        .carbideCaption()
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .leading)
                    if summary.isEmpty {
                        Text("—")
                            .carbideCaption()
                            .foregroundStyle(.tertiary)
                    } else {
                        Text(summary)
                            .carbideCaption()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 10))

        return Group {
            if includeListRowInsets {
                body.listRowInsets(EdgeInsets(top: CarbideSpacing.xs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xs, trailing: CarbideSpacing.screenHorizontalMargin))
            } else {
                body
            }
        }
    }

    private func configurationSummaryForSet(workoutExercise: WorkoutExercise, setIndex: Int) -> String {
        guard setIndex < workoutExercise.recommendedConfigBySet.count else { return "" }
        let config = workoutExercise.recommendedConfigBySet[setIndex]
        guard !config.isEmpty else { return "" }
        let parts: [String] = workoutExercise.configurationFields.compactMap { (field: String) -> String? in
            guard let value = config[field], !value.isEmpty else { return nil }
            return "\(field): \(value)"
        }
        return parts.joined(separator: ", ")
    }

    // MARK: - Status helpers

    private func isExerciseActive(_ log: ExerciseLog) -> Bool {
        guard let session = currentVM.currentSession,
              let id = log.workoutExercise.exerciseId else { return false }
        return session.activeExerciseIds.contains(id)
    }

    private func isExerciseCompleted(_ log: ExerciseLog) -> Bool {
        guard let session = currentVM.currentSession,
              let id = log.workoutExercise.exerciseId else { return false }
        return session.completedExerciseIds.contains(id)
    }

    private var isSupersetRoundActive: Bool {
        if ActiveExerciseRound.isSupersetRound(currentVM.currentSession?.activeExerciseIds ?? []) {
            return true
        }
        return currentVM.currentSession?.exerciseLogs.contains { $0.supersetTag != nil } ?? false
    }

    private func isPrimaryExercise(_ log: ExerciseLog) -> Bool {
        guard let session = currentVM.currentSession,
              let id = log.workoutExercise.exerciseId else { return false }
        return session.activeExerciseIds.first == id
    }

    private func statusDot(for log: ExerciseLog) -> some View {
        let color: Color
        if isExerciseCompleted(log) {
            color = FitlogPalette.success
        } else if isPrimaryExercise(log) {
            color = FitlogPalette.ice
        } else if isExerciseActive(log) {
            color = FitlogPalette.ice
        } else if !log.loggedSets.isEmpty {
            color = FitlogPalette.steel
        } else {
            color = .secondary
        }
        return Circle()
            .fill(color)
            .frame(width: 8, height: 8)
    }

    private func chipColor(for setType: ExerciseSetType) -> Color {
        switch setType {
        case .warmup: return FitlogPalette.caution
        case .dropSet: return FitlogPalette.accent
        case .failure: return FitlogPalette.destructive
        case .timed: return FitlogPalette.accent
        case .amrap: return FitlogPalette.highlight
        case .working: return .secondary
        case .intervalWork: return FitlogPalette.chartSecondary
        case .intervalRest: return FitlogPalette.caution
        case .steadyState: return FitlogPalette.success
        }
    }

}

// MARK: - Finish guard dialogs (extracted for Swift type-checker)

private struct PullUpFinishGuardAlerts: ViewModifier {
    @Binding var showFinishConfirmation: Bool
    @Binding var showFinishEmptyConfirm: Bool
    let unresolvedExerciseNames: [String]
    let onProceedAfterUnresolved: () -> Void
    let onProceedAfterEmpty: () -> Void

    func body(content: Content) -> some View {
        content
            .alert("Finish workout?", isPresented: $showFinishConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Finish anyway", role: .destructive, action: onProceedAfterUnresolved)
            } message: {
                Text("These still need attention: \(unresolvedExerciseNames.joined(separator: ", ")).")
            }
            .confirmationDialog(
                "Finish without logging any sets?",
                isPresented: $showFinishEmptyConfirm,
                titleVisibility: .visible
            ) {
                Button("Finish anyway", role: .destructive, action: onProceedAfterEmpty)
                Button("Cancel", role: .cancel) {}
            }
    }
}

/// Keeps Live Activity skip handling out of the sheet's already-large `body` type-check.
private struct RestSkipAutoAdvanceModifier: ViewModifier {
    let epoch: UInt64
    let onSkip: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: epoch) { _, _ in
            onSkip()
        }
    }
}
