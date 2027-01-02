//
//  HomeView.swift
//  FitLog
//
//  Created by Anthony Cianfrocco on 2/24/26.
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject var dayMonitor: CalendarDayMonitor
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var aiService: AIService
    @EnvironmentObject var userPreferences: UserPreferences
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(ConsistencyLockModel.self) private var consistencyLockModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(RampInModel.self) private var rampInModel
    @State private var showTrainingLimitations = false
    @State private var showConsistencyLock = false
    @State private var showAthleteStatus = false
    @State private var consistencyLockResumeFeedback = 0
    @State private var consistencyLockPromptStore = UserDefaultsConsistencyLockPromptStore()
    @State private var consistencyLockPromptDismissSerial = 0
    @Environment(\.openCurrentWorkoutSheet) private var openCurrentWorkoutSheet
    @Environment(\.openPullUpToExerciseLogIndex) private var openPullUpToExerciseLogIndex
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @Environment(\.fitlogCoachDeepLink) private var coachDeepLink
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.firstRunGuidance) private var firstRunGuidance

    @State private var readinessVM = ReadinessViewModel()
    @State private var readinessOverlayStore = ReadinessDailyPlanOverlayStore.shared
    @State private var showReadinessDetail = false
    @State private var showPaywall = false
    @State private var paywallTrigger: PremiumFeature?
    @State private var paywallAnalyticsSource: String?
    @State private var showDailyAdjust = false
    @State private var showReadinessWhySheet = false
    @State private var readinessWhySession: HomeReadinessWhySheetSession?
    @State private var nestedHealthGuidanceKind: HomeAppleHealthGuidanceKind?
    @State private var pendingLimitationSwap: FlaggedPlannedExercise?

    @State private var showNewWorkout = false
    @State private var newWorkoutLaunchHint: NewWorkoutLaunchHint?
    @State private var showSplitBuilder = false
    @State private var showActiveProgramDetail = false
    @State private var workoutToRename: Workout?
    @State private var renameText = ""
    @State private var pendingWorkoutReplace: PendingWorkoutReplace?
    /// After starting from Today's plan, push this detail route and open the workout sheet.
    @State private var todayPlanDetailRoute: TodayPlanDetailRoute?
    /// If Today's plan Start hit a replace conflict, navigate here after the user confirms.
    @State private var pendingTodayPlanNavigateAfterReplace: TodayPlanDetailRoute?

    @State private var cachedTodayPlan: ResolvedScheduleDay = .unscheduled
    @State private var cachedOutstandingMakeups: [TrainingProgramService.OutstandingMissedMakeup] = []
    @State private var cachedTodayCompletedRefs: Set<String> = []
    @State private var cachedProgressSummary: HomeProgressSummary?
    @State private var workoutSearch = HomeWorkoutSearchPresentation.collapsed
    @FocusState private var isWorkoutSearchFieldFocused: Bool
    @State private var showWorkoutLibrary = false
    @State private var healthGuidanceKind: HomeAppleHealthGuidanceKind?
    @State private var showNewExercise = false
    @State private var startWorkoutFeedbackSerial = 0
    @State private var homeFirstPaintSkeleton = true
    @State private var homeBlockTransitionToast: String?
    @State private var homeBlockTransitionToastSerial = 0
    @State private var homeBlockTransitionToastDismissSerial = 0
    @State private var showCardioResolveFailureAlert = false
    @State private var homeCardioFinisherOffered = false
    @State private var showHomeFinishEmptyConfirm = false
    @State private var showHomeFinishUnresolvedConfirm = false
    @State private var showHomeCardioFinisherOffer = false
    @State private var homeUnresolvedExerciseNames: [String] = []
    @State private var showHomeFinisherQuickAdd = false
    @State private var homeFinisherQuickAddLogCountBefore: Int?
    @State private var showSkipRotationConfirm = false
    @State private var showMissedDayRescheduleSheet = false
    @State private var missedDayRescheduleUndo: MissedDayRescheduleSessionUndo?
    @State private var missedDayRescheduleFeedbackSerial = 0
    @State private var showCardioGetStartedSheet = false
    @State private var pendingCardioSheetFollowUp: HomeCardioSheetFollowUp?
    @State private var showLimitationCheckInSheet = false
    @State private var weeklyRecapStore = UserDefaultsWeeklyRecapStore()
    @State private var weeklyRecapDismissSerial = 0
    @State private var weeklyRecapClockSerial = 0
    @State private var showWeeklyRecapSheet = false
    @State private var cachedSundayWeeklyRecap: WeeklyRecap?

    private var homeRefreshKey: String {
        let cycleSig = dataVM.trainingProgram.cycleEntries.map(\.cacheKey).joined(separator: ",")
        let dynSig: String = {
            guard let d = dataVM.dynamicProgramState else { return "dyn:none" }
            let shiftSig = d.blockShiftDays.map { "\($0.key.uuidString):\($0.value)" }.sorted().joined(separator: ",")
            let busySig = d.busyDayKeys.sorted().joined(separator: ",")
            let missedSig = d.missedSessionDayKeys.sorted().joined(separator: ",")
            let skippedSig = d.skippedProgramTrainingDayKeys.sorted().joined(separator: ",")
            return "dyn:\(d.program.id.uuidString)-\(Int(d.anchorDate.timeIntervalSince1970))-\(d.materializedTemplateWorkoutIds.count)-\(busySig)-\(missedSig)-\(skippedSig)-\(shiftSig)-\(d.rotationPhaseOffset)"
        }()
        let overrideSig = dataVM.trainingProgram.dayOverrides
            .map { key, override in
                "\(key):\(override.intent.rawValue):\(override.planRef?.cacheKey ?? "")"
            }
            .sorted()
            .joined(separator: ",")
        let lockSig = consistencyLockModel.activeLock?.id.uuidString ?? "lock:none"
        let promptSig = (consistencyLockPromptStore.dismissedDayKeys() ?? []).sorted().joined(separator: ",")
        return "\(dayMonitor.currentDayKey)-\(dataVM.completedSessions.count)-\(cycleSig)-\(dataVM.trainingProgram.anchorDayKey)-\(dataVM.trainingProgram.cyclePhaseOffset)-\(overrideSig)-\(dataVM.trainingProgram.weekOverrides.count)-\(userPreferences.dismissedProgramAssignmentBanner)-\(userPreferences.dismissedCardioGetStartedBanner)-\(dynSig)-\(lockSig)-\(promptSig)-\(consistencyLockPromptDismissSerial)-\(trainingLimitationsModel.active.count)-\(weeklyRecapDismissSerial)-\(weeklyRecapClockSerial)-\(userPreferences.weightDisplayUnit.rawValue)"
    }

    private var scheduledWorkoutForToday: Workout? {
        guard case .workout(let ref) = cachedTodayPlan else { return nil }
        return dataVM.userWorkouts.first(where: { $0.id == ref.libraryWorkoutId })
    }

    private var scheduledPlanRefForToday: WorkoutPlanRef? {
        guard case .workout(let ref) = cachedTodayPlan else { return nil }
        return ref
    }

    private var homeTodayHeroPlanKind: HomeTodayHeroPlanKind {
        switch cachedTodayPlan {
        case .rest:
            return .rest
        case .unscheduled:
            return .unscheduled(
                hasCatchUpMakeup: cachedOutstandingMakeups.contains(where: shouldShowCatchUpMakeupCard)
            )
        case .workout:
            if let name = scheduledWorkoutForToday?.name, !name.isEmpty {
                return .workout(name: name, isCompleted: false, isActive: false)
            }
            return .missingWorkout
        }
    }

    private var homeFlaggedPlannedExercises: [FlaggedPlannedExercise] {
        DailyAdjustViewModel().buildContext(
            dataVM: dataVM,
            readinessScore: readinessVM.todayScore,
            plannedWorkout: scheduledWorkoutForToday,
            activeLimitations: trainingLimitationsModel.active
        ).flaggedPlannedExercises
    }

    private func canOpenLimitationSwap(for item: FlaggedPlannedExercise) -> Bool {
        LimitationSwapHandoff.canOpenSwap(
            for: item,
            currentVM: currentVM,
            displayName: { dataVM.displayName(for: $0) },
            plannedWorkout: scheduledWorkoutForToday,
            planRef: scheduledPlanRefForToday
        )
    }

    private func openLimitationSwap(for item: FlaggedPlannedExercise) {
        _ = LimitationSwapHandoff.requestSwap(
            for: item,
            currentVM: currentVM,
            displayName: { dataVM.displayName(for: $0) },
            plannedWorkout: scheduledWorkoutForToday,
            planRef: scheduledPlanRefForToday,
            openWorkoutSheet: openCurrentWorkoutSheet
        )
    }

    /// One last-working-weight line per library workout. Built once per Home refresh
    /// so each row reads a string instead of scanning session history.
    private var lastWorkingWeightLines: [UUID: String] {
        LastWorkingWeightSummary.summaryLinesByWorkoutID(
            workouts: dataVM.userWorkouts,
            sessions: dataVM.completedSessions,
            library: dataVM.globalExercises,
            unit: userPreferences.weightDisplayUnit,
            localNames: dataVM.exerciseLocalDisplayNames
        )
    }

    private var shouldShowCardioGetStartedCard: Bool {
        !userPreferences.dismissedCardioGetStartedBanner && !dataVM.hasLoggedCardio()
    }

    private var shouldShowHomePremiumCard: Bool {
        PremiumPromptPolicy.shouldShowHomePremiumCard(
            isPremium: entitlementStore.isPremium,
            dismissed: userPreferences.dismissedHomePremiumCard,
            snoozeUntil: userPreferences.homePremiumCardSnoozeUntil,
            completedSessionCount: dataVM.completedSessions.count
        )
    }

    /// Brand-new Home: no library workouts and no applied program.
    private var isFirstRunHome: Bool {
        dataVM.userWorkouts.isEmpty && dataVM.dynamicProgramState == nil
    }

    private var workoutSearchTrimmed: String {
        workoutSearch.trimmedQuery
    }

    private var filteredWorkouts: [Workout] {
        guard !workoutSearchTrimmed.isEmpty else { return dataVM.userWorkouts }
        return dataVM.userWorkouts.filter {
            $0.name.localizedCaseInsensitiveContains(workoutSearchTrimmed)
        }
    }

    private var homeWorkoutPreviewCount: Int { HomeWorkoutsLibraryPresentation.defaultVisibleRowCap }

    private var homeProgramSetupPrompt: HomeProgramSetupPrompt {
        HomeProgramSetupPresentation.prompt(
            isFirstRunHome: isFirstRunHome,
            hasLibraryWorkouts: !dataVM.userWorkouts.isEmpty,
            hasScheduledWeek: !dataVM.trainingProgram.cycleEntries.isEmpty,
            hasDynamicProgram: dataVM.dynamicProgramState != nil,
            assignmentBannerDismissed: userPreferences.dismissedProgramAssignmentBanner
        )
    }

    private var shouldShowProgramAssignmentBanner: Bool {
        homeProgramSetupPrompt == .assignWeek
    }

    private var homeReadinessStrip: HomeReadinessStripPresentation {
        HomeReadinessStripPresentation.make(
            score: readinessVM.todayScore,
            isLoading: readinessVM.isLoading,
            healthConnectState: readinessVM.connectState
        )
    }

    private var homeContextualBannerCandidates: HomeContextualBannerCandidates {
        let missedPrompt = MissedDayReschedulePresentation.prompt(
            missedDays: homeMissedDayEvaluation.missed,
            recommended: homeMissedDayEvaluation.recommended
        )
        return HomeContextualBannerCandidates(
            missedDayUndo: homeMissedDayUndoIsVisible,
            consistencyLockPrompt: homeConsistencyLockPrompt.isVisible,
            missedDayReschedule: missedPrompt.isVisible,
            consistencyLock: consistencyLockModel.activeLock != nil,
            recoveryNotice: homeRecoveryNoticePresentation.isVisible,
            limitationCheckIn: trainingLimitationsModel.dueForReview().count > 0,
            healthConnect: homeReadinessStrip.connectsHealthOnTap,
            programAssignment: shouldShowProgramAssignmentBanner,
            cardioGetStarted: shouldShowCardioGetStartedCard,
            weeklyRecap: shouldShowHomeWeeklyRecapBanner,
            blockTransition: homeBlockTransitionToast != nil,
            premiumTeaser: entitlementStore.hasResolvedEntitlements && shouldShowHomePremiumCard
        )
    }

    private var visibleHomeContextualBanner: HomeContextualBanner? {
        HomeContextualBannerArbitration.visibleBanner(
            isFirstRunHome: isFirstRunHome,
            candidates: homeContextualBannerCandidates
        )
    }

    private func toggleWorkoutLibrarySearch() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            workoutSearch.tapSearchControl()
        }
        if !workoutSearch.isExpanded {
            isWorkoutSearchFieldFocused = false
        }
    }

    /// `@FocusState` cannot take focus until the conditional `TextField` is in the
    /// hierarchy. Consume the pending flag once, then yield so the keyboard opens
    /// on the same tap without re-focusing after a later manual dismiss.
    private func focusWorkoutSearchFieldIfNeeded() async {
        guard workoutSearch.consumePendingAutoFocus() else { return }
        await Task.yield()
        guard workoutSearch.isExpanded else { return }
        isWorkoutSearchFieldFocused = true
    }

    private var homeWorkoutsLibraryHeaderCaption: String? {
        HomeWorkoutsLibraryPresentation.headerCaption(
            workoutCount: dataVM.userWorkouts.count,
            showsPreviewOnly: homeShowsWorkoutPreviewOnly,
            previewCount: homeWorkoutPreviewCount,
            isSearching: !workoutSearchTrimmed.isEmpty
        )
    }

    private var homeShowsWorkoutPreviewOnly: Bool {
        HomeWorkoutsLibraryPresentation.isCollapsedPreview(
            workoutCount: dataVM.userWorkouts.count,
            isSearching: !workoutSearchTrimmed.isEmpty,
            isExpanded: false
        )
    }

    private var homeVisibleLibraryWorkouts: [Workout] {
        let libraryIDs = dataVM.userWorkouts.map(\.id)
        let visibleIDs = HomeWorkoutsLibraryPresentation.visibleWorkoutIDs(
            libraryIDs: libraryIDs,
            recentIDs: dataVM.recentCompletedLibraryWorkoutIds(limit: HomeWorkoutsLibraryPresentation.defaultVisibleRowCap),
            matchingIDs: filteredWorkouts.map(\.id),
            isSearching: !workoutSearchTrimmed.isEmpty,
            isExpanded: false
        )
        return visibleIDs.compactMap { id in dataVM.userWorkouts.first(where: { $0.id == id }) }
    }

    private var homeDashboardListInsets: EdgeInsets {
        EdgeInsets(top: CarbideSpacing.xs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xs, trailing: CarbideSpacing.screenHorizontalMargin)
    }

    /// Title + caption share one header so iOS 26 sticky plain-list headers
    /// cannot pin on top of a section footer after the library rows scroll away.
    private var homeWorkoutsLibraryHeader: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            HStack(alignment: .center, spacing: CarbideSpacing.xs) {
                Text(HomeWorkoutsLibraryPresentation.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: CarbideSpacing.xs)
                if HomeWorkoutsLibraryPresentation.showsSearchControl(workoutCount: dataVM.userWorkouts.count) {
                    Button {
                        toggleWorkoutLibrarySearch()
                    } label: {
                        Image(systemName: workoutSearch.isExpanded ? "xmark.circle.fill" : "magnifyingglass")
                            .carbideRowTitle()
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .carbideTapTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        workoutSearch.isExpanded
                            ? "Close workout search"
                            : HomeWorkoutsLibraryPresentation.searchAccessibilityLabel
                    )
                    .accessibilityHint(HomeWorkoutsLibraryPresentation.searchAccessibilityHint)
                    .accessibilityIdentifier(FitLogA11yID.homeWorkoutSearch)
                }
            }
            if workoutSearch.isExpanded,
               HomeWorkoutsLibraryPresentation.showsSearchControl(workoutCount: dataVM.userWorkouts.count) {
                TextField(HomeWorkoutsLibraryPresentation.searchPrompt, text: $workoutSearch.query)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($isWorkoutSearchFieldFocused)
                    .submitLabel(.search)
                    .accessibilityLabel(HomeWorkoutsLibraryPresentation.searchAccessibilityLabel)
                    .accessibilityHint(HomeWorkoutsLibraryPresentation.searchAccessibilityHint)
                    .task {
                        await focusWorkoutSearchFieldIfNeeded()
                    }
            }
            if let caption = homeWorkoutsLibraryHeaderCaption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .textCase(nil)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, CarbideSpacing.xxs)
        .padding(.bottom, 6)
        .background(FitlogPalette.canvas)
    }

    private var programAssignmentBannerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Assign workouts to your week")
                .carbideSectionHeader()
            Text("Your Plan calendar still needs a training lineup.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: CarbideSpacing.sm) {
                Button(ProgramBuilderCopy.homeBannerActionTitle) {
                    openProgramBuilderFromAssignmentBanner()
                }
                .buttonStyle(.borderedProminent)
                Button("Dismiss") {
                    userPreferences.dismissedProgramAssignmentBanner = true
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: CarbideSpacing.hairlineDividerHeight(displayScale: displayScale))
        }
    }

    private func openProgramBuilderFromAssignmentBanner() {
        openPlanProgramSurface(from: .assignWorkoutsBanner)
    }

    private func openPlanProgramSurface(from entry: ProgramBuilderEntryPoint = .homeAddMenu) {
        switch ProgramBuilderEntryRouting.destination(for: entry) {
        case .builderEntry:
            showSplitBuilder = true
        case .planProgramSurface, .weeklyLineupSheet:
            if let tab = rootTabSelection {
                tab.wrappedValue = .plan
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 250_000_000)
                NotificationCenter.default.post(name: .fitlogOpenProgramBuilder, object: nil)
            }
        }
    }

    private func openReadinessFromHero() {
        markGettingStartedReadinessOpened()
        if homeReadinessStrip.connectsHealthOnTap {
            connectAppleHealthFromHome()
        } else {
            showReadinessDetail = true
        }
    }

    private func markGettingStartedReadinessOpened() {
        userPreferences.gettingStartedOpenedReadiness = true
        firstRunGuidance?.checklist.openedReadiness = true
    }

    private func homeWorkoutEmptySearchRow(message: String) -> some View {
        Text(message)
            .font(.subheadline)
            .foregroundStyle(FitlogPalette.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, CarbideSpacing.pillVerticalPadding)
            .listRowInsets(homeDashboardListInsets)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .accessibilityLabel(message)
            .accessibilityIdentifier(FitLogA11yID.homeWorkoutEmptySearch)
    }

    private var homeEmptyWorkoutsCallout: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Text("No workouts yet")
                .font(.title3.weight(.semibold))
            Text("Create a workout or pick a template, then log your sets.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: CarbideSpacing.sm) {
                Button("New workout") {
                    newWorkoutLaunchHint = nil
                    showNewWorkout = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(FitLogA11yID.newWorkout)
                Button("From template") {
                    newWorkoutLaunchHint = .templatesFirst
                    showNewWorkout = true
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(FitLogA11yID.fromTemplate)
                if let tab = rootTabSelection {
                    Button("Open Plan") { tab.wrappedValue = .plan }
                        .buttonStyle(.bordered)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
    }

    private static let homeDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMM d"
        return f
    }()

    private func syncHomeFirstRunGuidance() {
        let startVisible: Bool = {
            guard !currentVM.isInProgress else { return false }
            if case .workout = cachedTodayPlan {
                return scheduledWorkoutForToday != nil
            }
            return false
        }()
        firstRunGuidance?.todayStartVisible = startVisible
        firstRunGuidance?.setToastVisible(homeBlockTransitionToast != nil, source: .home)
        firstRunGuidance?.blockingSheetPresented = showNewWorkout || showSplitBuilder
    }

    private func refreshCachedHomeData() {
        consistencyLockModel.reload()
        cachedTodayPlan = dataVM.resolvedScheduleDay(for: Date(), calendar: .current)
        cachedOutstandingMakeups = dataVM.outstandingMissedMakeups(calendar: .current)
        cachedProgressSummary = dataVM.homeProgressSummary(referenceDate: Date(), calendar: .current)
        cachedSundayWeeklyRecap = makeSundayWeeklyRecap()

        let cal = Calendar.current
        let today = Date()
        var completedRefs = Set<String>()
        for session in dataVM.completedSessions {
            guard let end = session.endTime, cal.isDate(end, inSameDayAs: today) else { continue }
            if let origin = session.sessionPlanOrigin {
                completedRefs.insert(origin.cacheKey)
            } else {
                completedRefs.insert(WorkoutPlanRef.workout(session.workout.id).cacheKey)
            }
        }
        cachedTodayCompletedRefs = completedRefs
        consistencyLockPromptStore.clearIfResolved(
            missedDayKeys: homeConsistencyLockMissedDayKeys
        )
        syncHomeFirstRunGuidance()
    }

    private func handleHomeFinishTap() {
        switch currentVM.nextFinishStep(cardioFinisherAlreadyOffered: homeCardioFinisherOffered) {
        case .confirmEmptyWorkout:
            showHomeFinishEmptyConfirm = true
        case .confirmUnresolvedExercises(let names):
            homeUnresolvedExerciseNames = names
            showHomeFinishUnresolvedConfirm = true
        case .offerCardioFinisher:
            showHomeCardioFinisherOffer = true
        case .ready:
            currentVM.finishWorkoutFromUI(showCompletionSummary: true)
            homeCardioFinisherOffered = false
        }
    }

    private func proceedHomeFinishAfterUnresolvedCheck() {
        switch currentVM.nextFinishStep(cardioFinisherAlreadyOffered: homeCardioFinisherOffered) {
        case .offerCardioFinisher:
            showHomeCardioFinisherOffer = true
        default:
            currentVM.finishWorkoutFromUI(showCompletionSummary: true)
            homeCardioFinisherOffered = false
        }
    }

    private func isPlannedWorkoutCompletedToday(plan: WorkoutPlanRef) -> Bool {
        cachedTodayCompletedRefs.contains(plan.cacheKey)
    }

    private func startWorkoutFromLibrary(_ library: Workout) {
        startWorkoutFeedbackSerial += 1
        let toStart = library.hasFlexibleSlots ? dataVM.sessionInstance(from: library) : library
        currentVM.startWorkoutResolvingConflict(toStart, sessionPlanOrigin: .workout(library.id)) {
            pendingWorkoutReplace = $0
        }
    }

    private func startWorkoutFromTodayPlan(_ library: Workout) {
        let ref = WorkoutPlanRef.workout(library.id)
        let toStart = library.hasFlexibleSlots ? dataVM.sessionInstance(from: library) : library
        switch currentVM.resolveStartingWorkout(toStart, sessionPlanOrigin: ref) {
        case .performStart:
            currentVM.startWorkout(toStart, sessionPlanOrigin: ref)
            navigateTodayPlanDetailAndOpenWorkoutSheet(.plannedWorkout(library.id))
        case .noOpAlreadyActive:
            break
        case .needsReplaceConfirmation(let pending):
            pendingWorkoutReplace = pending
            pendingTodayPlanNavigateAfterReplace = .plannedWorkout(library.id)
        }
    }

    /// Resume today’s last completed instance of this plan (same logged sets), or start fresh if none.
    private func resumeTodayPlanFromLastCompletedSession(_ library: Workout) {
        guard let last = dataVM.mostRecentCompletedSessionToday(forLibraryWorkoutId: library.id) else {
            startWorkoutFromTodayPlan(library)
            return
        }
        currentVM.startWorkoutResumingFromCompleted(last) { pending in
            pendingWorkoutReplace = pending
            pendingTodayPlanNavigateAfterReplace = .plannedWorkout(library.id)
        }
        if currentVM.isInProgress {
            navigateTodayPlanDetailAndOpenWorkoutSheet(.plannedWorkout(library.id))
        }
    }

    private func navigateTodayPlanDetailAndOpenWorkoutSheet(_ route: TodayPlanDetailRoute) {
        todayPlanDetailRoute = route
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 150_000_000)
            openCurrentWorkoutSheet?()
        }
    }

    private func performAppleHealthConnect() async -> HomeAppleHealthConnectOutcome {
        await readinessVM.connectAppleHealth(
            dataVM: dataVM,
            dayKey: dayMonitor.currentDayKey,
            userPreferences: userPreferences,
            activeWorkoutStart: currentVM.isInProgress ? currentVM.currentSession?.startTime : nil
        )
    }

    private func connectAppleHealthFromHome() {
        guard !readinessVM.isConnectingAppleHealth else { return }
        Task {
            let outcome = await performAppleHealthConnect()
            applyHealthGuidance(from: outcome)
        }
    }

    private func applyHealthGuidance(from outcome: HomeAppleHealthConnectOutcome) {
        let routed = HomeAppleHealthGuidanceHandoff.routedGuidance(
            outcome: outcome,
            isDailyAdjustPresented: showDailyAdjust,
            isReadinessWhyPresented: showReadinessWhySheet
        )
        guard let kind = routed.kind else { return }
        switch routed.host {
        case .home:
            healthGuidanceKind = kind
            nestedHealthGuidanceKind = nil
        case .dailyAdjust, .readinessWhy:
            nestedHealthGuidanceKind = kind
            healthGuidanceKind = nil
        }
    }

    private func liveReadinessWhySession() -> HomeReadinessWhySheetSession? {
        guard let workout = scheduledWorkoutForToday,
              let banner = todayReadinessBanner(for: workout) else { return nil }
        return HomeReadinessWhySheetSession.make(
            workoutID: workout.id,
            dayKey: dayMonitor.currentDayKey,
            bannerLine: banner.line,
            adjustment: banner.adjustment,
            plannedExercises: banner.plannedExercises,
            showsConnectHealth: banner.showsConnectHealth,
            connectHealthTitle: banner.connectHealthTitle
        )
    }

    private func presentReadinessWhySheet() {
        guard let session = liveReadinessWhySession() else { return }
        readinessWhySession = session
        showReadinessWhySheet = true
    }

    private func refreshReadinessForCurrentDay() async {
        await readinessVM.refresh(
            dataVM: dataVM,
            dayKey: dayMonitor.currentDayKey,
            userPreferences: userPreferences,
            activeWorkoutStart: currentVM.isInProgress ? currentVM.currentSession?.startTime : nil
        )
        if readinessVM.todayScore != nil, readinessVM.todayScore?.score ?? 0 > 0 {
            userPreferences.hasTriggeredReadinessInsight = true
        }
    }

    @ViewBuilder
    private var homeFirstRunSection: some View {
        if isFirstRunHome {
            Section {
                FirstRunHomeHeroView(
                    onNewWorkout: {
                        newWorkoutLaunchHint = nil
                        showNewWorkout = true
                    },
                    onFromTemplate: {
                        newWorkoutLaunchHint = .templatesFirst
                        showNewWorkout = true
                    },
                    onBuildProgram: { openPlanProgramSurface(from: .firstRunHero) },
                    readinessPill: HomeReadinessHeroPillPresentation.make(
                        score: readinessVM.todayScore,
                        isLoading: readinessVM.isLoading,
                        healthConnectState: readinessVM.connectState
                    ),
                    readinessAccessibilityHint: homeReadinessStrip.connectsHealthOnTap
                        ? homeReadinessStrip.accessibilityHint
                        : "Opens readiness details and how your score is calculated",
                    onOpenReadiness: openReadinessFromHero
                )
                .listRowInsets(homeDashboardListInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }

    @ViewBuilder
    private var homeUrgentSection: some View {
        if currentVM.isInProgress {
            Section {
                HomeActiveWorkoutCard(
                    onOpen: { openCurrentWorkoutSheet?() },
                    onFinish: handleHomeFinishTap
                )
                .listRowInsets(homeDashboardListInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
    }

    @ViewBuilder
    private var homeTodaySection: some View {
        if !isFirstRunHome {
            Section {
                if homeFirstPaintSkeleton {
                    FitlogSkeletonCardBlock()
                        .listRowInsets(homeDashboardListInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else {
                    todayDashboardBlock
                        .listRowInsets(homeDashboardListInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        // Keep the hero identifier on this container. Without
                        // `.contain`, SwiftUI copies it onto Start, overflow,
                        // and the readiness pill, and XCTest unique queries fail.
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier(FitLogA11yID.homeTodayHero)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
        }
    }

    @ViewBuilder
    private var homeGettingStartedSection: some View {
        if let firstRunGuidance, firstRunGuidance.checklist.isVisible {
            Section {
                GettingStartedChecklistView(
                    state: firstRunGuidance.checklist,
                    onDismiss: {
                        firstRunGuidance.dismissChecklist(preferences: userPreferences)
                    },
                    onSelect: { item in
                        handleGettingStartedSelection(item)
                    }
                )
                .listRowInsets(homeDashboardListInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }

    private func handleGettingStartedSelection(_ item: GettingStartedChecklistItem) {
        switch item {
        case .startWorkout, .logSet, .finishWorkout:
            if currentVM.isInProgress {
                openCurrentWorkoutSheet?()
            } else if let workout = scheduledWorkoutForToday {
                startWorkoutFromTodayPlan(workout)
            } else {
                newWorkoutLaunchHint = nil
                showNewWorkout = true
            }
        case .seeReadiness:
            openReadinessFromHero()
        case .tryPlan:
            userPreferences.gettingStartedTriedPlan = true
            rootTabSelection?.wrappedValue = .plan
        case .rampIn:
            userPreferences.gettingStartedTriedRampIn = true
            rootTabSelection?.wrappedValue = .more
        }
    }

    @ViewBuilder
    private var homeRampInSection: some View {
        if rampInModel.isActive {
            Section {
                RampInHomeActiveCard(
                    progressLine: rampInModel.progressLine,
                    onTurnOff: { rampInModel.turnOff() }
                )
                .listRowInsets(homeDashboardListInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        } else if let lastDate = RampInInactivityOffer.lastCompletedSessionDate(from: dataVM.completedSessions),
                  rampInModel.shouldShowInactivityOffer(lastSessionDate: lastDate) {
            Section {
                RampInHomeOfferCard(
                    onEnable: { rampInModel.turnOn() },
                    onDismiss: { rampInModel.dismissInactivityOffer(lastSessionDate: lastDate) }
                )
                .listRowInsets(homeDashboardListInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }

    @ViewBuilder
    private var homeWeeklyRhythmSlot: some View {
        if HomeDashboardLayoutPolicy.rendersWeeklyRhythmStrip(isFirstRunHome: isFirstRunHome) {
            Section {
                HomeWeekStripView(
                    days: homeWeeklyRhythmDays,
                    streakDays: cachedProgressSummary?.dayStreak ?? 0,
                    athleteStatus: homeAthleteStatus,
                    onAthleteStatusTap: openHomeAthleteStatus
                )
                .listRowInsets(homeDashboardListInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }

    @ViewBuilder
    private var homeContextualBannerSection: some View {
        if let banner = visibleHomeContextualBanner,
           !homeFirstPaintSkeleton || isFirstRunHome {
            Section {
                homeContextualBannerContent(banner)
                    .listRowInsets(homeDashboardListInsets)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier(FitLogA11yID.homeContextualBanner)
            }
        }
    }

    @ViewBuilder
    private func homeContextualBannerContent(_ banner: HomeContextualBanner) -> some View {
        switch banner {
        case .missedDayUndo:
            MissedDayRescheduleUndoBanner(
                presentation: MissedDayReschedulePresentation.undoBanner(hasUndoToken: true),
                onUndo: undoHomeMissedDayReschedule
            )
        case .consistencyLockPrompt:
            ConsistencyLockPromptView(
                presentation: homeConsistencyLockPrompt,
                onOpen: { showConsistencyLock = true },
                onDismiss: dismissHomeConsistencyLockPrompt
            )
            .accessibilityIdentifier(FitLogA11yID.homeConsistencyLockPrompt)
        case .missedDayReschedule:
            let evaluation = homeMissedDayEvaluation
            MissedDayReschedulePromptView(
                presentation: MissedDayReschedulePresentation.prompt(
                    missedDays: evaluation.missed,
                    recommended: evaluation.recommended
                )
            ) {
                showMissedDayRescheduleSheet = true
            }
        case .consistencyLock:
            if let active = consistencyLockModel.activeLock {
                ConsistencyLockHomeStatusView(
                    window: active,
                    onManage: { showConsistencyLock = true },
                    onResume: {
                        consistencyLockModel.resume()
                        consistencyLockResumeFeedback += 1
                        refreshCachedHomeData()
                    }
                )
                .sensoryFeedback(.success, trigger: consistencyLockResumeFeedback)
            }
        case .recoveryNotice:
            MuscleRecoveryGuardrailNoticeView(presentation: homeRecoveryNoticePresentation) {
                applyHomeRecoverySwap(homeRecoveryNoticePresentation)
            }
        case .limitationCheckIn:
            let dueCount = trainingLimitationsModel.dueForReview().count
            HomeHairlineRow(
                title: HomeDashboardLayoutPolicy.limitationCheckInTitle(dueCount: dueCount),
                subtitle: "Keep, pause, or resolve saved limitations",
                systemImage: "cross.case",
                accessibilityHintText: "Opens limitation check-in actions",
                accessibilityIdentifier: FitLogA11yID.homeLimitationRow,
                action: { showLimitationCheckInSheet = true }
            )
        case .healthConnect:
            HomeHairlineRow(
                title: homeReadinessStrip.title,
                subtitle: homeReadinessStrip.subtitle,
                systemImage: HomeUtilityRowLayout.readinessSystemImage,
                accessibilityHintText: homeReadinessStrip.accessibilityHint,
                accessibilityIdentifier: "home.readiness.connectHealth",
                action: connectAppleHealthFromHome
            )
        case .programAssignment:
            programAssignmentBannerCard
        case .cardioGetStarted:
            cardioGetStartedBanner
        case .weeklyRecap:
            if let recap = cachedSundayWeeklyRecap {
                WeeklyRecapHomeBanner(
                    recap: recap,
                    onOpen: { showWeeklyRecapSheet = true },
                    onDismiss: dismissHomeWeeklyRecapBanner
                )
            }
        case .blockTransition:
            if let homeBlockTransitionToast {
                Text(homeBlockTransitionToast)
                    .carbideCaption()
                    .foregroundStyle(.primary)
                    .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(FitlogPalette.hairline)
                            .frame(height: CarbideSpacing.hairlineDividerHeight(displayScale: displayScale))
                    }
                    .accessibilityLabel(homeBlockTransitionToast)
            }
        }
    }

    @ViewBuilder
    private var homeWorkoutsLibrarySection: some View {
        if !isFirstRunHome {
            let weightLines = lastWorkingWeightLines
            Section {
                if dataVM.userWorkouts.isEmpty {
                    homeEmptyWorkoutsCallout
                        .listRowInsets(homeDashboardListInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else if workoutSearchTrimmed.isEmpty {
                    ForEach(homeVisibleLibraryWorkouts) { workout in
                        HomeWorkoutListRow(
                            workout: workout,
                            lastWorkingWeightLine: weightLines[workout.id],
                            workoutToRename: $workoutToRename,
                            renameText: $renameText,
                            onStartLibrary: startWorkoutFromLibrary
                        )
                    }
                    if dataVM.userWorkouts.count > 1 {
                        homeWorkoutsSeeAllRow
                    }
                } else {
                    switch HomeWorkoutsLibraryPresentation.searchListState(
                        query: workoutSearchTrimmed,
                        matchCount: filteredWorkouts.count
                    ) {
                    case .empty(let message):
                        homeWorkoutEmptySearchRow(message: message)
                    case .idle, .matches:
                        ForEach(homeVisibleLibraryWorkouts) { workout in
                            HomeWorkoutListRow(
                                workout: workout,
                                lastWorkingWeightLine: weightLines[workout.id],
                                workoutToRename: $workoutToRename,
                                renameText: $renameText,
                                onStartLibrary: startWorkoutFromLibrary
                            )
                        }
                    }
                }
            } header: {
                homeWorkoutsLibraryHeader
            }
        }
    }

    private var homeWorkoutsLibraryRowTitle: String {
        HomeWorkoutsLibraryPresentation.showsSeeAllToggle(
            workoutCount: dataVM.userWorkouts.count,
            isSearching: false
        )
            ? HomeWorkoutsLibraryPresentation.seeAllTitle
            : "Workouts"
    }

    private var homeWorkoutsSeeAllRow: some View {
        Button {
            showWorkoutLibrary = true
        } label: {
            HStack(spacing: CarbideSpacing.sm) {
                Image(systemName: "rectangle.stack")
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(width: HomeUtilityRowLayout.leadingIconWidth)
                    .accessibilityHidden(true)
                Text(homeWorkoutsLibraryRowTitle)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                Spacer(minLength: 0)
                Text("\(dataVM.userWorkouts.count)")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
            .padding(.vertical, CarbideSpacing.rowVerticalPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: CarbideSpacing.hairlineDividerHeight(displayScale: displayScale))
        }
        .accessibilityLabel(
            "\(homeWorkoutsLibraryRowTitle), \(dataVM.userWorkouts.count) workouts"
        )
        .accessibilityHint("Opens the full workout library")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(FitLogA11yID.homeWorkoutsSeeAll)
        .listRowInsets(homeDashboardListInsets)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    var body: some View {
        NavigationStack {
            homeStackWithPresentation
        }
        .onReceive(NotificationCenter.default.publisher(for: .fitlogOpenReadinessDetail)) { _ in
            markGettingStartedReadinessOpened()
            showReadinessDetail = true
        }
    }

    /// List + chrome only — split from sheets so the type checker can finish.
    private var homeRootList: some View {
            List {
                homeUrgentSection
                homeFirstRunSection
                homeTodaySection
                homeGettingStartedSection
                homeRampInSection
                homeWeeklyRhythmSlot
                homeWorkoutsLibrarySection
                homeContextualBannerSection
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(FitlogPalette.canvas)
            .listSectionSpacing(12)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: homeFirstPaintSkeleton)
            .workoutBottomScrollClearance()
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(FitlogPalette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .task(id: dayMonitor.currentDayKey) {
                await refreshReadinessForCurrentDay()
            }
            .firstRunTabVisit(.home)
            .onAppear(perform: syncHomeFirstRunGuidance)
            .onChange(of: cachedTodayPlan) { _, _ in syncHomeFirstRunGuidance() }
            .onChange(of: homeBlockTransitionToast) { _, toast in
                firstRunGuidance?.setToastVisible(toast != nil, source: .home)
            }
            .onChange(of: showNewWorkout) { _, presented in
                if presented {
                    firstRunGuidance?.blockingSheetPresented = true
                } else if !showSplitBuilder {
                    firstRunGuidance?.blockingSheetPresented = false
                }
            }
            .onChange(of: showSplitBuilder) { _, presented in
                if presented {
                    firstRunGuidance?.blockingSheetPresented = true
                } else if !showNewWorkout {
                    firstRunGuidance?.blockingSheetPresented = false
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogWorkoutCompleted)) { _ in
                refreshCachedHomeData()
                Task { await refreshReadinessForCurrentDay() }
            }
            .onChange(of: dataVM.userWorkouts.count) { _, count in
                if count == 0 {
                    workoutSearch.collapseBecauseLibraryIsEmpty()
                    isWorkoutSearchFieldFocused = false
                    showWorkoutLibrary = false
                }
            }
            .onChange(of: visibleHomeContextualBanner) { _, _ in
                scheduleBlockTransitionToastDismissIfVisible()
            }
            .onChange(of: homeFirstPaintSkeleton) { _, _ in
                scheduleBlockTransitionToastDismissIfVisible()
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    CarbideWordmark()
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if PremiumUpgradeEntry.showsPersistentUpgrade(
                        isPremium: entitlementStore.isPremium,
                        entitlementsResolved: entitlementStore.hasResolvedEntitlements
                    ) {
                        PremiumUpgradeHeaderButton(
                            title: PremiumUpgradeEntry.homeHeaderTitle(
                                isPremium: entitlementStore.isPremium,
                                introEligibilityByProductID: entitlementStore.introEligibilityByProductID
                            ),
                            showsTrialOffer: PremiumUpgradeEntry.showsTrialHeaderCopy(
                                isPremium: entitlementStore.isPremium,
                                introEligibilityByProductID: entitlementStore.introEligibilityByProductID
                            )
                        ) {
                            paywallTrigger = nil
                            paywallAnalyticsSource = PaywallSource.homeHeader.rawValue
                            showPaywall = true
                        }
                    }
                    Menu {
                        Button(HomeAddMenuPresentation.newWorkoutTitle, systemImage: "plus.rectangle.on.folder") {
                            newWorkoutLaunchHint = nil
                            showNewWorkout = true
                        }
                        Button(HomeAddMenuPresentation.buildProgramTitle, systemImage: "rectangle.stack.badge.plus") {
                            openPlanProgramSurface()
                        }
                        Button(HomeAddMenuPresentation.newExerciseTitle, systemImage: "dumbbell") {
                            showNewExercise = true
                        }
                    } label: {
                        Label("Add", systemImage: "plus.circle")
                    }
                    .accessibilityLabel("Add")
                    .accessibilityHint(HomeAddMenuPresentation.accessibilityHint)
                }
            }
    }

    private var homeStackWithSheets: some View {
        homeRootList
            .sheet(isPresented: $showMissedDayRescheduleSheet) {
                Group {
                    if let proposal = homeMissedDayEvaluation.recommended {
                        MissedDayRescheduleDiffSheet(
                            presentation: MissedDayReschedulePresentation.diff(from: proposal),
                            onApply: applyHomeMissedDayReschedule,
                            onDismiss: { showMissedDayRescheduleSheet = false }
                        )
                    } else {
                        MissedDayRescheduleDiffSheet(
                            presentation: MissedDayRescheduleDiffPresentation(
                                title: MissedDayReschedulePresentation.sheetTitle,
                                summary: "No missed sessions to reschedule.",
                                kindLabel: MissedDayReschedulePresentation.kindLabel(.noOp),
                                rows: [],
                                applyTitle: MissedDayReschedulePresentation.applyTitle,
                                canApply: false,
                                emptyMessage: "No missed sessions to reschedule.",
                                accessibilityLabel: "No missed sessions to reschedule."
                            ),
                            onApply: {},
                            onDismiss: { showMissedDayRescheduleSheet = false }
                        )
                    }
                }
                .carbideInactiveEditMode()
            }
            .sensoryFeedback(.success, trigger: missedDayRescheduleFeedbackSerial)
            .sheet(item: $healthGuidanceKind) { kind in
                HomeAppleHealthPermissionSheet(kind: kind) {
                    healthGuidanceKind = nil
                }
                .carbideInactiveEditMode()
            }
            .sheet(isPresented: $showWeeklyRecapSheet, onDismiss: {
                markHomeWeeklyRecapSeen()
            }) {
                if let recap = cachedSundayWeeklyRecap {
                    WeeklyRecapSheet(
                        recap: recap,
                        displayUnit: userPreferences.weightDisplayUnit,
                        onDismiss: { showWeeklyRecapSheet = false }
                    )
                    .carbideInactiveEditMode()
                }
            }
            .sheet(isPresented: $showReadinessWhySheet, onDismiss: {
                readinessWhySession = nil
                nestedHealthGuidanceKind = nil
            }) {
                Group {
                    if let session = HomeReadinessWhyPresentation.resolvedSheetSession(
                        live: liveReadinessWhySession(),
                        snapshot: readinessWhySession
                    ) {
                        HomeReadinessWhySheet(
                            presentation: session.presentation,
                            adjustment: session.adjustment,
                            plannedExercises: session.plannedExercises,
                            dayKey: session.dayKey,
                            showsConnectHealth: session.showsConnectHealth,
                            connectHealthTitle: session.connectHealthTitle,
                            connectAppleHealth: performAppleHealthConnect,
                            routedHealthGuidanceKind: $nestedHealthGuidanceKind,
                            onUseAdjustedTargets: {
                                readinessOverlayStore.accept(session.adjustment, dayKey: session.dayKey)
                            },
                            onUsePlannedTargets: {
                                readinessOverlayStore.revert(dayKey: session.dayKey)
                            },
                            onDismiss: { showReadinessWhySheet = false }
                        )
                    } else {
                        HomeReadinessWhyUnavailableSheet {
                            showReadinessWhySheet = false
                        }
                    }
                }
                .carbideInactiveEditMode()
            }
            .sheet(isPresented: $showNewWorkout, onDismiss: {
                newWorkoutLaunchHint = nil
                firstRunGuidance?.blockingSheetPresented = showSplitBuilder
                NotificationCenter.default.post(name: .fitlogFirstRunSheetDismissed, object: nil)
            }) {
                NewWorkoutSheet(launchHint: newWorkoutLaunchHint)
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogPresentNewWorkout)) { output in
                if let hint = output.object as? NewWorkoutLaunchHint {
                    newWorkoutLaunchHint = hint
                } else {
                    newWorkoutLaunchHint = nil
                }
                showNewWorkout = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogDynamicProgramBlockChanged)) { note in
                let name = (note.userInfo?["newBlockName"] as? String) ?? "Next block"
                let idx = (note.userInfo?["newBlockIndex"] as? Int) ?? 0
                let total = (note.userInfo?["blockCount"] as? Int) ?? 0
                homeBlockTransitionToastSerial += 1
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                    homeBlockTransitionToast = total > 0 ? "Now in block \(idx) of \(total): \(name)" : "New training phase: \(name)"
                }
                scheduleBlockTransitionToastDismissIfVisible()
            }
            .sheet(isPresented: $showSplitBuilder, onDismiss: {
                firstRunGuidance?.blockingSheetPresented = showNewWorkout
                NotificationCenter.default.post(name: .fitlogFirstRunSheetDismissed, object: nil)
            }) {
                SplitBuilderView()
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
                    .environmentObject(userPreferences)
                    .environment(\.fitlogAISplitCoachPrefill, dataVM.planCycleContextLineForCoach())
            }
            .sheet(isPresented: $showActiveProgramDetail, onDismiss: {
                firstRunGuidance?.blockingSheetPresented = showSplitBuilder || showNewWorkout
                NotificationCenter.default.post(name: .fitlogFirstRunSheetDismissed, object: nil)
            }) {
                ActiveProgramDetailView()
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
                    .environmentObject(userPreferences)
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(
                    triggerFeature: paywallTrigger,
                    analyticsSource: paywallAnalyticsSource
                )
                .environment(entitlementStore)
                .carbideInactiveEditMode()
            }
            .sheet(isPresented: $showDailyAdjust, onDismiss: {
                nestedHealthGuidanceKind = nil
                guard let item = pendingLimitationSwap else { return }
                pendingLimitationSwap = nil
                openLimitationSwap(for: item)
            }) {
                DailyAdjustSheet(
                    readinessScore: readinessVM.todayScore,
                    readinessInputs: readinessVM.latestInputs,
                    completedSessionCount: dataVM.completedSessions.count,
                    plannedWorkout: scheduledWorkoutForToday,
                    healthConnectState: readinessVM.connectState,
                    connectAppleHealth: performAppleHealthConnect,
                    routedHealthGuidanceKind: $nestedHealthGuidanceKind,
                    onRequestSwap: { item in
                        pendingLimitationSwap = item
                        showDailyAdjust = false
                    }
                )
                .environment(dataVM)
                .environment(currentVM)
                .environmentObject(aiService)
                .environment(entitlementStore)
                .environment(trainingLimitationsModel)
                .carbideInactiveEditMode()
            }
            .sheet(isPresented: $showAthleteStatus) {
                AthleteStatusSummarySheet(
                    presentation: homeAthleteStatus,
                    activeLimitations: trainingLimitationsModel.active,
                    activeLock: consistencyLockModel.activeLock,
                    exerciseLibrary: dataVM.globalExercises,
                    displayName: { dataVM.resolvedDisplayName(for: $0) },
                    onDismiss: { showAthleteStatus = false }
                )
                .environment(trainingLimitationsModel)
                .environment(consistencyLockModel)
                .environment(easeBackInRampModel)
                .environment(conservativeTrainingPresetModel)
                .environment(rampInModel)
                .carbideInactiveEditMode()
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
                .carbideInactiveEditMode()
            }
            .sheet(isPresented: $showConsistencyLock, onDismiss: {
                consistencyLockModel.reload()
                refreshCachedHomeData()
            }) {
                NavigationStack {
                    ConsistencyLockView()
                }
                .environment(consistencyLockModel)
                .carbideInactiveEditMode()
            }
            .sheet(isPresented: $showCardioGetStartedSheet, onDismiss: runPendingCardioSheetFollowUp) {
                HomeCardioGetStartedSheet(
                    hasCardioLibrary: dataVM.hasCardioWorkoutInLibrary(),
                    isWorkoutInProgress: currentVM.isInProgress,
                    onPrimary: {
                        pendingCardioSheetFollowUp = .startOrBuild
                        showCardioGetStartedSheet = false
                    },
                    onStartTemplate: { template in
                        pendingCardioSheetFollowUp = .startTemplate(template)
                        showCardioGetStartedSheet = false
                    },
                    onDismissPermanently: {
                        userPreferences.dismissedCardioGetStartedBanner = true
                    },
                    onDismiss: { showCardioGetStartedSheet = false }
                )
                .carbideInactiveEditMode()
            }
            .sheet(isPresented: $showLimitationCheckInSheet) {
                HomeLimitationCheckInSheet(onDismiss: { showLimitationCheckInSheet = false })
                    .environment(trainingLimitationsModel)
                    .environment(easeBackInRampModel)
                    .environment(conservativeTrainingPresetModel)
                    .carbideInactiveEditMode()
            }
            .sheet(isPresented: $showNewExercise) {
                NewExerciseSheet()
                    .environment(dataVM)
                    .environmentObject(aiService)
                    .carbideInactiveEditMode()
            }
    }

    private var homeStackWithPresentation: some View {
        @Bindable var dm = dataVM
        return homeStackWithSheets
            .alert("Rename Workout", isPresented: Binding(
                get: { workoutToRename != nil },
                set: { if !$0 { workoutToRename = nil } }
            )) {
                TextField("New name", text: $renameText)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    if let workout = workoutToRename {
                        dataVM.renameWorkout(workout, newName: renameText)
                    }
                }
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
                "Finish without logging any sets?",
                isPresented: $showHomeFinishEmptyConfirm,
                titleVisibility: .visible
            ) {
                Button("Finish anyway", role: .destructive) {
                    currentVM.finishWorkoutFromUI(showCompletionSummary: true)
                    homeCardioFinisherOffered = false
                }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog(
                "Some exercises have no logged sets",
                isPresented: $showHomeFinishUnresolvedConfirm,
                titleVisibility: .visible
            ) {
                Button("Finish anyway", role: .destructive) {
                    proceedHomeFinishAfterUnresolvedCheck()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(homeUnresolvedExerciseNames.joined(separator: ", "))
            }
            .confirmationDialog(
                "Add a cardio finisher?",
                isPresented: $showHomeCardioFinisherOffer,
                titleVisibility: .visible
            ) {
                Button("Quick 10 min") {
                    if let template = CardioQuickAddTemplate.all.first,
                       let exercise = template.resolveExercise(in: dataVM.globalExercises),
                       currentVM.appendCardioExerciseToSession(exercise: exercise, prescription: template.prescription) {
                        homeCardioFinisherOffered = true
                        if let idx = currentVM.currentSession?.exerciseLogs.indices.last {
                            openPullUpToExerciseLogIndex?(idx)
                        } else {
                            openCurrentWorkoutSheet?()
                        }
                    } else {
                        showCardioResolveFailureAlert = true
                    }
                }
                .accessibilityLabel("Quick 10 minute cardio finisher")
                .accessibilityHint("Adds a 10 minute zone 2 cardio exercise to this workout.")
                Button("Choose exercise…") {
                    homeFinisherQuickAddLogCountBefore = currentVM.currentSession?.exerciseLogs.count
                    showHomeFinisherQuickAdd = true
                }
                .accessibilityLabel("Choose cardio exercise")
                .accessibilityHint("Opens the exercise picker to add a cardio finisher.")
                Button("Skip") {
                    homeCardioFinisherOffered = true
                    currentVM.finishWorkoutFromUI(showCompletionSummary: true)
                }
                .accessibilityLabel("Skip cardio finisher")
                .accessibilityHint("Finishes the workout without adding cardio.")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Optional cardio after your main work. You can log it now or skip and finish.")
            }
            .sheet(isPresented: $showHomeFinisherQuickAdd) {
                if let session = currentVM.currentSession {
                    SessionQuickAddExerciseSheet(
                        workout: session.workout,
                        currentVM: currentVM,
                        dataVM: dataVM
                    )
                    .environmentObject(aiService)
                    .carbideInactiveEditMode()
                }
            }
            .onChange(of: showHomeFinisherQuickAdd) { _, isPresented in
                guard !isPresented, let before = homeFinisherQuickAddLogCountBefore else { return }
                homeFinisherQuickAddLogCountBefore = nil
                let after = currentVM.currentSession?.exerciseLogs.count ?? 0
                if after > before {
                    homeCardioFinisherOffered = true
                    if let idx = currentVM.currentSession?.exerciseLogs.indices.last {
                        openPullUpToExerciseLogIndex?(idx)
                    } else {
                        openCurrentWorkoutSheet?()
                    }
                }
            }
            .navigationDestination(item: $todayPlanDetailRoute) { route in
                switch route {
                case .plannedWorkout(let id):
                    if let binding = $dm.userWorkouts[id] {
                        WorkoutPlanView(workout: binding, currentVM: currentVM)
                            .environment(dataVM)
                            .environmentObject(aiService)
                    } else {
                        Text("Workout not found")
                            .foregroundStyle(.red)
                    }
                }
            }
            .task(id: homeRefreshKey) {
                refreshCachedHomeData()
                dataVM.publishWidgetSnapshot()
                await WeeklyRecapNotificationScheduler.sync()
            }
            .task(id: "\(dayMonitor.currentDayKey)-\(weeklyRecapClockSerial)") {
                await waitForWeeklyRecapBannerBoundary()
            }
            .navigationDestination(isPresented: $showReadinessDetail) {
                ReadinessDetailView(viewModel: readinessVM, dayKey: dayMonitor.currentDayKey)
                    .carbideInactiveEditMode()
            }
            .navigationDestination(isPresented: $showWorkoutLibrary) {
                HomeWorkoutLibraryView()
            }
            .task {
                try? await Task.sleep(nanoseconds: 280_000_000)
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                    homeFirstPaintSkeleton = false
                }
            }
            .workoutReplaceConflictConfirmation(
                currentVM: currentVM,
                pending: $pendingWorkoutReplace,
                onAfterReplace: {
                    if let route = pendingTodayPlanNavigateAfterReplace {
                        pendingTodayPlanNavigateAfterReplace = nil
                        navigateTodayPlanDetailAndOpenWorkoutSheet(route)
                    }
                },
                onCancelReplace: {
                    pendingTodayPlanNavigateAfterReplace = nil
                }
            )
            .sensoryFeedback(.impact(weight: .medium), trigger: startWorkoutFeedbackSerial)
    }

    private var cardioGetStartedBanner: some View {
        let hasCardioLibrary = dataVM.hasCardioWorkoutInLibrary()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(hasCardioLibrary ? "Log your first cardio session" : "Build your first cardio workout")
                    .carbideSectionHeader()
                Spacer(minLength: CarbideSpacing.xs)
                Button("Don't show again") {
                    userPreferences.dismissedCardioGetStartedBanner = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHint("Hides the cardio get-started card on Home")
            }
            Text("Templates, time, and distance while you train.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: CarbideSpacing.sm) {
                Button(hasCardioLibrary ? "Start cardio workout" : "Build cardio workout") {
                    startOrBuildCardioFromHome()
                }
                .buttonStyle(.borderedProminent)
                Button("More") {
                    showCardioGetStartedSheet = true
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Opens quick cardio templates")
            }
        }
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: CarbideSpacing.hairlineDividerHeight(displayScale: displayScale))
        }
        .accessibilityIdentifier(FitLogA11yID.homeCardioRow)
    }

    private func startOrBuildCardioFromHome() {
        if dataVM.hasCardioWorkoutInLibrary(),
           let workout = dataVM.userWorkouts.first(where: { $0.workoutKind == .cardio || $0.workoutKind == .hybrid }) {
            startWorkoutFromLibrary(workout)
        } else {
            newWorkoutLaunchHint = .cardioFirst
            showNewWorkout = true
        }
    }

    /// SwiftUI drops a second sheet or confirmation if it is requested while
    /// the cardio sheet is still dismissing, so Home waits for `onDismiss`.
    private func runPendingCardioSheetFollowUp() {
        guard HomeDashboardLayoutPolicy.shouldRunQueuedFollowUp(sheetStillPresented: showCardioGetStartedSheet) else {
            return
        }
        guard let followUp = pendingCardioSheetFollowUp else { return }
        pendingCardioSheetFollowUp = nil
        switch followUp {
        case .startOrBuild:
            startOrBuildCardioFromHome()
        case .startTemplate(let template):
            startInstantCardio(template)
        }
    }

    private func startInstantCardio(_ template: CardioQuickAddTemplate) {
        guard let exercise = template.resolveExercise(in: dataVM.globalExercises) else {
            showCardioResolveFailureAlert = true
            return
        }
        let quickWorkoutName = "Quick \(template.name)"
        if let existing = dataVM.userWorkouts.first(where: {
            $0.workoutKind == .cardio && $0.name == quickWorkoutName
        }) {
            startWorkoutFromLibrary(existing)
            return
        }
        let workoutId = dataVM.createCardioWorkout(name: quickWorkoutName, kind: .cardio)
        guard let created = dataVM.workout(id: workoutId) else { return }
        _ = dataVM.addCardioExercise(to: created, exercise: exercise, prescription: template.prescription)
        guard let updated = dataVM.workout(id: workoutId) else { return }
        startWorkoutFromLibrary(updated)
    }

    private var todayDashboardBlock: some View {
        let plan = cachedTodayPlan
        let scheduledName = scheduledWorkoutForToday?.name
        let catchUpMakeup = cachedOutstandingMakeups.first(where: shouldShowCatchUpMakeupCard)
        let hasCatchUpMakeup = catchUpMakeup != nil
        let scheduledWorkout = scheduledWorkoutForToday
        let completedToday: Bool = {
            guard let ref = scheduledPlanRefForToday else { return false }
            return isPlannedWorkoutCompletedToday(plan: ref)
        }()
        let sessionWorkout = scheduledWorkout.map { workout in
            workout.hasFlexibleSlots ? dataVM.sessionInstance(from: workout) : workout
        }
        let thisPlanActive: Bool = {
            guard scheduledWorkout != nil, let sessionWorkout, let ref = scheduledPlanRefForToday else { return false }
            return currentVM.isActiveSessionMatching(workout: sessionWorkout, planRef: ref)
        }()
        let duration = scheduledWorkout.map {
            WorkoutDurationEstimate.make(workout: $0, library: dataVM.globalExercises).summary
        }
        let skip = dataVM.rotationSkipPreview()
        let planKind: HomeTodayHeroPlanKind = {
            switch plan {
            case .rest:
                return .rest
            case .unscheduled:
                return .unscheduled(hasCatchUpMakeup: hasCatchUpMakeup)
            case .workout:
                if let scheduledName, !scheduledName.isEmpty {
                    return .workout(name: scheduledName, isCompleted: completedToday, isActive: thisPlanActive)
                }
                return .missingWorkout
            }
        }()
        let hero = HomeTodayHeroPresentation.make(
            date: Date(),
            plan: planKind,
            workoutDetail: scheduledWorkout?.listDetailSubtitle,
            durationSummary: duration,
            readinessLine: HomeReadinessHeroPillPresentation.make(
                score: readinessVM.todayScore,
                isLoading: readinessVM.isLoading,
                healthConnectState: readinessVM.connectState
            ).label,
            nextWorkoutName: skip?.nextName
        )
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Text(hero.eyebrow)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .tracking(0.6)
                    .accessibilityAddTraits(.isHeader)
                Text(hero.title)
                    .font(.title.weight(.bold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !hero.workoutMetadataLine.isEmpty || hero.readinessLine != nil {
                    homeTodayHeroMetadata(hero)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(homeTodayHeroAccessibilityLabel(hero))
            // Keep "Readiness score …" on the pill button only. The screenshot
            // test taps the first matching label, and the header is not tappable.

            if case .workout(let ref) = plan, let workout = scheduledWorkout {
                let id = ref.libraryWorkoutId
                let readinessBanner = todayReadinessBanner(for: workout)
                TodayWorkoutCard(
                    title: workout.name,
                    subtitle: hero.metadataLine,
                    showsEmbeddedTitle: false,
                    primaryStartTitle: HomeTodayHeroPresentation.startTitle(for: workout.name),
                    isCompleted: completedToday,
                    isThisPlanActive: thisPlanActive,
                    isAnotherWorkoutActive: currentVM.isInProgress && !thisPlanActive,
                    onStartPlanWorkout: { startWorkoutFromTodayPlan(workout) },
                    onResumeCompletedToday: { resumeTodayPlanFromLastCompletedSession(workout) },
                    openActiveWorkout: { openCurrentWorkoutSheet?() },
                    onViewWorkoutDetail: { todayPlanDetailRoute = .plannedWorkout(id) },
                    detailLabel: "Preview exercises",
                    skipTitle: hero.overflow?.swapTitle,
                    onSkipToNext: skip == nil ? nil : { showSkipRotationConfirm = true },
                    onAdjustPlan: { showDailyAdjust = true },
                    onAskCoach: { openAskCoachFromHome(todayWorkoutName: workout.name, isRestDay: false) },
                    onShowReadinessWhy: presentReadinessWhySheet,
                    readinessBanner: readinessBanner,
                    flaggedPlannedExercises: homeFlaggedPlannedExercises,
                    onSwapFlaggedExercise: { item in
                        openLimitationSwap(for: item)
                    },
                    canSwapFlaggedExercise: { item in
                        canOpenLimitationSwap(for: item)
                    },
                    unavailableSwapMessage: { item in
                        LimitationSwapHandoff.unavailableSwapMessage(
                            for: item,
                            currentVM: currentVM,
                            displayName: { dataVM.displayName(for: $0) },
                            plannedWorkout: scheduledWorkoutForToday,
                            planRef: scheduledPlanRefForToday
                        )
                    },
                    onManageLimitations: { showTrainingLimitations = true }
                )
                .confirmationDialog(
                    "Skip \(workout.name)?",
                    isPresented: $showSkipRotationConfirm,
                    titleVisibility: .visible
                ) {
                    Button("Swap to \(skip?.nextName ?? "the next workout")", role: .destructive) {
                        dataVM.skipPlannedWorkoutAndAdvanceRotation()
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    if let skip {
                        Text("\(skip.currentName) comes out of today's plan. \(skip.nextName) becomes today's workout, and the rest of your rotation moves up with it.")
                    }
                }
            }

            if let makeup = catchUpMakeup {
                catchUpMakeupCard(makeup)
            }
        }
        .padding(.vertical, CarbideSpacing.xxs)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: CarbideSpacing.hairlineDividerHeight(displayScale: displayScale))
        }
    }

    @ViewBuilder
    private func homeTodayHeroMetadata(_ hero: HomeTodayHeroPresentation) -> some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            if !hero.workoutMetadataLine.isEmpty {
                Text(hero.workoutMetadataLine)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            homeTodayHeroReadinessButton(hero)
        }
    }

    @ViewBuilder
    private func homeTodayHeroReadinessButton(_ hero: HomeTodayHeroPresentation) -> some View {
        if hero.readinessLine != nil {
            HomeReadinessHeroPill(
                presentation: homeReadinessHeroPill,
                accessibilityHintText: homeReadinessStrip.connectsHealthOnTap
                    ? homeReadinessStrip.accessibilityHint
                    : "Opens readiness details and how your score is calculated",
                action: openReadinessFromHero
            )
        }
    }

    private var homeReadinessHeroPill: HomeReadinessHeroPillPresentation {
        HomeReadinessHeroPillPresentation.make(
            score: readinessVM.todayScore,
            isLoading: readinessVM.isLoading,
            healthConnectState: readinessVM.connectState
        )
    }

    private func homeTodayHeroAccessibilityLabel(_ hero: HomeTodayHeroPresentation) -> String {
        [hero.eyebrow, hero.title, hero.workoutMetadataLine]
            .filter { !$0.isEmpty }
            .joined(separator: ". ")
    }

    private func openAskCoachFromHome(todayWorkoutName: String?, isRestDay: Bool) {
        let payload = CoachAskCoachPayloadBuilder.homeOverflow(
            todayWorkoutName: todayWorkoutName,
            isRestDay: isRestDay
        )
        CoachAskCoachRouting.open(
            payload: payload,
            tabSelection: rootTabSelection,
            coachDeepLink: coachDeepLink
        )
    }

    private func openAskCoachFromCatchUp(missedWorkoutName: String) {
        let isRestDay: Bool = {
            if case .rest = cachedTodayPlan { return true }
            return false
        }()
        let payload = CoachAskCoachPayloadBuilder.homeCatchUp(
            missedWorkoutName: missedWorkoutName,
            isRestDay: isRestDay
        )
        CoachAskCoachRouting.open(
            payload: payload,
            tabSelection: rootTabSelection,
            coachDeepLink: coachDeepLink
        )
    }

    private func scheduleBlockTransitionToastDismissIfVisible() {
        homeBlockTransitionToastDismissSerial += 1
        guard HomeContextualBannerArbitration.shouldStartBlockTransitionDismissTimer(
            visibleBanner: visibleHomeContextualBanner,
            isFirstPaintSkeleton: homeFirstPaintSkeleton
        ) else { return }
        let toastSerial = homeBlockTransitionToastSerial
        let dismissSerial = homeBlockTransitionToastDismissSerial
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if HomeContextualBannerArbitration.shouldDismissBlockTransitionToast(
                scheduledDismissSerial: dismissSerial,
                currentDismissSerial: homeBlockTransitionToastDismissSerial,
                scheduledToastSerial: toastSerial,
                currentToastSerial: homeBlockTransitionToastSerial,
                visibleBanner: visibleHomeContextualBanner
            ) {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                    homeBlockTransitionToast = nil
                }
            }
        }
    }

    private func todayReadinessBanner(for workout: Workout) -> TodayReadinessBanner? {
        if readinessVM.isLoading, readinessVM.todayScore == nil { return nil }
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: readinessVM.todayScore,
            inputs: readinessVM.latestInputs,
            completedSessionCount: dataVM.completedSessions.count,
            plannedWorkout: workout,
            hasDynamicProgram: dataVM.dynamicProgramState != nil
        )
        let dayKey = dayMonitor.currentDayKey
        return TodayReadinessBanner(
            adjustment: adjustment,
            overlay: readinessOverlayStore.overlay(for: dayKey),
            plannedExercises: workout.exercises,
            showsConnectHealth: (readinessVM.connectState == .connect || readinessVM.connectState == .noData)
                && (adjustment.dataBasis == .trainingLoadOnly || adjustment.dataBasis == .none),
            connectHealthTitle: readinessVM.connectState == .noData
                ? "Check Apple Health access"
                : "Connect Apple Health",
            connectAppleHealth: performAppleHealthConnect,
            onUseAdjusted: { readinessOverlayStore.accept(adjustment, dayKey: dayKey) },
            onUsePlanned: { readinessOverlayStore.revert(dayKey: dayKey) }
        )
    }

    private func shouldShowCatchUpMakeupCard(_ makeup: TrainingProgramService.OutstandingMissedMakeup) -> Bool {
        switch cachedTodayPlan {
        case .rest, .unscheduled:
            // A missed-day reschedule marks the original day rest and moves the session later.
            // Keep the rotation skip so later dynamic days stay put, and hide catch-up for that moved session.
            if dataVM.trainingProgram.dayOverrides[makeup.dayKey]?.intent == .rest {
                return false
            }
            return true
        case .workout:
            return false
        }
    }

    private func catchUpMakeupCard(_ makeup: TrainingProgramService.OutstandingMissedMakeup) -> some View {
        let workout = makeup.workout
        let ref = makeup.planRef
        let sessionWorkout = workout.hasFlexibleSlots ? dataVM.sessionInstance(from: workout) : workout
        let thisPlanActive = currentVM.isActiveSessionMatching(workout: sessionWorkout, planRef: ref)
        let missedDateLabel = Self.homeDateFormatter.string(from: makeup.missedDate)
        let subtitle = "\(workout.listDetailSubtitle) · missed \(missedDateLabel)"
        return TodayWorkoutCard(
            title: workout.name,
            subtitle: subtitle,
            primaryStartTitle: HomeTodayHeroPresentation.startTitle(for: workout.name),
            isCompleted: false,
            isThisPlanActive: thisPlanActive,
            isAnotherWorkoutActive: currentVM.isInProgress && !thisPlanActive,
            onStartPlanWorkout: { startWorkoutFromTodayPlan(workout) },
            onResumeCompletedToday: {},
            openActiveWorkout: { openCurrentWorkoutSheet?() },
            onViewWorkoutDetail: { todayPlanDetailRoute = .plannedWorkout(workout.id) },
            detailLabel: "Preview exercises",
            onAskCoach: { openAskCoachFromCatchUp(missedWorkoutName: workout.name) },
            showsCatchUpBadge: true
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Catch up on missed workout \(workout.name) from \(missedDateLabel)")
        .accessibilityHint("Starts the planned workout you missed, or opens more actions including Ask Coach.")
    }

    @ViewBuilder
    private func missingItemMessage(_ title: String, detail: String) -> some View {
        Text(title)
            .font(.title3.weight(.semibold))
        Text(detail)
            .carbideCaption()
            .foregroundStyle(.secondary)
    }

    private var homeRecoveryNoticePresentation: MuscleRecoveryGuardrailNoticePresentation {
        let workout = scheduledWorkoutForToday
        let completed: Bool = {
            guard let ref = scheduledPlanRefForToday else { return false }
            return isPlannedWorkoutCompletedToday(plan: ref)
        }()
        return MuscleRecoveryGuardrailNoticePresentation.evaluateNotice(
            workout: workout,
            targetDate: Date(),
            isCompleted: completed,
            sessions: dataVM.completedSessions,
            exercises: dataVM.globalExercises,
            candidates: MuscleRecoveryGuardrailNoticePresentation.inProgramCandidates(
                program: dataVM.trainingProgram,
                workouts: dataVM.userWorkouts,
                dynamicTemplateWorkoutIds: dataVM.dynamicProgramState.map { Array($0.materializedTemplateWorkoutIds.values) } ?? []
            ),
            readiness: readinessVM.todayScore,
            now: Date(),
            calendar: .current
        )
    }

    private var homeMissedDayEvaluation: (missed: [MissedTrainingDay], recommended: MissedDayRescheduleProposal?) {
        let now = Date()
        let calendar = Calendar.current
        return MissedDayReschedulePresentation.evaluate(
            program: dataVM.trainingProgram,
            completedSessions: dataVM.completedSessions,
            workouts: dataVM.userWorkouts,
            exercises: dataVM.globalExercises,
            now: now,
            calendar: calendar,
            visibleSchedule: MissedDayReschedulePresentation.visibleWeekSchedule(
                now: now,
                calendar: calendar,
                resolve: { dataVM.resolvedScheduleDay(for: $0, calendar: calendar) }
            )
        )
    }

    private var homeCompletedSessionDates: [Date] {
        dataVM.completedSessions.compactMap { session in
            guard session.isCompleted else { return nil }
            return session.endTime ?? session.startTime
        }
    }

    private var homePausedDays: Set<Date> {
        ConsistencyLockCalendar.pausedDays(
            windows: consistencyLockModel.windows,
            asOf: Date(),
            calendar: .current
        )
    }

    private func homeVisibleScheduleDay(for date: Date, calendar: Calendar) -> ResolvedScheduleDay {
        HomeVisibleScheduleResolver.resolve(
            date: date,
            now: Date(),
            calendar: calendar,
            program: dataVM.trainingProgram,
            dynamicProgram: dataVM.dynamicProgramState
        )
    }

    private var homeWeeklyRhythmDays: [HomeWeeklyRhythmDayPresentation] {
        let now = Date()
        let calendar = Calendar.current
        let inputs = HomeWeeklyRhythmPresentation.weekInputs(
            now: now,
            calendar: calendar,
            schedule: { homeVisibleScheduleDay(for: $0, calendar: calendar) },
            completedSessionDates: homeCompletedSessionDates,
            pausedDays: homePausedDays
        )
        return HomeWeeklyRhythmPresentation.days(inputs: inputs, now: now, calendar: calendar)
    }

    private var homeConsistencyLockMissedDayKeys: [String] {
        let now = Date()
        let calendar = Calendar.current
        let snapshots = ConsistencyLockPromptPolicy.lookbackSnapshots(
            now: now,
            calendar: calendar,
            schedule: { homeVisibleScheduleDay(for: $0, calendar: calendar) },
            completedSessionDates: homeCompletedSessionDates,
            pausedDays: homePausedDays
        )
        return ConsistencyLockPromptPolicy.missedPlannedDayKeys(
            days: snapshots,
            now: now,
            calendar: calendar
        )
    }

    private var homeConsistencyLockPrompt: ConsistencyLockPromptPresentation {
        ConsistencyLockPromptPolicy.presentation(
            missedDayKeys: homeConsistencyLockMissedDayKeys,
            isLockActive: consistencyLockModel.activeLock != nil,
            dismissedDayKeys: consistencyLockPromptStore.dismissedDayKeys()
        )
    }

    private var homeAthleteStatus: AthleteStatusPresentation {
        AthleteStatusPresentation.make(
            activeLimitationCount: trainingLimitationsModel.active.count,
            lockReason: consistencyLockModel.activeLock?.reason
        )
    }

    private func openHomeAthleteStatus() {
        showAthleteStatus = true
    }

    private func dismissHomeConsistencyLockPrompt() {
        consistencyLockPromptStore.dismiss(dayKeys: homeConsistencyLockMissedDayKeys)
        consistencyLockPromptDismissSerial += 1
    }

    private var shouldShowHomeWeeklyRecapBanner: Bool {
        guard let recap = cachedSundayWeeklyRecap else { return false }
        return WeeklyRecapAvailability.shouldShowHomeBanner(
            now: Date(),
            calendar: .current,
            isDismissed: weeklyRecapStore.isDismissed(weekKey: recap.weekKey)
        )
    }

    private func makeSundayWeeklyRecap() -> WeeklyRecap {
        WeeklyRecapSnapshotBuilder.makeRecap(
            completedSessions: dataVM.completedSessions,
            trainingProgram: dataVM.trainingProgram,
            exercises: dataVM.globalExercises,
            consistencyLockWindows: consistencyLockModel.windows,
            dayStreak: cachedProgressSummary?.dayStreak ?? 0,
            weightUnit: userPreferences.weightDisplayUnit,
            hasDynamicProgram: dataVM.dynamicProgramState != nil,
            liveResolve: { dataVM.resolvedScheduleDay(for: $0) }
        )
    }

    private func waitForWeeklyRecapBannerBoundary() async {
        let now = Date()
        let next = WeeklyRecapAvailability.nextBannerRefreshDate(after: now, calendar: .current)
        let delay = next.timeIntervalSince(now)
        guard delay > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        weeklyRecapClockSerial += 1
    }

    private func markHomeWeeklyRecapSeen() {
        guard let recap = cachedSundayWeeklyRecap else { return }
        weeklyRecapStore.markSeen(weekKey: recap.weekKey)
    }

    private func dismissHomeWeeklyRecapBanner() {
        guard let recap = cachedSundayWeeklyRecap else { return }
        weeklyRecapStore.markDismissed(weekKey: recap.weekKey)
        weeklyRecapDismissSerial += 1
    }

    private var homeMissedDayUndoIsVisible: Bool {
        guard let session = missedDayRescheduleUndo else { return false }
        return MissedDayReschedulePresentation.undoIsStillValid(
            session: session,
            currentOverrides: dataVM.trainingProgram.dayOverrides
        )
    }

    private func applyHomeRecoverySwap(_ presentation: MuscleRecoveryGuardrailNoticePresentation) {
        guard let workoutId = presentation.swapWorkoutId else { return }
        dataVM.setTrainingDayOverride(
            dayKey: dayMonitor.currentDayKey,
            intent: .workout,
            planRef: .workout(workoutId)
        )
        refreshCachedHomeData()
    }

    private func applyHomeMissedDayReschedule() {
        guard let proposal = homeMissedDayEvaluation.recommended else { return }
        let result = MissedDayReschedulePresentation.applying(
            proposal: proposal,
            to: dataVM.trainingProgram.dayOverrides
        )
        let session = MissedDayReschedulePresentation.sessionUndo(
            applyResult: result,
            priorFrozen: dataVM.trainingProgram.frozenCalendarDays,
            clearedSkipKeys: [],
            now: Date(),
            calendar: .current
        )
        dataVM.replaceTrainingDayOverrides(result.dayOverrides)
        missedDayRescheduleUndo = session
        missedDayRescheduleFeedbackSerial += 1
        showMissedDayRescheduleSheet = false
        refreshCachedHomeData()
    }

    private func undoHomeMissedDayReschedule() {
        guard let session = missedDayRescheduleUndo else { return }
        guard MissedDayReschedulePresentation.undoIsStillValid(
            session: session,
            currentOverrides: dataVM.trainingProgram.dayOverrides
        ) else {
            missedDayRescheduleUndo = nil
            return
        }
        let restored = MissedDayReschedulePresentation.undoing(
            token: session.token,
            dayOverrides: dataVM.trainingProgram.dayOverrides
        )
        dataVM.replaceTrainingDayOverrides(restored)
        missedDayRescheduleUndo = nil
        missedDayRescheduleFeedbackSerial += 1
        refreshCachedHomeData()
    }
}

// MARK: - Workout library row (Home + full list)

private struct HomeWorkoutListRow: View {
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var aiService: AIService

    let workout: Workout
    /// Precomputed `Last: 185 lb × 8 · Bench Press` line. Nil when this workout has no working-set history.
    var lastWorkingWeightLine: String?
    @Binding var workoutToRename: Workout?
    @Binding var renameText: String
    let onStartLibrary: (Workout) -> Void

    private var exerciseCount: Int { workout.exercises.count }
    private var durationSummary: String {
        WorkoutDurationEstimate.make(workout: workout, library: dataVM.globalExercises).summary
    }
    private var lastDoneText: String {
        HomeWorkoutFormatting.lastDoneLabel(
            for: dataVM.lastCompletedDate(forLibraryWorkoutId: workout.id)
        )
    }

    private var libraryRowSubtitle: String {
        if let lastWorkingWeightLine, !lastWorkingWeightLine.isEmpty {
            return lastWorkingWeightLine
        }
        if exerciseCount > 0 {
            return durationSummary.isEmpty
                ? "\(exerciseCount) exercises"
                : "\(exerciseCount) exercises · \(durationSummary)"
        }
        return workout.listDetailSubtitle
    }

    var body: some View {
        @Bindable var dm = dataVM
        return Group {
            NavigationLink {
                if let binding = $dm.userWorkouts[workout.id] {
                    WorkoutPlanView(workout: binding, currentVM: currentVM)
                        .environment(dataVM)
                        .environmentObject(aiService)
                } else {
                    Text("Workout not found")
                        .foregroundStyle(.red)
                }
            } label: {
                HStack(spacing: CarbideSpacing.sm) {
                    Image(systemName: workout.workoutKind.homeSystemImage)
                        .carbideRowTitle()
                        .foregroundStyle(workout.workoutKind.homeAccentColor)
                        .frame(width: 22)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(workout.name)
                            .carbideRowTitle()
                            .lineLimit(1)
                        Text(libraryRowSubtitle)
                            .carbideCaption()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: CarbideSpacing.xs)
                    Text(lastDoneText)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.vertical, CarbideSpacing.xxs)
            }
        }
        .accessibilityIdentifier("fitlog.libraryWorkout.\(workout.name)")
        .accessibilityLabel("\(workout.name), \(libraryRowSubtitle), \(lastDoneText)")
        .contextMenu {
            Button {
                onStartLibrary(workout)
            } label: {
                Label("Start workout", systemImage: "play.fill")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                onStartLibrary(workout)
            } label: {
                Label("Start", systemImage: "play.fill")
            }
            .tint(FitlogPalette.success)
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", role: .destructive) {
                dataVM.deleteWorkout(workout)
            }
            Button("Rename") {
                workoutToRename = workout
                renameText = workout.name
            }
            .tint(.blue)
        }
    }
}

// MARK: - Full workout library (pushed from Home when the list is long)

private struct HomeWorkoutLibraryView: View {
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var aiService: AIService
    @EnvironmentObject var userPreferences: UserPreferences

    @State private var workoutSearchText = ""
    @State private var workoutToRename: Workout?
    @State private var renameText = ""
    @State private var pendingWorkoutReplace: PendingWorkoutReplace?

    private var searchTrimmed: String {
        workoutSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var displayedWorkouts: [Workout] {
        guard !searchTrimmed.isEmpty else { return dataVM.userWorkouts }
        return dataVM.userWorkouts.filter { $0.name.localizedCaseInsensitiveContains(searchTrimmed) }
    }

    private var lastWorkingWeightLines: [UUID: String] {
        LastWorkingWeightSummary.summaryLinesByWorkoutID(
            workouts: dataVM.userWorkouts,
            sessions: dataVM.completedSessions,
            library: dataVM.globalExercises,
            unit: userPreferences.weightDisplayUnit,
            localNames: dataVM.exerciseLocalDisplayNames
        )
    }

    private func startWorkoutFromLibrary(_ library: Workout) {
        let toStart = library.hasFlexibleSlots ? dataVM.sessionInstance(from: library) : library
        currentVM.startWorkoutResolvingConflict(toStart, sessionPlanOrigin: .workout(library.id)) {
            pendingWorkoutReplace = $0
        }
    }

    var body: some View {
        let weightLines = lastWorkingWeightLines
        List {
            switch HomeWorkoutsLibraryPresentation.searchListState(
                query: searchTrimmed,
                matchCount: displayedWorkouts.count
            ) {
            case .empty(let message):
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(message)
                    .accessibilityIdentifier(FitLogA11yID.homeWorkoutEmptySearch)
            case .idle, .matches:
                ForEach(displayedWorkouts) { workout in
                    HomeWorkoutListRow(
                        workout: workout,
                        lastWorkingWeightLine: weightLines[workout.id],
                        workoutToRename: $workoutToRename,
                        renameText: $renameText,
                        onStartLibrary: startWorkoutFromLibrary
                    )
                }
                .onMove { source, dest in
                    guard searchTrimmed.isEmpty else { return }
                    dataVM.moveWorkout(from: source, to: dest)
                }
            }
        }
        .listStyle(.plain)
        .carbideOwnedEditMode()
        .navigationTitle("Workouts")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $workoutSearchText, prompt: "Search workouts")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                CarbideToolbarEditButton(isEnabled: searchTrimmed.isEmpty)
            }
        }
        .alert("Rename Workout", isPresented: Binding(
            get: { workoutToRename != nil },
            set: { if !$0 { workoutToRename = nil } }
        )) {
            TextField("New name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let workout = workoutToRename {
                    dataVM.renameWorkout(workout, newName: renameText)
                }
            }
        }
        .workoutReplaceConflictConfirmation(currentVM: currentVM, pending: $pendingWorkoutReplace)
        .workoutBottomScrollClearance()
    }
}

// MARK: - Today’s plan → detail navigation

private enum TodayPlanDetailRoute: Hashable, Identifiable {
    case plannedWorkout(UUID)

    var id: String {
        switch self {
        case .plannedWorkout(let uuid):
            return "pw-\(uuid.uuidString)"
        }
    }
}

// MARK: - Today readiness banner

private struct TodayReadinessBanner {
    var adjustment: ReadinessDailyPlanAdjustment
    var overlay: ReadinessDailyPlanOverlay?
    var plannedExercises: [WorkoutExercise]
    var showsConnectHealth: Bool
    var connectHealthTitle: String = "Connect Apple Health"
    var connectAppleHealth: () async -> HomeAppleHealthConnectOutcome
    var onUseAdjusted: () -> Void
    var onUsePlanned: () -> Void

    var line: String {
        guard let overlay else { return adjustment.headline }
        let phrase = ReadinessDailyPlanAdjustment.readinessPhrase(for: overlay.mode)
        if let sets = ReadinessDailyPlanAdjustment.totalSetsLine(exercises: plannedExercises, multiplier: overlay.setMultiplier) {
            return "Adjusted for \(phrase) · \(sets)"
        }
        if let hint = ReadinessDailyPlanAdjustment.intensityHint(rpeDelta: overlay.targetRPEDelta) {
            return "Adjusted for \(phrase). \(hint)"
        }
        return overlay.headline
    }

    var accessibilitySummary: String {
        var parts = ["Adjusted for readiness.", line]
        if let hint = ReadinessDailyPlanAdjustment.intensityHint(rpeDelta: overlay?.targetRPEDelta ?? adjustment.targetRPEDelta),
           overlay != nil || adjustment.targetRPEDelta != 0 {
            parts.append(hint)
        }
        parts.append(contentsOf: adjustment.reasons.map { "\($0.component.displayTitle). \($0.signalText)" })
        parts.append(contentsOf: adjustment.notes)
        if let missing = adjustment.missingHealthNote {
            parts.append(missing)
        }
        parts.append(ReadinessDailyPlanAdjustment.medicalFooter)
        return parts.joined(separator: " ")
    }
}

// MARK: - Reusable today-workout card

/// Unified card component for the today-plan section, handling active/completed/startable states.
private struct TodayWorkoutCard: View {
    let title: String
    let subtitle: String
    var showsEmbeddedTitle: Bool = true
    var primaryStartTitle: String = "Start workout"
    let isCompleted: Bool
    let isThisPlanActive: Bool
    let isAnotherWorkoutActive: Bool
    let onStartPlanWorkout: () -> Void
    let onResumeCompletedToday: () -> Void
    let openActiveWorkout: () -> Void
    let onViewWorkoutDetail: () -> Void
    let detailLabel: String
    var skipTitle: String? = nil
    var onSkipToNext: (() -> Void)? = nil
    var onAdjustPlan: (() -> Void)? = nil
    var onAskCoach: (() -> Void)? = nil
    var onShowReadinessWhy: (() -> Void)? = nil
    var readinessBanner: TodayReadinessBanner? = nil
    var showsCatchUpBadge: Bool = false
    var flaggedPlannedExercises: [FlaggedPlannedExercise] = []
    var onSwapFlaggedExercise: ((FlaggedPlannedExercise) -> Void)? = nil
    var canSwapFlaggedExercise: ((FlaggedPlannedExercise) -> Bool)? = nil
    var unavailableSwapMessage: (FlaggedPlannedExercise) -> String = { _ in "Start this workout to swap" }
    var onManageLimitations: (() -> Void)? = nil

    @State private var limitationsExpanded = false
    @State private var readinessWhyTapSerial = 0

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            if showsEmbeddedTitle {
                VStack(alignment: .leading, spacing: 6) {
                    if showsCatchUpBadge {
                        catchUpBadge
                    }
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(subtitle)
                    .carbideCaption()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if showsCatchUpBadge {
                catchUpBadge
            }
            limitationFlagsBlock
            readinessAdjustmentBlock

            if isThisPlanActive {
                primaryOverflowRow(
                    primaryTitle: "Open workout",
                    primarySystemImage: "arrow.up.circle",
                    primaryTint: FitlogPalette.success,
                    primaryHint: "Opens exercise logging for the active workout",
                    primaryAction: openActiveWorkout
                )
            } else if isAnotherWorkoutActive {
                Text("Another workout is active. Starting this one will save it to history.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                primaryOverflowRow(
                    primaryTitle: HomeTodayHeroPresentation.startTitle(for: title),
                    primarySystemImage: "play.fill",
                    primaryTint: Color.accentColor,
                    primaryHint: "Saves the active workout to history, then starts this plan",
                    primaryAction: onStartPlanWorkout
                )
            } else if isCompleted {
                primaryOverflowRow(
                    primaryTitle: "Continue session",
                    primarySystemImage: "arrow.clockwise.circle.fill",
                    primaryTint: Color.accentColor,
                    primaryHint: "Resumes today’s completed session with logged sets",
                    primaryAction: onResumeCompletedToday
                )
                Button(action: onStartPlanWorkout) {
                    Text("Start fresh instead")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Start fresh instead")
                .accessibilityHint("Starts this plan as a new session without prior sets")
            } else {
                primaryOverflowRow(
                    primaryTitle: primaryStartTitle,
                    primarySystemImage: "play.fill",
                    primaryTint: Color.accentColor,
                    primaryHint: "Starts today’s planned workout",
                    primaryAction: onStartPlanWorkout,
                    showsStartTip: true
                )
            }
        }
    }

    private var catchUpBadge: some View {
        HStack(spacing: CarbideSpacing.xs) {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .accessibilityHidden(true)
            Text("Catch up")
        }
        .font(CarbideTypography.caption.weight(.semibold))
        .foregroundStyle(FitlogPalette.caution)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var limitationFlagsBlock: some View {
        if !flaggedPlannedExercises.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    limitationsExpanded.toggle()
                } label: {
                    HStack {
                        Text(flaggedPlannedExercises.count == 1
                             ? "1 exercise flagged by limitations"
                             : "\(flaggedPlannedExercises.count) exercises flagged by limitations")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FitlogPalette.caution)
                        Spacer(minLength: CarbideSpacing.xs)
                        Image(systemName: limitationsExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(limitationsExpanded ? "Hides limitation details" : "Shows limitation details and swap actions")

                if limitationsExpanded {
                InjuryLimitationAdvisoryNoticeView(
                    advisories: flaggedPlannedExercises.map { item in
                        let regions = item.regions.map(InjuryLimitationRegion.init)
                        let canSwap = canSwapFlaggedExercise?(item) ?? true
                        if item.mode == .avoid {
                            return InjuryLimitationAdvisory(
                                exerciseName: item.name,
                                decision: .avoid(
                                    regions: regions,
                                    cue: InjuryLimitationCopy.avoidCue,
                                    substitution: nil
                                ),
                                substitutionName: nil,
                                isBlocking: false,
                                exerciseId: item.exerciseId,
                                occurrenceIndex: item.occurrenceIndex,
                                showsSwap: canSwap,
                                unavailableSwapMessage: canSwap ? nil : unavailableSwapMessage(item)
                            )
                        }
                        return InjuryLimitationAdvisory(
                            exerciseName: item.name,
                            decision: .modify(regions: regions, cue: InjuryLimitationCopy.modifyCue),
                            substitutionName: nil,
                            isBlocking: false,
                            exerciseId: item.exerciseId,
                            occurrenceIndex: item.occurrenceIndex,
                            showsSwap: false
                        )
                    },
                    onSwap: { advisory in
                        guard let item = flaggedPlannedExercises.first(where: {
                            $0.name == advisory.exerciseName
                                && $0.occurrenceIndex == advisory.occurrenceIndex
                                && $0.exerciseId == advisory.exerciseId
                        }) else {
                            return
                        }
                        onSwapFlaggedExercise?(item)
                    },
                    onManage: onManageLimitations
                )
                Text(ReadinessDailyPlanAdjustment.medicalFooter)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel(ReadinessDailyPlanAdjustment.medicalFooter)
                }
            }
            .sensoryFeedback(.selection, trigger: limitationsExpanded)
        }
    }

    @ViewBuilder
    private var readinessAdjustmentBlock: some View {
        if let banner = readinessBanner {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    readinessWhyTapSerial += 1
                    onShowReadinessWhy?()
                } label: {
                    VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                        if banner.adjustment.mode != .insufficientData {
                            Text(HomeReadinessWhyPresentation.pillTitle)
                                .font(CarbideTypography.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.primaryText)
                                .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                                .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                                .background(FitlogPalette.accent.opacity(0.14), in: Capsule())
                        }
                        Text(banner.line)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .carbideTapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(banner.accessibilitySummary)
                .accessibilityHint(HomeReadinessWhyPresentation.pillAccessibilityHint)
                .accessibilityIdentifier(FitLogA11yID.homeReadinessAdjustedPill)
                .accessibilityAddTraits(.isButton)
            }
            .sensoryFeedback(.selection, trigger: readinessWhyTapSerial)
        }
    }

    @ViewBuilder
    private func primaryOverflowRow(
        primaryTitle: String,
        primarySystemImage: String,
        primaryTint: Color,
        primaryHint: String,
        primaryAction: @escaping () -> Void,
        showsStartTip: Bool = false
    ) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: primaryAction) {
                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    Image(systemName: primarySystemImage)
                        .font(.subheadline.weight(.semibold))
                    Text(primaryTitle)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(primaryTint)
            .controlSize(.regular)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(primaryTitle)
            .accessibilityHint(primaryHint)
            .accessibilityIdentifier(FitLogA11yID.homeTodayStart)
            .modifier(HomeTodayStartTipModifier(enabled: showsStartTip))

            Menu {
                Button(detailLabel, systemImage: "list.bullet.rectangle", action: onViewWorkoutDetail)
                if let skipTitle, let onSkipToNext, !isThisPlanActive, !isCompleted {
                    Button(skipTitle, systemImage: "arrow.triangle.2.circlepath", action: onSkipToNext)
                }
                if let onAdjustPlan, !isThisPlanActive, !isCompleted {
                    Button("Adjust today's plan", systemImage: "slider.horizontal.3", action: onAdjustPlan)
                }
                if let onAskCoach {
                    Button("Ask Coach", systemImage: "bubble.left.and.bubble.right", action: onAskCoach)
                }
            } label: {
                Image(systemName: "ellipsis")
                    .carbideRowTitle()
                    .carbideTapTarget()
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("More workout actions")
            .accessibilityHint(overflowAccessibilityHint)
            .accessibilityIdentifier(FitLogA11yID.homeTodayOverflow)
        }
    }

    private var overflowAccessibilityHint: String {
        var actions = [detailLabel]
        if let skipTitle, onSkipToNext != nil, !isThisPlanActive, !isCompleted {
            actions.append(skipTitle)
        }
        if onAdjustPlan != nil, !isThisPlanActive, !isCompleted {
            actions.append("Adjust today's plan")
        }
        if onAskCoach != nil {
            actions.append("Ask Coach")
        }
        return actions.joined(separator: ", ")
    }

    private var compactDetailLink: some View {
        Button(action: onViewWorkoutDetail) {
            Label(detailLabel, systemImage: "list.bullet.rectangle")
                .font(.subheadline.weight(.medium))
        }
        .buttonStyle(.bordered)
    }
}

private struct HomeTodayStartTipModifier: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.firstRunTip(FirstRunStartWorkoutTip(), id: .startFirstWorkout)
        } else {
            content
        }
    }
}

private enum HomeCardioSheetFollowUp {
    case startOrBuild
    case startTemplate(CardioQuickAddTemplate)
}

