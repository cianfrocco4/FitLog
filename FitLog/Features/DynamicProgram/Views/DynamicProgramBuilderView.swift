//
//  DynamicProgramBuilderView.swift
//  FitLog
//
//  Streamlined 3-step wizard for dynamic / periodized programs (AI or manual).
//

import SwiftData
import SwiftUI

// MARK: - Wizard pickers

private enum DPGoalPick: String, CaseIterable, Identifiable {
    case buildMuscle = "Build muscle & size"
    case strength = "Get stronger (strength focus)"
    case fatLoss = "Fat loss / conditioning"
    case general = "General fitness & health"
    case performance = "Athletic / sport performance"
    var id: String { rawValue }
}

private enum DPEquipmentPick: String, CaseIterable, Identifiable {
    case fullGym = "Full gym (machines + free weights)"
    case homeFreeWeights = "Home — barbell, dumbbells, bench"
    case dumbbellsOnly = "Home — dumbbells only"
    case bodyweight = "Mostly bodyweight"
    case minimal = "Very limited equipment"
    var id: String { rawValue }
}

private enum DPSplitPick: String, CaseIterable, Identifiable {
    case noPreference = "No preference — you decide"
    case pushPullLegs = "Push / Pull / Legs"
    case upperLower = "Upper / Lower"
    case fullBody = "Full body"
    case broSplit = "Muscle group (bro) split"
    var id: String { rawValue }
}

private enum DPExperiencePick: String, CaseIterable, Identifiable {
    case beginner = "Beginner"
    case intermediate = "Intermediate"
    case advanced = "Advanced"
    var id: String { rawValue }
}

private enum DPSessionDurationPick: String, CaseIterable, Identifiable {
    case unspecified = "No preference"
    case m30 = "~30 minutes per session"
    case m45 = "~45 minutes per session"
    case m60 = "~60 minutes per session"
    case m75 = "~75 minutes per session"
    case m90 = "~90+ minutes per session"
    var id: String { rawValue }
}

private enum DPIntensityPick: String, CaseIterable, Identifiable {
    case balanced = "Balanced (mix of heavy and moderate)"
    case heavy = "Heavier loads, lower reps"
    case moderate = "Moderate loads, controlled reps (RPE ~7–8)"
    case lighterVolume = "Lighter loads, higher reps / more volume"
    var id: String { rawValue }
}

private enum DPProgressionPick: String, CaseIterable, Identifiable {
    case linear = "Linear / add weight when form is solid"
    case doubleProgression = "Double progression (reps then weight)"
    case autoregulated = "Autoregulated (e.g. top set + back-offs)"
    case noPreference = "No preference — you decide"
    var id: String { rawValue }
}

private enum DPDeloadPick: String, CaseIterable, Identifiable {
    case none = "Not specified"
    case everyFourth = "Lighter week about every 4th week"
    case asNeeded = "Deload when I feel run-down"
    case manual = "I’ll manage deloads myself"
    var id: String { rawValue }
}

// MARK: - View

struct DynamicProgramBuilderView: View {
    @Bindable var viewModel: DynamicProgramBuilderViewModel
    /// When true (Advanced Builder path), hide the AI/Manual segmented control.
    var hidesBuilderModePicker: Bool = false
    /// Saved-split and active-program editors skip the entry screen, so they keep Ramp-in.
    var isDirectEditorRoot: Bool = false
    /// Dismisses the full builder sheet (not just a nested navigation destination).
    var onDismissBuilder: (() -> Void)? = nil
    @EnvironmentObject private var aiService: AIService
    @Environment(DataManager.self) private var dataManager
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @State private var confirmClearDynamicProgram = false
    @State private var showApplyReviewSheet = false
    @State private var showSavedPresetBrowser = false
    @State private var showSavePresetAlert = false
    @State private var presetSaveName = ""
    @State private var presetSavedMessage: String?
    @State private var showPaywall = false
    @State private var showDayEditorSheet = false
    @State private var confirmResetToGenerated = false
    @State private var showFullCalendarSheet = false
    @State private var showPhaseGoalsSheet = false
    @State private var showManualToolsSheet = false
    @State private var expandReviewNotice = false
    @State private var phaseGoalCommitTick = 0
    @State private var showInjuryLimitations = false

    private var calendar: Calendar { .current }

    private var maxSessionsAllowed: Int {
        CoachScheduleSync.maxSessions(for: viewModel.request.splitInput.preferredWeekdays)
    }

    private var builderModeHelp: String {
        switch viewModel.builderMode {
        case .aiGenerate:
            return "AI (when configured) or local presets draft your rotation. Everything stays editable before you save to Plan."
        case .manualBuild:
            return "Creates a blank rotation from your schedule so you can add exercises without calling AI."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            InjuryLimitationSummaryChip(
                text: InjuryLimitationGuardrailEngine.summaryChipText(
                    trainingLimitations: trainingLimitationsModel.active
                ),
                onEdit: { showInjuryLimitations = true }
            )
            .padding(.horizontal)
            .padding(.top, 8)

            if hidesBuilderModePicker {
                // Guided Coach lands directly on review — skip Essentials/Structure chrome.
                reviewAndEditStep
            } else {
                wizardStepIndicator
                    .padding(.horizontal)
                    .padding(.top, 8)

                TabView(selection: $viewModel.wizardStep) {
                    essentialsStep.tag(DynamicProgramBuilderViewModel.WizardStep.essentials)
                    structureStep.tag(DynamicProgramBuilderViewModel.WizardStep.structure)
                    reviewAndEditStep.tag(DynamicProgramBuilderViewModel.WizardStep.reviewAndEdit)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut(duration: 0.22), value: viewModel.wizardStep)

                if viewModel.wizardStep != .reviewAndEdit {
                    livePreviewChip
                        .padding(.horizontal)
                        .padding(.bottom, 4)
                }

                wizardChromeBar
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.wizardStep == .reviewAndEdit {
                ProgramBuilderFloatingActionBar(
                    summaryLine: viewModel.liveSummaryLine,
                    validationResult: viewModel.programValidationResult,
                    primaryTitle: viewModel.generatedProgram == nil
                        ? (viewModel.builderMode == .aiGenerate ? "Generate" : "Create draft")
                        : ProgramReviewPresentation.saveToPlanTitle,
                    isPrimaryDisabled: reviewPrimaryDisabled,
                    isLoading: viewModel.isGenerating || viewModel.isConnectingToProxy || viewModel.isApplying,
                    pinsPrimaryOnly: viewModel.generatedProgram != nil,
                    onPrimary: handleReviewPrimaryAction
                )
            }
        }
        .navigationTitle(hidesBuilderModePicker ? ProgramReviewPresentation.screenTitle : ProgramBuilderCopy.customBuildTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsReviewActionsMenu {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if viewModel.generatedProgram != nil, viewModel.wizardStep == .reviewAndEdit {
                            if viewModel.canUndo {
                                Button {
                                    _ = viewModel.undoLastEdit()
                                } label: {
                                    Label("Undo", systemImage: "arrow.uturn.backward")
                                }
                                .accessibilityLabel("Undo last edit")
                            }
                            if viewModel.canResetToGenerated {
                                Button {
                                    confirmResetToGenerated = true
                                } label: {
                                    Label("Reset", systemImage: "arrow.counterclockwise")
                                }
                                .accessibilityLabel("Reset to generated program")
                            }
                            Button("Save as Preset") {
                                presetSaveName = viewModel.request.programName
                                showSavePresetAlert = true
                            }
                            .accessibilityLabel("Save rotation as preset")
                            .accessibilityHint("Saves the rotation for reuse. Does not add this program to your Plan.")
                        }
                        if !hidesBuilderModePicker {
                            Button {
                                showSavedPresetBrowser = true
                            } label: {
                                Label("Load preset", systemImage: "square.stack.3d.up")
                            }
                            .accessibilityLabel("Load saved preset")
                        }
                        if dataManager.dynamicProgramState != nil {
                            Button("Clear", role: .destructive) {
                                confirmClearDynamicProgram = true
                            }
                            .accessibilityLabel("Clear dynamic program")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(ProgramReviewPresentation.moreActionsLabel)
                    .accessibilityHint("Undo, reset, save as preset, and other program actions")
                }
            }
        }
        .sheet(isPresented: $showInjuryLimitations) {
            NavigationStack {
                TrainingLimitationsView(
                    exerciseLibrary: dataManager.globalExercises,
                    displayName: { dataManager.resolvedDisplayName(for: $0) }
                )
            }
            .environment(trainingLimitationsModel)
            .environment(easeBackInRampModel)
            .environment(conservativeTrainingPresetModel)
        }
        .sheet(isPresented: $showSavedPresetBrowser) {
            SplitPresetBrowser { name, days, sessions, weekdays in
                viewModel.applySavedPreset(name: name, days: days, sessionsPerWeek: sessions, preferredWeekdays: weekdays)
                showSavedPresetBrowser = false
            }
            .environment(dataManager)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(triggerFeature: .aiProgramGeneration, analyticsSource: PaywallSource.programBuilder.rawValue)
                .environment(entitlementStore)
        }
        .confirmationDialog(
            "Stop using this dynamic program?",
            isPresented: $confirmClearDynamicProgram,
            titleVisibility: .visible
        ) {
            Button("Remove from plan", role: .destructive) {
                dataManager.setDynamicProgramState(nil)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Workout templates stay in your library. The Plan tab will follow your training program rotation again.")
        }
        .confirmationDialog(
            "Reset to the generated program?",
            isPresented: $confirmResetToGenerated,
            titleVisibility: .visible
        ) {
            Button("Reset", role: .destructive) {
                _ = viewModel.resetToGenerated()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This restores the program as it was right after generation. Your latest edits can still be undone once.")
        }
        .sheet(isPresented: $showDayEditorSheet, onDismiss: {
            viewModel.commitFieldEdit()
        }) {
            NavigationStack {
                Form {
                    if viewModel.generatedProgram != nil,
                       viewModel.perBlockEditableDays.indices.contains(viewModel.editableBlockIndex) {
                        DynamicProgramBlockTemplateEditorSection(
                            days: viewModel.bindingForBlockDays(viewModel.editableBlockIndex),
                            enableManualSlotChrome: true,
                            preferredDayIndex: viewModel.editableDayIndex,
                            onStructuralChange: {
                                viewModel.commitStructuralEdit()
                            },
                            onSlotFieldChange: {
                                viewModel.commitFieldEdit()
                            },
                            onBeforeStructuralChange: {
                                viewModel.pushUndoSnapshot()
                            },
                            onSlotRemoved: { name in
                                viewModel.undoBannerMessage = "Removed “\(name)” — Undo"
                            }
                        )
                    }
                }
                .navigationTitle(dayEditorTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            viewModel.commitFieldEdit()
                            showDayEditorSheet = false
                        }
                            .carbideToolbarTextButton()
                    }
                }
            }
            .environment(dataManager)
            .environmentObject(aiService)
            .presentationDetents([.large])
        }
        .sensoryFeedback(.success, trigger: viewModel.generationSuccessCount)
        .sensoryFeedback(.success, trigger: viewModel.applySuccessCount)
        .alert("Saved to plan", isPresented: $viewModel.showApplySavedAlert) {
            Button("View Plan") {
                ProgramBuilderSavedAlertAction.perform(
                    viewPlan: true,
                    selectPlanTab: { rootTabSelection?.wrappedValue = .plan },
                    dismissBuilder: dismissBuilderSheet
                )
            }
            Button("Done", role: .cancel) {
                ProgramBuilderSavedAlertAction.perform(
                    viewPlan: false,
                    selectPlanTab: { rootTabSelection?.wrappedValue = .plan },
                    dismissBuilder: dismissBuilderSheet
                )
            }
        } message: {
            Text(viewModel.applySavedDetail)
        }
        .alert("Save as Preset", isPresented: $showSavePresetAlert) {
            TextField("Preset name", text: $presetSaveName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                guard let prog = viewModel.generatedProgram else { return }
                let ok = dataManager.saveSplitPreset(
                    name: presetSaveName,
                    days: viewModel.flattenedEditableDaysForConfirmation(),
                    sessionsPerWeek: prog.defaultSessionsPerWeek,
                    preferredWeekdays: prog.preferredWeekdays
                )
                presetSavedMessage = ok ? "Preset saved." : "Could not save preset. Add at least one training day first."
            }
        } message: {
            Text("Saves this weekly rotation so you can reuse it in a future program. Your Plan is unchanged until you tap Save to Plan.")
        }
        .alert(
            "Preset",
            isPresented: Binding(
                get: { presetSavedMessage != nil },
                set: { if !$0 { presetSavedMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(presetSavedMessage ?? "")
        }
        .sheet(isPresented: $showFullCalendarSheet) {
            if let program = viewModel.generatedProgram {
                NavigationStack {
                    ScrollView {
                        ProgramCalendarPreviewView(
                            program: program,
                            anchorDate: viewModel.programAnchorDate,
                            weeklySetTotalsByBlock: ProgramCalendarPreviewView.weeklySetTotalsPerBlock(program: program)
                        )
                        .padding(20)
                    }
                    .navigationTitle("Calendar")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showFullCalendarSheet = false }
                                .carbideToolbarTextButton()
                        }
                    }
                }
                .presentationDetents([.large])
            }
        }
        .sheet(isPresented: $showPhaseGoalsSheet) {
            NavigationStack {
                Form {
                    blockSelectionSection
                    ProgramPhaseGoalEditorSection(
                        viewModel: viewModel,
                        commitTick: phaseGoalCommitTick
                    )
                }
                .navigationTitle(ProgramReviewPresentation.phaseGoalsTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            phaseGoalCommitTick += 1
                            fitlogDismissKeyboard()
                            showPhaseGoalsSheet = false
                        }
                            .carbideToolbarTextButton()
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showManualToolsSheet) {
            NavigationStack {
                Form {
                    blockSelectionSection
                    ManualBlockEditorView(viewModel: viewModel)
                }
                .navigationTitle(ProgramReviewPresentation.manualToolsTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showManualToolsSheet = false }
                            .carbideToolbarTextButton()
                    }
                }
            }
            .environment(dataManager)
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showApplyReviewSheet) {
            if let prog = viewModel.generatedProgram {
                SplitApplyConfirmationView(
                    days: viewModel.flattenedEditableDaysForConfirmation(),
                    sessionsPerWeek: prog.defaultSessionsPerWeek,
                    preferredWeekdays: prog.preferredWeekdays,
                    rationale: viewModel.lastGenerationUsedLocalPresets
                        ? "Local preset dynamic program."
                        : "AI-generated dynamic program.",
                    updateTrainingProgram: true,
                    dataVM: dataManager,
                    onConfirm: { anchor in
                        viewModel.applyToPlan(dataManager: dataManager, anchorDate: anchor)
                        showApplyReviewSheet = false
                    },
                    onCancel: { showApplyReviewSheet = false }
                )
            }
        }
        .onAppear {
            viewModel.bootstrapFromContext(dataManager: dataManager)
        }
        .onDisappear {
            viewModel.persistPreferencesToStore()
        }
        .onChange(of: viewModel.builderMode) { _, _ in
            viewModel.builderModeChangeCount += 1
            viewModel.persistPreferencesToStore()
            if viewModel.wizardStep == .reviewAndEdit {
                viewModel.ensureManualDraftIfNeeded()
            }
        }
        .onChange(of: viewModel.wizardStep) { _, newStep in
            if newStep == .reviewAndEdit {
                viewModel.ensureManualDraftIfNeeded()
            }
        }
        .onChange(of: viewModel.request.splitInput.experienceLevel) { _, _ in
            viewModel.applyExperienceBasedDefaults()
        }
        .sensoryFeedback(.selection, trigger: viewModel.builderModeChangeCount)
    }

    // MARK: - Step chrome

    private var wizardStepIndicator: some View {
        HStack(spacing: 0) {
            ForEach(DynamicProgramBuilderViewModel.WizardStep.allCases) { step in
                VStack(spacing: 4) {
                    Circle()
                        .fill(step.rawValue <= viewModel.wizardStep.rawValue ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                    Text(step.title)
                        .font(.caption2)
                        .foregroundStyle(step == viewModel.wizardStep ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wizard step \(viewModel.wizardStep.title)")
    }

    private var livePreviewChip: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.chartPrimary)
            Text(viewModel.liveSummaryLine)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(FitlogPalette.subtleFill)
        )
        .accessibilityLabel("Program preview: \(viewModel.liveSummaryLine)")
    }

    private var wizardChromeBar: some View {
        HStack {
            Button("Back") {
                if let prev = DynamicProgramBuilderViewModel.WizardStep(rawValue: viewModel.wizardStep.rawValue - 1) {
                    viewModel.wizardStep = prev
                }
            }
            .disabled(viewModel.wizardStep == .essentials)
            .accessibilityHint("Go to previous step")

            Spacer()

            if viewModel.wizardStep != .reviewAndEdit {
                Button("Next") {
                    if let next = DynamicProgramBuilderViewModel.WizardStep(rawValue: viewModel.wizardStep.rawValue + 1) {
                        viewModel.wizardStep = next
                    }
                }
                .fontWeight(.semibold)
                .accessibilityHint("Go to next step")
            }
        }
    }

    // MARK: - Step 1 — Essentials

    private var essentialsStep: some View {
        Form {
            if !hidesBuilderModePicker {
                Section {
                    Picker("Program build style", selection: $viewModel.builderMode) {
                        ForEach(DynamicProgramBuilderViewModel.ProgramBuilderMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(builderModeHelp)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text("Builder")
                }
            }

            Section("Essentials") {
                if RampInBuilderTogglePlacement.showsOnDownstreamBuilderScreen(
                    isDirectEditorRoot: isDirectEditorRoot
                ) {
                    RampInProgramToggleSection()
                }
                TextField("Program name", text: $viewModel.request.programName)
                    .textInputAutocapitalization(.words)

                Picker("Primary goal", selection: goalBinding) {
                    ForEach(DPGoalPick.allCases) { g in Text(g.rawValue).tag(g.rawValue) }
                }

                Picker("Equipment", selection: equipmentBinding) {
                    ForEach(DPEquipmentPick.allCases) { g in Text(g.rawValue).tag(g.rawValue) }
                }

                Picker("Experience", selection: experienceBinding) {
                    ForEach(DPExperiencePick.allCases) { g in Text(g.rawValue).tag(g.rawValue) }
                }

                Stepper(value: Binding(
                    get: { viewModel.request.splitInput.sessionsPerWeek },
                    set: { viewModel.request.splitInput.sessionsPerWeek = min(max(1, $0), maxSessionsAllowed) }
                ), in: 1 ... maxSessionsAllowed) {
                    Text("Sessions per week: \(viewModel.request.splitInput.sessionsPerWeek)")
                }

                Picker("Include cardio?", selection: cardioInclusionBinding) {
                    Text("None — strength only").tag(CardioProgramPreference.none.rawValue)
                    Text("Light (short finishers after lifting)").tag(CardioProgramPreference.postWorkout.rawValue)
                    Text("Dedicated cardio days").tag(CardioProgramPreference.dedicatedDays.rawValue)
                    Text("Mixed (dedicated + finishers)").tag(CardioProgramPreference.mixed.rawValue)
                }
                .accessibilityHint("Choose whether your program includes cardio work")
            }
            .onChange(of: viewModel.request.splitInput.primaryGoal) { _, _ in
                viewModel.applyGoalBasedCardioDefaults()
            }

            Section("Preferred training days") {
                Text("Leave none selected to use weekdays Mon–Fri as the scheduling pool.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                weekdayPickGrid
            }
        }
    }

    // MARK: - Step 2 — Structure

    private var structureStep: some View {
        Form {
            Section("Length & split") {
                Picker("Program length", selection: $viewModel.totalWeeksTemplate) {
                    ForEach(DynamicProgramBuilderViewModel.TotalWeeksTemplate.allCases) { t in
                        Text(t.label).tag(t)
                    }
                }

                if viewModel.totalWeeksTemplate == .custom {
                    Stepper(value: $viewModel.customTotalProgramWeeks, in: 1 ... 52) {
                        Text("Total: \(viewModel.customTotalProgramWeeks) weeks")
                    }
                }

                Picker("Split style", selection: splitBinding) {
                    ForEach(DPSplitPick.allCases) { g in Text(g.rawValue).tag(g.rawValue) }
                }

                Picker("Training phases", selection: $viewModel.programStructurePreset) {
                    ForEach(DynamicProgramBuilderViewModel.ProgramStructurePreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }

                Text(viewModel.programStructurePreset.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .onChange(of: viewModel.totalWeeksTemplate) { _, _ in viewModel.applyTotalWeeksOrLengthChange() }
            .onChange(of: viewModel.customTotalProgramWeeks) { _, _ in
                guard viewModel.totalWeeksTemplate == .custom else { return }
                viewModel.applyTotalWeeksOrLengthChange()
            }
            .onChange(of: viewModel.programStructurePreset) { old, new in
                guard old != new else { return }
                viewModel.applyProgramStructurePresetChange(from: old)
            }

            if programStructureSummaryVisible {
                Section("What we’ll build") {
                    Text(programPhaseSummaryLine)
                        .font(.subheadline)
                }
            }

            if viewModel.programStructurePreset != .singlePhase {
                Toggle("Customize phases", isOn: $viewModel.showPhaseCustomization)
            }

            if phaseEditorVisible {
                Section("Your phases") {
                    ForEach($viewModel.request.blockSpecs) { $spec in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Phase name", text: $spec.title)
                            Picker("Phase goal", selection: $spec.focus.kind) {
                                ForEach(BlockFocusKind.allCases, id: \.self) { k in
                                    Text(k.userFriendlyShortLabel).tag(k)
                                }
                            }
                            Stepper(value: $spec.durationWeeks, in: 1 ... 52) {
                                Text("Duration: \(spec.durationWeeks) weeks")
                            }
                            if viewModel.showPhaseCustomization || viewModel.programStructurePreset == .custom {
                                BlockCardioOverrideSection(
                                    spec: $spec,
                                    inheritLabel: CardioProgramPreference.fromStored(viewModel.request.splitInput.cardioPreference).rawValue
                                )
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            if viewModel.hasCardioEnabled {
                Section("Cardio details") {
                    CardioProgramConfigurationSection(
                        splitInput: $viewModel.request.splitInput,
                        showPerBlockHint: viewModel.request.isPeriodized,
                        onUserEdited: { viewModel.markCardioPreferenceCustomized() }
                    )
                }
            }

            Section {
                Toggle("Advanced settings", isOn: $viewModel.showAdvancedSettings)
            }

            if viewModel.showAdvancedSettings {
                advancedSettingsSection
            }
        }
        .onChange(of: viewModel.showPhaseCustomization) { _, isOn in
            if !isOn, viewModel.programStructurePreset != .custom {
                viewModel.applyProgramStructureSelections()
            }
        }
    }

    private var advancedSettingsSection: some View {
        Group {
            Section("Training style") {
                Picker("Session length", selection: sessionDurationBinding) {
                    ForEach(DPSessionDurationPick.allCases) { g in Text(g.rawValue).tag(g.rawValue) }
                }
                Picker("Intensity style", selection: intensityBinding) {
                    ForEach(DPIntensityPick.allCases) { g in Text(g.rawValue).tag(g.rawValue) }
                }
                Picker("Progression style", selection: progressionBinding) {
                    ForEach(DPProgressionPick.allCases) { g in Text(g.rawValue).tag(g.rawValue) }
                }
                Picker("Deload preference", selection: deloadBinding) {
                    ForEach(DPDeloadPick.allCases) { g in Text(g.rawValue).tag(g.rawValue) }
                }
            }

            Section("Schedule variation") {
                Picker("Template variation", selection: $viewModel.request.splitInput.variationMode) {
                    ForEach(SplitBuilderVariationMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode.rawValue)
                    }
                }
                if SplitBuilderVariationMode(rawValue: viewModel.request.splitInput.variationMode) == .custom {
                    Stepper(value: Binding(
                        get: { viewModel.request.splitInput.desiredWorkoutRotationLength ?? viewModel.request.splitInput.sessionsPerWeek },
                        set: { viewModel.request.splitInput.desiredWorkoutRotationLength = $0 }
                    ), in: 1 ... 7) {
                        Text("Templates in rotation: \(viewModel.request.splitInput.desiredWorkoutRotationLength ?? viewModel.request.splitInput.sessionsPerWeek)")
                    }
                }
            }

            Section("Adaptation") {
                Picker("Busy day policy", selection: $viewModel.request.busyDayPolicy) {
                    ForEach(BusyDayPolicy.allCases, id: \.self) { pol in
                        Text(busyPolicyLabel(pol)).tag(pol)
                    }
                }
            }

            Section("Notes") {
                TextField("Limitations or injuries", text: $viewModel.request.splitInput.limitationsNotes, axis: .vertical)
                    .lineLimit(2 ... 5)
                TextField("Additional notes", text: $viewModel.request.splitInput.additionalNotes, axis: .vertical)
                    .lineLimit(2 ... 5)
                TextField("Priority muscles or lifts", text: $viewModel.request.splitInput.priorityMusclesOrLiftsNotes, axis: .vertical)
                    .lineLimit(2 ... 4)
            }
        }
    }

    // MARK: - Step 3 — Review & edit

    @ViewBuilder
    private var reviewAndEditStep: some View {
        if viewModel.generatedProgram != nil {
            unifiedReviewScreen
        } else {
            reviewGenerationForm
        }
    }

    private var reviewGenerationForm: some View {
        Form {
            if viewModel.builderMode == .aiGenerate {
                Section {
                    Button {
                        requestAIGeneration()
                    } label: {
                        if viewModel.isGenerating || viewModel.isConnectingToProxy {
                            HStack {
                                ProgressView()
                                Text(viewModel.generationStatusMessage ?? "Generating…")
                            }
                        } else {
                            Text(aiService.isConfigured ? "Generate with AI" : "Build from local presets")
                        }
                    }
                    .disabled(viewModel.isGenerating || viewModel.isConnectingToProxy)
                } footer: {
                    Text(aiService.isConfigured
                        ? "Uses your essentials and structure settings to draft a program."
                        : "No AI configured — uses \(AppBrand.name)’s built-in rotation templates.")
                }
            } else {
                Section {
                    Label("Manual program draft", systemImage: "square.and.pencil")
                    Text("A blank rotation is created automatically. Add slots below, then save to Plan.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let err = viewModel.errorMessage, !err.isEmpty {
                Section {
                    Text(err).foregroundStyle(.red).font(.footnote)
                }
            }

            if viewModel.offersLocalPresetFallback {
                Section {
                    Button {
                        Task { await viewModel.generateFromLocalPresets(dataManager: dataManager) }
                    } label: {
                        Label("Use built-in presets instead", systemImage: "books.vertical")
                    }
                    .disabled(viewModel.isGenerating || viewModel.isConnectingToProxy)
                } footer: {
                    Text("Creates a program locally without AI when the service is slow or unavailable.")
                }
            }
        }
    }

    private var unifiedReviewScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let err = viewModel.errorMessage, !err.isEmpty {
                    Text(err).foregroundStyle(.red).font(.footnote)
                }

                if let banner = viewModel.undoBannerMessage {
                    undoBanner(banner)
                }

                reviewHeader

                InjuryLimitationAdvisoryNoticeView(
                    advisories: generatedLimitationAdvisories,
                    removalWarnings: generatedLimitationRemovalWarnings,
                    onManage: { showInjuryLimitations = true }
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text(ProgramReviewPresentation.workoutsTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityAddTraits(.isHeader)
                    DynamicProgramGeneratedTemplateEditor(
                        viewModel: viewModel,
                        onRequestEdit: { blockIndex, dayIndex in
                            viewModel.selectEditableBlock(blockIndex)
                            if let dayIndex {
                                viewModel.selectEditableDay(dayIndex)
                            }
                            showDayEditorSheet = true
                        },
                        onBalanceAction: { warning in
                            handleBalanceSuggestion(warning)
                        }
                    )
                }

                weekOnePreview

                startDateRow

                reviewStatusLine

                secondaryReviewRows

                if let applyErr = viewModel.applyErrorMessage, !applyErr.isEmpty {
                    Text(applyErr).foregroundStyle(.red).font(.footnote)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .carbideScreen()
    }

    private var reviewHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(viewModel.generatedProgram?.name ?? viewModel.request.programName)
                .font(.title.weight(.bold))
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let program = viewModel.generatedProgram {
                Text(ProgramReviewPresentation.headerMetadata(for: program))
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var weekOnePreview: some View {
        if let program = viewModel.generatedProgram {
            VStack(alignment: .leading, spacing: 8) {
                Text(ProgramReviewPresentation.weekOneTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .accessibilityAddTraits(.isHeader)
                ProgramCalendarPreviewView(
                    program: program,
                    anchorDate: viewModel.programAnchorDate,
                    weeklySetTotalsByBlock: ProgramCalendarPreviewView.weeklySetTotalsPerBlock(program: program),
                    weekLimit: 1,
                    showsTitle: false,
                    showsVolumeLegend: false
                )
                Button {
                    showFullCalendarSheet = true
                } label: {
                    ProgramHairlineRow(
                        title: ProgramReviewPresentation.viewFullCalendarTitle,
                        value: nil
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ProgramReviewPresentation.viewFullCalendarTitle)
                .accessibilityHint("Opens the full multi-week calendar")
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private var startDateRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgramHairlineDivider()
            DatePicker(
                ProgramReviewPresentation.startDateTitle,
                selection: $viewModel.programAnchorDate,
                displayedComponents: [.date]
            )
            .padding(.vertical, 10)
            .accessibilityLabel(ProgramReviewPresentation.startDateTitle)
            .accessibilityHint("Choose the first day of this program")
            ProgramHairlineDivider()
        }
    }

    @ViewBuilder
    private var reviewStatusLine: some View {
        let validation = viewModel.programValidationResult
        let suggestions = viewModel.programReviewSuggestions
        let kind = ProgramReviewPresentation.statusKind(
            validation: validation,
            suggestionCount: suggestions.count
        )
        if kind == .looksGood {
            Label(ProgramReviewPresentation.looksGoodTitle, systemImage: "checkmark.circle")
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .accessibilityLabel("\(ProgramReviewPresentation.looksGoodTitle). \(ProgramReviewPresentation.looksGoodDetail)")
        } else {
            DisclosureGroup(isExpanded: $expandReviewNotice) {
                VStack(alignment: .leading, spacing: 10) {
                    if !validation.blockingIssues.isEmpty || !validation.warningIssues.isEmpty {
                        ProgramValidationBanner(result: validation)
                    }
                    ForEach(suggestions) { suggestion in
                        ProgramReviewSuggestionRow(suggestion: suggestion) {
                            handleReviewSuggestion(suggestion)
                        }
                    }
                }
                .padding(.top, 8)
            } label: {
                Text(ProgramReviewPresentation.noticeSummary(
                    validation: validation,
                    suggestionCount: suggestions.count
                ))
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
            }
            .accessibilityHint("Shows program notes and suggested fixes")
        }
    }

    private var secondaryReviewRows: some View {
        VStack(spacing: 0) {
            Button {
                showPhaseGoalsSheet = true
            } label: {
                ProgramHairlineRow(
                    title: ProgramReviewPresentation.phaseGoalsTitle,
                    value: selectedBlockName
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(ProgramReviewPresentation.phaseGoalsTitle), \(selectedBlockName ?? "current phase")")
            .accessibilityHint("Choose a phase and edit its weekly targets")
            .accessibilityAddTraits(.isButton)

            if viewModel.builderMode == .manualBuild {
                ProgramHairlineDivider()
                Button {
                    showManualToolsSheet = true
                } label: {
                    ProgramHairlineRow(
                        title: ProgramReviewPresentation.manualToolsTitle,
                        value: selectedBlockName
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(ProgramReviewPresentation.manualToolsTitle), \(selectedBlockName ?? "current phase")")
                .accessibilityHint("Choose a phase, then duplicate blocks or import a saved rotation")
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private var selectedBlockName: String? {
        guard let program = viewModel.generatedProgram,
              program.blocks.indices.contains(viewModel.editableBlockIndex) else {
            return nil
        }
        let name = program.blocks[viewModel.editableBlockIndex].name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Phase \(viewModel.editableBlockIndex + 1)" : name
    }

    @ViewBuilder
    private var blockSelectionSection: some View {
        if let program = viewModel.generatedProgram, program.blocks.count > 1 {
            Section("Phase") {
                Picker("Phase", selection: Binding(
                    get: { viewModel.editableBlockIndex },
                    set: { viewModel.selectEditableBlock($0) }
                )) {
                    ForEach(Array(program.blocks.enumerated()), id: \.offset) { index, block in
                        Text(block.name.isEmpty ? "Phase \(index + 1)" : block.name).tag(index)
                    }
                }
                .accessibilityLabel("Phase")
                .accessibilityHint("Choose which program phase to edit")
            }
        }
    }

    private func undoBanner(_ banner: String) -> some View {
        HStack {
            Text(banner)
                .font(.footnote)
            Spacer()
            if viewModel.canUndo {
                Button("Undo") {
                    _ = viewModel.undoLastEdit()
                }
                .font(.footnote.weight(.semibold))
            }
            Button {
                viewModel.dismissUndoBanner()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
    }

    private var dayEditorTitle: String {
        guard viewModel.perBlockEditableDays.indices.contains(viewModel.editableBlockIndex) else {
            return "Edit day"
        }
        let days = viewModel.perBlockEditableDays[viewModel.editableBlockIndex]
        guard days.indices.contains(viewModel.editableDayIndex) else {
            return viewModel.generatedProgram?.blocks[safe: viewModel.editableBlockIndex]?.name ?? "Edit day"
        }
        let name = days[viewModel.editableDayIndex].name
        return name.isEmpty ? "Edit day" : name
    }

    private func handleReviewSuggestion(_ suggestion: ProgramReviewSuggestion) {
        if let blockIndex = suggestion.blockIndex {
            viewModel.selectEditableBlock(blockIndex)
        }
        applySuggestionAction(suggestion.action, dayIndexFallback: nil)
    }

    private func handleBalanceSuggestion(_ warning: SplitProposalProgramWarning) {
        applySuggestionAction(warning.suggestion, dayIndexFallback: warning.dayIndex)
    }

    private func applySuggestionAction(
        _ suggestion: SplitProposalProgramWarning.Suggestion?,
        dayIndexFallback: Int?
    ) {
        switch suggestion {
        case .openDay(let dayIndex):
            viewModel.openDayFromSuggestion(dayIndex: dayIndex)
            showDayEditorSheet = true
        case .addSlot(let dayIndex, let label, let muscles):
            viewModel.openDayFromSuggestion(dayIndex: dayIndex)
            _ = viewModel.addComplementarySlot(dayIndex: dayIndex, label: label, muscles: muscles)
            showDayEditorSheet = true
        case .regenerateWithNote(let note):
            viewModel.appendRegenerateConstraint(note)
            requestAIGeneration()
        case .addDeloadPhase:
            _ = viewModel.applyAddDeloadPhase()
        case .raiseWeeklyVolume(let target):
            _ = viewModel.applyRaiseWeeklyVolume(targetHardSets: target)
        case .none:
            if let dayIndex = dayIndexFallback {
                viewModel.openDayFromSuggestion(dayIndex: dayIndex)
                showDayEditorSheet = true
            }
        }
    }

    // MARK: - Helpers

    private var showsReviewActionsMenu: Bool {
        if viewModel.generatedProgram != nil, viewModel.wizardStep == .reviewAndEdit {
            return true
        }
        if !hidesBuilderModePicker {
            return true
        }
        return dataManager.dynamicProgramState != nil
    }

    private var reviewPrimaryDisabled: Bool {
        if viewModel.generatedProgram == nil {
            return viewModel.isGenerating || viewModel.isConnectingToProxy
        }
        return viewModel.isApplying
            || viewModel.flattenedEditableDaysForConfirmation().isEmpty
            || !viewModel.programValidationResult.canSaveToPlan
    }

    private func handleReviewPrimaryAction() {
        if viewModel.generatedProgram == nil {
            if viewModel.builderMode == .manualBuild {
                viewModel.ensureManualDraftIfNeeded()
            } else {
                requestAIGeneration()
            }
        } else {
            showApplyReviewSheet = true
        }
    }

    private func requestAIGeneration() {
        guard entitlementStore.hasAccess(to: .aiProgramGeneration) else {
            showPaywall = true
            return
        }
        Task {
            await viewModel.generate(
                aiService: aiService,
                dataManager: dataManager,
                entitlementStore: entitlementStore
            )
        }
    }

    private var programStructureSummaryVisible: Bool {
        !viewModel.showPhaseCustomization && viewModel.programStructurePreset != .custom
    }

    private var phaseEditorVisible: Bool {
        viewModel.programStructurePreset == .custom || viewModel.showPhaseCustomization
    }

    private var programPhaseSummaryLine: String {
        viewModel.request.blockSpecs.map { spec in
            "\(spec.title.isEmpty ? "Phase" : spec.title) (\(spec.durationWeeks) wk)"
        }.joined(separator: " → ")
    }

    private var goalBinding: Binding<String> {
        Binding(get: { viewModel.request.splitInput.primaryGoal }, set: { viewModel.request.splitInput.primaryGoal = $0 })
    }

    private var cardioInclusionBinding: Binding<String> {
        Binding(
            get: { viewModel.request.splitInput.cardioPreference },
            set: { newValue in
                viewModel.request.splitInput.cardioPreference = newValue
                viewModel.markCardioPreferenceCustomized()
                if CardioProgramPreference.fromStored(newValue) != .none {
                    viewModel.applyCardioGoalForCurrentPrimaryGoal()
                }
            }
        )
    }

    private var equipmentBinding: Binding<String> {
        Binding(get: { viewModel.request.splitInput.equipment }, set: { viewModel.request.splitInput.equipment = $0 })
    }

    private var experienceBinding: Binding<String> {
        Binding(get: { viewModel.request.splitInput.experienceLevel }, set: { viewModel.request.splitInput.experienceLevel = $0 })
    }

    private var sessionDurationBinding: Binding<String> {
        Binding(
            get: { SessionDurationBuckets.pickerLabel(fromMinutes: viewModel.request.splitInput.sessionDurationMinutes) },
            set: { viewModel.request.splitInput.sessionDurationMinutes = SessionDurationBuckets.minutes(fromPickerLabel: $0) }
        )
    }

    private var intensityBinding: Binding<String> {
        Binding(get: { viewModel.request.splitInput.intensityStyle }, set: { viewModel.request.splitInput.intensityStyle = $0 })
    }

    private var progressionBinding: Binding<String> {
        Binding(get: { viewModel.request.splitInput.progressionStyle }, set: { viewModel.request.splitInput.progressionStyle = $0 })
    }

    private var deloadBinding: Binding<String> {
        Binding(get: { viewModel.request.splitInput.deloadPreference }, set: { viewModel.request.splitInput.deloadPreference = $0 })
    }

    private var splitBinding: Binding<String> {
        Binding(get: { viewModel.request.splitInput.splitPreference }, set: { viewModel.request.splitInput.splitPreference = $0 })
    }

    private var weekdayPickGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
            ForEach(CoachScheduleSync.orderedWeekdayNumbers(calendar: calendar), id: \.self) { weekday in
                let sym = CoachScheduleSync.shortSymbol(for: weekday, calendar: calendar)
                let on = viewModel.request.splitInput.preferredWeekdays.contains(weekday)
                Button { toggleWeekday(weekday) } label: {
                    VStack(spacing: 4) {
                        Text(String(sym.prefix(3))).font(.caption2.weight(.semibold))
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(on ? Color.accentColor : Color.secondary.opacity(0.35))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(on ? Color.accentColor.opacity(0.12) : Color(.secondarySystemGroupedBackground))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(sym) training day")
                .accessibilityHint(on ? "Deselect training day" : "Select training day")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func dismissBuilderSheet() {
        if let onDismissBuilder {
            onDismissBuilder()
        } else {
            dismiss()
        }
    }

    private func toggleWeekday(_ weekday: Int) {
        let currentWeekdays = Set(viewModel.request.splitInput.preferredWeekdays)
        let result = CoachScheduleSync.toggleWeekday(
            weekday,
            sessions: viewModel.request.splitInput.sessionsPerWeek,
            weekdays: currentWeekdays
        )
        viewModel.request.splitInput.preferredWeekdays = result.weekdays.sorted()
        viewModel.request.splitInput.sessionsPerWeek = result.sessions
    }

    private var generatedLimitationAdvisories: [InjuryLimitationAdvisory] {
        guard let program = viewModel.generatedProgram else { return [] }
        let names = program.blocks.flatMap(\.weeklyTemplates).flatMap(\.slots).compactMap { slot -> String? in
            let name = slot.suggestedExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return name.isEmpty ? nil : name
        }
        return InjuryLimitationGuardrailEngine.advisories(
            exerciseNames: names,
            library: dataManager.globalExercises,
            trainingLimitations: trainingLimitationsModel.active
        )
    }

    private var generatedLimitationRemovalWarnings: [String] {
        guard let program = viewModel.generatedProgram else { return [] }
        return InjuryLimitationGuardrailEngine.removalWarnings(from: program)
    }

    private func busyPolicyLabel(_ pol: BusyDayPolicy) -> String {
        switch pol {
        case .compress: return "Compress — prefer fewer heavier days"
        case .shift: return "Shift — extend the current block"
        case .flexDay: return "Flex day — lighter recovery template"
        case .skip: return "Skip — keep rotation as-is"
        }
    }
}

#Preview("Light") {
    let schema = Schema(versionedSchema: FitLogSchemaV5.self)
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, migrationPlan: FitLogMigrationPlan.self, configurations: config)
    let data = DataManager(modelContainer: container)
    let vm = DynamicProgramBuilderViewModel()
    NavigationStack {
        DynamicProgramBuilderView(viewModel: vm)
    }
    .environmentObject(AIService(apiKey: nil, baseURL: nil))
    .environment(data)
    .environment(EntitlementStore())
    .environment(TrainingLimitationsModel(store: InMemoryLimitationStore()))
    .environment(EaseBackInRampModel(store: InMemoryEaseBackInRampStore()))
    .environment(ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore()))
    .environment(RampInModel(store: InMemoryRampInStore()))
}
