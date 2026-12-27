//
//  HistoryOverviewTab.swift
//  FitLog
//

import SwiftUI
import Charts

struct HistoryOverviewTab: View {
    @Environment(DataManager.self) private var dataVM
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var viewModel: HistoryViewModel

    @State private var showVolumeInfo = false
    @State private var showPaywall = false
    @State private var paywallTrigger: PremiumFeature = .advancedAnalytics
    @State private var showWeeklyRecapSheet = false
    @State private var weeklyRecapStore = UserDefaultsWeeklyRecapStore()

    private var isPremium: Bool {
        entitlementStore.isPremium
    }

    private var hasAdvancedAnalytics: Bool {
        entitlementStore.hasAccess(to: .advancedAnalytics)
    }

    private var hasUnlimitedHistory: Bool {
        entitlementStore.hasAccess(to: .unlimitedHistory)
    }

    private var volumeUnit: String {
        HistoryFormatters.volumeUnitLabel(weightUnit: userPreferences.weightDisplayUnit)
    }

    var body: some View {
        Group {
            weeklyRecapSection
                .sheet(isPresented: $showWeeklyRecapSheet, onDismiss: {
                    weeklyRecapStore.markSeen(weekKey: historyWeeklyRecap.weekKey)
                }) {
                    WeeklyRecapSheet(
                        recap: historyWeeklyRecap,
                        displayUnit: userPreferences.weightDisplayUnit,
                        onDismiss: { showWeeklyRecapSheet = false }
                    )
                }
            timeframeSection
            kpiSection
            if HistoryOverviewPresentation.showsHeroChartSection(hasAdvancedAnalytics: hasAdvancedAnalytics) {
                heroChartSection
            }
            HistoryProgressSection()
                .environment(dataVM)
                .environmentObject(userPreferences)
            muscleVolumeRecoverySection
            if hasUnlimitedHistory {
                heatmapSection
            }
            if hasAdvancedAnalytics {
                trendsSection
                muscleBalanceSection
            }
            if HistoryOverviewPresentation.showsSubtlePremiumUpsell(isPremium: isPremium) {
                subtlePremiumUpsell
            }
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(
                triggerFeature: paywallTrigger,
                analyticsSource: paywallTrigger == .advancedAnalytics
                    ? "history_overview_analytics"
                    : "history_overview_history"
            )
            .environment(entitlementStore)
        }
        .onChange(of: entitlementStore.isPremium) { _, premium in
            let resolved = HistoryOverviewPresentation.resolvedRange(
                selected: viewModel.dayRange,
                isPremium: premium
            )
            if resolved != viewModel.dayRange {
                viewModel.dayRange = resolved
            }
        }
        .popover(isPresented: $showVolumeInfo) {
            Text(HistoryFormatters.volumeUnitExplanation(weightUnit: userPreferences.weightDisplayUnit))
                .font(.subheadline)
                .padding()
                .presentationCompactAdaptation(.popover)
        }
    }

    private var historyWeeklyRecap: WeeklyRecap {
        WeeklyRecapSnapshotBuilder.makeRecap(
            completedSessions: dataVM.completedSessions,
            trainingProgram: dataVM.trainingProgram,
            exercises: dataVM.globalExercises,
            consistencyLockWindows: UserDefaultsConsistencyLockStore().loadAll(),
            dayStreak: dataVM.homeProgressSummary().dayStreak,
            weightUnit: userPreferences.weightDisplayUnit,
            hasDynamicProgram: dataVM.dynamicProgramState != nil,
            liveResolve: { dataVM.resolvedScheduleDay(for: $0) }
        )
    }

    private var weeklyRecapSection: some View {
        Section {
            Button {
                showWeeklyRecapSheet = true
            } label: {
                HStack(alignment: .center, spacing: CarbideSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weekly recap")
                            .carbideRowTitle()
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text(historyWeeklyRecap.sessionsLine)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: CarbideSpacing.xs)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                .frame(minHeight: CarbideHitTarget.minimum)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(FitLogA11yID.historyWeeklyRecap)
            .accessibilityLabel("Weekly recap. \(historyWeeklyRecap.sessionsLine)")
            .accessibilityHint("Opens this week's recap and momentum card")
            .accessibilityAddTraits(.isButton)
        }
    }

    private var kpiSection: some View {
        Section {
            if viewModel.sessionsInDateRange.isEmpty {
                emptyOverviewMessage
            } else {
                HistoryStatsStrip(items: overviewStatItems)
            }
        } header: {
            Text("At a glance")
        } footer: {
            if !viewModel.sessionsInDateRange.isEmpty {
                Text("Showing data for \(viewModel.rangeDescription).")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var showsPriorPeriodComparison: Bool {
        HistoryOverviewPresentation.sanitizedComparePriorPeriod(
            viewModel.comparePriorPeriod,
            range: viewModel.dayRange
        )
    }

    private var overviewStatItems: [HistoryStatsStripItem] {
        [
            HistoryStatsStripItem(
                id: "sessions",
                title: "Sessions",
                value: "\(viewModel.currentKPIs.sessions)",
                deltaLine: showsPriorPeriodComparison
                    ? HistoryAggregator.deltaLine(
                        current: viewModel.currentKPIs.sessions,
                        prior: viewModel.priorKPIs.sessions,
                        invert: false
                    )
                    : nil
            ),
            HistoryStatsStripItem(
                id: "volume",
                title: "Volume",
                value: "\(HistoryFormatters.formatCompact(viewModel.currentKPIs.totalVolume)) \(volumeUnit)",
                deltaLine: showsPriorPeriodComparison
                    ? HistoryAggregator.deltaLine(
                        current: Int(viewModel.currentKPIs.totalVolume.rounded()),
                        prior: Int(viewModel.priorKPIs.totalVolume.rounded()),
                        invert: false
                    )
                    : nil,
                showsInfoButton: true,
                onInfo: { showVolumeInfo = true }
            ),
            HistoryStatsStripItem(
                id: "avg",
                title: "Avg session",
                value: HistoryFormatters.formatAvgDuration(viewModel.currentKPIs.avgSessionSeconds),
                deltaLine: showsPriorPeriodComparison
                    ? HistoryAggregator.deltaLine(
                        current: viewModel.currentKPIs.avgSessionSeconds,
                        prior: viewModel.priorKPIs.avgSessionSeconds,
                        invert: true
                    )
                    : nil
            ),
            HistoryStatsStripItem(
                id: "sets",
                title: "Total sets",
                value: HistoryFormatters.formatCompactInt(viewModel.currentKPIs.totalSets),
                deltaLine: showsPriorPeriodComparison
                    ? HistoryAggregator.deltaLine(
                        current: viewModel.currentKPIs.totalSets,
                        prior: viewModel.priorKPIs.totalSets,
                        invert: false
                    )
                    : nil
            ),
            HistoryStatsStripItem(
                id: "days",
                title: "Days trained",
                value: "\(viewModel.currentKPIs.daysTrained)",
                deltaLine: showsPriorPeriodComparison
                    ? HistoryAggregator.deltaLine(
                        current: viewModel.currentKPIs.daysTrained,
                        prior: viewModel.priorKPIs.daysTrained,
                        invert: false
                    )
                    : nil
            ),
            HistoryStatsStripItem(
                id: "streak",
                title: "Streak",
                value: viewModel.currentTrainingStreak == 0
                    ? "—"
                    : "\(viewModel.currentTrainingStreak) day\(viewModel.currentTrainingStreak == 1 ? "" : "s")"
            )
        ]
    }

    private var timeframeSection: some View {
        Section {
            HistoryTimeframePills(
                selected: viewModel.dayRange,
                isPremium: hasUnlimitedHistory,
                onTap: handleTimeframeTap
            )
            .listRowInsets(EdgeInsets(top: CarbideSpacing.xs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xs, trailing: CarbideSpacing.screenHorizontalMargin))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private var heroChartSection: some View {
        Section {
            switch HistoryOverviewPresentation.heroChartState(sessionCount: viewModel.sessionsInDateRange.count) {
            case .lowData:
                heroLowDataPrompt
            case .chart:
                VStack(alignment: .leading, spacing: 18) {
                    volumePerWeekChart
                    workoutsPerWeekChart
                }
                .padding(.vertical, CarbideSpacing.xxs)
            }
        } header: {
            Text("Progress")
        }
    }

    private var heroLowDataPrompt: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(HistoryOverviewPresentation.lowDataTitle)
                .carbideSectionHeader()
                .foregroundStyle(FitlogPalette.primaryText)
            Text(HistoryOverviewPresentation.lowDataMessage)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(FitLogA11yID.historyHeroLowData)
    }

    private var muscleVolumeRecoverySection: some View {
        Section {
            MuscleVolumeRecoveryCardView(presentation: muscleVolumeRecoveryPresentation)
                .listRowInsets(EdgeInsets(top: CarbideSpacing.xs, leading: CarbideSpacing.screenHorizontalMargin, bottom: CarbideSpacing.xs, trailing: CarbideSpacing.screenHorizontalMargin))
                .listRowBackground(Color.clear)
        } header: {
            Text("Volume & recovery")
        }
    }

    private var muscleVolumeRecoveryPresentation: MuscleVolumeRecoveryCardPresentation {
        let library = Dictionary(dataVM.globalExercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let dayKey = TrainingProgramState.dayKey(for: Date())
        let readiness = dataVM.readinessStore.load(dayKey: dayKey)
        let report = MuscleVolumeRecoveryEngine.report(
            sessions: dataVM.completedSessions,
            exercisesById: library,
            window: .rollingSevenDays,
            readiness: readiness,
            now: Date(),
            calendar: .current
        )
        return MuscleVolumeRecoveryCardPresentation.make(
            report: report,
            completedSessions: dataVM.completedSessions
        )
    }

    @ViewBuilder
    private var emptyOverviewMessage: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Nothing in this range yet")
                .carbideSectionHeader()
            Text("Finish a workout from Home or follow your Plan to populate History.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let tab = rootTabSelection {
                HStack(spacing: CarbideSpacing.sm) {
                    Button("Home") { tab.wrappedValue = .home }
                        .buttonStyle(.borderedProminent)
                    Button("Plan") { tab.wrappedValue = .plan }
                        .buttonStyle(.bordered)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
    }

    private var heatmapSection: some View {
        Section {
            if dataVM.completedSessions.isEmpty {
                Text("Complete workouts to see your training density here.")
                    .carbideCaption()
                    .foregroundStyle(.secondary)
            } else {
                TrainingHeatmapView(days: viewModel.yearHeatmapDays)
                    .padding(.vertical, CarbideSpacing.xxs)
                    .padding(.bottom, 28)
            }
        } header: {
            Text("Training year (365 days)")
        }
    }

    private var trendsSection: some View {
        Section {
            if viewModel.sessionsInDateRange.isEmpty {
                Text("Complete workouts to see trends")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, CarbideSpacing.xl)
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    cardioChart
                    setsPerWeekChart
                }
                .padding(.vertical, 6)
            }
        } header: {
            Text("Trends")
        }
    }

    private var workoutsPerWeekChart: some View {
        TrendChartCard(
            title: "Workouts per week",
            style: .bar(color: FitlogPalette.chartPrimary),
            weekStarts: viewModel.weeklyWorkouts.map(\.weekStart),
            values: viewModel.weeklyWorkouts.map { Double($0.count) },
            priorWeekStarts: viewModel.priorWeeklyWorkouts.map(\.weekStart),
            priorValues: viewModel.priorWeeklyWorkouts.map { Double($0.count) },
            showComparison: showsPriorPeriodComparison,
            average: weeklyWorkoutsAverage,
            averageLabel: averageWorkoutsLabel,
            yAxisFormatter: { "\(Int($0.rounded()))" },
            selectionAnnotation: { week, value in
                "Week of \(HistoryFormatters.formatMediumDate(week)): \(Int(value.rounded())) workouts"
            },
            accessibilitySummary: "Workouts per week trend chart",
            selectedWeek: $viewModel.selectedWorkoutsWeek,
            summaryValueText: HistoryChartScrubFormatting.countText(
                Double(viewModel.currentKPIs.sessions),
                noun: "session"
            ),
            summaryCaption: viewModel.rangeDescription,
            valueText: { HistoryChartScrubFormatting.countText($0, noun: "workout") },
            chartAccessibilityIdentifier: "fitlog.history.hero.workouts"
        )
    }

    private var volumePerWeekChart: some View {
        TrendChartCard(
            title: "Volume per week (\(volumeUnit))",
            style: .areaLine(
                areaGradient: [FitlogPalette.caution.opacity(0.35), FitlogPalette.caution.opacity(0.06)],
                lineColor: FitlogPalette.caution
            ),
            weekStarts: viewModel.weeklyVolume.map(\.weekStart),
            values: viewModel.weeklyVolume.map(\.volume),
            priorWeekStarts: viewModel.priorWeeklyVolume.map(\.weekStart),
            priorValues: viewModel.priorWeeklyVolume.map(\.volume),
            showComparison: showsPriorPeriodComparison,
            average: weeklyVolumeAverage,
            averageLabel: "avg \(HistoryFormatters.formatCompact(weeklyVolumeAverage ?? 0))",
            yAxisFormatter: HistoryFormatters.formatCompact,
            selectionAnnotation: { week, value in
                "Week of \(HistoryFormatters.formatMediumDate(week)): \(HistoryFormatters.formatCompact(value)) \(volumeUnit)"
            },
            accessibilitySummary: "Weekly training volume trend chart",
            selectedWeek: $viewModel.selectedVolumeWeek,
            summaryValueText: "\(HistoryFormatters.formatCompact(viewModel.currentKPIs.totalVolume)) \(volumeUnit)",
            summaryCaption: viewModel.rangeDescription,
            valueText: { "\(HistoryFormatters.formatCompact($0)) \(volumeUnit)" },
            chartAccessibilityIdentifier: FitLogA11yID.historyHeroChart
        )
    }

    private var setsPerWeekChart: some View {
        TrendChartCard(
            title: "Sets per week",
            style: .areaLine(
                areaGradient: [FitlogPalette.success.opacity(0.32), FitlogPalette.success.opacity(0.06)],
                lineColor: FitlogPalette.success
            ),
            weekStarts: viewModel.weeklySetCounts.map(\.weekStart),
            values: viewModel.weeklySetCounts.map { Double($0.count) },
            priorWeekStarts: viewModel.priorWeeklySetCounts.map(\.weekStart),
            priorValues: viewModel.priorWeeklySetCounts.map { Double($0.count) },
            showComparison: showsPriorPeriodComparison,
            average: weeklySetsAverage,
            averageLabel: "avg \(HistoryFormatters.formatCompact(weeklySetsAverage ?? 0))",
            yAxisFormatter: { "\(Int($0.rounded()))" },
            selectionAnnotation: { week, value in
                "Week of \(HistoryFormatters.formatMediumDate(week)): \(Int(value.rounded())) sets"
            },
            accessibilitySummary: "Weekly sets trend chart",
            selectedWeek: $viewModel.selectedSetsWeek,
            summaryValueText: HistoryChartScrubFormatting.countText(
                Double(viewModel.currentKPIs.totalSets),
                noun: "set"
            ),
            summaryCaption: viewModel.rangeDescription,
            valueText: { HistoryChartScrubFormatting.countText($0, noun: "set") },
            chartAccessibilityIdentifier: "fitlog.history.trends.sets"
        )
    }

    private var cardioChart: some View {
        CardioTrendChartCard(
            weeklyCardio: viewModel.weeklyCardio,
            priorWeeklyCardio: viewModel.priorWeeklyCardio,
            showComparison: showsPriorPeriodComparison,
            average: weeklyCardioAverage,
            selectedWeek: $viewModel.selectedCardioWeek
        )
    }

    @ViewBuilder
    private var muscleBalanceSection: some View {
        if !viewModel.sessionsInDateRange.isEmpty {
            Section {
                if viewModel.muscleVolumeRows.isEmpty {
                    Text("No muscle-tagged exercises in this range")
                        .foregroundStyle(.secondary)
                } else {
                    HistoryChartCard(title: "Volume by muscle (\(volumeUnit))", infoAction: { showVolumeInfo = true }) {
                        Chart(viewModel.muscleVolumeRows) { row in
                            BarMark(
                                x: .value("Volume", row.volume),
                                y: .value("Muscle", row.name)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.mint.opacity(0.85), .teal.opacity(0.75)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        }
                        .chartXAxis {
                            AxisMarks { v in
                                AxisGridLine()
                                AxisValueLabel {
                                    if let n = v.as(Double.self) {
                                        Text(HistoryFormatters.formatCompact(n))
                                    }
                                }
                            }
                        }
                        .chartYAxis {
                            AxisMarks(preset: .aligned) { _ in
                                AxisValueLabel()
                            }
                        }
                        .frame(height: CGFloat(min(380, max(140, viewModel.muscleVolumeRows.count * 30))))
                        .accessibilityChartDescriptor(
                            MuscleVolumeChartAXDescriptor(
                                rows: viewModel.muscleVolumeRows,
                                valueFormatter: HistoryFormatters.formatCompact
                            )
                        )
                    }
                }
            } header: {
                Text("Muscle balance")
            }
        }
    }

    private var subtlePremiumUpsell: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(HistoryOverviewPresentation.subtleUpsellTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                Text(HistoryOverviewPresentation.subtleUpsellMessage)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button(HistoryOverviewPresentation.subtleUpsellButtonTitle) {
                    paywallTrigger = .advancedAnalytics
                    showPaywall = true
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .buttonStyle(.plain)
                .accessibilityLabel(HistoryPremiumUpsellAccessibility.unlockLabel(for: .overviewPremium))
                .accessibilityHint(HistoryPremiumUpsellAccessibility.unlockHint(for: .overviewPremium))
                .accessibilityIdentifier(FitLogA11yID.historyOverviewPremiumUpsell)
            }
            .padding(.vertical, CarbideSpacing.xxs)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: isPremium)
        }
    }

    private func handleTimeframeTap(_ range: HistoryDayRange) {
        switch HistoryOverviewPresentation.tapDecision(
            tapped: range,
            current: viewModel.dayRange,
            isPremium: hasUnlimitedHistory
        ) {
        case .select(let selected):
            viewModel.dayRange = selected
        case .presentPaywall(let keeping):
            if viewModel.dayRange != keeping {
                viewModel.dayRange = keeping
            }
            paywallTrigger = .unlimitedHistory
            showPaywall = true
        }
    }

    private var weeklyWorkoutsAverage: Double? {
        let values = viewModel.weeklyWorkouts.map { Double($0.count) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(viewModel.weeksInSelectedRange)
    }

    private var averageWorkoutsLabel: String {
        guard let avg = weeklyWorkoutsAverage else { return "" }
        return "avg \(Int(avg.rounded()))"
    }

    private var weeklyVolumeAverage: Double? {
        let values = viewModel.weeklyVolume.map(\.volume)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(viewModel.weeksInSelectedRange)
    }

    private var weeklySetsAverage: Double? {
        let values = viewModel.weeklySetCounts.map { Double($0.count) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(viewModel.weeksInSelectedRange)
    }

    private var weeklyCardioAverage: Double? {
        let values = viewModel.weeklyCardio.map(\.minutes)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(viewModel.weeksInSelectedRange)
    }
}
