//
//  HomeView.swift
//  FitLog
//
//  Created by Anthony Cianfrocco on 2/24/26.
//

import SwiftUI
import Charts

struct HomeView: View {
    @EnvironmentObject var dayMonitor: CalendarDayMonitor
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var aiService: AIService
    @EnvironmentObject var userPreferences: UserPreferences
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @State private var showTrainingLimitations = false
    @Environment(\.openCurrentWorkoutSheet) private var openCurrentWorkoutSheet
    @Environment(\.openPullUpToExerciseLogIndex) private var openPullUpToExerciseLogIndex
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection

    @State private var readinessVM = ReadinessViewModel()
    @State private var readinessOverlayStore = ReadinessDailyPlanOverlayStore.shared
    @State private var showReadinessDetail = false
    @State private var showPaywall = false
    @State private var paywallTrigger: PremiumFeature?
    @State private var paywallAnalyticsSource: String?
    @State private var showDailyAdjust = false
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
    @State private var cachedWeekGlance: DataManager.WeekAtAGlance?
    @State private var cachedOutstandingMakeups: [DataManager.OutstandingMissedMakeup] = []
    @State private var cachedTodayCompletedRefs: Set<String> = []
    @State private var cachedTodayCompletedWorkoutName: String?
    @State private var cachedProgressSummary: HomeProgressSummary?
    @State private var cachedWeeklyRecap: DataManager.WeeklyRecapSummary?
    @State private var workoutSearchText = ""
    @State private var showNewExercise = false
    @State private var showStartWorkoutSheet = false
    @State private var startWorkoutFeedbackSerial = 0
    @State private var homeFirstPaintSkeleton = true
    @State private var homeBlockTransitionToast: String?
    @State private var homeBlockTransitionToastSerial = 0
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
        return "\(dayMonitor.currentDayKey)-\(dataVM.completedSessions.count)-\(cycleSig)-\(dataVM.trainingProgram.anchorDayKey)-\(dataVM.trainingProgram.cyclePhaseOffset)-\(overrideSig)-\(dataVM.trainingProgram.weekOverrides.count)-\(userPreferences.dismissedProgramAssignmentBanner)-\(userPreferences.dismissedCardioGetStartedBanner)-\(dynSig)"
    }

    private var homeGreetingFirstName: String? {
        HomeGreeting.firstName(from: authVM.userName)
    }

    private var homeNavigationTitle: String {
        HomeGreeting.navigationTitle(firstName: homeGreetingFirstName)
    }

    private var scheduledWorkoutForToday: Workout? {
        guard case .workout(let ref) = cachedTodayPlan else { return nil }
        return dataVM.userWorkouts.first(where: { $0.id == ref.libraryWorkoutId })
    }

    private var scheduledPlanRefForToday: WorkoutPlanRef? {
        guard case .workout(let ref) = cachedTodayPlan else { return nil }
        return ref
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

    private var recentQuickStartWorkouts: [Workout] {
        let ids = dataVM.recentCompletedLibraryWorkoutIds(limit: 4)
        return ids.compactMap { id in dataVM.userWorkouts.first(where: { $0.id == id }) }
    }

    private var recentWorkoutLastDoneDates: [UUID: Date] {
        Dictionary(uniqueKeysWithValues: dataVM.userWorkouts.map { workout in
            (workout.id, dataVM.lastCompletedDate(forLibraryWorkoutId: workout.id))
        }.compactMap { pair -> (UUID, Date)? in
            guard let date = pair.1 else { return nil }
            return (pair.0, date)
        })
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

    /// One last-cardio-duration line per cardio/hybrid library workout.
    private var lastCardioDurationLines: [UUID: String] {
        LastCardioDurationSummary.summaryLinesByWorkoutID(
            workouts: dataVM.userWorkouts,
            sessions: dataVM.completedSessions,
            library: dataVM.globalExercises
        )
    }

    private var lastCardioDurationA11yLabels: [UUID: String] {
        LastCardioDurationSummary.accessibilityLabelsByWorkoutID(
            workouts: dataVM.userWorkouts,
            sessions: dataVM.completedSessions,
            library: dataVM.globalExercises
        )
    }

    /// After the first saved workout, nudge toward a second template (Pull/Legs).
    private var shouldShowSecondWorkoutCallout: Bool {
        dataVM.userWorkouts.count == 1 && !isFirstRunHome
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
        workoutSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredWorkouts: [Workout] {
        guard !workoutSearchTrimmed.isEmpty else { return dataVM.userWorkouts }
        return dataVM.userWorkouts.filter {
            $0.name.localizedCaseInsensitiveContains(workoutSearchTrimmed)
        }
    }

    /// Beyond this count (with no search query), Home shows a short preview plus **All workouts**.
    private var homeWorkoutFullListThreshold: Int { 8 }
    private var homeWorkoutPreviewCount: Int { 6 }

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

    private var homeWorkoutsLibraryHeaderCaption: String? {
        HomeWorkoutsLibraryPresentation.headerCaption(
            workoutCount: dataVM.userWorkouts.count,
            showsPreviewOnly: homeShowsWorkoutPreviewOnly,
            previewCount: homeWorkoutPreviewCount,
            isSearching: !workoutSearchTrimmed.isEmpty
        )
    }

    private var homeShowsWorkoutPreviewOnly: Bool {
        dataVM.userWorkouts.count > homeWorkoutFullListThreshold && workoutSearchTrimmed.isEmpty
    }

    private var homePreviewWorkouts: [Workout] {
        Array(dataVM.userWorkouts.prefix(homeWorkoutPreviewCount))
    }

    private var homeDashboardListInsets: EdgeInsets {
        EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)
    }

    /// Title + caption share one header so iOS 26 sticky plain-list headers
    /// cannot pin on top of a section footer after the library rows scroll away.
    private var homeWorkoutsLibraryHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(HomeWorkoutsLibraryPresentation.title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            if let caption = homeWorkoutsLibraryHeaderCaption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .textCase(nil)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(FitlogPalette.canvas)
        .accessibilityElement(children: .combine)
    }

    private var programAssignmentBannerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Assign workouts to your week")
                .font(.headline)
            Text("You have saved workouts, but your Plan calendar needs a training lineup. Set how many days you train and order your sessions.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button("Open Program builder") {
                    if let tab = rootTabSelection {
                        tab.wrappedValue = .plan
                    }
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        NotificationCenter.default.post(name: .fitlogOpenProgramBuilder, object: nil)
                    }
                }
                .buttonStyle(.borderedProminent)
                Button("Dismiss") {
                    userPreferences.dismissedProgramAssignmentBanner = true
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
    }

    private var homeEmptyWorkoutsCallout: some View {
        VStack(spacing: 16) {
            Image(systemName: "rectangle.stack.badge.plus")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
                .symbolEffect(.bounce, value: homeFirstPaintSkeleton)
            Text("No workouts yet")
                .font(.title3.weight(.semibold))
            Text("Get training in three quick steps:")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 8) {
                emptyStepRow(number: 1, text: "Create a workout or pick a template")
                emptyStepRow(number: 2, text: "Add exercises from your library")
                emptyStepRow(number: 3, text: "Start training and log your sets")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            HStack(spacing: 12) {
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
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
    }

    private var homeSecondWorkoutCallout: some View {
        let named: String = {
            guard let name = dataVM.userWorkouts.first?.name.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else {
                return "this workout"
            }
            return name
        }()
        return VStack(alignment: .leading, spacing: 12) {
            Text("Add a second training day")
                .font(.headline)
            Text("A Pull or Legs template next to \(named) keeps you from stalling on one session.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("From template") {
                newWorkoutLaunchHint = .templatesFirst
                showNewWorkout = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(FitLogA11yID.addSecondTemplate)
            .accessibilityLabel("Add a workout from a template")
            .accessibilityHint("Opens workout templates so you can add Pull or Legs next to your first saved workout")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Add a second training day")
    }

    private func emptyStepRow(number: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor, in: Circle())
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private static let homeDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMM d"
        return f
    }()

    private func startPendingSpotlightIfNeeded() {
        NotificationCenter.default.post(name: .fitlogStartPendingSpotlight, object: nil)
    }

    private func refreshCachedHomeData() {
        cachedTodayPlan = dataVM.resolvedScheduleDay(for: Date(), calendar: .current)
        cachedOutstandingMakeups = dataVM.outstandingMissedMakeups(calendar: .current)
        cachedWeekGlance = dataVM.weekAtAGlance(referenceDate: Date(), calendar: .current)
        cachedProgressSummary = dataVM.homeProgressSummary(referenceDate: Date(), calendar: .current)
        cachedWeeklyRecap = dataVM.weeklyRecapSummary()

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
        if let session = dataVM.primaryCompletedSession(on: today, calendar: cal) {
            let name = session.workout.name.trimmingCharacters(in: .whitespacesAndNewlines)
            cachedTodayCompletedWorkoutName = name.isEmpty ? nil : name
        } else {
            cachedTodayCompletedWorkoutName = nil
        }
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

    private func connectAppleHealthFromHome() {
        Task {
            await readinessVM.connectAppleHealth(
                dataVM: dataVM,
                dayKey: dayMonitor.currentDayKey,
                userPreferences: userPreferences,
                activeWorkoutStart: currentVM.isInProgress ? currentVM.currentSession?.startTime : nil
            )
        }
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
    private var readinessDashboardCard: some View {
        ReadinessCardView(
            score: readinessVM.todayScore,
            isLoading: readinessVM.isLoading,
            healthConnectState: readinessVM.connectState,
            showPremiumTrendsCTA: !entitlementStore.isPremium && readinessVM.todayScore != nil,
            onTap: { showReadinessDetail = true },
            onConnectHealth: connectAppleHealthFromHome,
            onUnlockTrends: {
                paywallTrigger = .readinessTrends
                paywallAnalyticsSource = PaywallSource.homeReadiness.rawValue
                showPaywall = true
            }
        )
        .listRowInsets(homeDashboardListInsets)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    @ViewBuilder
    private var homePremiumTeaserCard: some View {
        HomePremiumCardView(
            onSeePremium: {
                paywallTrigger = .aiCoach
                paywallAnalyticsSource = PaywallSource.homeCard.rawValue
                showPaywall = true
            },
            onRemindLater: {
                userPreferences.snoozeHomePremiumCard()
            },
            onDismiss: {
                userPreferences.dismissedHomePremiumCard = true
            }
        )
        .listRowInsets(homeDashboardListInsets)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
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
                    onBuildProgram: { showSplitBuilder = true }
                )
                .listRowInsets(homeDashboardListInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }

    @ViewBuilder
    private var homeUrgentSection: some View {
        if !trainingLimitationsModel.dueForReview().isEmpty || currentVM.isInProgress {
            Section {
                if !trainingLimitationsModel.dueForReview().isEmpty {
                    LimitationReviewHomeSection()
                        .listRowInsets(homeDashboardListInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }

                if currentVM.isInProgress {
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
                        .spotlightAnchor(.todayPlan)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
        }
    }

    @ViewBuilder
    private var homeReadinessSection: some View {
        if !isFirstRunHome {
            Section {
                readinessDashboardCard
            }
        }
    }

    @ViewBuilder
    private var homeSecondarySection: some View {
        if !isFirstRunHome, !homeFirstPaintSkeleton {
            Section {
                if entitlementStore.hasResolvedEntitlements, shouldShowHomePremiumCard {
                    homePremiumTeaserCard
                }

                if let progress = cachedProgressSummary {
                    progressSummaryCard(progress)
                        .listRowInsets(homeDashboardListInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                if shouldShowCardioGetStartedCard {
                    cardioGetStartedCard
                        .listRowInsets(homeDashboardListInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                if !recentQuickStartWorkouts.isEmpty {
                    HomeRecentWorkoutsRow(
                        workouts: recentQuickStartWorkouts,
                        lastCompletedDates: recentWorkoutLastDoneDates,
                        onStart: startWorkoutFromLibrary
                    )
                    .listRowInsets(homeDashboardListInsets)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
        }
    }

    @ViewBuilder
    private var homeWeekInReviewSection: some View {
        if !isFirstRunHome,
           let recap = cachedWeeklyRecap,
           HomeWeekInReviewPolicy.shouldShow(sessionsThisWeek: recap.sessionsThisWeek) {
            Section {
                WeeklyInsightCard(
                    readinessTrendSummaries: readinessVM.todayScore.map { ["Today: \($0.score)/100 — \($0.band.displayTitle)"] } ?? [],
                    sessionsThisWeek: recap.sessionsThisWeek,
                    recapSubtitle: HomeWeekInReviewPolicy.collapsedSubtitle(
                        sessionsThisWeek: recap.sessionsThisWeek,
                        setsThisWeek: recap.setsThisWeek
                    ),
                    recapDetail: weekInReviewDetail(recap),
                    metWeeklyGoal: recap.metWeeklyGoal
                )
                .listRowInsets(homeDashboardListInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }

    private func weekInReviewDetail(_ recap: DataManager.WeeklyRecapSummary) -> String {
        var parts = [WeightStoreConversion.formatVolumeLbRep(recap.volumeThisWeekLbRep, unit: userPreferences.weightDisplayUnit)]
        if let fr = recap.volumeChangeFraction, recap.sessionsPriorWeek > 0 {
            let pct = Int((fr * 100).rounded())
            parts.append(
                pct >= 0
                    ? "Volume up about \(pct)% vs last week."
                    : "Volume down about \(-pct)% vs last week."
            )
        }
        return parts.joined(separator: " ")
    }

    @ViewBuilder
    private var homeProgramSections: some View {
        if shouldShowProgramAssignmentBanner, !isFirstRunHome {
            Section {
                programAssignmentBannerCard
                    .listRowInsets(homeDashboardListInsets)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
        }

        if !isFirstRunHome, dataVM.dynamicProgramState != nil || homeProgramSetupPrompt == .buildProgram {
            Section {
                if let dyn = dataVM.dynamicProgramState {
                    HomeProgramSummaryCard(
                        state: dyn,
                        onOpenDetail: { showActiveProgramDetail = true },
                        onBuildNew: { showSplitBuilder = true },
                        onOpenWorkout: { todayPlanDetailRoute = .plannedWorkout($0) },
                        onStartWorkout: { startWorkoutFromTodayPlan($0) }
                    )
                    .listRowInsets(homeDashboardListInsets)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .spotlightAnchor(.programCard)
                } else {
                    HomeBuildProgramCard { showSplitBuilder = true }
                        .listRowInsets(homeDashboardListInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .spotlightAnchor(.programCard)
                }
            } header: {
                Text("Program")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .textCase(nil)
            } footer: {
                Text("Uses your goals, schedule, and exercise library—then updates Plan.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private var homeWorkoutsLibrarySection: some View {
        if !isFirstRunHome {
            let weightLines = lastWorkingWeightLines
            let cardioLines = lastCardioDurationLines
            let cardioA11y = lastCardioDurationA11yLabels
            Section {
                if dataVM.userWorkouts.isEmpty {
                    homeEmptyWorkoutsCallout
                        .listRowInsets(homeDashboardListInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else if homeShowsWorkoutPreviewOnly {
                    ForEach(homePreviewWorkouts) { workout in
                        HomeWorkoutListRow(
                            workout: workout,
                            lastWorkingWeightLine: weightLines[workout.id],
                            lastCardioDurationLine: cardioLines[workout.id],
                            lastCardioDurationA11yLabel: cardioA11y[workout.id],
                            workoutToRename: $workoutToRename,
                            renameText: $renameText,
                            onStartLibrary: startWorkoutFromLibrary
                        )
                    }
                    NavigationLink {
                        HomeWorkoutLibraryView()
                            .environment(dataVM)
                            .environment(currentVM)
                            .environmentObject(aiService)
                            .environmentObject(userPreferences)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "rectangle.stack")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("All workouts")
                                    .font(.headline)
                                Text("\(dataVM.userWorkouts.count) saved · search, reorder, and edit")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                } else if workoutSearchTrimmed.isEmpty {
                    ForEach(dataVM.userWorkouts) { workout in
                        HomeWorkoutListRow(
                            workout: workout,
                            lastWorkingWeightLine: weightLines[workout.id],
                            lastCardioDurationLine: cardioLines[workout.id],
                            lastCardioDurationA11yLabel: cardioA11y[workout.id],
                            workoutToRename: $workoutToRename,
                            renameText: $renameText,
                            onStartLibrary: startWorkoutFromLibrary
                        )
                    }
                    .onMove(perform: dataVM.moveWorkout)
                    if shouldShowSecondWorkoutCallout {
                        homeSecondWorkoutCallout
                            .listRowInsets(homeDashboardListInsets)
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                } else {
                    ForEach(filteredWorkouts) { workout in
                        HomeWorkoutListRow(
                            workout: workout,
                            lastWorkingWeightLine: weightLines[workout.id],
                            lastCardioDurationLine: cardioLines[workout.id],
                            lastCardioDurationA11yLabel: cardioA11y[workout.id],
                            workoutToRename: $workoutToRename,
                            renameText: $renameText,
                            onStartLibrary: startWorkoutFromLibrary
                        )
                    }
                }
            } header: {
                homeWorkoutsLibraryHeader
            }
            .spotlightAnchor(.workoutsList)
        }
    }

    var body: some View {
        NavigationStack {
            homeStackWithPresentation
        }
        .onReceive(NotificationCenter.default.publisher(for: .fitlogOpenReadinessDetail)) { _ in
            showReadinessDetail = true
        }
    }

    /// List + chrome only — split from sheets so the type checker can finish.
    private var homeRootList: some View {
            List {
                if let homeBlockTransitionToast {
                    Section {
                        Text(homeBlockTransitionToast)
                            .font(.caption)
                            .foregroundStyle(.primary)
                            .padding(10)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.15)))
                            .accessibilityLabel(homeBlockTransitionToast)
                    }
                    .listRowInsets(homeDashboardListInsets)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
                }
                homeUrgentSection
                homeFirstRunSection
                homeTodaySection
                homeWorkoutsLibrarySection
                homeReadinessSection
                homeProgramSections
                homeSecondarySection
                homeWeekInReviewSection
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(FitlogPalette.canvas)
            .listSectionSpacing(12)
            .animation(.easeInOut(duration: 0.28), value: homeFirstPaintSkeleton)
            .workoutBottomScrollClearance()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !currentVM.isInProgress {
                    HomeStartWorkoutFAB(isWorkoutActive: currentVM.isInProgress) {
                        showStartWorkoutSheet = true
                    }
                    .spotlightAnchor(.startWorkoutFAB)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                    .background(FitlogPalette.canvas.opacity(0.94))
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(FitlogPalette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .modifier(HomeWorkoutSearchModifier(
                isEnabled: !isFirstRunHome && !homeShowsWorkoutPreviewOnly,
                text: $workoutSearchText,
                prompt: "Search workouts"
            ))
            .task(id: dayMonitor.currentDayKey) {
                await refreshReadinessForCurrentDay()
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogWorkoutCompleted)) { _ in
                Task { await refreshReadinessForCurrentDay() }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    CarbideWordmark()
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                        .disabled(
                            isFirstRunHome
                                || !workoutSearchTrimmed.isEmpty
                                || homeShowsWorkoutPreviewOnly
                                || dataVM.userWorkouts.isEmpty
                        )
                        .opacity(isFirstRunHome ? 0 : 1)
                        .accessibilityHidden(isFirstRunHome)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if PremiumUpgradeEntry.showsPersistentUpgrade(
                        isPremium: entitlementStore.isPremium,
                        entitlementsResolved: entitlementStore.hasResolvedEntitlements
                    ) {
                        PremiumUpgradeHeaderButton {
                            paywallTrigger = nil
                            paywallAnalyticsSource = PaywallSource.homeHeader.rawValue
                            showPaywall = true
                        }
                    }
                    Menu {
                        Button("New workout", systemImage: "plus.rectangle.on.folder") {
                            newWorkoutLaunchHint = nil
                            showNewWorkout = true
                        }
                        Button("Build program", systemImage: "rectangle.stack.badge.plus") {
                            showSplitBuilder = true
                        }
                        Button("New exercise", systemImage: "dumbbell") {
                            showNewExercise = true
                        }
                    } label: {
                        Label("Add", systemImage: "plus.circle")
                    }
                    .accessibilityLabel("Add")
                    .accessibilityHint("New workout, program, or exercise")
                }
            }
    }

    private var homeStackWithSheets: some View {
        homeRootList
            .sheet(isPresented: $showMissedDayRescheduleSheet) {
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
            .sensoryFeedback(.success, trigger: missedDayRescheduleFeedbackSerial)
            .sheet(isPresented: $showStartWorkoutSheet) {
                HomeStartWorkoutSheet(
                    todayPlan: cachedTodayPlan,
                    scheduledWorkout: scheduledWorkoutForToday,
                    recentWorkouts: recentQuickStartWorkouts,
                    lastCompletedDates: recentWorkoutLastDoneDates,
                    onStartScheduled: {
                        if let workout = scheduledWorkoutForToday {
                            startWorkoutFromTodayPlan(workout)
                        }
                    },
                    onStartLibrary: startWorkoutFromLibrary,
                    onNewWorkout: {
                        newWorkoutLaunchHint = nil
                        showNewWorkout = true
                    },
                    onNewFromTemplate: {
                        newWorkoutLaunchHint = .templatesFirst
                        showNewWorkout = true
                    }
                )
                .environment(dataVM)
            }
            .sheet(isPresented: $showNewWorkout, onDismiss: {
                newWorkoutLaunchHint = nil
                startPendingSpotlightIfNeeded()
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
            .onReceive(NotificationCenter.default.publisher(for: .fitlogPresentSplitBuilder)) { _ in
                showSplitBuilder = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogDynamicProgramBlockChanged)) { note in
                let name = (note.userInfo?["newBlockName"] as? String) ?? "Next block"
                let idx = (note.userInfo?["newBlockIndex"] as? Int) ?? 0
                let total = (note.userInfo?["blockCount"] as? Int) ?? 0
                homeBlockTransitionToastSerial += 1
                let serial = homeBlockTransitionToastSerial
                withAnimation(.easeInOut(duration: 0.25)) {
                    homeBlockTransitionToast = total > 0 ? "Now in block \(idx) of \(total): \(name)" : "New training phase: \(name)"
                }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    if serial == homeBlockTransitionToastSerial {
                        withAnimation(.easeOut(duration: 0.2)) {
                            homeBlockTransitionToast = nil
                        }
                    }
                }
            }
            .sheet(isPresented: $showSplitBuilder, onDismiss: startPendingSpotlightIfNeeded) {
                SplitBuilderView()
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
            }
            .sheet(isPresented: $showActiveProgramDetail) {
                ActiveProgramDetailView()
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(
                    triggerFeature: paywallTrigger,
                    analyticsSource: paywallAnalyticsSource
                )
                .environment(entitlementStore)
            }
            .sheet(isPresented: $showDailyAdjust, onDismiss: {
                guard let item = pendingLimitationSwap else { return }
                pendingLimitationSwap = nil
                openLimitationSwap(for: item)
            }) {
                DailyAdjustSheet(
                    readinessScore: readinessVM.todayScore,
                    readinessInputs: readinessVM.latestInputs,
                    completedSessionCount: dataVM.completedSessions.count,
                    plannedWorkout: scheduledWorkoutForToday,
                    onConnectAppleHealth: connectAppleHealthFromHome,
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
            }
            .sheet(isPresented: $showTrainingLimitations) {
                NavigationStack {
                    TrainingLimitationsView(exerciseLibrary: dataVM.globalExercises)
                }
                .environment(trainingLimitationsModel)
                .environment(dataVM)
            }
            .sheet(isPresented: $showNewExercise) {
                NewExerciseSheet()
                    .environment(dataVM)
                    .environmentObject(aiService)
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
            }
            .navigationDestination(isPresented: $showReadinessDetail) {
                ReadinessDetailView(viewModel: readinessVM, dayKey: dayMonitor.currentDayKey)
            }
            .task {
                try? await Task.sleep(nanoseconds: 280_000_000)
                withAnimation(.easeInOut(duration: 0.3)) {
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

    private var cardioGetStartedCard: some View {
        let hasCardioLibrary = dataVM.hasCardioWorkoutInLibrary()
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Spacer(minLength: 0)
                Button("Don't show again") {
                    userPreferences.dismissedCardioGetStartedBanner = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHint("Hides the cardio get-started card on Home")
            }

            CardioEmptyStateView(
                title: hasCardioLibrary
                    ? "Log your first cardio session"
                    : "Build your first cardio workout",
                message: "Use interval or steady-state templates, then track time and distance while you train.",
                primaryTitle: hasCardioLibrary ? "Start cardio workout" : "Build cardio workout",
                primaryAccessibilityHint: hasCardioLibrary
                    ? "Starts your saved cardio workout"
                    : "Opens the cardio workout builder",
                onPrimary: {
                    if hasCardioLibrary,
                       let workout = dataVM.userWorkouts.first(where: { $0.workoutKind == .cardio || $0.workoutKind == .hybrid }) {
                        startWorkoutFromLibrary(workout)
                    } else {
                        newWorkoutLaunchHint = .cardioFirst
                        showNewWorkout = true
                    }
                },
                secondaryTitle: nil,
                onSecondary: nil
            )

            if !currentVM.isInProgress {
                Text("Quick cardio")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(CardioQuickAddTemplate.all) { template in
                            Button {
                                startInstantCardio(template)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Image(systemName: template.systemImage)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(FitlogPalette.chartSecondary)
                                    Text(template.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(template.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(width: 132, alignment: .leading)
                                .padding(12)
                                .background(FitlogPalette.chartSecondary.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(template.name), \(template.subtitle)")
                            .accessibilityHint("Starts a cardio session immediately with this template.")
                        }
                    }
                }
            }
        }
        .homeCardTier(.tertiary)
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

    private func progressSummaryCard(_ summary: HomeProgressSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Progress", systemImage: "chart.line.uptrend.xyaxis")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let tab = rootTabSelection {
                    Button("See stats") { tab.wrappedValue = .history }
                        .font(.caption.weight(.semibold))
                        .accessibilityHint("Opens the History tab for more analytics")
                }
            }

            HStack(spacing: 10) {
                homeStatTile(
                    title: "Strength",
                    value: "\(summary.strengthScore.score)",
                    systemImage: "bolt.fill",
                    accent: strengthDeltaColor(summary.strengthScore),
                    subtitle: strengthScoreDeltaLine(summary.strengthScore)
                )
                homeStatTile(
                    title: "PRs (week)",
                    value: "\(summary.weeklyPRCount)",
                    systemImage: "trophy.fill",
                    accent: summary.weeklyPRCount > 0 ? FitlogPalette.highlight : .secondary,
                    subtitle: summary.weeklyPRCount == 0 ? "Keep pushing" : "New records"
                )
                homeStatTile(
                    title: "Streak",
                    value: "\(summary.dayStreak)d",
                    systemImage: "flame.fill",
                    accent: summary.dayStreak > 0 ? FitlogPalette.highlight : .secondary,
                    subtitle: summary.weekStreak > 0 ? "\(summary.weekStreak)w consistency" : "Build momentum"
                )
            }

            if summary.weeklyCardioMinutes > 0 || summary.cardioDistanceKm > 0.01 {
                homeStatTile(
                    title: "Cardio",
                    value: "\(summary.weeklyCardioMinutes)m",
                    systemImage: "figure.run",
                    accent: FitlogPalette.chartSecondary,
                    subtitle: summary.cardioDistanceKm >= 0.1
                        ? String(format: "%.1f km this week", summary.cardioDistanceKm)
                        : "\(summary.cardioStreakDays)d cardio streak"
                )
            }

            strengthTrendSparkline(summary.strengthScore.trend)

            if let unlocked = summary.latestUnlockedMilestone {
                HStack(spacing: 8) {
                    Image(systemName: "rosette")
                        .font(.title3)
                        .foregroundStyle(.yellow)
                        .symbolEffect(.bounce, value: unlocked.label)
                    Text("Latest: \(unlocked.label)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            } else if let next = summary.nextMilestone {
                HStack(spacing: 8) {
                    Image(systemName: "flag.checkered")
                        .foregroundStyle(.blue)
                    Text("Next: \(next.label)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .homeCardTier(.secondary)
        .sensoryFeedback(.success, trigger: summary.latestUnlockedMilestone?.label)
    }

    private func homeStatTile(title: String, value: String, systemImage: String, accent: Color, subtitle: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
            Text(value)
                .font(.headline.weight(.semibold))
                .minimumScaleFactor(0.8)
                .lineLimit(1)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value), \(subtitle)")
    }

    private func strengthDeltaColor(_ summary: StrengthScoreSummary) -> Color {
        guard let delta = summary.delta else { return FitlogPalette.chartPrimary }
        if delta > 0 { return FitlogPalette.success }
        if delta < 0 { return FitlogPalette.caution }
        return .secondary
    }

    private func strengthScoreDeltaLine(_ summary: StrengthScoreSummary) -> String {
        guard let delta = summary.delta else { return "No prior period" }
        if delta == 0 { return "Flat vs prior" }
        return delta > 0 ? "+\(delta) vs prior" : "\(delta) vs prior"
    }

    @ViewBuilder
    private func strengthTrendSparkline(_ trend: [StrengthScorePoint]) -> some View {
        let hasAny = trend.contains { $0.score > 0 }
        if hasAny {
            VStack(alignment: .leading, spacing: 6) {
                Text("8-week strength trend")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Chart(trend) { pt in
                    AreaMark(
                        x: .value("Week", pt.weekStart),
                        y: .value("Score", pt.score)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [FitlogPalette.chartPrimary.opacity(0.35), FitlogPalette.chartPrimary.opacity(0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Week", pt.weekStart),
                        y: .value("Score", pt.score)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(FitlogPalette.chartPrimary)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .frame(height: 88)
            }
            .padding(.top, 4)
        }
    }

    private var todayDashboardBlock: some View {
        let plan = cachedTodayPlan
        let scheduledName = scheduledWorkoutForToday?.name
        let catchUpMakeup = cachedOutstandingMakeups.first(where: shouldShowCatchUpMakeupCard)
        let hasCatchUpMakeup = catchUpMakeup != nil
        let todaySubtitle = HomeGreeting.contextualSubtitle(
            plan: plan,
            weekGlance: cachedWeekGlance,
            scheduledWorkoutName: scheduledName,
            hasCatchUpMakeup: hasCatchUpMakeup,
            trainedTodayWorkoutName: cachedTodayCompletedWorkoutName
        )
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Today's Workout")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .accessibilityAddTraits(.isHeader)
                Text(homeNavigationTitle == AppBrand.name ? "Today" : homeNavigationTitle)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(FitlogPalette.primaryText)
                Text(Self.homeDateFormatter.string(from: Date()))
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(FitlogPalette.secondaryText)
                if !todaySubtitle.isEmpty {
                    Text(todaySubtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            switch plan {
            case .rest:
                Text("Rest day")
                    .font(.title3.weight(.semibold))
                Text(HomeGreeting.restDayDetail(trainedTodayWorkoutName: cachedTodayCompletedWorkoutName))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .unscheduled:
                if HomeGreeting.showsUnscheduledEmptyHeading(
                    plan: plan,
                    hasCatchUpMakeup: hasCatchUpMakeup,
                    trainedTodayWorkoutName: cachedTodayCompletedWorkoutName
                ) {
                    if let trained = cachedTodayCompletedWorkoutName {
                        Text(HomeGreeting.unscheduledEmptyHeading(trainedToday: true))
                            .font(.title3.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier(FitLogA11yID.homeAlreadyTrained)
                        Text(HomeGreeting.unscheduledEmptyDetail(trainedTodayWorkoutName: trained))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(HomeGreeting.unscheduledEmptyHeading())
                            .font(.title3.weight(.semibold))
                        Text(HomeGreeting.unscheduledEmptyDetail())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            case .workout(let ref):
                let id = ref.libraryWorkoutId
                if let workout = dataVM.userWorkouts.first(where: { $0.id == id }) {
                    let sessionWorkout = workout.hasFlexibleSlots ? dataVM.sessionInstance(from: workout) : workout
                    let thisPlanActive = currentVM.isActiveSessionMatching(workout: sessionWorkout, planRef: ref)
                    let duration = WorkoutDurationEstimate.make(workout: workout, library: dataVM.globalExercises).summary
                    let durationSuffix = duration.isEmpty ? "" : " · \(duration)"
                    let subtitle = "\(workout.listDetailSubtitle)\(durationSuffix) · from your plan"
                    let skip = dataVM.rotationSkipPreview()
                    let readinessBanner = todayReadinessBanner(for: workout)
                    TodayWorkoutCard(
                        title: workout.name,
                        subtitle: subtitle,
                        isCompleted: isPlannedWorkoutCompletedToday(plan: ref),
                        isThisPlanActive: thisPlanActive,
                        isAnotherWorkoutActive: currentVM.isInProgress && !thisPlanActive,
                        onStartPlanWorkout: { startWorkoutFromTodayPlan(workout) },
                        onResumeCompletedToday: { resumeTodayPlanFromLastCompletedSession(workout) },
                        openActiveWorkout: { openCurrentWorkoutSheet?() },
                        onViewWorkoutDetail: { todayPlanDetailRoute = .plannedWorkout(id) },
                        detailLabel: "View workout",
                        skipTitle: skip.map { "Skip to \($0.nextName)" },
                        onSkipToNext: skip == nil ? nil : { showSkipRotationConfirm = true },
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
                        Button("Skip to \(skip?.nextName ?? "the next workout")", role: .destructive) {
                            dataVM.skipPlannedWorkoutAndAdvanceRotation()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        if let skip {
                            Text("\(skip.currentName) comes out of today's plan. \(skip.nextName) becomes today's workout, and the rest of your rotation moves up with it.")
                        }
                    }
                    Button {
                        showDailyAdjust = true
                    } label: {
                        Label("Adjust today’s plan", systemImage: "slider.horizontal.3")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .accessibilityHint("Opens readiness-aware coaching to adjust today’s workout")
                } else {
                    missingItemMessage("Missing workout", detail: "Your plan references a workout that isn’t in your library. Update the split in the Plan tab.")
                }
            }

            if let makeup = catchUpMakeup {
                catchUpMakeupCard(makeup)
            }

            homeRecoveryGuardrailNotice
            homeMissedDayRescheduleChrome

            if let glance = cachedWeekGlance {
                Divider()
                    .padding(.vertical, 2)
                HomeWeekStripView(
                    glance: glance,
                    streakDays: cachedProgressSummary?.dayStreak ?? 0
                )
            }
        }
        .homeCardTier(.primary)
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
            showsConnectHealth: adjustment.dataBasis == .trainingLoadOnly || adjustment.dataBasis == .none,
            onConnectHealth: connectAppleHealthFromHome,
            onUseAdjusted: { readinessOverlayStore.accept(adjustment, dayKey: dayKey) },
            onUsePlanned: { readinessOverlayStore.revert(dayKey: dayKey) }
        )
    }

    private func shouldShowCatchUpMakeupCard(_ makeup: DataManager.OutstandingMissedMakeup) -> Bool {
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

    private func catchUpMakeupCard(_ makeup: DataManager.OutstandingMissedMakeup) -> some View {
        let workout = makeup.workout
        let ref = makeup.planRef
        let sessionWorkout = workout.hasFlexibleSlots ? dataVM.sessionInstance(from: workout) : workout
        let thisPlanActive = currentVM.isActiveSessionMatching(workout: sessionWorkout, planRef: ref)
        let missedDateLabel = Self.homeDateFormatter.string(from: makeup.missedDate)
        let subtitle = "\(workout.listDetailSubtitle) · missed \(missedDateLabel)"
        return TodayWorkoutCard(
            title: workout.name,
            subtitle: subtitle,
            isCompleted: false,
            isThisPlanActive: thisPlanActive,
            isAnotherWorkoutActive: currentVM.isInProgress && !thisPlanActive,
            onStartPlanWorkout: { startWorkoutFromTodayPlan(workout) },
            onResumeCompletedToday: {},
            openActiveWorkout: { openCurrentWorkoutSheet?() },
            onViewWorkoutDetail: { todayPlanDetailRoute = .plannedWorkout(workout.id) },
            detailLabel: "View workout",
            showsCatchUpBadge: true
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Catch up on missed workout \(workout.name) from \(missedDateLabel)")
        .accessibilityHint("Starts the planned workout you missed so your program order stays on track.")
    }

    @ViewBuilder
    private func missingItemMessage(_ title: String, detail: String) -> some View {
        Text(title)
            .font(.title3.weight(.semibold))
        Text(detail)
            .font(.caption)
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

    @ViewBuilder
    private var homeRecoveryGuardrailNotice: some View {
        let presentation = homeRecoveryNoticePresentation
        if presentation.isVisible {
            MuscleRecoveryGuardrailNoticeView(presentation: presentation) {
                applyHomeRecoverySwap(presentation)
            }
        }
    }

    @ViewBuilder
    private var homeMissedDayRescheduleChrome: some View {
        let undoVisible = homeMissedDayUndoIsVisible
        let undo = MissedDayReschedulePresentation.undoBanner(hasUndoToken: undoVisible)
        if undo.isVisible {
            MissedDayRescheduleUndoBanner(presentation: undo, onUndo: undoHomeMissedDayReschedule)
        }
        let evaluation = homeMissedDayEvaluation
        let prompt = MissedDayReschedulePresentation.prompt(
            missedDays: evaluation.missed,
            recommended: evaluation.recommended
        )
        MissedDayReschedulePromptView(presentation: prompt) {
            showMissedDayRescheduleSheet = true
        }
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
    /// Precomputed `Last: 45 min` line for cardio/hybrid rows.
    var lastCardioDurationLine: String? = nil
    /// VoiceOver copy for `lastCardioDurationLine` (`Last duration 45 minutes`).
    var lastCardioDurationA11yLabel: String? = nil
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
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(workout.workoutKind.homeAccentColor.opacity(0.14))
                            .frame(width: 40, height: 40)
                        Image(systemName: workout.workoutKind.homeSystemImage)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(workout.workoutKind.homeAccentColor)
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(workout.name)
                            .font(.body.weight(.semibold))
                        if exerciseCount > 0 {
                            Text(durationSummary.isEmpty
                                 ? "\(exerciseCount) exercises"
                                 : "\(exerciseCount) exercises · \(durationSummary)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(workout.listDetailSubtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let lastWorkingWeightLine {
                            Text(lastWorkingWeightLine)
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .accessibilityLabel(
                                    lastWorkingWeightLine
                                        .replacingOccurrences(of: "×", with: " by ")
                                        .replacingOccurrences(of: "·", with: ",")
                                )
                        }
                        if let lastCardioDurationLine {
                            Text(lastCardioDurationLine)
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .accessibilityLabel(lastCardioDurationA11yLabel ?? lastCardioDurationLine)
                        }
                    }
                    Spacer(minLength: 8)
                    Text(lastDoneText)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(workout.workoutKind.homeAccentColor)
                        .frame(width: 3)
                        .padding(.vertical, 4)
                }
            }
        }
        .accessibilityIdentifier("fitlog.libraryWorkout.\(workout.name)")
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

    private var lastCardioDurationLines: [UUID: String] {
        LastCardioDurationSummary.summaryLinesByWorkoutID(
            workouts: dataVM.userWorkouts,
            sessions: dataVM.completedSessions,
            library: dataVM.globalExercises
        )
    }

    private var lastCardioDurationA11yLabels: [UUID: String] {
        LastCardioDurationSummary.accessibilityLabelsByWorkoutID(
            workouts: dataVM.userWorkouts,
            sessions: dataVM.completedSessions,
            library: dataVM.globalExercises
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
        let cardioLines = lastCardioDurationLines
        let cardioA11y = lastCardioDurationA11yLabels
        List {
            ForEach(displayedWorkouts) { workout in
                HomeWorkoutListRow(
                    workout: workout,
                    lastWorkingWeightLine: weightLines[workout.id],
                    lastCardioDurationLine: cardioLines[workout.id],
                    lastCardioDurationA11yLabel: cardioA11y[workout.id],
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
        .listStyle(.plain)
        .navigationTitle("Workouts")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $workoutSearchText, prompt: "Search workouts")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
                    .disabled(!searchTrimmed.isEmpty)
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
    var onConnectHealth: () -> Void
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
    var readinessBanner: TodayReadinessBanner? = nil
    var showsCatchUpBadge: Bool = false
    var flaggedPlannedExercises: [FlaggedPlannedExercise] = []
    var onSwapFlaggedExercise: ((FlaggedPlannedExercise) -> Void)? = nil
    var canSwapFlaggedExercise: ((FlaggedPlannedExercise) -> Bool)? = nil
    var unavailableSwapMessage: (FlaggedPlannedExercise) -> String = { _ in "Start this workout to swap" }
    var onManageLimitations: (() -> Void)? = nil

    @State private var whyExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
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
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            limitationFlagsBlock
            readinessAdjustmentBlock

            if isThisPlanActive {
                Label("In progress", systemImage: "figure.run")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.success)
                Text("Continue from the bar below or open the full workout.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                primaryDetailRow(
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
                primaryDetailRow(
                    primaryTitle: "Start workout",
                    primarySystemImage: "play.fill",
                    primaryTint: Color.accentColor,
                    primaryHint: "Saves the active workout to history, then starts this plan",
                    primaryAction: onStartPlanWorkout
                )
            } else if isCompleted {
                Label("Done today", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.success)
                Text("Pick up where you left off—including logged sets—or start fresh below.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                primaryDetailRow(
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
                primaryDetailRow(
                    primaryTitle: "Start workout",
                    primarySystemImage: "play.fill",
                    primaryTint: Color.accentColor,
                    primaryHint: "Starts today’s planned workout",
                    primaryAction: onStartPlanWorkout
                )
            }

            if !isThisPlanActive, !isCompleted, let skipTitle, let onSkipToNext {
                Button(action: onSkipToNext) {
                    Text(skipTitle)
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(skipTitle)
                .accessibilityHint("Skips this planned workout and makes the next one in your rotation today's workout")
            }
        }
    }

    private var catchUpBadge: some View {
        Label("Catch up", systemImage: "arrow.uturn.backward.circle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(FitlogPalette.caution)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var limitationFlagsBlock: some View {
        if !flaggedPlannedExercises.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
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
    }

    @ViewBuilder
    private var readinessAdjustmentBlock: some View {
        if let banner = readinessBanner {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    whyExpanded.toggle()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        if banner.adjustment.mode != .insufficientData {
                            Text("Adjusted for readiness")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.accentColor.opacity(0.14), in: Capsule())
                        }
                        Text(banner.line)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(whyExpanded ? "Adjusted for readiness. \(banner.line)" : banner.accessibilitySummary)
                .accessibilityHint("Shows why today is adjusted")

                if whyExpanded {
                    ReadinessDailyPlanSection(
                        adjustment: banner.adjustment,
                        plannedExercises: banner.plannedExercises,
                        overlayActive: banner.overlay != nil,
                        showsHeadline: false,
                        showsConnectHealth: banner.showsConnectHealth,
                        onConnectHealth: banner.onConnectHealth,
                        onUseAdjustedTargets: banner.onUseAdjusted,
                        onUsePlannedTargets: banner.onUsePlanned
                    )
                }
            }
            .sensoryFeedback(.selection, trigger: whyExpanded)
        }
    }

    @ViewBuilder
    private func primaryDetailRow(
        primaryTitle: String,
        primarySystemImage: String,
        primaryTint: Color,
        primaryHint: String,
        primaryAction: @escaping () -> Void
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

            Button(action: onViewWorkoutDetail) {
                Image(systemName: "list.bullet.rectangle")
                    .font(.body.weight(.medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .accessibilityLabel(detailLabel)
            .accessibilityHint("Shows exercises and details for this workout")
        }
    }

    private var compactDetailLink: some View {
        Button(action: onViewWorkoutDetail) {
            Label(detailLabel, systemImage: "list.bullet.rectangle")
                .font(.subheadline.weight(.medium))
        }
        .buttonStyle(.bordered)
    }
}

/// Applies `.searchable` only when enabled (SwiftUI has no built-in conditional searchable).
private struct HomeWorkoutSearchModifier: ViewModifier {
    let isEnabled: Bool
    @Binding var text: String
    let prompt: String

    func body(content: Content) -> some View {
        if isEnabled {
            content.searchable(text: $text, prompt: prompt)
        } else {
            content
        }
    }
}
