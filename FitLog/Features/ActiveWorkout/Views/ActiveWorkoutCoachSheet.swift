//
//  ActiveWorkoutCoachSheet.swift
//  FitLog
//
//  In-session Coach half-sheet: prompt chips, chat, and Apply action cards.
//  Lives off the main logging screen so Set 1 stays calm and loggable.
//

import SwiftUI

struct ActiveWorkoutCoachPane: View {
    let exerciseIndex: Int
    @Bindable var viewModel: InSessionCoachViewModel
    var onApplied: () -> Void = {}

    @Environment(CurrentWorkoutSessionViewModel.self) private var currentVM
    @EnvironmentObject private var aiService: AIService
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(EntitlementStore.self) private var entitlementStore
    @FocusState private var composerFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                    chipRow
                    ForEach(viewModel.messages) { message in
                        messageBlock(message)
                    }
                    if let errorBanner = viewModel.errorBanner {
                        Text(errorBanner)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.destructive)
                    }
                }
                .padding(CarbideSpacing.screenHorizontalMargin)
            }

            composer
        }
        .background(FitlogPalette.canvas)
        .onAppear(perform: refreshContext)
        .onChange(of: exerciseIndex) { _, _ in
            refreshContext()
        }
        .accessibilityIdentifier(FitLogA11yID.inSessionCoachSheet)
    }

    private var chipRow: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text("Ask about this exercise")
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CarbideSpacing.xs) {
                    ForEach(viewModel.chips) { chip in
                        Button {
                            Task { await sendChip(chip) }
                        } label: {
                            Text(chip.title)
                                .carbideCaption()
                                .fontWeight(.semibold)
                                .foregroundStyle(FitlogPalette.primaryText)
                                .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                                .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                                .background(FitlogPalette.card, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(FitlogPalette.cardBorder, lineWidth: CarbideSpacing.hairlineDividerHeight)
                                )
                                .carbideTapTarget()
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isSending)
                        .accessibilityLabel(chip.title)
                        .accessibilityHint("Sends this Coach prompt for the current exercise")
                        .accessibilityIdentifier(FitLogA11yID.inSessionCoachChip(chip.id))
                    }
                }
            }
            .accessibilityIdentifier(FitLogA11yID.inSessionCoachChips)
        }
    }

    @ViewBuilder
    private func messageBlock(_ message: InSessionCoachMessage) -> some View {
        VStack(alignment: message.isUser ? .trailing : .leading, spacing: CarbideSpacing.xs) {
            Text(message.text)
                .carbideBody()
                .foregroundStyle(FitlogPalette.primaryText)
                .padding(CarbideSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                        .fill(message.isUser ? FitlogPalette.subtleFill : FitlogPalette.card)
                )
                .frame(maxWidth: .infinity, alignment: message.isUser ? .trailing : .leading)

            if let action = message.action {
                InSessionCoachActionCardView(
                    summary: action.summary,
                    isApplied: message.isApplied || viewModel.isApplied(messageId: message.id),
                    onApply: { apply(message) }
                )
            }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: CarbideSpacing.xs) {
            TextField("Ask Coach", text: $viewModel.draft, axis: .vertical)
                .carbideBody()
                .foregroundStyle(FitlogPalette.primaryText)
                .padding(CarbideSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: CarbideRadius.input, style: .continuous)
                        .fill(FitlogPalette.card)
                )
                .focused($composerFocused)
                .accessibilityLabel("Ask Coach")

            Button {
                Task { await sendDraft() }
            } label: {
                Text("Send")
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canSend)
            .accessibilityLabel("Send")
            .accessibilityHint("Sends your question to Coach")
        }
        .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
        .padding(.vertical, CarbideSpacing.xs)
        .background(FitlogPalette.canvas)
    }

    private func refreshContext() {
        let context = currentVM.inSessionCoachLiveContext(
            exerciseIndex: exerciseIndex,
            displayUnit: userPreferences.weightDisplayUnit
        )
        viewModel.refresh(
            context: context,
            catalog: currentVM.dataManager.globalExercises
        )
    }

    private func sendChip(_ chip: CoachPromptChip) async {
        viewModel.draft = chip.prompt
        await sendDraft()
    }

    private func sendDraft() async {
        guard entitlementStore.hasAccess(to: .aiCoach) else {
            viewModel.premiumAccessRequired = true
            viewModel.errorBanner = "Premium is required for AI Coach."
            return
        }
        refreshContext()
        await viewModel.send { text, snapshot in
            try await aiService.coachChat(
                conversation: [(role: "user", content: text)],
                contextSnapshot: snapshot,
                includeStructuredActions: false
            )
        }
        refreshContext()
    }

    private func apply(_ message: InSessionCoachMessage) {
        let applied = viewModel.apply(messageId: message.id) { action in
            currentVM.applyInSessionCoachAction(action, exerciseIndex: exerciseIndex)
        }
        if applied {
            onApplied()
            refreshContext()
        }
    }
}

struct ActiveWorkoutCoachSheet: View {
    let exerciseIndex: Int
    let exerciseName: String
    @State private var viewModel = InSessionCoachViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ActiveWorkoutCoachPane(
                exerciseIndex: exerciseIndex,
                viewModel: viewModel
            )
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityLabel("Coach for \(exerciseName)")
    }
}
