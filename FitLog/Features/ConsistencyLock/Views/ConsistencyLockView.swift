//
//  ConsistencyLockView.swift
//  FitLog
//

import SwiftUI

struct ConsistencyLockView: View {
    @Environment(ConsistencyLockModel.self) private var model
    @State private var reason: ConsistencyLockReason = .plannedBreak
    @State private var hasPlannedEnd = true
    @State private var plannedEndDate = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    @State private var note = ""
    @State private var pendingDelete: ConsistencyLockWindow?
    @State private var resumeFeedback = 0

    var body: some View {
        List {
            if let active = model.activeLock {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ConsistencyLockCopy.homeHeadline(reason: active.reason))
                            .font(.headline)
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text(ConsistencyLockCopy.homeDetail(plannedEndDate: active.plannedEndDate))
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                        if let note = active.note, !note.isEmpty {
                            Text(note)
                                .font(.footnote)
                                .foregroundStyle(FitlogPalette.secondaryText)
                        }
                        Button(ConsistencyLockCopy.resume) {
                            model.resume()
                            resumeFeedback += 1
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel(ConsistencyLockCopy.resume)
                        .accessibilityHint("Ends the current pause so training counts normally again")
                        .accessibilityAddTraits(.isButton)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text(ConsistencyLockCopy.activeStatus)
                }
            } else {
                Section {
                    Picker(ConsistencyLockCopy.reasonLabel, selection: $reason) {
                        ForEach(ConsistencyLockReason.allCases) { item in
                            Text(item.displayTitle).tag(item)
                        }
                    }
                    .accessibilityLabel(ConsistencyLockCopy.reasonLabel)
                    .accessibilityHint("Chooses why training is paused")

                    Toggle("Set a planned end date", isOn: $hasPlannedEnd)
                        .accessibilityLabel("Set a planned end date")
                        .accessibilityHint("Automatically resumes after the planned end date")

                    if hasPlannedEnd {
                        DatePicker(
                            ConsistencyLockCopy.plannedEndLabel,
                            selection: $plannedEndDate,
                            in: Date()...,
                            displayedComponents: .date
                        )
                        .accessibilityLabel(ConsistencyLockCopy.plannedEndLabel)
                    }

                    TextField(ConsistencyLockCopy.noteLabel, text: $note, axis: .vertical)
                        .accessibilityLabel(ConsistencyLockCopy.noteLabel)
                        .accessibilityHint("Optional note for this pause")

                    Button(ConsistencyLockCopy.activate) {
                        model.start(
                            reason: reason,
                            plannedEndDate: hasPlannedEnd ? plannedEndDate : nil,
                            note: note
                        )
                    }
                    .accessibilityLabel(ConsistencyLockCopy.activate)
                    .accessibilityHint("Pauses streak decay until you resume or the planned end date")
                    .accessibilityAddTraits(.isButton)
                } header: {
                    Text("Start a pause")
                } footer: {
                    Text(ConsistencyLockCopy.inactiveFooter)
                }
            }

            Section(ConsistencyLockCopy.historyTitle) {
                if model.history.isEmpty {
                    Text(ConsistencyLockCopy.emptyHistory)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityLabel(ConsistencyLockCopy.emptyHistory)
                } else {
                    ForEach(model.history) { window in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(window.reason.displayTitle)
                                .font(.body)
                                .foregroundStyle(FitlogPalette.primaryText)
                            Text(ConsistencyLockCopy.historySubtitle(window: window))
                                .font(.caption)
                                .foregroundStyle(FitlogPalette.secondaryText)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(window.reason.displayTitle), \(ConsistencyLockCopy.historySubtitle(window: window))")
                        .swipeActions {
                            Button(ConsistencyLockCopy.deleteHistory, role: .destructive) {
                                pendingDelete = window
                            }
                            .accessibilityLabel("Delete pause")
                        }
                    }
                }
            }

            if let message = model.lastErrorMessage {
                Section {
                    Text(message)
                        .foregroundStyle(FitlogPalette.coral)
                        .accessibilityLabel(message)
                }
            }
        }
        .navigationTitle(ConsistencyLockCopy.featureTitle)
        .navigationBarTitleDisplayMode(.large)
        .scrollContentBackground(.hidden)
        .background(FitlogPalette.canvas)
        .sensoryFeedback(.success, trigger: resumeFeedback)
        .onAppear { model.reload() }
        .confirmationDialog(
            "Delete this pause?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let pendingDelete {
                    model.delete(id: pendingDelete.id)
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) {
                pendingDelete = nil
            }
        }
    }
}

#if DEBUG
#Preview("Consistency Lock") {
    NavigationStack {
        ConsistencyLockView()
    }
    .environment(ConsistencyLockModel(store: InMemoryConsistencyLockStore()))
}

#Preview("Consistency Lock dark") {
    NavigationStack {
        ConsistencyLockView()
    }
    .environment(ConsistencyLockModel(store: InMemoryConsistencyLockStore()))
    .preferredColorScheme(.dark)
}
#endif
