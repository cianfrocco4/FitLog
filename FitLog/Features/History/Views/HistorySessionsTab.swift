//
//  HistorySessionsTab.swift
//  FitLog
//

import SwiftUI

struct HistorySessionsTab: View {
    @Environment(DataManager.self) private var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) private var currentVM
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(\.openCurrentWorkoutSheet) private var openCurrentWorkoutSheet
    @Environment(\.dismissCurrentWorkoutSheet) private var dismissCurrentWorkoutSheet
    @Environment(\.undoManager) private var undoManager
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @Bindable var viewModel: HistoryViewModel

    @State private var pendingStartAgainReplace: PendingWorkoutReplace?
    @State private var skipRecords: [ExerciseSkipRecord] = ExerciseSkipReasonLookup.records()

    var body: some View {
        let sessions = viewModel.filteredSessionsForSessionsTab
        let sections = viewModel.sessionsSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? viewModel.sessionSections
            : [HistorySessionSection(id: "search", title: "Results", sessions: sessions)]

        Group {
            if sessions.isEmpty {
                Section {
                    emptySessionsContent
                }
            } else {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.sessions) { session in
                            sessionRow(session)
                        }
                    } header: {
                        Text(section.title)
                    }
                    .listRowSeparatorTint(FitlogPalette.cardBorder)
                }
            }
        }
        .onAppear {
            skipRecords = ExerciseSkipReasonLookup.records()
            viewModel.ensureSessionsData()
        }
        .workoutReplaceConflictConfirmation(
            currentVM: currentVM,
            pending: $pendingStartAgainReplace,
            onAfterReplace: { openCurrentWorkoutSheet?() }
        )
    }

    @ViewBuilder
    private var emptySessionsContent: some View {
        let isSearchEmpty = viewModel.sessionsSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isSearchEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("No workouts completed yet")
                    .foregroundStyle(.secondary)
                Text("Start a workout from Home to build your history.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let tab = rootTabSelection {
                    Button("Start Workout") {
                        tab.wrappedValue = .home
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Start Workout")
                    .accessibilityHint("Switches to Home so you can begin a workout")
                }
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("No sessions match your search")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func sessionRow(_ session: WorkoutSession) -> some View {
        NavigationLink(destination: SessionDetailView(session: session)
            .environment(dataVM)
            .environment(currentVM)
        ) {
            HistorySessionRow(
                session: session,
                summary: viewModel.sessionSummary(for: session, dataVM: dataVM),
                volumeUnit: userPreferences.weightDisplayUnit,
                skipCaption: SessionSkipReasonCopy.sessionLine(
                    session: session,
                    records: skipRecords
                )
            )
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if completedSessionIsSameCalendarDay(session) {
                Button {
                    startAgainFromCompletedSession(
                        session,
                        currentVM: currentVM,
                        openCurrentWorkoutSheet: openCurrentWorkoutSheet,
                        setPendingReplace: { pendingStartAgainReplace = $0 }
                    )
                } label: {
                    Label("Continue", systemImage: "arrow.clockwise.circle.fill")
                }
                .tint(FitlogPalette.success)
                .accessibilityHint("Continues this session with the same logged sets")
            }
            if session.isCompleted {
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
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button("Delete", role: .destructive) {
                fitlogDeleteCompletedSessionWithUndo(session, dataVM: dataVM, undoManager: undoManager)
            }
        }
    }
}
