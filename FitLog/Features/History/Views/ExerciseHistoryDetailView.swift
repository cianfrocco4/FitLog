//
//  ExerciseHistoryDetailView.swift
//  FitLog
//

import SwiftUI

struct ExerciseHistoryDetailView: View {
    @Environment(DataManager.self) var dataVM
    @Environment(EntitlementStore.self) private var entitlementStore
    @EnvironmentObject var userPreferences: UserPreferences
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @Environment(\.fitlogCoachDeepLink) private var coachDeepLink
    @Environment(\.dismissCurrentWorkoutSheet) private var dismissCurrentWorkoutSheet
    @Environment(\.fitlogOpenInSessionCoach) private var openInSessionCoach
    let exerciseId: UUID
    let rangeSessions: [WorkoutSession]
    let allSessionsSorted: [WorkoutSession]
    @State private var dataScope: ExerciseHistoryDataScope = .selectedRange
    @State private var showPaywall = false
    /// Bumps when a Premium-only scope is rejected so the segmented picker resyncs visually.
    @State private var dataScopePickerEpoch = 0

    /// Rejects All-time for free users without briefly mutating `dataScope` (avoids chart/session flash).
    private var dataScopeSelection: Binding<ExerciseHistoryDataScope> {
        PremiumGatedSelection.binding(
            get: { dataScope },
            set: { dataScope = $0 },
            requiresPremium: { $0.requiresPremium },
            hasPremiumAccess: { entitlementStore.hasAccess(to: .unlimitedHistory) },
            onDenied: { showPaywall = true },
            resyncToken: $dataScopePickerEpoch
        )
    }

    private var effectiveSessions: [WorkoutSession] {
        switch dataScope {
        case .selectedRange:
            return rangeSessions
        case .allTime:
            return allSessionsSorted
        }
    }

    private var sessionLogs: [(session: WorkoutSession, log: ExerciseLog)] {
        effectiveSessions.compactMap { session in
            guard let log = session.exerciseLogs.first(where: {
                $0.workoutExercise.exerciseId == exerciseId
                    || $0.workoutExercise.snapshot?.exerciseId == exerciseId
            }) else { return nil }
            return (session, log)
        }.sorted { ($0.session.endTime ?? $0.session.startTime) > ($1.session.endTime ?? $1.session.startTime) }
    }

    private var navigationTitle: String {
        if let ex = dataVM.globalExercises.first(where: { $0.id == exerciseId }) {
            return dataVM.resolvedDisplayName(for: ex)
        }
        if let log = sessionLogs.first?.log {
            return dataVM.displayName(for: log.workoutExercise)
        }
        return "Exercise"
    }

    private var chartLogs: [(sessionId: UUID, date: Date, log: ExerciseLog)] {
        sessionLogs.map { item in
            (
                sessionId: item.session.id,
                date: item.session.endTime ?? item.session.startTime,
                log: item.log
            )
        }
    }

    private var progressionPoints: [HistoryChartScrubPoint] {
        HistoryExerciseChartPresentation.estimatedOneRMPoints(logs: chartLogs)
    }

    private var topSetPoints: [HistoryChartScrubPoint] {
        HistoryExerciseChartPresentation.topSetPoints(logs: chartLogs)
    }

    private var volumePoints: [HistoryChartScrubPoint] {
        HistoryExerciseChartPresentation.volumePoints(logs: chartLogs)
    }

    private var progressionInsight: String? {
        guard let peak = HistoryExerciseChartPresentation.peakValue(in: progressionPoints) else { return nil }
        let d = WeightStoreConversion.displayValue(storedPounds: peak, unit: userPreferences.weightDisplayUnit)
        let rounded = d == floor(d) ? "\(Int(d))" : String(format: "%.1f", d)
        let u = userPreferences.weightDisplayUnit.shortLabel
        return "Peak estimated 1RM in this range: \(rounded) \(u) (Epley, working sets only)."
    }

    var body: some View {
        List {
            Section {
                Picker("Scope", selection: dataScopeSelection) {
                    ForEach(ExerciseHistoryDataScope.allCases, id: \.rawValue) { scope in
                        if scope.requiresPremium, !entitlementStore.hasAccess(to: .unlimitedHistory) {
                            Label("\(scope.label) (Premium)", systemImage: "lock.fill").tag(scope)
                        } else {
                            Text(scope.label).tag(scope)
                        }
                    }
                }
                .pickerStyle(.segmented)
                .id(dataScopePickerEpoch)
            } footer: {
                Text(
                    dataScope == .selectedRange
                        ? "Matches the time range on the History tab."
                        : "Every session that included this exercise (no date limit)."
                )
                .font(.caption2)
            }

            if !progressionPoints.isEmpty {
                Section {
                    if progressionPoints.count >= 2 {
                        ExerciseHistoryScrubChart(
                            title: "Strength trend (est. 1RM)",
                            kind: .estimatedOneRM,
                            points: progressionPoints,
                            unit: userPreferences.weightDisplayUnit,
                            accessibilitySummary: "Strength progression chart"
                        )
                    }
                    if topSetPoints.count >= 2 {
                        ExerciseHistoryScrubChart(
                            title: "Top set",
                            kind: .topSet,
                            points: topSetPoints,
                            unit: userPreferences.weightDisplayUnit,
                            accessibilitySummary: "Top set trend chart"
                        )
                    }
                    if let progressionInsight {
                        Text(progressionInsight)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Progression")
                }
            }

            if volumePoints.count >= 2 {
                Section {
                    ExerciseHistoryScrubChart(
                        title: "Volume per session",
                        kind: .volume,
                        points: volumePoints,
                        unit: userPreferences.weightDisplayUnit,
                        accessibilitySummary: "Volume per session chart"
                    )
                } header: {
                    Text("Volume trend")
                } footer: {
                    Text("Sum of load × reps for this exercise each session (including drop segments).")
                        .font(.caption2)
                }
            }

            ForEach(sessionLogs, id: \.session.id) { item in
                Section {
                    HStack {
                        Text("Workout")
                        Spacer()
                        Text(item.session.workout.name)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Date")
                        Spacer()
                        Text(HistoryView.formatDateStatic(item.session.endTime ?? item.session.startTime))
                            .foregroundStyle(.secondary)
                    }
                    if let slotLabel = HistoryView.templateSlotCaption(for: item.log, session: item.session, libraryWorkouts: dataVM.userWorkouts) {
                        HStack {
                            Text("From plan")
                            Spacer()
                            Text(slotLabel)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    ForEach(item.log.loggedSets) { set in
                        VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                            HStack {
                                Text(set.weightRepsDisplaySummary(displayUnit: userPreferences.weightDisplayUnit))
                                if let badge = set.setTypeBadgeLabel {
                                    Text(badge)
                                        .carbideCaption()
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(.quaternary, in: Capsule())
                                }
                                Spacer()
                            }
                            let summary = set.configurationSummary(fieldNames: item.log.workoutExercise.configurationFields)
                            if !summary.isEmpty {
                                Text(summary)
                                    .carbideCaption()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text(HistoryView.formatDateStatic(item.session.endTime ?? item.session.startTime))
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(FitlogPalette.canvas)
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Ask Coach") {
                    if let openInSessionCoach {
                        openInSessionCoach()
                        return
                    }
                    let payload = CoachAskCoachPayloadBuilder.exerciseDetail(exerciseName: navigationTitle)
                    CoachAskCoachRouting.open(
                        payload: payload,
                        tabSelection: rootTabSelection,
                        coachDeepLink: coachDeepLink
                    )
                    dismissCurrentWorkoutSheet?()
                }
                .accessibilityLabel("Ask Coach")
                .accessibilityHint("Opens Coach with a prompt about this exercise")
                .accessibilityIdentifier(FitLogA11yID.exerciseAskCoach)
                    .carbideToolbarTextButton()
            }
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(
                triggerFeature: .unlimitedHistory,
                analyticsSource: "exercise_history_all_time"
            )
            .environment(entitlementStore)
        }
    }
}
