//
//  PlanCalendarView.swift
//  FitLog
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Haptics

private enum FitlogHaptics {
    static func lightImpact() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func mediumImpact() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}

// MARK: - Calendar grid

struct PlanCalendarView: View {
    @EnvironmentObject var dayMonitor: CalendarDayMonitor
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var aiService: AIService
    @EnvironmentObject var userPreferences: UserPreferences
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.firstRunGuidance) private var firstRunGuidance

    @State private var planSegmentState = PlanTabSegmentState.initial
    @State private var visibleMonth: Date = Date()
    @State private var weekStripWeekOffset: Int = 0
    @State private var daySheetDate: Date?
    @State private var weekEditAnchor: Date?
    @State private var showProgramBuilder = false
    @State private var showSplitBuilder = false
    @State private var pendingSplitPresetId: UUID?
    @State private var presentBuilderAfterLineupDismiss = false
    @State private var showActiveProgramDetail = false
    @State private var showPremiumPaywall = false
    @State private var showCalendarTips = false
    @State private var resolvedDayCache: [String: ResolvedScheduleDay] = [:]
    @State private var pendingWorkoutReplace: PendingWorkoutReplace?
    @State private var blockTransitionToast: String?
    @State private var blockTransitionToastSerial = 0
    @State private var showMissedDayRescheduleSheet = false
    @State private var missedDayRescheduleUndo: MissedDayRescheduleSessionUndo?
    @State private var missedDayRescheduleFeedbackSerial = 0
    @State private var dragRescheduleUndo: PlanDragRescheduleUndo?
    @State private var dragRescheduleFeedbackSerial = 0
    @State private var editingTemplateWorkoutId: UUID?
    @State private var routineImportCoordinator = RoutineSharingImportCoordinator()
    @State private var showRoutineFileImporter = false
    @State private var showRoutinePasteLink = false
    @State private var showRoutineImportPreview = false
    @State private var routineImportError: String?
    @State private var routineShareProgramURL: URL?
    @State private var routineShareProgramLink: String?

    private var calendar: Calendar { .current }

    private var showsTodayJumpButton: Bool {
        PlanTodayButtonPresentation.isVisible(
            segment: planSegmentState.segment,
            weekStripWeekOffset: weekStripWeekOffset,
            isMonthDrawerExpanded: planSegmentState.isMonthDrawerExpanded,
            visibleMonth: visibleMonth,
            today: Date(),
            calendar: calendar
        )
    }

    /// Drives `.task` refresh for day rollover and session count; full program edits use `onChange(of: trainingProgram)` because count-based keys miss reorder / swap-with-same-length / override body changes.
    private var calendarRefreshKey: String {
        let p = dataVM.trainingProgram
        let cycleSig = p.cycleEntries.map(\.cacheKey).joined(separator: ",")
        let weekdaysSig = p.preferredWeekdays.map(String.init).joined(separator: ",")
        let skipSig = p.skippedCycleTrainingDayKeys.joined(separator: ",")
        let dynSig: String = {
            guard let d = dataVM.dynamicProgramState else { return "dyn:none" }
            let shiftSig = d.blockShiftDays.map { "\($0.key.uuidString):\($0.value)" }.sorted().joined(separator: ",")
            return "dyn:\(d.program.id.uuidString)-\(Int(d.anchorDate.timeIntervalSince1970))-\(d.materializedTemplateWorkoutIds.count)-\(d.program.blocks.count)-\(d.busyDayKeys.count)-\(d.missedSessionDayKeys.count)-\(shiftSig)-\(d.rotationPhaseOffset)"
        }()
        return "\(dayMonitor.currentDayKey)-\(cycleSig)-\(p.sessionsPerWeek)-\(weekdaysSig)-\(p.anchorDayKey)-\(p.cyclePhaseOffset)-\(skipSig)-\(p.dayOverrides.count)-\(p.weekOverrides.count)-\(p.frozenCalendarDays.count)-\(dataVM.completedSessions.count)-\(dynSig)"
    }

    private func rebuildResolvedDayCache() {
        var dates: [Date] = weekStripDays + currentCalendarWeekDays
        for day in daysInMonthGrid(for: visibleMonth) {
            if let d = day { dates.append(d) }
        }
        var cache: [String: ResolvedScheduleDay] = [:]
        for d in dates {
            let key = TrainingProgramState.dayKey(for: d, calendar: calendar)
            cache[key] = dataVM.resolvedScheduleDay(for: d, calendar: calendar)
        }
        resolvedDayCache = cache
    }

    private func cachedResolve(date: Date) -> ResolvedScheduleDay {
        let key = TrainingProgramState.dayKey(for: date, calendar: calendar)
        return resolvedDayCache[key] ?? dataVM.resolvedScheduleDay(for: date, calendar: calendar)
    }

    private var orderedShortWeekdays: [String] {
        let symbols = calendar.shortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...]) + Array(symbols[..<first])
    }

    var body: some View {
        NavigationStack {
            planCalendarSheets
        }
    }

    private var planCalendarScroll: some View {
        ScrollView {
            VStack(spacing: 0) {
                PlanSegmentPickerView(segment: planSegmentBinding)
                if planSegmentState.showsSchedule {
                    scheduleSegmentContent
                } else {
                    programsSegmentContent
                }
            }
        }
        .refreshable {
            await MainActor.run {
                dataVM.reconcileSkippedCycleTrainingDays()
                rebuildResolvedDayCache()
                dataVM.publishWidgetSnapshot()
            }
        }
        .workoutBottomScrollClearance()
    }

    private var planCalendarLifecycle: some View {
        planCalendarScroll
            .onReceive(NotificationCenter.default.publisher(for: .fitlogOpenProgramBuilder)) { _ in
                planSegmentState.select(.programsAndRoutines)
                openPlanProgramEntry(fromToolbar: false)
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogOpenRoutineImport)) { note in
                planSegmentState.select(.programsAndRoutines)
                if let url = note.object as? URL {
                    openRoutineImport(url: url)
                }
            }
            .onAppear(perform: refreshRoutineShareExports)
            .onReceive(NotificationCenter.default.publisher(for: .fitlogDynamicProgramBlockChanged)) { note in
                let name = (note.userInfo?["newBlockName"] as? String) ?? "Next block"
                let idx = (note.userInfo?["newBlockIndex"] as? Int) ?? 0
                let total = (note.userInfo?["blockCount"] as? Int) ?? 0
                blockTransitionToastSerial += 1
                let serial = blockTransitionToastSerial
                blockTransitionToast = total > 0 ? "Now in block \(idx) of \(total): \(name)" : "New training phase: \(name)"
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    if serial == blockTransitionToastSerial {
                        blockTransitionToast = nil
                    }
                }
            }
            .task(id: calendarRefreshKey) {
                rebuildResolvedDayCache()
            }
            .onChange(of: dataVM.trainingProgram) { _, _ in
                rebuildResolvedDayCache()
                dataVM.publishWidgetSnapshot()
            }
            .onChange(of: dataVM.dynamicProgramState) { _, _ in
                rebuildResolvedDayCache()
                refreshRoutineShareExports()
            }
            .onChange(of: dataVM.userWorkouts) { _, _ in
                refreshRoutineShareExports()
            }
            .onChange(of: visibleMonth) { _, _ in
                rebuildResolvedDayCache()
            }
            .onChange(of: weekStripWeekOffset) { _, _ in
                rebuildResolvedDayCache()
            }
    }

    private var planCalendarChrome: some View {
        planCalendarLifecycle
            .navigationTitle("Plan")
            .navigationBarTitleDisplayMode(.large)
            .firstRunTabVisit(.plan)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        openPlanProgramEntry(fromToolbar: true)
                    } label: {
                        Label(PlanCalendarPresentation.programActionTitle, systemImage: "rectangle.grid.1x2")
                    }
                    .carbideToolbarTextButton()
                    .accessibilityLabel(PlanCalendarPresentation.programActionTitle)
                    .accessibilityHint(PlanCalendarPresentation.programActionHint)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if PremiumUpgradeEntry.showsPersistentUpgrade(
                        isPremium: entitlementStore.isPremium,
                        entitlementsResolved: entitlementStore.hasResolvedEntitlements
                    ) {
                        PremiumUpgradeHeaderButton(
                            title: PremiumUpgradeEntry.planHeaderTitle(
                                isPremium: entitlementStore.isPremium,
                                introEligibilityByProductID: entitlementStore.introEligibilityByProductID
                            ),
                            accessibilityIdentifier: FitLogA11yID.planPremiumUpgrade,
                            showsTrialOffer: PremiumUpgradeEntry.showsTrialHeaderCopy(
                                isPremium: entitlementStore.isPremium,
                                introEligibilityByProductID: entitlementStore.introEligibilityByProductID
                            )
                        ) {
                            showPremiumPaywall = true
                        }
                    }
                    if showsTodayJumpButton {
                        Button {
                            jumpToTodayMonth()
                        } label: {
                            Text(PlanTodayButtonPresentation.title)
                                .carbideToolbarTextButton()
                        }
                        .accessibilityLabel(PlanTodayButtonPresentation.title)
                        .accessibilityHint(PlanTodayButtonPresentation.accessibilityHint)
                    }
                }
            }
    }

    private var planCalendarSheets: some View {
        planCalendarChrome
            .sheet(item: Binding(
                get: { daySheetDate.map { DaySheetItem(date: $0) } },
                set: { daySheetDate = $0?.date }
            )) { item in
                DayPlanSheet(date: item.date)
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
            }
            .sheet(item: Binding(
                get: { weekEditAnchor.map { WeekSheetItem(anchor: $0) } },
                set: { weekEditAnchor = $0?.anchor }
            )) { item in
                WeekOverrideSheet(weekContaining: item.anchor)
                    .environment(dataVM)
            }
            .sheet(isPresented: $showProgramBuilder, onDismiss: presentPendingBuilderAfterLineupDismiss) {
                ProgramBuilderSheet(
                    onBuildProgram: {
                        presentBuilderAfterLineupDismiss = true
                        showProgramBuilder = false
                    },
                    onViewActiveProgram: {
                        showProgramBuilder = false
                        showActiveProgramDetail = true
                    }
                )
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
            }
            .sheet(isPresented: $showSplitBuilder, onDismiss: {
                pendingSplitPresetId = nil
                firstRunGuidance?.blockingSheetPresented = showProgramBuilder
                NotificationCenter.default.post(name: .fitlogFirstRunSheetDismissed, object: nil)
            }) {
                SplitBuilderView(hydrateSplitPresetId: pendingSplitPresetId)
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
                    .environmentObject(userPreferences)
                    .environment(\.fitlogAISplitCoachPrefill, dataVM.planCycleContextLineForCoach())
            }
            .sheet(isPresented: $showActiveProgramDetail, onDismiss: {
                firstRunGuidance?.blockingSheetPresented = showSplitBuilder || showProgramBuilder
                NotificationCenter.default.post(name: .fitlogFirstRunSheetDismissed, object: nil)
            }) {
                ActiveProgramDetailView()
                    .environment(dataVM)
                    .environment(currentVM)
                    .environmentObject(aiService)
                    .environmentObject(userPreferences)
            }
            .onChange(of: blockTransitionToast) { _, toast in
                firstRunGuidance?.setToastVisible(toast != nil, source: .plan)
            }
            .onChange(of: showSplitBuilder) { _, presented in
                firstRunGuidance?.blockingSheetPresented = presented || showProgramBuilder
            }
            .onChange(of: showProgramBuilder) { _, presented in
                firstRunGuidance?.blockingSheetPresented = presented || showSplitBuilder
            }
            .sheet(isPresented: $showPremiumPaywall) {
                PaywallView(
                    triggerFeature: nil,
                    analyticsSource: PaywallSource.planHeader.rawValue
                )
                .environment(entitlementStore)
            }
            .sheet(isPresented: $showCalendarTips) {
                PlanCalendarTipSheet()
            }
            .sheet(isPresented: $showMissedDayRescheduleSheet) {
                planMissedDayRescheduleSheet
            }
            .sensoryFeedback(.success, trigger: missedDayRescheduleFeedbackSerial)
            .sensoryFeedback(.success, trigger: dragRescheduleFeedbackSerial)
            .workoutReplaceConflictConfirmation(currentVM: currentVM, pending: $pendingWorkoutReplace)
            .sheet(item: Binding(
                get: { editingTemplateWorkoutId.map { TemplateWorkoutSheetItem(id: $0) } },
                set: { editingTemplateWorkoutId = $0?.id }
            )) { item in
                NavigationStack {
                    templateWorkoutEditor(for: item.id)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { editingTemplateWorkoutId = nil }
                                    .carbideToolbarTextButton()
                            }
                        }
                }
            }
    }

    @ViewBuilder
    private var planMissedDayRescheduleSheet: some View {
        if let proposal = planMissedDayEvaluation.recommended {
            MissedDayRescheduleDiffSheet(
                presentation: MissedDayReschedulePresentation.diff(from: proposal),
                onApply: applyPlanMissedDayReschedule,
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

    private var showsEmptyProgramHero: Bool {
        dataVM.dynamicProgramState == nil && dataVM.trainingProgram.cycleEntries.isEmpty
    }

    private var planSegmentBinding: Binding<PlanTabSegment> {
        Binding(
            get: { planSegmentState.segment },
            set: { planSegmentState.select($0) }
        )
    }

    @ViewBuilder
    private var scheduleSegmentContent: some View {
        if showsEmptyProgramHero {
            PlanEmptyProgramHeroView(
                onBuildProgram: { presentSplitBuilder() },
                onNewWorkout: { presentNewWorkoutFromPlan() }
            )
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
        if let blockTransitionToast {
            Text(blockTransitionToast)
                .font(.caption)
                .foregroundStyle(.primary)
                .padding(10)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.15)))
                .padding(.horizontal)
                .accessibilityLabel(blockTransitionToast)
        }
        dynamicProgramStatusBanner
        planMissedDayRescheduleChrome
        planDragRescheduleChrome
        PlanScheduleWeekView(
            days: weekDayPresentations,
            weekOffset: weekStripWeekOffset,
            onPreviousWeek: { shiftVisibleWeek(by: -1) },
            onNextWeek: { shiftVisibleWeek(by: 1) },
            onThisWeek: { jumpToTodayMonth() },
            onSelectDay: { daySheetDate = $0 },
            onMove: { source, target in
                applyPlanDragReschedule(sourceDayKey: source, targetDayKey: target)
            },
            onEditWeek: { weekEditAnchor = $0 }
        )
        PlanMonthDrawerView(
            isExpanded: planSegmentState.isMonthDrawerExpanded,
            monthTitle: visibleMonth.formatted(.dateTime.month(.wide).year()),
            weekdaySymbols: orderedShortWeekdays,
            cells: monthDrawerCells,
            onToggle: {
                if reduceMotion {
                    planSegmentState.toggleMonthDrawer()
                } else {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        planSegmentState.toggleMonthDrawer()
                    }
                }
            },
            onPreviousMonth: { advanceVisibleMonth(by: -1) },
            onNextMonth: { advanceVisibleMonth(by: 1) },
            onSelectDay: { daySheetDate = $0 },
            onMove: { source, target in
                applyPlanDragReschedule(sourceDayKey: source, targetDayKey: target)
            },
            onEditWeek: { weekEditAnchor = $0 },
            droppableDays: monthDroppableDays
        )
        if planSegmentState.isMonthDrawerExpanded {
            legend
        } else {
            scheduleTipsButton
        }
    }

    private var programsSegmentContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlanProgramsRoutinesView(
                presentation: programsRoutinesPresentation,
                onSelectRow: handleProgramsRow,
                onBuildProgram: { presentSplitBuilder() }
            )
            RoutineSharingPlanControls(
                canShareProgram: dataVM.dynamicProgramState != nil || !dataVM.trainingProgram.cycleEntries.isEmpty,
                shareProgramURL: routineShareProgramURL,
                shareProgramLink: routineShareProgramLink,
                onImportFile: { showRoutineFileImporter = true },
                onPasteLink: { showRoutinePasteLink = true },
                onCopyProgramLink: copyRoutineProgramLink
            )
            if let routineImportError {
                Text(routineImportError)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
                    .padding(.top, CarbideSpacing.sm)
            }
        }
        .fileImporter(
            isPresented: $showRoutineFileImporter,
            allowedContentTypes: [.json]
        ) { result in
            switch result {
            case .success(let url):
                openRoutineImport(fileURL: url)
            case .failure:
                routineImportError = RoutineSharingError.unreadableFile.errorDescription
            }
        }
        .sheet(isPresented: $showRoutinePasteLink) {
            RoutineSharingPasteLinkSheet { text in
                openRoutineImport(pastedText: text)
            }
        }
        .sheet(isPresented: $showRoutineImportPreview, onDismiss: {
            routineImportCoordinator.reset()
        }) {
            if let preview = routineImportCoordinator.preview {
                RoutineSharingPreviewSheet(
                    preview: preview,
                    library: dataVM.globalExercises,
                    errorMessage: routineImportCoordinator.errorMessage,
                    collisionConfirmed: routineImportCoordinator.collisionResolution == .createAsNew,
                    programImportMode: routineImportCoordinator.programImportMode,
                    onAcceptSuggestion: { row in
                        routineImportCoordinator.acceptSuggestion(row)
                        refreshRoutineImportPreview()
                    },
                    onRemap: { row, exercise in
                        routineImportCoordinator.remap(row, to: exercise)
                        refreshRoutineImportPreview()
                    },
                    onCreateCustom: { row, name in
                        routineImportCoordinator.createCustom(row, name: name)
                        refreshRoutineImportPreview()
                    },
                    onConfirmCollision: {
                        routineImportCoordinator.confirmCreateAsNew()
                    },
                    onChooseProgramImportMode: { mode in
                        routineImportCoordinator.chooseProgramImportMode(mode)
                    },
                    onImport: confirmRoutineImport,
                    onCancel: {
                        routineImportCoordinator.reset()
                    }
                )
            }
        }
    }

    @ViewBuilder
    private var planDragRescheduleChrome: some View {
        let undoVisible = planDragRescheduleUndoIsVisible
        let banner = PlanDragRescheduleEngine.undoBanner(undo: undoVisible ? dragRescheduleUndo : nil)
        if banner.isVisible {
            PlanDragRescheduleUndoBanner(presentation: banner, onUndo: undoPlanDragReschedule)
                .padding(.horizontal)
        }
    }

    private var planDragRescheduleUndoIsVisible: Bool {
        guard let undo = dragRescheduleUndo else { return false }
        return PlanDragRescheduleEngine.undoIsStillValid(
            undo: undo,
            currentOverrides: dataVM.trainingProgram.dayOverrides
        )
    }

    private var weekDayPresentations: [PlanScheduleDayPresentation] {
        weekStripDays.map { scheduleDayPresentation(for: $0) }
    }

    private var monthDrawerCells: [PlanMonthDrawerCell] {
        daysInMonthGrid(for: visibleMonth).enumerated().map { index, date in
            if let date {
                return PlanMonthDrawerCell(
                    id: TrainingProgramState.dayKey(for: date, calendar: calendar),
                    day: scheduleDayPresentation(for: date)
                )
            }
            return PlanMonthDrawerCell(id: "empty-\(index)", day: nil)
        }
    }

    private var monthDroppableDays: [PlanScheduleDayPresentation] {
        monthDrawerCells.compactMap(\.day).filter(\.canDrop)
    }

    private var programsRoutinesPresentation: PlanProgramsRoutinesPresentation {
        let cycleNames: [(id: UUID, name: String)] = dataVM.trainingProgram.cycleEntries.map { ref in
            (ref.libraryWorkoutId, dataVM.planLabel(for: ref))
        }
        let presets = dataVM.loadSplitPresets().map { preset in
            (id: preset.presetId, name: preset.name, dayCount: preset.days.count)
        }
        let templates = dataVM.userWorkouts.map { workout in
            (id: workout.id, name: workout.name, exerciseCount: workout.exercises.count)
        }
        let weekResolved = currentCalendarWeekDays.map { cachedResolve(date: $0) }
        let workoutsById = Dictionary(dataVM.userWorkouts.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let exercisesById = Dictionary(dataVM.globalExercises.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let hasProgram = dataVM.dynamicProgramState != nil || !dataVM.trainingProgram.cycleEntries.isEmpty
        let weeklySets = PlanWeeklySetsAggregator.presentation(
            weekResolvedDays: weekResolved,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            hasActiveProgram: hasProgram
        )
        var blockSummary: String?
        if let dyn = dataVM.dynamicProgramState {
            let pe = PeriodizationEngine(calendar: calendar)
            if dyn.program.blocks.count > 1,
               let placement = pe.blockPlacement(on: calendar.startOfDay(for: Date()), state: dyn) {
                blockSummary = "Block \(placement.index + 1) of \(dyn.program.blocks.count) · Week \(placement.weekInBlock + 1)"
            } else {
                blockSummary = "\(dyn.program.blocks.count) blocks"
            }
        }
        return PlanProgramsRoutinesPresentation.make(
            dynamicProgramName: dataVM.dynamicProgramState?.program.name,
            dynamicBlockSummary: blockSummary,
            cycleWorkoutNames: cycleNames,
            splitPresets: presets,
            templates: templates,
            weeklySets: weeklySets
        )
    }

    private func scheduleDayPresentation(for date: Date) -> PlanScheduleDayPresentation {
        let resolved = cachedResolve(date: date)
        let status = dayStatus(date: date, resolved: resolved)
        let mappedStatus: PlanScheduleDayStatus = {
            switch status {
            case .logged: return .logged
            case .missedWorkout: return .missedWorkout
            case .rest: return .rest
            case .unscheduled: return .unscheduled
            case .plannedWorkout: return .plannedWorkout
            }
        }()
        let isPast = calendar.startOfDay(for: date) < calendar.startOfDay(for: Date())
        let canDrag = !isPast && {
            if case .workout = resolved { return true }
            return false
        }()
        let title = dayPlanSubtitle(date: date, resolved: resolved)
        return PlanScheduleDayPresentation(
            date: date,
            dayKey: TrainingProgramState.dayKey(for: date, calendar: calendar),
            weekdayLabel: shortWeekdayName(for: date),
            dayNumber: "\(calendar.component(.day, from: date))",
            title: title,
            status: mappedStatus,
            statusLabel: PlanSchedulePresentation.statusLabel(mappedStatus),
            isToday: calendar.isDateInToday(date),
            isPast: isPast,
            canDrag: canDrag,
            canDrop: !isPast,
            accessibilityLabel: PlanSchedulePresentation.accessibilityLabel(
                date: date,
                isToday: calendar.isDateInToday(date),
                title: title,
                status: mappedStatus
            ),
            accessibilityHint: canDrag
                ? PlanSchedulePresentation.dragHint
                : (isPast ? PlanSchedulePresentation.cannotMovePast : "Opens this day's plan")
        )
    }

    private func shiftVisibleWeek(by delta: Int) {
        guard let next = calendar.date(byAdding: .weekOfYear, value: delta, to: weekStripReferenceDate) else {
            return
        }
        focusVisibleWeek(containing: next)
    }

    private func focusVisibleWeek(containing date: Date) {
        let month = PlanScheduleFocus.visibleMonthAfterFocusingWeek(weekDate: date, calendar: calendar)
        visibleMonth = month
        weekStripWeekOffset = PlanScheduleFocus.weekOffset(
            focusing: date,
            visibleMonth: month,
            today: Date(),
            calendar: calendar
        )
    }

    private var currentCalendarWeekDays: [Date] {
        PlanScheduleFocus.daysInWeek(containing: Date(), calendar: calendar)
    }

    private var scheduleTipsButton: some View {
        HStack {
            Spacer()
            Button {
                showCalendarTips = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.body)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PlanCalendarPresentation.calendarTipAccessibilityLabel)
            .accessibilityHint(PlanCalendarPresentation.calendarTipAccessibilityHint)
        }
        .padding(.horizontal)
    }

    private func applyPlanDragReschedule(sourceDayKey: String, targetDayKey: String) {
        guard let sourceDate = TrainingProgramState.date(fromDayKey: sourceDayKey, calendar: calendar),
              let targetDate = TrainingProgramState.date(fromDayKey: targetDayKey, calendar: calendar) else {
            return
        }
        let today = calendar.startOfDay(for: Date())
        guard calendar.startOfDay(for: sourceDate) >= today,
              calendar.startOfDay(for: targetDate) >= today else {
            return
        }
        let sourceResolved = dataVM.resolvedScheduleDay(for: sourceDate, calendar: calendar)
        let targetResolved = dataVM.resolvedScheduleDay(for: targetDate, calendar: calendar)
        let sourceLabel: String = {
            if case .workout(let ref) = sourceResolved { return dataVM.planLabel(for: ref) }
            return "Workout"
        }()
        let targetLabel: String = {
            if case .workout(let ref) = targetResolved { return dataVM.planLabel(for: ref) }
            return "Workout"
        }()
        let result = PlanDragRescheduleEngine.apply(
            sourceDayKey: sourceDayKey,
            targetDayKey: targetDayKey,
            sourceResolved: sourceResolved,
            targetResolved: targetResolved,
            currentOverrides: dataVM.trainingProgram.dayOverrides,
            sourceLabel: sourceLabel,
            targetLabel: targetLabel
        )
        guard result.didChange, InteractionHapticPolicy.shouldConfirmPlanReschedule(didMove: true) else {
            return
        }
        dataVM.replaceTrainingDayOverrides(result.overrides)
        dragRescheduleUndo = result.undo
        dragRescheduleFeedbackSerial += 1
        rebuildResolvedDayCache()
        dataVM.publishWidgetSnapshot()
    }

    private func undoPlanDragReschedule() {
        guard let undo = dragRescheduleUndo else { return }
        guard PlanDragRescheduleEngine.undoIsStillValid(
            undo: undo,
            currentOverrides: dataVM.trainingProgram.dayOverrides
        ) else {
            dragRescheduleUndo = nil
            return
        }
        let restored = PlanDragRescheduleEngine.undoing(
            undo: undo,
            currentOverrides: dataVM.trainingProgram.dayOverrides
        )
        dataVM.replaceTrainingDayOverrides(restored)
        dragRescheduleUndo = nil
        dragRescheduleFeedbackSerial += 1
        rebuildResolvedDayCache()
        dataVM.publishWidgetSnapshot()
    }

    private func refreshRoutineShareExports() {
        let document: RoutineSharingDocument?
        if let state = dataVM.dynamicProgramState {
            var workoutsByTemplate: [UUID: Workout] = [:]
            for (templateID, workoutID) in state.materializedTemplateWorkoutIds {
                if let workout = dataVM.userWorkouts.first(where: { $0.id == workoutID }) {
                    workoutsByTemplate[templateID] = workout
                }
            }
            document = RoutineSharingExportService.exportDynamicProgram(
                state.program,
                workoutsByTemplateID: workoutsByTemplate,
                library: dataVM.globalExercises,
                sidecar: UserDefaultsRoutineSupersetSidecarStore()
            )
        } else if !dataVM.trainingProgram.cycleEntries.isEmpty {
            let workouts = dataVM.trainingProgram.cycleEntries.compactMap { ref in
                dataVM.userWorkouts.first { $0.id == ref.libraryWorkoutId }
            }
            document = RoutineSharingExportService.exportProgram(
                name: "Weekly lineup",
                sessionsPerWeek: dataVM.trainingProgram.sessionsPerWeek,
                workoutsInCycle: workouts,
                library: dataVM.globalExercises,
                sidecar: UserDefaultsRoutineSupersetSidecarStore()
            )
        } else {
            document = nil
        }
        guard let document else {
            routineShareProgramURL = nil
            routineShareProgramLink = nil
            return
        }
        routineShareProgramURL = try? RoutineSharingExportService.jsonFile(for: document)
        routineShareProgramLink = try? RoutineShareLinkCodec.makeURL(for: document).absoluteString
    }

    private func copyRoutineProgramLink() {
        refreshRoutineShareExports()
        guard let routineShareProgramLink else {
            routineImportError = RoutineSharingError.oversizedShareLink.errorDescription
            return
        }
        UIPasteboard.general.string = routineShareProgramLink
        routineImportError = nil
    }

    private func openRoutineImport(fileURL: URL) {
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { fileURL.stopAccessingSecurityScopedResource() }
        }
        let data: Data
        do {
            data = try RoutineSharingCodec.data(fromFile: fileURL)
        } catch let error as RoutineSharingError {
            routineImportError = error.errorDescription
            showRoutineImportPreview = false
            return
        } catch {
            routineImportError = RoutineSharingError.unreadableFile.errorDescription
            showRoutineImportPreview = false
            return
        }
        routineImportCoordinator.loadJSON(
            data,
            library: dataVM.globalExercises,
            limitations: trainingLimitationsModel.active,
            existingWorkoutNames: dataVM.userWorkouts.map(\.name),
            existingProgramName: dataVM.dynamicProgramState?.program.name
        )
        presentRoutineImportResult()
    }

    private func openRoutineImport(url: URL) {
        routineImportCoordinator.loadShareURL(
            url,
            library: dataVM.globalExercises,
            limitations: trainingLimitationsModel.active,
            existingWorkoutNames: dataVM.userWorkouts.map(\.name),
            existingProgramName: dataVM.dynamicProgramState?.program.name
        )
        presentRoutineImportResult()
    }

    private func openRoutineImport(pastedText: String) {
        routineImportCoordinator.loadPastedText(
            pastedText,
            library: dataVM.globalExercises,
            limitations: trainingLimitationsModel.active,
            existingWorkoutNames: dataVM.userWorkouts.map(\.name),
            existingProgramName: dataVM.dynamicProgramState?.program.name
        )
        presentRoutineImportResult()
    }

    private func refreshRoutineImportPreview() {
        routineImportCoordinator.refreshPreview(
            library: dataVM.globalExercises,
            limitations: trainingLimitationsModel.active,
            existingWorkoutNames: dataVM.userWorkouts.map(\.name),
            existingProgramName: dataVM.dynamicProgramState?.program.name
        )
    }

    private func presentRoutineImportResult() {
        if routineImportCoordinator.preview != nil {
            routineImportError = nil
            showRoutineImportPreview = true
        } else {
            routineImportError = routineImportCoordinator.errorMessage
            showRoutineImportPreview = false
        }
    }

    private func confirmRoutineImport() {
        do {
            let plan = try routineImportCoordinator.makeCommitPlan(
                library: dataVM.globalExercises,
                existingWorkoutNames: dataVM.userWorkouts.map(\.name)
            )
            let previousWorkouts = dataVM.userWorkouts
            let previousExercises = dataVM.globalExercises
            var workouts = previousWorkouts
            var exercises = previousExercises
            RoutineSharingCommitApplier.apply(plan, workouts: &workouts, exercises: &exercises)
            dataVM.globalExercises = exercises
            dataVM.userWorkouts = workouts
            guard dataVM.saveExercises() else {
                dataVM.globalExercises = previousExercises
                dataVM.userWorkouts = previousWorkouts
                routineImportCoordinator.errorMessage = "Could not save the imported routine or program. Try again."
                return
            }
            guard dataVM.saveWorkouts() else {
                dataVM.globalExercises = previousExercises
                dataVM.userWorkouts = previousWorkouts
                _ = dataVM.saveExercises()
                routineImportCoordinator.errorMessage = "Could not save the imported routine or program. Try again."
                return
            }
            if let state = RoutineSharingCommitApplier.programState(from: plan) {
                dataVM.setDynamicProgramState(state)
            }
            routineImportCoordinator.persistConfirmedSideEffects(
                plan: plan,
                library: dataVM.globalExercises
            )
            routineImportCoordinator.reset()
            showRoutineImportPreview = false
            routineImportError = nil
            refreshRoutineShareExports()
        } catch let error as RoutineSharingError {
            routineImportCoordinator.errorMessage = error.errorDescription
        } catch {
            routineImportCoordinator.errorMessage = RoutineSharingError.malformedJSON.errorDescription
        }
    }

    private func handleProgramsRow(_ row: PlanProgramsRowPresentation) {
        switch row.kind {
        case .activeProgram:
            showActiveProgramDetail = true
        case .weeklyLineup:
            if let workoutId = row.workoutId {
                editingTemplateWorkoutId = workoutId
            } else {
                showProgramBuilder = true
            }
        case .split:
            presentSplitBuilder(loadingSplitPresetId: PlanSplitRowLoad.presetID(for: row))
        case .template:
            if let workoutId = row.workoutId {
                editingTemplateWorkoutId = workoutId
            }
        case .buildProgram:
            presentSplitBuilder()
        }
    }

    @ViewBuilder
    private func templateWorkoutEditor(for workoutId: UUID) -> some View {
        @Bindable var dm = dataVM
        if let binding = $dm.userWorkouts[workoutId] {
            WorkoutPlanView(workout: binding, currentVM: currentVM)
                .environment(dataVM)
                .environmentObject(aiService)
        } else {
            Text("This workout was removed from your library.")
                .foregroundStyle(.secondary)
        }
    }

    private func openPlanProgramEntry(fromToolbar: Bool) {
        let entry: ProgramBuilderEntryPoint = fromToolbar ? .planToolbar : .homeAddMenu
        switch ProgramBuilderEntryRouting.destination(for: entry) {
        case .builderEntry:
            presentSplitBuilder()
        case .weeklyLineupSheet, .planProgramSurface:
            showProgramBuilder = true
        }
    }

    private func presentSplitBuilder(loadingSplitPresetId: UUID? = nil) {
        pendingSplitPresetId = loadingSplitPresetId
        FitlogHaptics.lightImpact()
        showSplitBuilder = true
    }

    private func presentPendingBuilderAfterLineupDismiss() {
        guard presentBuilderAfterLineupDismiss else { return }
        presentBuilderAfterLineupDismiss = false
        presentSplitBuilder()
    }

    private func presentNewWorkoutFromPlan() {
        FitlogHaptics.lightImpact()
        rootTabSelection?.wrappedValue = .home
        NotificationCenter.default.post(
            name: .fitlogPresentNewWorkout,
            object: NewWorkoutLaunchHint.templatesFirst
        )
    }

    private var planMissedDayEvaluation: (missed: [MissedTrainingDay], recommended: MissedDayRescheduleProposal?) {
        let now = Date()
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
    private var planMissedDayRescheduleChrome: some View {
        let undoVisible = planMissedDayUndoIsVisible
        let undo = MissedDayReschedulePresentation.undoBanner(hasUndoToken: undoVisible)
        if undo.isVisible {
            MissedDayRescheduleUndoBanner(presentation: undo, onUndo: undoPlanMissedDayReschedule)
                .padding(.horizontal)
        }
        let evaluation = planMissedDayEvaluation
        let prompt = MissedDayReschedulePresentation.prompt(
            missedDays: evaluation.missed,
            recommended: evaluation.recommended
        )
        if prompt.isVisible {
            MissedDayReschedulePromptView(presentation: prompt) {
                showMissedDayRescheduleSheet = true
            }
            .padding(.horizontal)
        }
    }

    private var planMissedDayUndoIsVisible: Bool {
        guard let session = missedDayRescheduleUndo else { return false }
        return MissedDayReschedulePresentation.undoIsStillValid(
            session: session,
            currentOverrides: dataVM.trainingProgram.dayOverrides
        )
    }

    private func applyPlanMissedDayReschedule() {
        guard let proposal = planMissedDayEvaluation.recommended else { return }
        let result = MissedDayReschedulePresentation.applying(
            proposal: proposal,
            to: dataVM.trainingProgram.dayOverrides
        )
        let session = MissedDayReschedulePresentation.sessionUndo(
            applyResult: result,
            priorFrozen: dataVM.trainingProgram.frozenCalendarDays,
            clearedSkipKeys: [],
            now: Date(),
            calendar: calendar
        )
        dataVM.replaceTrainingDayOverrides(result.dayOverrides)
        missedDayRescheduleUndo = session
        missedDayRescheduleFeedbackSerial += 1
        showMissedDayRescheduleSheet = false
        rebuildResolvedDayCache()
        dataVM.publishWidgetSnapshot()
    }

    private func undoPlanMissedDayReschedule() {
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
        rebuildResolvedDayCache()
        dataVM.publishWidgetSnapshot()
    }

    private func jumpToTodayMonth() {
        FitlogHaptics.mediumImpact()
        let today = Date()
        visibleMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        weekStripWeekOffset = 0
        planSegmentState.select(.schedule)
    }

    private func advanceVisibleMonth(by months: Int) {
        visibleMonth = calendar.date(byAdding: .month, value: months, to: visibleMonth) ?? visibleMonth
        weekStripWeekOffset = 0
    }

    // MARK: - Week strip (focused week)

    private var weekStripAnchorDate: Date {
        PlanScheduleFocus.weekAnchor(visibleMonth: visibleMonth, today: Date(), calendar: calendar)
    }

    private var weekStripReferenceDate: Date {
        PlanScheduleFocus.weekReferenceDate(
            offset: weekStripWeekOffset,
            visibleMonth: visibleMonth,
            today: Date(),
            calendar: calendar
        )
    }

    private var weekStripDays: [Date] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: weekStripReferenceDate) else { return [] }
        var d = interval.start
        var out: [Date] = []
        while d < interval.end {
            out.append(calendar.startOfDay(for: d))
            guard let n = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = n
        }
        return out
    }

    private func shortWeekdaySymbol(for date: Date) -> String {
        let idx = calendar.component(.weekday, from: date) - 1
        guard idx >= 0, idx < calendar.shortWeekdaySymbols.count else { return "" }
        return String(calendar.shortWeekdaySymbols[idx].prefix(1))
    }

    private func shortWeekdayName(for date: Date) -> String {
        let idx = calendar.component(.weekday, from: date) - 1
        guard idx >= 0, idx < calendar.shortWeekdaySymbols.count else { return shortWeekdaySymbol(for: date) }
        return calendar.shortWeekdaySymbols[idx]
    }

    private enum PlanDayStatus {
        case logged
        case missedWorkout
        case rest
        case unscheduled
        case plannedWorkout
    }

    private func dayStatus(date: Date, resolved: ResolvedScheduleDay) -> PlanDayStatus {
        if dataVM.primaryCompletedSession(on: date, calendar: calendar) != nil {
            return .logged
        }
        let past = calendar.startOfDay(for: date) < calendar.startOfDay(for: Date())
        switch resolved {
        case .rest:
            return .rest
        case .unscheduled:
            return .unscheduled
        case .workout:
            if past {
                return .missedWorkout
            }
            return .plannedWorkout
        }
    }

    @ViewBuilder
    private var dynamicProgramStatusBanner: some View {
        if let dyn = dataVM.dynamicProgramState {
            let pe = PeriodizationEngine(calendar: calendar)
            let today = calendar.startOfDay(for: Date())
            let placement = pe.blockPlacement(on: today, state: dyn)
            Button {
                FitlogHaptics.lightImpact()
                showActiveProgramDetail = true
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Dynamic program")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(dyn.program.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if dyn.program.blocks.count > 1, let placement {
                            Text("Block \(placement.index + 1) of \(dyn.program.blocks.count) · Week \(placement.weekInBlock + 1)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 8)
                    Text("\(dyn.program.blocks.count) blocks")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(FitlogPalette.cardBorder)
                        .frame(height: 1)
                        .padding(.horizontal)
                }
                .padding(.horizontal)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(dynamicProgramBannerAccessibility(dyn: dyn, placement: placement))
            .accessibilityHint("Opens your active program details")
        }
    }

    private func dynamicProgramBannerAccessibility(dyn: DynamicProgramState, placement: (index: Int, block: ProgramBlock, weekInBlock: Int)?) -> String {
        var parts = ["Dynamic program", dyn.program.name, "\(dyn.program.blocks.count) blocks"]
        if dyn.program.blocks.count > 1, let placement {
            parts.append("Block \(placement.index + 1) of \(dyn.program.blocks.count), week \(placement.weekInBlock + 1)")
        }
        return parts.joined(separator: ", ")
    }


    private func dayPlanSubtitle(date: Date, resolved: ResolvedScheduleDay) -> String {
        if let s = dataVM.primaryCompletedSession(on: date, calendar: calendar) {
            return s.workout.name
        }
        switch resolved {
        case .rest:
            return "Rest"
        case .unscheduled:
            return "—"
        case .workout(let ref):
            return dataVM.planLabel(for: ref)
        }
    }

    private var legend: some View {
        HStack(alignment: .top, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                legendLabels(axis: .horizontal)
                legendLabels(axis: .vertical)
            }
            Spacer(minLength: 8)
            Button {
                showCalendarTips = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.body)
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel(PlanCalendarPresentation.calendarTipAccessibilityLabel)
            .accessibilityHint(PlanCalendarPresentation.calendarTipAccessibilityHint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }

    @ViewBuilder
    private func legendLabels(axis: Axis) -> some View {
        let labels = Group {
            Label("Logged", systemImage: "checkmark.circle.fill")
                .foregroundStyle(FitlogPalette.success)
            Label("Missed", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(FitlogPalette.caution)
            Label("Rest", systemImage: "moon.zzz.fill")
                .foregroundStyle(.secondary)
            Label("Planned", systemImage: "dumbbell.fill")
                .foregroundStyle(Color.accentColor)
        }
        .font(.caption2)
        .lineLimit(1)
        .minimumScaleFactor(0.8)

        switch axis {
        case .horizontal:
            HStack(spacing: 12) { labels }
        case .vertical:
            VStack(alignment: .leading, spacing: 6) { labels }
        }
    }


    private func daysInMonthGrid(for month: Date) -> [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let monthStart = monthInterval.start
        guard let monthRange = calendar.range(of: .day, in: .month, for: monthStart) else { return [] }

        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let lead = (firstWeekday - calendar.firstWeekday + 7) % 7

        var cells: [Date?] = Array(repeating: nil, count: lead)
        for day in monthRange {
            var comp = calendar.dateComponents([.year, .month], from: monthStart)
            comp.day = day
            if let d = calendar.date(from: comp) {
                cells.append(d)
            }
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }
}

// MARK: - Sheet item wrappers (Identifiable)

private struct DaySheetItem: Identifiable {
    let date: Date
    var id: TimeInterval { date.timeIntervalSince1970 }
}

private struct WeekSheetItem: Identifiable {
    let anchor: Date
    var id: String { TrainingProgramState.isoWeekKey(for: anchor) }
}

private struct TemplateWorkoutSheetItem: Identifiable {
    let id: UUID
}

// MARK: - Day plan sheet

struct DayPlanSheet: View {
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var aiService: AIService
    @Environment(\.dismiss) private var dismiss

    let date: Date

    @State private var swapPlanRef: WorkoutPlanRef?
    @State private var pendingWorkoutReplace: PendingWorkoutReplace?
    @State private var showMoveWorkoutPicker = false
    @State private var moveTargetDate = Date()
    @State private var showMoveReplaceConfirm = false
    @State private var pendingMoveTargetDate: Date?
    @State private var moveWorkoutFeedbackSerial = 0
    @State private var showSkipRotationConfirm = false

    private var calendar: Calendar { .current }
    private var dayKey: String { TrainingProgramState.dayKey(for: date, calendar: calendar) }

    private var dayRecoveryNoticePresentation: MuscleRecoveryGuardrailNoticePresentation {
        let resolved = dataVM.resolvedScheduleDay(for: date, calendar: calendar)
        let workout: Workout?
        if case .workout(let ref) = resolved {
            workout = dataVM.workout(id: ref.libraryWorkoutId)
        } else {
            workout = nil
        }
        let completed = dataVM.primaryCompletedSession(on: date, calendar: calendar) != nil
        let isPast = calendar.startOfDay(for: date) < calendar.startOfDay(for: Date())
        let readiness: ReadinessScore? = calendar.isDateInToday(date)
            ? dataVM.storedReadinessScore(dayKey: dayKey)
            : nil
        return MuscleRecoveryGuardrailNoticePresentation.evaluateNotice(
            workout: isPast ? nil : workout,
            targetDate: date,
            isCompleted: completed,
            sessions: dataVM.completedSessions,
            exercises: dataVM.globalExercises,
            candidates: MuscleRecoveryGuardrailNoticePresentation.inProgramCandidates(
                program: dataVM.trainingProgram,
                workouts: dataVM.userWorkouts,
                dynamicTemplateWorkoutIds: dataVM.dynamicProgramState.map { Array($0.materializedTemplateWorkoutIds.values) } ?? []
            ),
            readiness: readiness,
            now: Date(),
            calendar: calendar
        )
    }

    private func applyDayRecoverySwap() {
        guard let workoutId = dayRecoveryNoticePresentation.swapWorkoutId else { return }
        dataVM.setTrainingDayOverride(
            dayKey: dayKey,
            intent: .workout,
            planRef: .workout(workoutId)
        )
    }

    var body: some View {
        @Bindable var dm = dataVM
        return NavigationStack {
            List {
                Section {
                    Text(date, style: .date)
                        .font(.headline)
                }

                Section("Assignment") {
                    let resolved = dataVM.resolvedScheduleDay(for: date, calendar: calendar)
                    switch resolved {
                    case .rest:
                        Label("Rest day", systemImage: "moon.zzz")
                    case .unscheduled:
                        Label("Off / unscheduled", systemImage: "circle.dashed")
                    case .workout(let ref):
                        Label(dataVM.planLabel(for: ref), systemImage: "dumbbell")
                    }
                }

                if dayRecoveryNoticePresentation.isVisible {
                    Section {
                        MuscleRecoveryGuardrailNoticeView(presentation: dayRecoveryNoticePresentation) {
                            applyDayRecoverySwap()
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    }
                }

                if dm.dynamicProgramState != nil,
                   calendar.startOfDay(for: date) >= calendar.startOfDay(for: Date()) {
                    Section("Dynamic program") {
                        Toggle(
                            "Low availability (busy day)",
                            isOn: Binding(
                                get: { dm.dynamicProgramState?.busyDayKeys.contains(dayKey) ?? false },
                                set: { dm.setDynamicProgramBusyDay(dayKey: dayKey, isBusy: $0) }
                            )
                        )
                        .accessibilityHint("Marks this day as lower time so your periodized plan can compress, shift, or swap sessions based on your busy-day policy.")

                        if let pol = dm.dynamicProgramState?.program.busyDayPolicy {
                            Text(dynamicProgramBusyPolicyFootnote(pol))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if calendar.startOfDay(for: date) >= calendar.startOfDay(for: Date()),
                   case .workout(let ref) = dataVM.resolvedScheduleDay(for: date, calendar: calendar) {
                    Section {
                        Text(PlanCalendarPresentation.cycleStartDayTitle)
                            .font(.subheadline.weight(.semibold))
                        Text(PlanCalendarPresentation.rotationStartExplanation)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button(PlanCalendarPresentation.rotationStartButton) {
                            dataVM.realignTrainingCycleAnchor(to: date, for: ref, calendar: calendar)
                            dismiss()
                        }
                        .accessibilityHint("Makes this day the start of your repeating workout cycle")
                    } header: {
                        Text(PlanCalendarPresentation.rotationStartHeader)
                    }
                }

                if let done = dataVM.primaryCompletedSession(on: date, calendar: calendar) {
                    Section("Completed") {
                        Label(done.workout.name, systemImage: "checkmark.circle.fill")
                    }
                }

                if case .workout(let ref) = dataVM.resolvedScheduleDay(for: date, calendar: calendar),
                   let planned = dataVM.workout(id: ref.libraryWorkoutId),
                   !planned.exercises.isEmpty {
                    Section("Exercises") {
                        ForEach(planned.exercises) { row in
                            dayPlanExerciseRow(row)
                        }
                    }
                }

                if calendar.startOfDay(for: date) >= calendar.startOfDay(for: Date()) {
                    Section("Actions") {
                        if case .workout(let ref) = dataVM.resolvedScheduleDay(for: date, calendar: calendar),
                           let w = dataVM.workout(id: ref.libraryWorkoutId) {
                            Button("Start workout") {
                                let session = w.hasFlexibleSlots ? dataVM.sessionInstance(from: w) : w
                                switch currentVM.resolveStartingWorkout(session, sessionPlanOrigin: .workout(w.id)) {
                                case .performStart:
                                    currentVM.startWorkout(session, sessionPlanOrigin: .workout(w.id))
                                    dismiss()
                                case .noOpAlreadyActive:
                                    dismiss()
                                case .needsReplaceConfirmation(let p):
                                    pendingWorkoutReplace = p
                                }
                            }
                        }

                        Picker("Swap to workout", selection: $swapPlanRef) {
                            Text("Choose…").tag(nil as WorkoutPlanRef?)
                            Section("Library") {
                                ForEach(dataVM.userWorkouts) { w in
                                    Text(w.name).tag(Optional(WorkoutPlanRef.workout(w.id)))
                                }
                            }
                        }
                        Button("Apply swap") {
                            guard let ref = swapPlanRef else { return }
                            dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .workout, planRef: ref)
                        }
                        .disabled(swapPlanRef == nil)

                        Button("Mark rest day") {
                            dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .rest)
                        }

                        Button("Use default plan") {
                            dataVM.clearTrainingDayOverride(dayKey: dayKey)
                        }

                        if case .workout = dataVM.resolvedScheduleDay(for: date, calendar: calendar) {
                            Button("Move to another day…") {
                                let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? date
                                moveTargetDate = max(tomorrow, calendar.startOfDay(for: date))
                                showMoveWorkoutPicker = true
                            }
                            .accessibilityHint("Reschedules this workout to a different day and marks this day as rest.")
                        }

                        if calendar.isDateInToday(date), let skip = dataVM.rotationSkipPreview(on: date, calendar: calendar) {
                            Button("Skip to \(skip.nextName)") {
                                showSkipRotationConfirm = true
                            }
                            .accessibilityHint("Skips this planned workout and advances your rotation so the next workout is today.")
                        }
                    }
                }

                Section {
                    if let wid = planWorkoutIdForLink {
                        NavigationLink("Open workout") {
                            if let binding = $dm.userWorkouts[wid] {
                                WorkoutPlanView(workout: binding, currentVM: currentVM)
                                    .environment(dataVM)
                                    .environmentObject(aiService)
                            } else {
                                Text("This workout was removed from your library.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(FitlogPalette.canvas)
            .navigationTitle("Day")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                "Skip this workout?",
                isPresented: $showSkipRotationConfirm,
                titleVisibility: .visible
            ) {
                let skip = dataVM.rotationSkipPreview(on: date, calendar: calendar)
                Button("Skip to \(skip?.nextName ?? "the next workout")", role: .destructive) {
                    dataVM.skipPlannedWorkoutAndAdvanceRotation(on: date, calendar: calendar)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                if let skip = dataVM.rotationSkipPreview(on: date, calendar: calendar) {
                    Text("\(skip.currentName) comes out of today's plan. \(skip.nextName) becomes today's workout, and the rest of your rotation moves up with it.")
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
            .workoutReplaceConflictConfirmation(
                currentVM: currentVM,
                pending: $pendingWorkoutReplace,
                onAfterReplace: { dismiss() }
            )
            .onAppear {
                if let o = dataVM.trainingProgram.dayOverrides[dayKey], o.intent == .workout {
                    swapPlanRef = o.planRef
                } else {
                    swapPlanRef = nil
                }
            }
            .sheet(isPresented: $showMoveWorkoutPicker) {
                moveWorkoutDatePickerSheet
            }
            .confirmationDialog(
                "Replace existing workout?",
                isPresented: $showMoveReplaceConfirm,
                titleVisibility: .visible
            ) {
                Button("Replace and move", role: .destructive) {
                    if let target = pendingMoveTargetDate {
                        performMoveWorkout(to: target)
                    }
                    pendingMoveTargetDate = nil
                }
                Button("Cancel", role: .cancel) {
                    pendingMoveTargetDate = nil
                }
            } message: {
                if let target = pendingMoveTargetDate {
                    Text(moveReplaceConfirmationMessage(for: target))
                }
            }
            .sensoryFeedback(.success, trigger: moveWorkoutFeedbackSerial)
        }
        .presentationDetents([.medium, .large])
    }

    private var moveWorkoutDatePickerSheet: some View {
        let todayStart = calendar.startOfDay(for: Date())
        let sourceStart = calendar.startOfDay(for: date)
        return NavigationStack {
            Form {
                if case .workout(let ref) = dataVM.resolvedScheduleDay(for: date, calendar: calendar) {
                    Section {
                        Text("Move \(dataVM.planLabel(for: ref)) from this day to another date. This day becomes a rest day.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("This is a one-off day swap for this week—it does not permanently reorder your program rotation.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                Section("New day") {
                    DatePicker(
                        "Target date",
                        selection: $moveTargetDate,
                        in: todayStart...,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .accessibilityLabel("Target date for moved workout")
                }
            }
            .navigationTitle("Move workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showMoveWorkoutPicker = false }
                        .carbideToolbarTextButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Move") {
                        requestMoveWorkout(to: moveTargetDate, sourceStart: sourceStart)
                    }
                        .carbideToolbarTextButton()
                    .disabled(calendar.isDate(moveTargetDate, inSameDayAs: sourceStart))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func requestMoveWorkout(to targetDate: Date, sourceStart: Date) {
        guard !calendar.isDate(targetDate, inSameDayAs: sourceStart) else { return }
        if targetDayHasWorkout(targetDate) {
            pendingMoveTargetDate = targetDate
            showMoveReplaceConfirm = true
        } else {
            performMoveWorkout(to: targetDate)
        }
    }

    private func targetDayHasWorkout(_ targetDate: Date) -> Bool {
        if case .workout = dataVM.resolvedScheduleDay(for: targetDate, calendar: calendar) {
            return true
        }
        return false
    }

    private func moveReplaceConfirmationMessage(for targetDate: Date) -> String {
        let label: String
        switch dataVM.resolvedScheduleDay(for: targetDate, calendar: calendar) {
        case .workout(let ref):
            label = dataVM.planLabel(for: ref)
        default:
            label = "the existing assignment"
        }
        let dateText = targetDate.formatted(date: .abbreviated, time: .omitted)
        return "\(dateText) already has \(label). Moving here will replace that assignment."
    }

    private func performMoveWorkout(to targetDate: Date) {
        guard case .workout(let ref) = dataVM.resolvedScheduleDay(for: date, calendar: calendar) else { return }
        let targetKey = TrainingProgramState.dayKey(for: targetDate, calendar: calendar)
        dataVM.setTrainingDayOverride(dayKey: targetKey, intent: .workout, planRef: ref)
        dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .rest)
        moveWorkoutFeedbackSerial += 1
        showMoveWorkoutPicker = false
        dismiss()
    }

    private func dynamicProgramBusyPolicyFootnote(_ policy: BusyDayPolicy) -> String {
        switch policy {
        case .compress:
            return "Busy training days become rest; other sessions in the same week may absorb a little extra volume."
        case .shift:
            return "Busy training days become rest and the active block can extend so you don’t lose the whole phase."
        case .flexDay:
            return "Busy training days swap to a lighter flex template when possible."
        case .skip:
            return "Busy training days become rest; the rotation stays on the default cadence."
        }
    }

    private var planWorkoutIdForLink: UUID? {
        switch dataVM.resolvedScheduleDay(for: date, calendar: calendar) {
        case .workout(let ref):
            return ref.libraryWorkoutId
        default:
            return nil
        }
    }

    @ViewBuilder
    private func dayPlanExerciseRow(_ row: WorkoutExercise) -> some View {
        let resolvedModality = row.exerciseId.flatMap { id in
            dataVM.globalExercises.first { $0.id == id }?.modality
        }
        let isCardio = row.effectiveCardioPrescription != nil
            || resolvedModality == .cardio
            || resolvedModality == .hybrid

        if isCardio, let rx = row.effectiveCardioPrescription {
            let exercise = row.exerciseId.flatMap { id in dataVM.globalExercises.first { $0.id == id } }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "figure.run")
                        .foregroundStyle(FitlogPalette.chartSecondary)
                    Text(dataVM.displayName(for: row))
                        .font(.subheadline.weight(.semibold))
                }
                CardioPrescriptionRowView(prescription: rx, exercise: exercise)
            }
            .padding(.vertical, 4)
            .listRowBackground(FitlogPalette.chartSecondary.opacity(0.08))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Cardio, \(dataVM.displayName(for: row)), \(CardioMetricsCalculator.prescriptionSummary(rx))")
        } else {
            HStack {
                Text(dataVM.displayName(for: row))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(row.recommendedSets)×\(row.recommendedReps)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(dataVM.displayName(for: row)), \(row.recommendedSets) sets, \(row.recommendedReps) reps")
        }
    }
}

// MARK: - Week override sheet

struct WeekOverrideSheet: View {
    @Environment(DataManager.self) var dataVM
    @Environment(\.dismiss) private var dismiss

    let weekContaining: Date

    private var calendar: Calendar { .current }
    private var weekKey: String { TrainingProgramState.isoWeekKey(for: weekContaining, calendar: calendar) }

    /// Weekdays in order for this calendar (e.g. Sun…Sat).
    private var weekDaysOrdered: [(weekday: Int, date: Date)] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: weekContaining) else { return [] }
        var d = interval.start
        var out: [(Int, Date)] = []
        while d < interval.end {
            let wd = calendar.component(.weekday, from: d)
            out.append((wd, calendar.startOfDay(for: d)))
            d = calendar.date(byAdding: .day, value: 1, to: d) ?? interval.end
        }
        return out
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("ISO week \(weekKey)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Section("This week only (overrides base plan)") {
                    ForEach(weekDaysOrdered, id: \.date) { pair in
                        WeekdayRow(
                            title: "\(weekdayName(pair.weekday)) · \(shortDate(pair.date))",
                            weekKey: weekKey,
                            weekday: pair.weekday,
                            defaultResolved: dataVM.resolvedScheduleDay(for: pair.date, calendar: calendar)
                        )
                    }
                }

                Section {
                    Button("Clear all overrides for this week", role: .destructive) {
                        dataVM.clearWeekOverride(weekKey: weekKey)
                    }
                }
            }
            .navigationTitle("Edit week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
        }
    }

    private func weekdayName(_ wd: Int) -> String {
        let idx = (wd + 6) % 7
        let symbols = calendar.weekdaySymbols
        guard idx < symbols.count else { return "\(wd)" }
        return symbols[idx]
    }

    private func shortDate(_ d: Date) -> String {
        d.formatted(.dateTime.month(.abbreviated).day())
    }
}

private struct WeekdayRow: View {
    @Environment(DataManager.self) var dataVM

    let title: String
    let weekKey: String
    let weekday: Int
    let defaultResolved: ResolvedScheduleDay

    @State private var mode: Int = 0
    @State private var pickedPlanRef: WorkoutPlanRef?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.medium))
            Text("Default (no week override): \(defaultLabel)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker("Override", selection: $mode) {
                Text("Inherit").tag(0)
                Text("Rest").tag(1)
                Text("Workout").tag(2)
            }
            .pickerStyle(.segmented)
            .onAppear {
                syncFromStore()
            }
            .onChange(of: mode) { _, _ in
                persist()
            }

            if mode == 2 {
                Picker("Workout", selection: $pickedPlanRef) {
                    Text("Choose…").tag(nil as WorkoutPlanRef?)
                    Section("Library") {
                        ForEach(dataVM.userWorkouts) { w in
                            Text(w.name).tag(Optional(WorkoutPlanRef.workout(w.id)))
                        }
                    }
                }
                .onChange(of: pickedPlanRef) { _, _ in
                    persist()
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var defaultLabel: String {
        switch defaultResolved {
        case .rest: return "Rest"
        case .unscheduled: return "Off"
        case .workout(let ref):
            return dataVM.planLabel(for: ref)
        }
    }

    private func syncFromStore() {
        if let o = dataVM.trainingProgram.weekOverrides[weekKey]?.weekdayOverrides[String(weekday)] {
            switch o.intent {
            case .inherit:
                mode = 0
            case .rest:
                mode = 1
            case .workout:
                mode = 2
                pickedPlanRef = o.planRef
            }
        } else {
            mode = 0
            pickedPlanRef = nil
        }
    }

    private func persist() {
        switch mode {
        case 0:
            dataVM.setWeekDayOverride(weekKey: weekKey, weekday: weekday, intent: .inherit)
        case 1:
            dataVM.setWeekDayOverride(weekKey: weekKey, weekday: weekday, intent: .rest)
        case 2:
            guard let ref = pickedPlanRef else { return }
            dataVM.setWeekDayOverride(weekKey: weekKey, weekday: weekday, intent: .workout, planRef: ref)
        default:
            break
        }
    }
}

// MARK: - Program builder (schedule + training order)

struct ProgramBuilderSheet: View {
    var onBuildProgram: () -> Void
    /// When set, shown as a quick action while a dynamic program is active (Plan tab).
    var onViewActiveProgram: (() -> Void)? = nil

    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var aiService: AIService
    @Environment(\.dismiss) private var dismiss

    @State private var sessionsPerWeek: Int = 3
    @State private var selectedWeekdays: Set<Int> = []
    @State private var anchorDate: Date = Date()
    @State private var showClearCycleConfirm = false
    @State private var clearedRotationUndo: [WorkoutPlanRef]?
    @State private var clearRotationUndoTask: Task<Void, Never>?

    private var program: TrainingProgramState { dataVM.trainingProgram }

    private var hasActiveDynamicProgram: Bool { dataVM.dynamicProgramState != nil }

    var body: some View {
        NavigationStack {
            List {
                if hasActiveDynamicProgram, program.cycleEntries.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 12) {
                            Label(
                                "Your generated program controls this lineup on the calendar.",
                                systemImage: "rectangle.stack.fill"
                            )
                            .font(.subheadline)
                            Text("Open \(ProgramBuilderCopy.entryTitle) to change phases, templates, or regenerate.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button {
                                dismiss()
                                onBuildProgram()
                            } label: {
                                Label(ProgramBuilderCopy.entryTitle, systemImage: "calendar.badge.clock")
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityHint(
                                ProgramBuilderUnifiedEntryFlag.isEnabled()
                                    ? "Opens Build a program"
                                    : "Opens the program builder"
                            )
                        }
                    } header: {
                        Text("Program lineup")
                    }
                } else if program.cycleEntries.isEmpty, !dataVM.userWorkouts.isEmpty {
                    Section {
                        Label(
                            "Add workouts to the list below so the calendar knows what to schedule on training days.",
                            systemImage: "calendar.badge.plus"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    } header: {
                        Text("Set up your week")
                    }
                }

                Section {
                    Stepper("Strength days per week: \(sessionsPerWeek)", value: $sessionsPerWeek, in: 1...7)
                        .onChange(of: sessionsPerWeek) { _, n in
                            dataVM.setTrainingSessionsPerWeek(n)
                        }
                    Text("Optional: tap days you prefer. Leave none selected to use Monday–Friday as training-day options.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    programBuilderWeekdayGrid
                    DisclosureGroup("Advanced") {
                        DatePicker("Plan start reference", selection: $anchorDate, displayedComponents: .date)
                            .onChange(of: anchorDate) { _, d in
                                dataVM.setTrainingAnchorDate(d)
                            }
                        Text("The reference date aligns your workout order with the calendar. Change it if defaults feel “off” after a vacation or schedule change.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Your week")
                }

                Section {
                    if hasActiveDynamicProgram, let onView = onViewActiveProgram {
                        Button {
                            dismiss()
                            onView()
                        } label: {
                            Label("View active program", systemImage: "rectangle.stack.badge.checkmark")
                        }
                        .accessibilityHint("Shows your applied program, schedule, and templates")
                    }
                    Button {
                        dismiss()
                        onBuildProgram()
                    } label: {
                        Label(ProgramBuilderCopy.entryTitle, systemImage: "calendar.badge.clock")
                    }
                    .accessibilityHint(
                        ProgramBuilderUnifiedEntryFlag.isEnabled()
                            ? "Opens Build a program to create or edit a training program"
                            : "Opens the program builder to create or edit a training program"
                    )
                } header: {
                    Text("Quick actions")
                }

                Section {
                    ForEach(Array(program.cycleEntries.enumerated()), id: \.offset) { index, entry in
                        NavigationLink {
                            workoutEditorDestination(for: entry)
                        } label: {
                            cycleRowLabel(index: index, entry: entry)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                duplicateEntry(at: index)
                            } label: {
                                Label("Duplicate", systemImage: "plus.square.on.square")
                            }
                            .tint(FitlogPalette.chartPrimary)
                        }
                    }
                    .onDelete { indexSet in
                        var entries = program.cycleEntries
                        entries.remove(atOffsets: indexSet)
                        dataVM.setTrainingCycleEntries(entries)
                    }
                    .onMove { source, dest in
                        var entries = program.cycleEntries
                        entries.move(fromOffsets: source, toOffset: dest)
                        dataVM.setTrainingCycleEntries(entries)
                    }
                } header: {
                    Text(programBuilderTrainingDayOrderHeader)
                } footer: {
                    Text(programBuilderTrainingDayOrderFooter)
                        .font(.caption)
                }

                Section("Add to your lineup") {
                    let inCycle: (UUID) -> Bool = { wid in
                        program.cycleEntries.contains { $0 == .workout(wid) }
                    }
                    if dataVM.userWorkouts.allSatisfy({ inCycle($0.id) }) {
                        Text("Every saved workout is already in the lineup. Duplicate a step above to repeat a day.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(dataVM.userWorkouts.filter { !inCycle($0.id) }) { w in
                        Button {
                            var entries = program.cycleEntries
                            entries.append(.workout(w.id))
                            dataVM.setTrainingCycleEntries(entries)
                        } label: {
                            Label(w.name, systemImage: "plus.circle.fill")
                        }
                    }
                }

                Section {
                    Button("Clear entire lineup", role: .destructive) {
                        showClearCycleConfirm = true
                    }
                    .disabled(program.cycleEntries.isEmpty)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(ProgramBuilderCopy.weeklyLineupSheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
            .onAppear {
                syncScheduleStateFromProgram()
            }
            .onChange(of: dataVM.trainingProgram.anchorDayKey) { _, _ in
                syncScheduleStateFromProgram()
            }
            .confirmationDialog("Clear all workouts from your lineup?", isPresented: $showClearCycleConfirm, titleVisibility: .visible) {
                Button("Clear lineup", role: .destructive) {
                    let previous = program.cycleEntries
                    dataVM.setTrainingCycleEntries([])
                    clearedRotationUndo = previous
                    clearRotationUndoTask?.cancel()
                    clearRotationUndoTask = Task {
                        try? await Task.sleep(nanoseconds: 12_000_000_000)
                        await MainActor.run {
                            clearedRotationUndo = nil
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .overlay(alignment: .bottom) {
                if let entries = clearedRotationUndo {
                    HStack {
                        Text("Lineup cleared")
                            .font(.subheadline)
                        Spacer()
                        Button("Undo") {
                            clearRotationUndoTask?.cancel()
                            dataVM.setTrainingCycleEntries(entries)
                            clearedRotationUndo = nil
                        }
                        .fontWeight(.semibold)
                    }
                    .padding()
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onDisappear {
                clearRotationUndoTask?.cancel()
            }
        }
    }

    private var programBuilderTrainingDayOrderHeader: String {
        let n = program.cycleEntries.count
        if hasActiveDynamicProgram {
            return "Training day order (\(n)) — from your program"
        }
        return "Training day order (\(n))"
    }

    private var programBuilderTrainingDayOrderFooter: String {
        if hasActiveDynamicProgram {
            return "This lineup mirrors your generated program’s current block. Use \(ProgramBuilderCopy.coachMenuTitle) in Coach for block-level changes; you can still reorder or duplicate days here for the repeating rotation."
        }
        return "This is the repeating lineup (e.g. Push → Pull → Legs). Open a row to edit exercises. Duplicate adds another step."
    }

    private func syncScheduleStateFromProgram() {
        sessionsPerWeek = program.sessionsPerWeek
        selectedWeekdays = Set(program.preferredWeekdays)
        if let d = TrainingProgramState.date(fromDayKey: program.anchorDayKey) {
            anchorDate = d
        }
    }

    private var programBuilderWeekdayGrid: some View {
        let days: [(Int, String)] = [
            (1, "Sun"), (2, "Mon"), (3, "Tue"), (4, "Wed"),
            (5, "Thu"), (6, "Fri"), (7, "Sat")
        ]
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 52))], spacing: 8) {
            ForEach(days, id: \.0) { wd, label in
                let on = selectedWeekdays.contains(wd)
                Button {
                    if on { selectedWeekdays.remove(wd) } else { selectedWeekdays.insert(wd) }
                    dataVM.setTrainingPreferredWeekdays(Array(selectedWeekdays).sorted())
                } label: {
                    Text(label)
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(on ? Color.accentColor.opacity(0.2) : Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func workoutEditorDestination(for entry: WorkoutPlanRef) -> some View {
        @Bindable var dm = dataVM
        switch entry {
        case .workout(let id):
            if let binding = $dm.userWorkouts[id] {
                WorkoutPlanView(workout: binding, currentVM: currentVM)
                    .environment(dataVM)
                    .environmentObject(aiService)
            } else {
                Text("This workout is missing from your library.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func cycleRowLabel(index: Int, entry: WorkoutPlanRef) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(index + 1)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .frame(minWidth: 22, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(dataVM.planLabel(for: entry))
                Text("Next in your cycle")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            switch entry {
            case .workout(let wid):
                if dataVM.workout(id: wid) == nil {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(FitlogPalette.caution)
                }
            }
        }
    }

    private func duplicateEntry(at index: Int) {
        var entries = program.cycleEntries
        guard index < entries.count else { return }
        let copy = entries[index]
        entries.insert(copy, at: index + 1)
        dataVM.setTrainingCycleEntries(entries)
    }
}
