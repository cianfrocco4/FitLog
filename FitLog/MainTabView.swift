//
//  MainTabView.swift
//  FitLog
//
//  Created by Anthony Cianfrocco on 2/24/26.
//

import StoreKit
import SwiftUI
import UIKit
import UserNotifications

struct MainTabView: View {
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @Environment(DataManager.self) var dataVM
    @EnvironmentObject var aiService: AIService
    @EnvironmentObject var dayMonitor: CalendarDayMonitor
    @EnvironmentObject var userPreferences: UserPreferences
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(ExerciseFormGuideService.self) private var formGuideService
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(RampInModel.self) private var rampInModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showCurrentWorkoutPullUp = false
    @State private var workoutSheetDetent: PresentationDetent = FitlogWorkoutSheetDetent.defaultOpen
    /// Invalidates an in-flight collapsed-detent dismiss when the sheet moves or opens again.
    @State private var pullUpCollapseGeneration = 0
    @State private var showOnboarding = false
    @State private var showPostWorkoutPaywall = false
    @State private var rootTab: FitlogRootTab = .home
    @State private var coachDeepLink: FitlogCoachDeepLink = .idle
    @State private var workoutChromeMetrics = WorkoutChromeMetrics()
    @State private var firstRunGuidance = FirstRunGuidanceModel()
    @State private var pendingFirstRunSheet = false
    @State private var didApplyUITestHarness = false
    @State private var quickLogYesterdaySession: WorkoutSession?
    @State private var pendingQuickLogRepeatReplace: PendingWorkoutReplace?
    @State private var trialRecapOffer: TrialRecapOffer?
    @State private var showTrialRecapPaywall = false
    @State private var trialRecapActionTracked = false
    @State private var trialRecapShownRecorded = false

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $rootTab) {
                HomeView()
                    .workoutCollapsedBarInset()
                    .tabItem { Label("Home", systemImage: "house") }
                    .tag(FitlogRootTab.home)
                PlanCalendarView()
                    .workoutCollapsedBarInset()
                    .tabItem { Label("Plan", systemImage: "calendar") }
                    .tag(FitlogRootTab.plan)
                HistoryView()
                    .workoutCollapsedBarInset()
                    .tabItem { Label("History", systemImage: "chart.bar") }
                    .tag(FitlogRootTab.history)
                AIChatView()
                    .workoutCollapsedBarInset()
                    .tabItem { Label("Coach", systemImage: "bubble.left.and.bubble.right") }
                    .tag(FitlogRootTab.coach)
                MoreTabRootView()
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(userPreferences)
                    .environmentObject(authVM)
                    .workoutCollapsedBarInset()
                    .tabItem { Label("More", systemImage: "ellipsis.circle") }
                    .tag(FitlogRootTab.more)
            }
            .environment(\.fitlogRootTabSelection, $rootTab)
            .environment(\.fitlogCoachDeepLink, $coachDeepLink)
            .environment(\.isCurrentWorkoutSheetPresented, showCurrentWorkoutPullUp)
            .environment(\.fitlogWorkoutSheetDetent, workoutSheetDetent)
            .environment(\.workoutChromeMetrics, workoutChromeMetrics)
            .environment(\.firstRunGuidance, firstRunGuidance)
            .environment(\.openCurrentWorkoutSheet, {
                currentVM.pendingPullUpFocus = nil
                presentCurrentWorkoutPullUp()
            })
            .environment(\.dismissCurrentWorkoutSheet, {
                showCurrentWorkoutPullUp = false
            })
            .environment(\.openPullUpToExerciseLogIndex, { logIndex in
                currentVM.pendingPullUpFocus = PendingPullUpFocus(exerciseLogIndex: logIndex, presentLogSetSheet: true)
                presentCurrentWorkoutPullUp()
            })
        }
        .environment(\.firstRunGuidance, firstRunGuidance)
        .modifier(
            FirstRunGuidanceRefreshModifier(
                rootTab: rootTab,
                showOnboarding: showOnboarding,
                showPostWorkoutPaywall: showPostWorkoutPaywall,
                showTrialRecapPaywall: showTrialRecapPaywall,
                pendingFirstRunSheet: pendingFirstRunSheet,
                workoutInProgress: currentVM.isInProgress,
                completedSessionCount: dataVM.completedSessions.count,
                restActive: currentVM.isRestCountdownActive,
                loggedSetCount: currentLoggedSetCount,
                toastVisible: firstRunGuidance.toastVisible,
                paywallPresented: firstRunGuidance.paywallPresented,
                blockingSheetPresented: firstRunGuidance.blockingSheetPresented || pendingFirstRunSheet,
                todayStartVisible: firstRunGuidance.todayStartVisible,
                onRefresh: refreshFirstRunGuidance
            )
        )
        .sheet(isPresented: $showCurrentWorkoutPullUp) {
            CurrentWorkoutPullUpSheet(sheetDetent: $workoutSheetDetent)
                .environment(currentVM)
                .environment(dataVM)
                .environment(formGuideService)
                .environmentObject(aiService)
                .environmentObject(userPreferences)
                .environment(trainingLimitationsModel)
                .environment(easeBackInRampModel)
                .environment(conservativeTrainingPresetModel)
                .environment(rampInModel)
                .environment(\.fitlogRootTabSelection, $rootTab)
                .environment(\.fitlogCoachDeepLink, $coachDeepLink)
                .environment(\.dismissCurrentWorkoutSheet, {
                    showCurrentWorkoutPullUp = false
                })
                .environment(\.firstRunGuidance, firstRunGuidance)
                .presentationDetents(
                    FitlogWorkoutSheetDetent.all,
                    selection: $workoutSheetDetent
                )
                .presentationDragIndicator(.visible)
                .presentationBackground(Color(.systemBackground))
                .presentationBackgroundInteraction(.enabled(upThrough: FitlogWorkoutSheetDetent.expanded))
                .interactiveDismissDisabled()
        }
        .onChange(of: showCurrentWorkoutPullUp) { _, isOpen in
            if isOpen {
                withAnimation(.easeInOut(duration: 0.35)) {
                    workoutSheetDetent = FitlogWorkoutSheetDetent.defaultOpen
                }
            }
        }
        .onChange(of: workoutSheetDetent) { _, newDetent in
            // Collapsed = minimize to the floating bar. Dismissing synchronously while the
            // detent gesture is still settling races sheet teardown with List unmount and
            // has crashed mid-workout (see workout feedback: collapse during active session).
            pullUpCollapseGeneration += 1
            guard WorkoutSheetCollapsePolicy.shouldDismissPullUp(for: newDetent) else { return }
            let generation = pullUpCollapseGeneration
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: WorkoutSheetCollapsePolicy.dismissSettleNanoseconds)
                guard generation == pullUpCollapseGeneration,
                      showCurrentWorkoutPullUp,
                      WorkoutSheetCollapsePolicy.shouldDismissPullUp(for: workoutSheetDetent)
                else { return }
                // Leave the detent at collapsed. Resetting it to expanded in this turn
                // updates the sheet selection while dismissal is in progress.
                showCurrentWorkoutPullUp = false
            }
        }
        .sheet(item: Binding(
            get: { currentVM.pendingWorkoutCompletionSummary },
            set: { newValue in
                currentVM.pendingWorkoutCompletionSummary = newValue
                if newValue == nil {
                    currentVM.pendingSessionWinHero = nil
                }
            }
        )) { summary in
            WorkoutCompletionSummaryView(
                summary: summary,
                hero: currentVM.pendingSessionWinHero,
                onDone: {
                    dismissWorkoutCompletion(summary: summary, kind: .done)
                },
                onViewInHistory: {
                    dismissWorkoutCompletion(summary: summary, kind: .viewInHistory)
                },
                onAskCoach: {
                    let payload = CoachAskCoachPayloadBuilder.workoutCompletion(
                        workoutName: summary.workoutName,
                        personalRecordCount: summary.personalRecordCount
                    )
                    dismissWorkoutCompletion(summary: summary, kind: .askCoach)
                    coachDeepLink = .askCoach(prompt: payload.prompt)
                    rootTab = .coach
                },
                onConsiderReview: {
                    considerAppStoreReviewPrompt(for: summary, deferForUpcomingPaywall: true)
                }
            )
            .environmentObject(userPreferences)
        }
        .sheet(isPresented: $showPostWorkoutPaywall) {
            PaywallView(
                triggerFeature: .aiCoach,
                analyticsSource: PaywallSource.postWorkout.rawValue,
                onDismiss: {
                    userPreferences.hasSeenPostWorkoutPaywall = true
                }
            )
            .environment(entitlementStore)
        }
        .modifier(trialRecapHost)
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingFlowView(isPresented: $showOnboarding) { action in
                handlePostOnboarding(action)
            }
            .environment(dataVM)
            .environment(trainingLimitationsModel)
            .environmentObject(userPreferences)
            .environment(entitlementStore)
            .interactiveDismissDisabled()
        }
        .onChange(of: showOnboarding) { _, presented in
            if !presented {
                refreshTrialRecapPresentation()
                refreshFirstRunGuidance()
            }
        }
        .onChange(of: firstRunGuidance.blockingSheetPresented) { _, blocking in
            if blocking {
                pendingFirstRunSheet = false
            }
            refreshFirstRunGuidance()
        }
        .onChange(of: currentVM.isInProgress) { wasActive, isActive in
            if isActive && !wasActive {
                presentCurrentWorkoutPullUp()
            }
            if !isActive {
                showCurrentWorkoutPullUp = false
                refreshTrialRecapPresentation()
            }
            refreshFirstRunGuidance()
        }
        .onChange(of: dayMonitor.currentDayKey) { _, _ in
            dataVM.freezeYesterdayPlanAssignmentIfNeeded()
            dataVM.reconcileSkippedCycleTrainingDays()
        }
        .onAppear(perform: handleRootAppear)
        .alert(
            "Could not save",
            isPresented: Binding(
                get: { dataVM.persistenceFailureReporter.alertMessage != nil },
                set: { if !$0 { dataVM.persistenceFailureReporter.clear() } }
            )
        ) {
            Button("OK", role: .cancel) {
                dataVM.persistenceFailureReporter.clear()
            }
        } message: {
            Text(dataVM.persistenceFailureReporter.alertMessage ?? "")
        }
        .onChange(of: dataVM.persistenceFailureReporter.alertMessage) { _, message in
            if message != nil {
                userPreferences.recordUserVisibleError()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .fitlogReplayFirstRunTips)) { _ in
            refreshFirstRunGuidance()
        }
        .onReceive(NotificationCenter.default.publisher(for: .fitlogFirstRunSheetDismissed)) { _ in
            pendingFirstRunSheet = false
            firstRunGuidance.blockingSheetPresented = false
            refreshFirstRunGuidance()
        }
        .onReceive(NotificationCenter.default.publisher(for: .fitlogWorkoutCompleted)) { _ in
            guard !userPreferences.hasLoggedFirstWorkout else { return }
            userPreferences.hasLoggedFirstWorkout = true
            AnalyticsService.shared.track(.firstWorkoutLogged)
        }
        .onReceive(NotificationCenter.default.publisher(for: .fitlogDidEraseUserData)) { _ in
            userPreferences.resetFirstRunExperience()
            firstRunGuidance.replayTips(preferences: userPreferences)
            pendingFirstRunSheet = false
            firstRunGuidance.blockingSheetPresented = false
            refreshFirstRunGuidance()
            Task { await WeeklyRecapNotificationScheduler.cancel() }
        }
        .sheet(item: $quickLogYesterdaySession) { session in
            QuickLogRepeatYesterdaySheet(
                session: session,
                hasWorkoutInProgress: currentVM.isInProgress,
                onRepeat: {
                    quickLogYesterdaySession = nil
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        repeatWorkoutFromCompletedSession(
                            session,
                            currentVM: currentVM,
                            openCurrentWorkoutSheet: { presentCurrentWorkoutPullUp() },
                            dismissCurrentWorkoutSheet: { showCurrentWorkoutPullUp = false },
                            setPendingReplace: { pendingQuickLogRepeatReplace = $0 }
                        )
                    }
                },
                onOther: {
                    quickLogYesterdaySession = nil
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        if currentVM.isInProgress {
                            presentCurrentWorkoutPullUp()
                        } else {
                            NotificationCenter.default.post(name: .fitlogPresentNewWorkout, object: nil)
                        }
                    }
                }
            )
        }
        .workoutReplaceConflictConfirmation(
            currentVM: currentVM,
            pending: $pendingQuickLogRepeatReplace,
            onAfterReplace: { presentCurrentWorkoutPullUp() }
        )
        .onReceive(NotificationCenter.default.publisher(for: .fitlogQuickWorkoutShortcut)) { _ in
            handleQuickWorkoutShortcut()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                handleQuickWorkoutShortcut()
            }
        }
        .onOpenURL { url in
            guard let link = FitLogDeepLink(url: url) else { return }
            switch link {
            case .quickLog:
                handleQuickLogDeepLink()
            case .open:
                rootTab = .home
            case .readiness:
                rootTab = .home
                NotificationCenter.default.post(name: .fitlogOpenReadinessDetail, object: nil)
            case .uitestTab(let tab):
                guard FitLogUITestLaunch.isActive else { return }
                rootTab = tab
            case .importRoutine:
                rootTab = .plan
                NotificationCenter.default.post(name: .fitlogOpenRoutineImport, object: url)
            }
        }
    }

    /// Quick log opens yesterday’s completed session when one exists, otherwise the current or new workout.
    private func handleQuickLogDeepLink() {
        rootTab = .home
        if let yesterday = RepeatWorkoutLookup.mostRecentCompletedSessionYesterday(in: dataVM.completedSessions) {
            quickLogYesterdaySession = yesterday
            return
        }
        if currentVM.isInProgress {
            presentCurrentWorkoutPullUp()
        } else {
            NotificationCenter.default.post(name: .fitlogPresentNewWorkout, object: nil)
        }
    }

    /// Opens the pull-up already at the expanded detent. The collapsed detent is only
    /// the dismiss signal, so the selection must move off collapsed before the sheet appears.
    private func presentCurrentWorkoutPullUp() {
        pullUpCollapseGeneration += 1
        workoutSheetDetent = FitlogWorkoutSheetDetent.defaultOpen
        showCurrentWorkoutPullUp = true
    }

    private func handlePostOnboarding(_ action: PostOnboardingRoutineAction) {
        switch action {
        case .none:
            pendingFirstRunSheet = false
            firstRunGuidance.blockingSheetPresented = false
        case .homeProgramBuilder:
            pendingFirstRunSheet = true
            firstRunGuidance.blockingSheetPresented = false
            rootTab = .home
            presentFirstRunSheet {
                NotificationCenter.default.post(name: .fitlogPresentSplitBuilder, object: nil)
            }
        case .homeNewWorkout:
            pendingFirstRunSheet = true
            firstRunGuidance.blockingSheetPresented = false
            rootTab = .home
            presentFirstRunSheet {
                NotificationCenter.default.post(
                    name: .fitlogPresentNewWorkout,
                    object: NewWorkoutLaunchHint.templatesFirst
                )
            }
        case .homeImportedHistory:
            pendingFirstRunSheet = false
            firstRunGuidance.blockingSheetPresented = false
            rootTab = .home
        case .homeDay1Ready:
            pendingFirstRunSheet = false
            firstRunGuidance.blockingSheetPresented = false
            rootTab = .home
        case .homeStartDay1Workout(let workoutID):
            pendingFirstRunSheet = true
            firstRunGuidance.blockingSheetPresented = false
            rootTab = .home
            presentFirstRunSheet {
                if let workout = dataVM.workout(id: workoutID) {
                    currentVM.startWorkout(workout, sessionPlanOrigin: .workout(workoutID))
                }
                pendingFirstRunSheet = false
                firstRunGuidance.blockingSheetPresented = false
            }
        }
        refreshFirstRunGuidance()
    }

    private func presentFirstRunSheet(_ post: @escaping () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            post()
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard pendingFirstRunSheet, !firstRunGuidance.blockingSheetPresented else { return }
            pendingFirstRunSheet = false
            refreshFirstRunGuidance()
        }
    }

    private var currentLoggedSetCount: Int {
        currentVM.currentSession?.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count } ?? 0
    }

    private func refreshFirstRunGuidance() {
        firstRunGuidance.refresh(
            preferences: userPreferences,
            completedSessionCount: dataVM.completedSessions.count,
            workoutInProgress: currentVM.isInProgress,
            loggedSetCount: currentLoggedSetCount,
            restBarPresented: currentVM.isRestCountdownActive,
            onboardingPresented: showOnboarding,
            paywallPresented: showPostWorkoutPaywall || showTrialRecapPaywall || firstRunGuidance.paywallPresented,
            toastVisible: firstRunGuidance.toastVisible,
            currentTab: rootTab.firstRunTab,
            todayStartVisible: firstRunGuidance.todayStartVisible,
            rampInActive: rampInModel.isActive,
            blockingSheetPresented: firstRunGuidance.blockingSheetPresented || pendingFirstRunSheet
        )
    }

    private func dismissWorkoutCompletion(summary: WorkoutCompletionSummary, kind: WorkoutCompletionDismissKind) {
        currentVM.pendingWorkoutCompletionSummary = nil
        currentVM.pendingSessionWinHero = nil
        if kind == .viewInHistory {
            userPreferences.gettingStartedOpenedHistory = true
            rootTab = .history
            NotificationCenter.default.post(
                name: .fitlogOpenHistorySession,
                object: summary.id
            )
        }
        let deferReview = WorkoutCompletionNavigation.shouldDeferReviewForUpcomingPaywall(after: kind)
        considerAppStoreReviewPrompt(for: summary, deferForUpcomingPaywall: deferReview)
        if WorkoutCompletionNavigation.shouldOfferPostWorkoutPaywall(after: kind) {
            maybePresentPostWorkoutPaywall()
        }
    }

    /// Asks for an App Store review on the completion flow when the moment is eligible.
    /// The completion view waits until the share preview and activity sheet are gone.
    /// While Done or View in History will present the paywall, the request is skipped
    /// so the two prompts do not stack. Returns true when a review was requested.
    @discardableResult
    private func considerAppStoreReviewPrompt(
        for summary: WorkoutCompletionSummary,
        deferForUpcomingPaywall: Bool
    ) -> Bool {
        guard !FitLogUITestLaunch.isActive || FitLogUITestLaunch.shouldSurfaceReviewPrompt else { return false }
        if FitLogUITestLaunch.shouldSurfaceReviewPrompt {
            // Erase-all can reset onboarding after launch. Restore that flag only.
            // Do not clear the cooldown the first prompt just recorded.
            if !userPreferences.hasCompletedOnboarding {
                userPreferences.markOnboardingComplete()
            }
        }
        let upcomingPaywall = deferForUpcomingPaywall && AppStoreReviewPromptPolicy.blocksForPaywall(
            paywallPresented: false,
            isPremium: entitlementStore.isPremium,
            hasSeenPostWorkoutPaywall: userPreferences.hasSeenPostWorkoutPaywall,
            completedSessionCount: dataVM.completedSessions.count
        )
        let requested = AppStoreReviewPrompting.live.considerPrompt(
            personalRecordCount: summary.personalRecordCount,
            completedSessionCount: dataVM.completedSessions.count,
            isOnboarding: showOnboarding || !userPreferences.hasCompletedOnboarding,
            isPaywallPresented: showPostWorkoutPaywall || upcomingPaywall,
            isWorkoutInProgress: currentVM.isInProgress,
            preferences: userPreferences
        )
        if requested {
            firstRunGuidance.reviewPromptPresented = true
            refreshFirstRunGuidance()
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                firstRunGuidance.reviewPromptPresented = false
                refreshFirstRunGuidance()
            }
        }
        return requested
    }

    private var trialRecapHost: TrialRecapHostModifier {
        TrialRecapHostModifier(
            offer: $trialRecapOffer,
            showPaywall: $showTrialRecapPaywall,
            weightUnit: userPreferences.weightDisplayUnit,
            entitlementStore: entitlementStore,
            premiumDetails: entitlementStore.premiumDetails,
            entitlementsResolved: entitlementStore.hasResolvedEntitlements,
            isWorkoutInProgress: currentVM.isInProgress,
            showPostWorkoutPaywall: showPostWorkoutPaywall,
            quickLogSessionID: quickLogYesterdaySession?.id,
            completionSummaryID: currentVM.pendingWorkoutCompletionSummary?.id,
            onSheetAppear: { offer in recordTrialRecapShownIfNeeded(offer) },
            onPrimary: { offer in handleTrialRecapPrimary(offer) },
            onManage: { handleTrialRecapManage() },
            onDismissOffer: { trialRecapOffer = nil },
            onSheetDismiss: { trackTrialRecapDismissIfNeeded() },
            onRefresh: { reset in refreshTrialRecapPresentation(resetUnpresentedOffer: reset) }
        )
    }

    private func handleRootAppear() {
        if FitLogUITestLaunch.isActive {
            applyUITestStoreHarnessIfNeeded()
            if FitLogUITestLaunch.shouldForceOnboarding {
                userPreferences.resetFirstRunExperience()
            } else if FitLogUITestLaunch.shouldSkipOnboarding {
                userPreferences.applyUITestDefaults()
                if FitLogUITestLaunch.shouldSurfaceReviewPrompt {
                    userPreferences.prepareForUITestReviewProbe()
                }
            }
        } else {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                guard granted else { return }
                Task { @MainActor in
                    await WeeklyRecapNotificationScheduler.sync()
                }
            }
        }
        if FitLogUITestLaunch.shouldForceOnboarding {
            showOnboarding = true
        } else if !userPreferences.hasCompletedOnboarding, !dataVM.completedSessions.isEmpty {
            userPreferences.markOnboardingComplete()
        } else if !userPreferences.hasCompletedOnboarding {
            showOnboarding = true
        }
        refreshTrialRecapPresentation()
        Task { await WeeklyRecapNotificationScheduler.sync() }
        handleQuickWorkoutShortcut()
    }

    /// Long-press Quick workout: resume an active session, otherwise start a blank one.
    private func handleQuickWorkoutShortcut() {
        guard let type = QuickWorkoutShortcutInbox.shared.consume() else { return }
        switch QuickWorkoutShortcutRouter.route(type: type, isWorkoutInProgress: currentVM.isInProgress) {
        case .resumeActiveWorkout:
            rootTab = .home
            presentCurrentWorkoutPullUp()
        case .startEmptyWorkout:
            rootTab = .home
            currentVM.startEmptyWorkout()
        case .ignored:
            break
        }
    }

    private var trialRecapPresentationBlocked: Bool {
        showOnboarding
            || showPostWorkoutPaywall
            || currentVM.isInProgress
            || quickLogYesterdaySession != nil
            || currentVM.pendingWorkoutCompletionSummary != nil
    }

    private func refreshTrialRecapPresentation(resetUnpresentedOffer: Bool = false) {
        guard !FitLogUITestLaunch.isActive else { return }
        guard entitlementStore.hasResolvedEntitlements else { return }
        let details = entitlementStore.premiumDetails
        let productID = entitlementStore.activeSubscriptionProductID
        Task {
            await TrialRecapLifecycle.syncNotifications(details: details, productID: productID)
        }
        if trialRecapOffer != nil {
            if trialRecapShownRecorded {
                return
            }
            if TrialRecapPresentationGate.dropsUnpresentedOffer(
                hasOffer: true,
                sheetAppeared: false,
                blocked: trialRecapPresentationBlocked || resetUnpresentedOffer
            ) {
                trialRecapOffer = nil
            } else {
                return
            }
        }
        guard !trialRecapPresentationBlocked else { return }

        let alreadyShown = TrialRecapLifecycle.alreadyShown(
            details: details,
            productID: productID,
            store: .shared
        )
        guard !alreadyShown else { return }
        let records = dataVM.allTimePersonalRecords().map { record in
            TrialRecapPRSnapshot(
                exerciseName: record.exerciseName,
                kind: record.kind.rawValue,
                value: record.value,
                achievedAt: record.achievedAt
            )
        }
        guard let offer = TrialRecapSheetPresentation.offer(
            details: details,
            productID: productID,
            policy: .standard(now: Date()),
            alreadyShown: false,
            workouts: TrialRecapSummary.workoutSnapshots(from: dataVM.completedSessions),
            personalRecords: records
        ) else { return }

        trialRecapActionTracked = false
        trialRecapShownRecorded = false
        trialRecapOffer = offer
    }

    /// Records the once-per-trial recap only after the sheet is on screen.
    /// A late appearance from a cleared offer does not consume the recap.
    private func recordTrialRecapShownIfNeeded(_ offer: TrialRecapOffer) {
        guard TrialRecapPresentationGate.acceptsAppearance(
            currentOfferID: trialRecapOffer?.id,
            appearingOfferID: offer.id
        ) else { return }
        guard !trialRecapShownRecorded else { return }
        trialRecapShownRecorded = true
        TrialRecapDedupeStore.shared.markShown(dedupeKey: offer.presentation.dedupeKey)
        AnalyticsService.shared.trackTrialRecapShown(
            willRenew: offer.presentation.willRenew,
            dedupeKey: offer.presentation.dedupeKey
        )
        Task {
            await TrialRecapLifecycle.syncNotifications(
                details: entitlementStore.premiumDetails,
                productID: entitlementStore.activeSubscriptionProductID
            )
        }
    }

    private func handleTrialRecapPrimary(_ offer: TrialRecapOffer) {
        let model = TrialRecapSheetPresentation.model(
            recap: offer.presentation,
            summary: offer.summary,
            weightUnit: userPreferences.weightDisplayUnit
        )
        trialRecapActionTracked = true
        AnalyticsService.shared.trackTrialRecapAction(model.primaryAction)
        trialRecapOffer = nil
        if model.primaryAction == .viewPlans {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 350_000_000)
                showTrialRecapPaywall = true
            }
        }
    }

    private func handleTrialRecapManage() {
        trialRecapActionTracked = true
        AnalyticsService.shared.trackTrialRecapAction(.manageSubscription)
        trialRecapOffer = nil
        Task { await openManageSubscriptions() }
    }

    private func trackTrialRecapDismissIfNeeded() {
        guard TrialRecapPresentationGate.recordsDismissal(
            sheetAppeared: trialRecapShownRecorded,
            actionAlreadyTracked: trialRecapActionTracked
        ) else {
            trialRecapActionTracked = false
            return
        }
        trialRecapActionTracked = false
        AnalyticsService.shared.trackTrialRecapAction(.dismissed)
    }

    @MainActor
    private func openManageSubscriptions() async {
        AnalyticsService.shared.track(.manageSubscriptionOpened)
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        try? await AppStore.showManageSubscriptions(in: scene)
    }

    private func maybePresentPostWorkoutPaywall() {
        guard PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
            isPremium: entitlementStore.isPremium,
            hasSeen: userPreferences.hasSeenPostWorkoutPaywall,
            completedCount: dataVM.completedSessions.count
        ) else { return }
        userPreferences.hasSeenPostWorkoutPaywall = true
        showPostWorkoutPaywall = true
    }

    private func applyUITestStoreHarnessIfNeeded() {
        guard !didApplyUITestHarness else { return }
        didApplyUITestHarness = true
        if currentVM.isInProgress {
            currentVM.cancelWorkout()
        }
        if FitLogUITestLaunch.shouldResetStore {
            dataVM.eraseAllAppData(createSafetyBackup: false)
            FitLogUITestLaunch.purgeLocalSnapshotsForStoreReset(dataVM.dataTransferService)
            if let persona = FitLogUITestLaunch.persona {
                FitLogSimulatedUserSeeder.seed(
                    persona,
                    into: dataVM,
                    carbideScreenshotHome: FitLogUITestLaunch.isCarbideScreenshotCapture
                )
            }
        } else {
            var tickOutcome: FitLogSimulatedUserLivingDay.Outcome?
            if FitLogUITestLaunch.isDailyLiving, let persona = FitLogUITestLaunch.persona {
                tickOutcome = FitLogSimulatedUserLivingDay.runTick(persona, into: dataVM)
            }
            if FitLogUITestLaunch.shouldWriteReview, let persona = FitLogUITestLaunch.persona {
                _ = FitLogSimulatedUserReviewer.run(persona, into: dataVM, tickOutcome: tickOutcome)
            }
        }
        seedUITestReadinessIfRequested()
        seedUITestCoachConversationIfRequested()
    }

    private func seedUITestReadinessIfRequested() {
        guard let score = FitLogUITestLaunch.readinessScore else { return }
        let dayKey = TrainingProgramState.dayKey(for: Date())
        // Populated HRV / sleep / RHR tiles for Simulator UI tests. Cached here so
        // Home does not keep the empty-component "UI test readiness" placeholder.
        let snapshot = ReadinessScore.uiTestMeasured(
            score: score,
            dayKey: dayKey,
            summary: "Primed for heavy upper push"
        )
        try? dataVM.readinessStore.upsert(snapshot)
    }

    /// Screenshot-only 1-turn Coach thread. Gated behind UI-test + Carbide screenshot args.
    private func seedUITestCoachConversationIfRequested() {
        guard FitLogUITestLaunch.shouldSeedCarbideScreenshotCoach else { return }
        let store = dataVM.coachChatStore
        store.deleteAllConversations()
        let conversationID = store.createConversation(title: "Bench progression")
        let askedAt = Date().addingTimeInterval(-90)
        let user = CoachChatMessage(
            role: .user,
            text: "Bench felt heavy today and my chest is still sore from Tuesday. Should I push for 230 next Push A?",
            created: askedAt
        )
        let coach = CoachChatMessage(
            role: .assistant,
            text: "Hold 225 lb for one more Push A. If the last two sets stay at 5 clean reps around RPE 8, add 5 lb next time. Keep incline dumbbell work at 85 lb × 8 and stop a rep shy of failure while you're sore.",
            created: askedAt.addingTimeInterval(20),
            actions: [
                CoachChatAction(
                    kind: .openPlanTab,
                    title: "Review Push A",
                    detail: "Keep bench at 225 lb until the last sets stay crisp."
                )
            ]
        )
        _ = store.appendMessage(user, conversationID: conversationID)
        _ = store.appendMessage(coach, conversationID: conversationID)
    }
}

/// Keeps the Day-12 recap sheets and refresh hooks out of `MainTabView.body`
/// so the compiler can type-check the tab shell.
private struct TrialRecapHostModifier: ViewModifier {
    @Binding var offer: TrialRecapOffer?
    @Binding var showPaywall: Bool
    var weightUnit: WeightDisplayUnit
    var entitlementStore: EntitlementStore
    var premiumDetails: PremiumAccessDetails
    var entitlementsResolved: Bool
    var isWorkoutInProgress: Bool
    var showPostWorkoutPaywall: Bool
    var quickLogSessionID: UUID?
    var completionSummaryID: UUID?
    var onSheetAppear: (TrialRecapOffer) -> Void
    var onPrimary: (TrialRecapOffer) -> Void
    var onManage: () -> Void
    var onDismissOffer: () -> Void
    var onSheetDismiss: () -> Void
    var onRefresh: (Bool) -> Void

    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .sheet(item: $offer, onDismiss: onSheetDismiss) { presented in
                TrialRecapSheetView(
                    model: TrialRecapSheetPresentation.model(
                        recap: presented.presentation,
                        summary: presented.summary,
                        weightUnit: weightUnit
                    ),
                    onPrimary: { onPrimary(presented) },
                    onManageSubscription: onManage,
                    onDismiss: onDismissOffer,
                    onAppear: { onSheetAppear(presented) }
                )
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(
                    triggerFeature: nil,
                    analyticsSource: PaywallSource.subscriptionSettings.rawValue
                )
                .environment(entitlementStore)
            }
            .onChange(of: premiumDetails) { _, _ in
                onRefresh(false)
            }
            .onChange(of: entitlementsResolved) { _, resolved in
                if resolved { onRefresh(false) }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { onRefresh(true) }
            }
            .onChange(of: showPostWorkoutPaywall) { _, showing in
                if !showing { onRefresh(false) }
            }
            .onChange(of: quickLogSessionID) { _, sessionID in
                if sessionID == nil { onRefresh(false) }
            }
            .onChange(of: completionSummaryID) { _, summaryID in
                if summaryID == nil { onRefresh(false) }
            }
            .onChange(of: isWorkoutInProgress) { _, inProgress in
                if !inProgress { onRefresh(false) }
            }
    }
}

/// Keeps first-run TipKit refresh hooks out of `MainTabView.body`.
private struct FirstRunGuidanceRefreshModifier: ViewModifier {
    var rootTab: FitlogRootTab
    var showOnboarding: Bool
    var showPostWorkoutPaywall: Bool
    var showTrialRecapPaywall: Bool
    var pendingFirstRunSheet: Bool
    var workoutInProgress: Bool
    var completedSessionCount: Int
    var restActive: Bool
    var loggedSetCount: Int
    var toastVisible: Bool
    var paywallPresented: Bool
    var blockingSheetPresented: Bool
    var todayStartVisible: Bool
    var onRefresh: () -> Void

    func body(content: Content) -> some View {
        content
            .onAppear(perform: onRefresh)
            .onChange(of: rootTab) { _, _ in onRefresh() }
            .onChange(of: showOnboarding) { _, _ in onRefresh() }
            .onChange(of: showPostWorkoutPaywall) { _, _ in onRefresh() }
            .onChange(of: showTrialRecapPaywall) { _, _ in onRefresh() }
            .onChange(of: workoutInProgress) { _, _ in onRefresh() }
            .onChange(of: completedSessionCount) { _, _ in onRefresh() }
            .onChange(of: restActive) { _, _ in onRefresh() }
            .onChange(of: loggedSetCount) { _, _ in onRefresh() }
            .onChange(of: toastVisible) { _, _ in onRefresh() }
            .onChange(of: paywallPresented) { _, _ in onRefresh() }
            .onChange(of: todayStartVisible) { _, _ in onRefresh() }
            .onChange(of: pendingFirstRunSheet) { _, _ in onRefresh() }
            .onChange(of: blockingSheetPresented) { _, _ in onRefresh() }
    }
}
