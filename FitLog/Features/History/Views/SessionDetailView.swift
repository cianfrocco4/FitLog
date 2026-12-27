//
//  SessionDetailView.swift
//  FitLog
//

import SwiftUI

struct SessionDetailView: View {
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var userPreferences: UserPreferences
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openCurrentWorkoutSheet) private var openCurrentWorkoutSheet
    @Environment(\.dismissCurrentWorkoutSheet) private var dismissCurrentWorkoutSheet
    @Environment(\.undoManager) private var undoManager
    let session: WorkoutSession

    @State private var confirmDeleteSession = false
    @State private var pendingStartAgainReplace: PendingWorkoutReplace?
    @State private var prKindsBySetId: [UUID: [PersonalRecordEvent.Kind]] = [:]
    @State private var skipRecords: [ExerciseSkipRecord] = ExerciseSkipReasonLookup.records()

    private var endDate: Date { session.endTime ?? session.startTime }

    private var canStartAgainToday: Bool {
        completedSessionIsSameCalendarDay(session)
    }

    private var sessionPlanLine: String {
        switch session.sessionPlanOrigin {
        case nil:
            return "Not recorded (older log)"
        case .workout(let id):
            if let w = dataVM.workout(id: id) {
                return "\(w.name) (\(w.listDetailSubtitle))"
            }
            return "Plan workout (removed from library)"
        }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Text("Date")
                    Spacer()
                    Text(HistoryView.formatDateStatic(endDate))
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Duration")
                    Spacer()
                    Text(HistoryView.durationStringStatic(for: session))
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Session plan")
                    Spacer()
                    Text(sessionPlanLine)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            }
            if !session.sessionNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("Workout notes") {
                    Text(session.sessionNotes)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if session.isCompleted {
                Section {
                    if canStartAgainToday {
                        Button {
                            startAgainFromCompletedSession(
                                session,
                                currentVM: currentVM,
                                openCurrentWorkoutSheet: openCurrentWorkoutSheet,
                                setPendingReplace: { pendingStartAgainReplace = $0 }
                            )
                        } label: {
                            Label("Continue session", systemImage: "arrow.clockwise.circle.fill")
                        }
                        .accessibilityHint("Continues this session with the same logged sets and progress")
                    }
                    Button {
                        repeatWorkoutFromCompletedSession(
                            session,
                            currentVM: currentVM,
                            openCurrentWorkoutSheet: openCurrentWorkoutSheet,
                            dismissCurrentWorkoutSheet: dismissCurrentWorkoutSheet,
                            setPendingReplace: { pendingStartAgainReplace = $0 }
                        )
                    } label: {
                        Label("Repeat workout", systemImage: "arrow.counterclockwise")
                    }
                    .tint(FitlogPalette.accent)
                    .accessibilityHint("Starts a new workout today with these exercises and last sets. This history entry stays unchanged.")
                } footer: {
                    if canStartAgainToday {
                        Text("Continue keeps this session’s logged sets. Repeat workout starts a new session today with those sets ready to log. This history entry stays unchanged.")
                    } else {
                        Text("Starts a new session today with the same exercises. Last weights, reps, and cardio are filled in for you to log. This history entry stays unchanged.")
                    }
                }
            }
            let sessionCardio = CardioSessionAggregatesCalculator.aggregates(
                for: session,
                exercises: dataVM.globalExercises
            )
            if sessionCardio.hasCardio {
                Section("Cardio summary") {
                    CardioCompletionRingView(
                        durationSeconds: sessionCardio.durationSeconds,
                        distanceMeters: sessionCardio.distanceMeters,
                        durationGoalSeconds: nil,
                        distanceGoalMeters: nil
                    )
                    LabeledContent("Segments", value: "\(sessionCardio.segmentCount)")
                }
            }

            ForEach(session.exerciseLogs) { log in
                let memberCount = SupersetPairing.taggedMemberCount(for: log, in: session.exerciseLogs)
                let letter = memberCount >= 2 ? SupersetPairing.letter(for: log, in: session) : nil
                let accent = letter == nil ? nil : SupersetAccent.color(for: log, in: session)
                let isFirstInGroup = log.supersetTag.map { tag in
                    session.exerciseLogs.first(where: { $0.supersetTag?.groupId == tag.groupId })?.id == log.id
                } ?? false
                Section {
                    if isFirstInGroup, memberCount >= 2,
                       let groupId = log.supersetTag?.groupId {
                        let members = session.supersetMembers(for: groupId)
                        if let label = SupersetPairing.historyGroupLabel(for: members) {
                            HistorySupersetGroupBanner(
                                label: label,
                                accent: accent ?? Color.blue
                            )
                        }
                    }
                    historyExerciseBlock(log: log, accent: accent)
                } header: {
                    historyExerciseHeader(log: log, letter: letter, accent: accent)
                }
            }
        }
        .navigationTitle(session.workout.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete", role: .destructive) {
                    confirmDeleteSession = true
                }
            }
        }
        .confirmationDialog(
            "Remove this workout from your history? You can undo from the navigation bar.",
            isPresented: $confirmDeleteSession,
            titleVisibility: .visible
        ) {
            Button("Delete from history", role: .destructive) {
                fitlogDeleteCompletedSessionWithUndo(session, dataVM: dataVM, undoManager: undoManager)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
        .workoutReplaceConflictConfirmation(
            currentVM: currentVM,
            pending: $pendingStartAgainReplace,
            onAfterReplace: { openCurrentWorkoutSheet?() }
        )
        .onAppear {
            skipRecords = ExerciseSkipReasonLookup.records()
            rebuildSessionDetailPRMap()
        }
    }

    private func rebuildSessionDetailPRMap() {
        var map: [UUID: [PersonalRecordEvent.Kind]] = [:]
        for log in session.exerciseLogs {
            for set in log.loggedSets {
                if set.unilateral != nil, set.countsTowardLoadPRMetrics, let exerciseId = log.workoutExercise.exerciseId, let entry = set.unilateral {
                    var kinds: [PersonalRecordEvent.Kind] = []
                    let prior = UnilateralPersonalRecordDetector.priorSessions(
                        before: set,
                        log: log,
                        session: session,
                        completed: dataVM.completedSessions
                    )
                    for side in ExerciseSide.allCases {
                        kinds.append(contentsOf: UnilateralPersonalRecordDetector.kindsBeaten(
                            entry: entry,
                            side: side,
                            exerciseId: exerciseId,
                            priorSessions: prior
                        ))
                    }
                    if !kinds.isEmpty {
                        map[set.id] = Array(Set(kinds))
                    }
                } else {
                    let kinds = dataVM.personalRecordKindsForHistoricalSet(set: set, log: log, session: session)
                    if !kinds.isEmpty {
                        map[set.id] = kinds
                    }
                }
            }
        }
        prKindsBySetId = map
    }

    @ViewBuilder
    private func historyExerciseHeader(log: ExerciseLog, letter: String?, accent: Color?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                if let accent {
                    Capsule()
                        .fill(accent)
                        .frame(width: 4, height: 16)
                }
                Text(dataVM.displayName(for: log.workoutExercise))
                if let letter, let accent {
                    Text(letter)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(accent, in: Capsule())
                        .accessibilityLabel("Superset \(letter)")
                }
            }
            if let slotLabel = HistoryView.templateSlotCaption(for: log, session: session, libraryWorkouts: dataVM.userWorkouts) {
                Text("From plan: \(slotLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let skipLine = SessionSkipReasonCopy.exerciseLine(
                log: log,
                sessionID: session.id,
                records: skipRecords
            ) {
                Text(skipLine)
                    .font(CarbideTypography.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .accessibilityIdentifier(FitLogA11yID.historyExerciseSkipReason)
                    .accessibilityLabel(skipLine)
            }
            if !log.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(log.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func historyExerciseBlock(log: ExerciseLog, accent: Color?) -> some View {
        let showCardioTimeline = log.loggedSets.contains(where: { $0.isCardioEntry })
            && log.loggedSets.allSatisfy { $0.isCardioEntry || $0.countsTowardCardioTotals }
        if showCardioTimeline {
            CardioIntervalTimelineView(loggedSets: log.loggedSets)
                .padding(.vertical, 4)
        }
        let listedSets = showCardioTimeline
            ? log.loggedSets.filter { !$0.isCardioEntry }
            : log.loggedSets
        if listedSets.isEmpty,
           SessionSkipReasonCopy.exerciseLine(
            log: log,
            sessionID: session.id,
            records: skipRecords
           ) != nil {
            Text("No sets logged")
                .font(CarbideTypography.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
        }
        ForEach(listedSets) { set in
            historyLoggedSetRow(set: set, log: log, accent: accent)
        }
    }

    @ViewBuilder
    private func historyLoggedSetRow(set: LoggedSet, log: ExerciseLog, accent: Color?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if let accent {
                    Capsule()
                        .fill(accent)
                        .frame(width: 3, height: 18)
                }
                Text(
                    set.isCardioEntry
                        ? set.cardioDisplaySummary
                        : set.weightRepsDisplaySummary(displayUnit: userPreferences.weightDisplayUnit)
                )
                if let badge = WorkoutSetTypeCycle.compactBadge(for: set.setType) ?? set.setTypeBadgeLabel {
                    Text(badge)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
                if let rpe = set.rpe {
                    Text(HistoryFormatters.rpeLabel(rpe))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
                if let kinds = prKindsBySetId[set.id], !kinds.isEmpty {
                    ForEach(kinds, id: \.self) { k in
                        Text(historySessionPRBadgeLabel(k))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(FitlogPalette.highlight)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(FitlogPalette.highlight.opacity(0.15), in: Capsule())
                    }
                }
                Spacer()
            }
            let summary = set.configurationSummary(fieldNames: log.workoutExercise.configurationFields)
            if !summary.isEmpty {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !set.dropSegments.isEmpty {
                HistoryNestedDropRows(
                    segments: set.dropSegments,
                    unit: userPreferences.weightDisplayUnit
                )
            }
        }
        .overlay(alignment: .leading) {
            if let accent {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent)
                    .frame(width: 3)
                    .padding(.vertical, 2)
                    .offset(x: -8)
            }
        }
    }
}
