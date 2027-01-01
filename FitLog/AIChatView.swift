//
//  AIChatView.swift
//  FitLog
//
//  In-app coach chat scoped to FitLog data; persisted threads + streaming.
//

import SwiftUI
import UIKit

struct AIChatView: View {
    @Environment(DataManager.self) private var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) private var currentVM
    @EnvironmentObject private var aiService: AIService
    @Environment(EntitlementStore.self) private var entitlementStore
    @EnvironmentObject private var userPreferences: UserPreferences
    @EnvironmentObject private var dayMonitor: CalendarDayMonitor
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(\.fitlogCoachDeepLink) private var coachDeepLink
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @Environment(\.firstRunGuidance) private var firstRunGuidance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var viewModel = CoachChatViewModel()
    @FocusState private var isComposerFocused: Bool
    @State private var showProgramBuilder = false
    @State private var programBuilderPrefill: String?
    @State private var showHistory = false
    @State private var showContextSheet = false
    @State private var showPaywall = false
    @State private var showTrainingLimitations = false
    @AppStorage("fitlog.trainingLimitations.coachInlineCardDismissed.v1") private var coachLimitationsCardDismissed = false
    @State private var paywallAnalyticsSource = PaywallSource.aiChat.rawValue
    @State private var localTip: CoachLocalTip?
    @State private var weeklyCheckIn: CoachWeeklyCheckIn?
    @State private var skippedWeeklyProposalIDs: Set<UUID> = []
    @State private var weeklyCheckInStore = UserDefaultsCoachWeeklyCheckInStore()
    /// After the check-in is shown, follow the transcript once the user sends or switches threads.
    @State private var coachFollowsLatestMessage = false
    /// Bumped when Premium becomes active so an in-flight free layout scrolls to the latest message.
    @State private var premiumScrollToken = 0

    var body: some View {
        NavigationStack {
            coachChrome
        }
    }

    private var coachChrome: some View {
        coachLifecycle
    }

    private var coachSheets: some View {
        coachColumn
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.large)
            .firstRunTabVisit(.coach)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { dismissCoachKeyboard() }
                        .carbideKeyboardToolbarTextButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    overflowMenu
                }
            }
            .sheet(isPresented: $showProgramBuilder, onDismiss: {
                programBuilderPrefill = nil
                firstRunGuidance?.blockingSheetPresented = false
                NotificationCenter.default.post(name: .fitlogFirstRunSheetDismissed, object: nil)
            }) {
                SplitBuilderView()
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
                    .environmentObject(userPreferences)
                    .environment(\.fitlogRootTabSelection, rootTabSelection)
                    .environment(\.fitlogAISplitCoachPrefill, programBuilderPrefill)
            }
            .onChange(of: showProgramBuilder) { _, presented in
                firstRunGuidance?.blockingSheetPresented = presented
            }
            .sheet(isPresented: $showHistory) {
                CoachConversationHistorySheet(
                    conversations: viewModel.conversations,
                    currentID: viewModel.currentConversationID,
                    onSelect: { id in viewModel.loadConversation(id: id, dataVM: dataVM) },
                    onDelete: { id in viewModel.deleteConversation(id: id, dataVM: dataVM) },
                    onRename: { id, title in viewModel.renameConversation(id: id, title: title, dataVM: dataVM) },
                    onNewChat: { viewModel.startNewConversation(dataVM: dataVM) }
                )
            }
            .sheet(isPresented: $showContextSheet) {
                CoachContextSheet(
                    summary: viewModel.contextSummary,
                    exerciseLibrary: dataVM.globalExercises,
                    displayName: { dataVM.resolvedDisplayName(for: $0) }
                )
                    .environment(trainingLimitationsModel)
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
            .sheet(isPresented: $showPaywall) {
                PaywallView(
                    triggerFeature: .aiCoach,
                    analyticsSource: paywallAnalyticsSource
                )
                .environment(entitlementStore)
            }
    }

    private var coachLifecycle: some View {
        coachSheets
            .onAppear {
                viewModel.bindLiveActionContext(
                    currentVM: currentVM,
                    displayUnit: userPreferences.weightDisplayUnit
                )
                viewModel.bootstrap(dataVM: dataVM)
                viewModel.refreshActionCardReadiness(dataVM: dataVM)
                refreshCoachLaunchState()
                applyCoachDeepLinkIfNeeded()
            }
            .onChange(of: currentVM.isInProgress) { _, _ in
                viewModel.refreshActionCardReadiness(dataVM: dataVM)
            }
            .onChange(of: userPreferences.weightDisplayUnit) { _, unit in
                viewModel.bindLiveActionContext(currentVM: currentVM, displayUnit: unit)
                viewModel.refreshActionCardReadiness(dataVM: dataVM)
            }
            .onChange(of: viewModel.premiumAccessRequired) { _, required in
                guard required else { return }
                viewModel.premiumAccessRequired = false
                paywallAnalyticsSource = PaywallSource.aiChat.rawValue
                showPaywall = true
            }
            .onChange(of: rootTabSelection?.wrappedValue) { _, tab in
                if tab == .coach {
                    refreshCoachLaunchState()
                }
            }
            .onChange(of: dayMonitor.currentDayKey) { _, _ in
                refreshCoachLaunchState()
            }
            .onChange(of: entitlementStore.isPremium) { _, isPremium in
                if isPremium {
                    localTip = nil
                    Task { @MainActor in
                        premiumScrollToken += 1
                    }
                } else {
                    refreshCoachLaunchState()
                }
            }
            .onChange(of: dataVM.completedSessions.count) { _, _ in
                refreshCoachLaunchState()
            }
            .onChange(of: dataVM.userWorkouts.count) { _, _ in
                refreshCoachLaunchState()
            }
            .onChange(of: dataVM.dynamicProgramState?.program.id) { _, _ in
                refreshCoachLaunchState()
            }
            .onChange(of: userPreferences.weightDisplayUnit) { _, _ in
                refreshCoachLaunchState()
            }
            .onChange(of: trainingLimitationsModel.active) { _, _ in
                refreshCoachLaunchState()
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogWorkoutCompleted)) { _ in
                refreshCoachLaunchState()
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogReadinessDidUpdate)) { _ in
                refreshCoachLaunchState()
            }
            .onChange(of: coachDeepLink.wrappedValue) { _, _ in
                applyCoachDeepLinkIfNeeded()
            }
            .sensoryFeedback(.selection, trigger: viewModel.sendFeedbackCount)
            .sensoryFeedback(.success, trigger: viewModel.receiveFeedbackCount)
    }

    private var coachColumn: some View {
        VStack(spacing: 0) {
            if entitlementStore.isPremium, !aiService.isConfigured {
                notConfiguredBanner
            }

            if let err = viewModel.errorBanner {
                errorBannerView(err)
            }

            coachScroll

            if !coachDisclaimerInScrollContent {
                disclaimerFooter
            }

            composer
        }
    }

    /// Keep the weekly check-in below the large title until the user starts or switches a conversation.
    private var coachPinsWeeklyCheckIn: Bool {
        weeklyCheckIn != nil && !coachFollowsLatestMessage
    }

    /// At large Dynamic Type the fixed disclaimer squeezed the scroll viewport and overlapped the check-in card.
    private var coachDisclaimerInScrollContent: Bool {
        weeklyCheckIn != nil && dynamicTypeSize >= .accessibility3
    }

    private var coachScrollTopContentMargin: CGFloat {
        guard coachPinsWeeklyCheckIn else { return CarbideSpacing.md }
        if dynamicTypeSize >= .accessibility5 {
            return CarbideSpacing.md + CarbideSpacing.xxl
        }
        if dynamicTypeSize >= .accessibility3 {
            return CarbideSpacing.md + CarbideSpacing.xl
        }
        return CarbideSpacing.md
    }

    private var weeklyCheckInScrollAnchor: UnitPoint {
        dynamicTypeSize >= .accessibility3
            ? UnitPoint(x: 0.5, y: 0.06)
            : .top
    }

    private var coachScrollBottomContentMargin: CGFloat {
        guard weeklyCheckIn != nil, dynamicTypeSize >= .accessibility3 else {
            return coachDisclaimerInScrollContent ? CarbideSpacing.xs : 0
        }
        return CarbideSpacing.sectionGap
    }

    /// Bottom anchoring is for long Premium threads; keep the weekly check-in header below the large title.
    private var coachScrollAnchor: UnitPoint {
        if coachPinsWeeklyCheckIn {
            return .top
        }
        if entitlementStore.isPremium, !viewModel.messages.isEmpty {
            return .bottom
        }
        return .top
    }

    private var coachScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                coachTranscript
            }
            .contentMargins(.top, coachScrollTopContentMargin, for: .scrollContent)
            .contentMargins(.bottom, coachScrollBottomContentMargin, for: .scrollContent)
            .defaultScrollAnchor(coachScrollAnchor)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: weeklyCheckIn?.summary.weekKey) { _, weekKey in
                coachFollowsLatestMessage = false
                guard weekKey != nil else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(120))
                    scrollWeeklyCheckInIntoView(proxy: proxy)
                }
            }
            .onChange(of: viewModel.isSending) { _, sending in
                guard sending else { return }
                coachFollowsLatestMessage = true
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: viewModel.currentConversationID) { oldID, newID in
                guard let oldID, oldID != newID else { return }
                coachFollowsLatestMessage = true
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: viewModel.messages.count) { _, _ in
                guard entitlementStore.isPremium || viewModel.isSending || viewModel.isStreaming else { return }
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: premiumScrollToken) { _, _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: viewModel.isStreaming) { _, streaming in
                if streaming { scrollToBottom(proxy: proxy) }
            }
            .onChange(of: viewModel.messages.last?.text) { _, _ in
                if viewModel.isStreaming { scrollToBottom(proxy: proxy) }
            }
        }
    }

    private var coachTranscript: some View {
        LazyVStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            if !trainingLimitationsModel.active.isEmpty, !coachLimitationsCardDismissed {
                coachLimitationsCard
            }

            weeklyCheckInSection

            if !entitlementStore.isPremium {
                freeCoachCards
            }

            if viewModel.isConversationEmpty {
                emptyStateHero
                CoachPromptChipSection(
                    chips: viewModel.starterChips,
                    isEnabled: chipSendEnabled,
                    onSelect: sendChip
                )
            }

            ForEach(viewModel.messages) { msg in
                messageRow(msg)
                    .id(msg.id)
            }

            if viewModel.isSending && !viewModel.isStreaming {
                typingIndicator
                    .id("typing")
            }

            if coachDisclaimerInScrollContent {
                disclaimerFooter
                    .id("coach-disclaimer")
            }
        }
        .padding()
    }

    @ViewBuilder
    private var weeklyCheckInSection: some View {
        if let weeklyCheckIn {
            CoachWeeklyCheckInCard(
                checkIn: weeklyCheckIn,
                skippedProposalIDs: skippedWeeklyProposalIDs,
                onApply: applyWeeklyCheckInProposal,
                onSkipProposal: skipWeeklyCheckInProposal,
                onAskWhy: askCoachWhyWeeklyProposal,
                onAskWeek: askCoachWhyWeeklyCheckIn,
                onDismiss: dismissWeeklyCheckIn
            )
            .id(FitLogA11yID.coachWeeklyCheckIn)
        }
    }

    private func skipWeeklyCheckInProposal(_ proposal: CoachWeeklyCheckInProposal) {
        skippedWeeklyProposalIDs.insert(proposal.id)
    }

    // MARK: - Toolbar

    private var overflowMenu: some View {
        Menu {
            Button {
                viewModel.startNewConversation(dataVM: dataVM)
            } label: {
                Label("New chat", systemImage: "plus.bubble")
            }

            Button {
                showHistory = true
            } label: {
                Label("Chat history", systemImage: "clock.arrow.circlepath")
            }

            Button {
                programBuilderPrefill = nil
                showProgramBuilder = true
            } label: {
                Label(ProgramBuilderCopy.coachMenuTitle, systemImage: "calendar.badge.clock")
            }

            Button {
                showContextSheet = true
            } label: {
                Label("What your coach sees", systemImage: "eye")
            }

            Divider()

            Button(role: .destructive) {
                dismissCoachKeyboard()
                viewModel.clearCurrentConversation(dataVM: dataVM)
            } label: {
                Label("Clear chat", systemImage: "trash")
            }
            .disabled(viewModel.isConversationEmpty && viewModel.draft.isEmpty)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Coach options")
    }

    // MARK: - Messages

    @ViewBuilder
    private func messageRow(_ msg: CoachChatMessage) -> some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            CoachChatBubbleView(
                message: msg,
                onCopy: { UIPasteboard.general.string = msg.text },
                onRegenerate: msg.role == .assistant ? {
                    viewModel.send(dataVM: dataVM, aiService: aiService, entitlementStore: entitlementStore, regenerateFrom: msg.id)
                } : nil,
                onFeedback: { feedback in
                    viewModel.setFeedback(feedback, messageID: msg.id, dataVM: dataVM)
                }
            )

            if !msg.actions.isEmpty {
                ForEach(msg.actions) { action in
                    CoachChatActionCardView(action: action) {
                        applyAction(action, messageID: msg.id)
                    }
                }
                .padding(.leading, 36)
            }

            if !msg.actionCards.isEmpty {
                ForEach(msg.actionCards) { card in
                    CoachChatMutationActionCardView(
                        card: card,
                        canUndo: viewModel.canUndoActionCard(card.id),
                        limitationBadge: limitationBadge(for: card),
                        onApply: {
                            viewModel.applyActionCard(actionID: card.id, messageID: msg.id, dataVM: dataVM)
                        },
                        onUndo: {
                            viewModel.undoActionCard(actionID: card.id, messageID: msg.id, dataVM: dataVM)
                        }
                    )
                }
                .padding(.leading, 36)
            }
        }
    }

    private func applyCoachDeepLinkIfNeeded() {
        switch coachDeepLink.wrappedValue {
        case .openDynamicProgramBuilder(let prefill):
            programBuilderPrefill = prefill
            showProgramBuilder = true
            coachDeepLink.wrappedValue = .idle
        case .askCoach(let prompt):
            if !viewModel.isConversationEmpty {
                viewModel.startNewConversation(dataVM: dataVM)
            }
            viewModel.applyAskCoachPrefill(prompt)
            isComposerFocused = true
            coachDeepLink.wrappedValue = .idle
        case .idle:
            break
        }
    }

    private func applyAction(_ action: CoachChatAction, messageID: UUID) {
        switch action.kind {
        case .openProgramBuilder:
            programBuilderPrefill = action.prefill
            showProgramBuilder = true
        case .openPlanTab:
            rootTabSelection?.wrappedValue = .plan
        case .openHomeTab:
            rootTabSelection?.wrappedValue = .home
        }
        viewModel.markActionApplied(actionID: action.id, messageID: messageID)
    }

    // MARK: - Empty state

    private var freeCoachCards: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            if let localTip {
                CoachLocalTipCard(tip: localTip)
            }
            if shouldShowCoachUpgradeCard {
                CoachPremiumUpgradeCard(
                    onSeePremium: {
                        paywallAnalyticsSource = PaywallSource.coachUpgradeCard.rawValue
                        showPaywall = true
                    },
                    onRemindLater: {
                        userPreferences.snoozeCoachUpgradeCard()
                    },
                    onDismiss: {
                        userPreferences.dismissedCoachUpgradeCard = true
                    }
                )
            }
        }
    }

    private var shouldShowCoachUpgradeCard: Bool {
        PremiumPromptPolicy.shouldShowCoachUpgradeCard(
            isPremium: entitlementStore.isPremium,
            dismissed: userPreferences.dismissedCoachUpgradeCard,
            snoozedUntil: userPreferences.coachUpgradeCardSnoozedUntil
        )
    }

    private func refreshCoachLaunchState() {
        viewModel.setLimitationSummary(
            LimitationSummaryFormatter.pillText(trainingLimitationsModel.active)
        )
        viewModel.refreshContext(dataVM: dataVM)
        refreshLocalTip()
        refreshWeeklyCheckIn()
    }

    private func refreshLocalTip() {
        guard !entitlementStore.isPremium else {
            localTip = nil
            return
        }
        let input = CoachLocalTipInputBuilder.makeInput(
            dataVM: dataVM,
            preferences: userPreferences,
            activeLimitations: trainingLimitationsModel.active
        )
        localTip = CoachLocalTipEngine().tip(for: input)
    }

    private func refreshWeeklyCheckIn() {
        let calendar = Calendar.current
        let now = Date()
        let weekKey = TrainingProgramState.isoWeekKey(for: now, calendar: calendar)
        if weeklyCheckInStore.isSettled(weekKey: weekKey) {
            weeklyCheckIn = nil
            skippedWeeklyProposalIDs = []
            return
        }

        let lastWeekDate = calendar.date(byAdding: .weekOfYear, value: -1, to: now) ?? now
        let priorWeekDate = calendar.date(byAdding: .weekOfYear, value: -2, to: now) ?? now
        let completed = dataVM.completedSessions
        let lock = ConsistencyLockRuntime.reconciledWindows(
            completedWorkouts: ConsistencyLockRuntime.completedWorkoutTimes(from: completed),
            now: now,
            calendar: calendar
        ).first(where: \.isActive)

        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: completed,
            trainingProgram: dataVM.trainingProgram,
            workouts: dataVM.userWorkouts,
            exercises: dataVM.globalExercises,
            readinessLastWeek: measuredReadinessPoints(weekContaining: lastWeekDate, calendar: calendar),
            readinessPriorWeekAverage: measuredReadinessAverage(weekContaining: priorWeekDate, calendar: calendar),
            limitations: trainingLimitationsModel.active,
            consistencyLock: lock,
            weightUnit: userPreferences.weightDisplayUnit,
            hasDynamicProgram: dataVM.dynamicProgramState != nil,
            hasActiveSession: currentVM.isInProgress,
            planDays: weeklyCheckInPlanDays(now: now, calendar: calendar),
            now: now,
            calendar: calendar
        )
        weeklyCheckIn = CoachWeeklyCheckInEngine.checkIn(for: input)
    }

    private func measuredReadinessPoints(
        weekContaining date: Date,
        calendar: Calendar
    ) -> [CoachWeeklyCheckInReadinessPoint] {
        weekDayKeys(containing: date, calendar: calendar).compactMap { key in
            guard let score = dataVM.storedReadinessScore(dayKey: key),
                  score.isMeasured,
                  score.score > 0
            else { return nil }
            return CoachWeeklyCheckInReadinessPoint(dayKey: key, score: score.score)
        }
    }

    private func measuredReadinessAverage(weekContaining date: Date, calendar: Calendar) -> Double? {
        let scores = measuredReadinessPoints(weekContaining: date, calendar: calendar).map(\.score)
        guard !scores.isEmpty else { return nil }
        return Double(scores.reduce(0, +)) / Double(scores.count)
    }

    private func weekDayKeys(containing date: Date, calendar: Calendar) -> [String] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        var keys: [String] = []
        var day = interval.start
        while day < interval.end {
            keys.append(TrainingProgramState.dayKey(for: day, calendar: calendar))
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? interval.end
        }
        return keys
    }

    private func weeklyCheckInPlanDays(now: Date, calendar: Calendar) -> [CoachWeeklyCheckInPlanDay] {
        let lastWeekDate = calendar.date(byAdding: .weekOfYear, value: -1, to: now) ?? now
        var days: [CoachWeeklyCheckInPlanDay] = []
        if let lastWeek = calendar.dateInterval(of: .weekOfYear, for: lastWeekDate) {
            var day = lastWeek.start
            while day < lastWeek.end {
                days.append(planDay(for: day, calendar: calendar))
                day = calendar.date(byAdding: .day, value: 1, to: day) ?? lastWeek.end
            }
        }
        if let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now) {
            var day = calendar.startOfDay(for: now)
            while day < thisWeek.end {
                days.append(planDay(for: day, calendar: calendar))
                day = calendar.date(byAdding: .day, value: 1, to: day) ?? thisWeek.end
            }
        }
        return days
    }

    private func planDay(for date: Date, calendar: Calendar) -> CoachWeeklyCheckInPlanDay {
        let workoutId: UUID?
        switch dataVM.resolvedScheduleDay(for: date, calendar: calendar) {
        case .workout(let ref):
            workoutId = ref.libraryWorkoutId
        case .rest, .unscheduled:
            workoutId = nil
        }
        let dayStart = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: Date())
        let key = TrainingProgramState.dayKey(for: date, calendar: calendar)
        let recorded = dayStart >= today
            || dataVM.trainingProgram.frozenCalendarDays[key] != nil
            || dataVM.trainingProgram.resolvedPastDayOverride(dayKey: key) != nil
        return CoachWeeklyCheckInPlanDay(
            date: dayStart,
            dayKey: key,
            libraryWorkoutId: workoutId,
            hasRecordedAssignment: recorded
        )
    }

    private func applyWeeklyCheckInProposal(_ proposal: CoachWeeklyCheckInProposal) {
        var card = proposal.card
        let context = CoachActionLiveStateAdapter.validationContext(
            dataVM: dataVM,
            currentVM: currentVM,
            displayUnit: userPreferences.weightDisplayUnit
        )
        let liveProposal = CoachActionProposal(
            id: card.id,
            schemaVersion: card.schemaVersion,
            title: card.title,
            detail: card.detail,
            payload: card.payload,
            applyToTemplate: false
        )
        switch CoachActionValidator.validate(liveProposal, context: context) {
        case .rejected(let rejection):
            // Weekly adjustments target the previewed plan day, even if a different
            // workout is already in progress.
            if rejection.reason == .exerciseNotInTarget,
               case .applySessionAdjustment(let payload) = card.payload,
               programDayContains(exerciseId: payload.exerciseId, dayKey: proposal.targetDayKey, context: context) {
                card.state = .ready
            } else {
                return
            }
        case .accepted(let validated):
            card = validated
            if case .applySessionAdjustment(let payload) = card.payload,
               case .disabled = card.state,
               programDayContains(exerciseId: payload.exerciseId, dayKey: proposal.targetDayKey, context: context) {
                card.state = .ready
            }
        }
        guard case .ready = card.state else { return }

        let live = CoachActionLiveStateAdapter.mutableState(
            dataVM: dataVM,
            currentVM: currentVM
        )
        guard let next = CoachWeeklyCheckInApplyEngine.apply(
            card,
            to: live,
            targetDayKey: proposal.targetDayKey
        ) else { return }
        guard let targetDayKey = proposal.targetDayKey, !targetDayKey.isEmpty else { return }
        guard CoachActionLiveStateAdapter.writeBack(
            next,
            dataVM: dataVM,
            currentVM: currentVM,
            weeklyDayKey: targetDayKey
        ) else { return }
        weeklyCheckInStore.markApplied(weekKey: proposalWeekKey)
        weeklyCheckIn = nil
        skippedWeeklyProposalIDs = []
        refreshCoachLaunchState()
    }

    private func programDayContains(
        exerciseId: UUID,
        dayKey: String?,
        context: CoachActionValidationContext
    ) -> Bool {
        guard let days = context.mesocycleDays else { return false }
        if let dayKey, let day = days.first(where: { $0.dayKey == dayKey }) {
            return day.exercises.contains(where: { $0.exerciseId == exerciseId })
        }
        return days.contains { day in
            !day.isRestDay && day.exercises.contains(where: { $0.exerciseId == exerciseId })
        }
    }

    private var proposalWeekKey: String {
        weeklyCheckIn?.summary.weekKey
            ?? TrainingProgramState.isoWeekKey(for: Date(), calendar: .current)
    }

    private func dismissWeeklyCheckIn() {
        weeklyCheckInStore.markDismissed(weekKey: proposalWeekKey)
        weeklyCheckIn = nil
        skippedWeeklyProposalIDs = []
    }

    private func askCoachWhyWeeklyProposal(_ proposal: CoachWeeklyCheckInProposal) {
        paywallAnalyticsSource = PaywallSource.aiChat.rawValue
        guard requirePremiumOrPaywall(feature: .aiCoach, entitlementStore: entitlementStore, showPaywall: $showPaywall) else { return }
        let prompt = CoachPromptCopySanitizer.prompt(proposal.whyPrompt)
        viewModel.sendStarter(prompt, dataVM: dataVM, aiService: aiService, entitlementStore: entitlementStore)
    }

    private func askCoachWhyWeeklyCheckIn() {
        guard let weeklyCheckIn else { return }
        paywallAnalyticsSource = PaywallSource.aiChat.rawValue
        guard requirePremiumOrPaywall(feature: .aiCoach, entitlementStore: entitlementStore, showPaywall: $showPaywall) else { return }
        let prompt = CoachWeeklyCheckInPromptBuilder.weekPrompt(summary: weeklyCheckIn.summary)
        viewModel.sendStarter(prompt, dataVM: dataVM, aiService: aiService, entitlementStore: entitlementStore)
    }

    private var coachLimitationsCard: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text("Training Limitations")
                .font(.subheadline.weight(.semibold))
            Text("Coach can see your saved training limitations and will suggest alternatives. This is general fitness guidance, not medical advice.")
                .carbideCaption()
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                LimitationsSummaryPill(
                    text: LimitationSummaryFormatter.pillText(trainingLimitationsModel.active)
                ) {
                    showTrainingLimitations = true
                }
                Spacer()
                Button("Dismiss") {
                    coachLimitationsCardDismissed = true
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Dismiss training limitations card")
                .accessibilityHint("Hides this one-time Coach reminder")
                .accessibilityAddTraits(.isButton)
            }
        }
        .padding(CarbideSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FitlogPalette.amber.opacity(0.10), in: RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func limitationBadge(for card: ValidatedCoachActionCard) -> LimitationBadgeModel? {
        guard case .swapExercise(let payload) = card.payload,
              let exercise = dataVM.globalExercises.first(where: { $0.id == payload.toExerciseId })
        else { return nil }
        let displayName = dataVM.resolvedDisplayName(for: exercise)
        let matched = LimitationExerciseMatcher.matchingLimitations(
            exercise: exercise,
            displayName: displayName,
            limitations: trainingLimitationsModel.active
        )
        switch LimitationExerciseMatcher.match(
            exercise: exercise,
            displayName: displayName,
            limitations: trainingLimitationsModel.active
        ) {
        case .none:
            return nil
        case .avoid(let regions):
            return .avoid(regions: regions, matching: matched)
        case .modifyCapLoad(let regions):
            return .modify(regions: regions, matching: matched)
        }
    }

    private var emptyStateHero: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text("Your training coach")
                .font(.title3.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
            Text("Ask about your plan, workouts, exercises, or recent training. I'll use your logged data to give practical advice.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if viewModel.contextSummary.sessionsThisWeek > 0 {
                Text("You've logged \(viewModel.contextSummary.sessionsThisWeek) session\(viewModel.contextSummary.sessionsThisWeek == 1 ? "" : "s") in the last 7 days.")
                    .carbideCaption()
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var chipSendEnabled: Bool {
        if viewModel.isSending { return false }
        if entitlementStore.isPremium, !aiService.isConfigured { return false }
        return true
    }

    private func sendChip(_ chip: CoachPromptChip) {
        paywallAnalyticsSource = PaywallSource.aiChat.rawValue
        guard requirePremiumOrPaywall(feature: .aiCoach, entitlementStore: entitlementStore, showPaywall: $showPaywall) else { return }
        viewModel.sendStarter(chip.prompt, dataVM: dataVM, aiService: aiService, entitlementStore: entitlementStore)
    }

    private var disclaimerFooter: some View {
        Text("Not medical advice. AI can be wrong—verify important changes.")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.top, CarbideSpacing.xxs)
            .accessibilityLabel("Disclaimer. Not medical advice. AI can be wrong. Verify important changes.")
    }

    // MARK: - Banners & indicators

    private var notConfiguredBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("AI not configured", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
            Text("Add an API key or proxy URL in your scheme (see project docs) to use the coach.")
                .carbideCaption()
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.orange.opacity(0.15))
    }

    private func errorBannerView(_ message: String) -> some View {
        HStack {
            Text(message)
                .carbideCaption()
                .foregroundStyle(.red)
            Spacer()
            if viewModel.showRetry {
                Button("Retry") {
                    viewModel.retryLastSend(dataVM: dataVM, aiService: aiService, entitlementStore: entitlementStore)
                }
                .font(.caption.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    private var typingIndicator: some View {
        HStack(alignment: .center, spacing: CarbideSpacing.xs) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.chartPrimary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(FitlogPalette.subtleFill))
                .accessibilityHidden(true)

            CoachTypingIndicator()
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)
                        .fill(FitlogPalette.subtleFill)
                )
            Spacer(minLength: 48)
        }
        .accessibilityLabel("Coach is thinking")
    }

    // MARK: - Composer

    private var composer: some View {
        HStack(alignment: .bottom, spacing: CarbideSpacing.xs) {
            TextField("Ask about your training…", text: $viewModel.draft, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...5)
                .focused($isComposerFocused)
                .onChange(of: viewModel.draft) { _, new in
                    if new.count > 800 {
                        viewModel.draft = String(new.prefix(800))
                    }
                }
                .accessibilityLabel("Message")
                .accessibilityHint("Ask your coach about your training")

            if viewModel.isSending {
                Button {
                    viewModel.cancelSend(dataVM: dataVM)
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.title)
                        .foregroundStyle(FitlogPalette.destructive)
                        .carbideTapTarget()
                }
                .accessibilityLabel("Stop")
                .accessibilityHint("Stop the current response")
            } else {
                Button {
                    paywallAnalyticsSource = PaywallSource.aiChat.rawValue
                    guard requirePremiumOrPaywall(feature: .aiCoach, entitlementStore: entitlementStore, showPaywall: $showPaywall) else { return }
                    viewModel.send(dataVM: dataVM, aiService: aiService, entitlementStore: entitlementStore)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                        .carbideTapTarget()
                }
                .disabled(!viewModel.canSend || !entitlementStore.isPremium || !aiService.isConfigured)
                .accessibilityLabel("Send")
                .accessibilityHint("Send your message to the coach")
            }
        }
        .padding()
        .background(.bar)
    }

    // MARK: - Helpers

    private func dismissCoachKeyboard() {
        isComposerFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func scrollWeeklyCheckInIntoView(proxy: ScrollViewProxy) {
        withAnimation(nil) {
            proxy.scrollTo(FitLogA11yID.coachWeeklyCheckIn, anchor: weeklyCheckInScrollAnchor)
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        guard !coachPinsWeeklyCheckIn else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            if viewModel.isSending, !viewModel.isStreaming {
                proxy.scrollTo("typing", anchor: .bottom)
            } else if let last = viewModel.messages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }
}
