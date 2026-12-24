//
//  ConsistencyLockView.swift
//  FitLog
//
//  Hairline Consistency Lock settings. Pause windows persist in UserDefaults.
//

import SwiftUI

struct ConsistencyLockView: View {
    @Environment(ConsistencyLockModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reason: ConsistencyLockReason = .plannedBreak
    @State private var hasPlannedEnd = true
    @State private var plannedEndDate = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    @State private var note = ""
    @State private var pendingDelete: ConsistencyLockWindow?
    @State private var resumeFeedback = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let active = model.activeLock {
                    activeSection(active)
                } else {
                    startSection
                }

                historySection

                if let message = model.lastErrorMessage {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.destructive)
                        .accessibilityLabel(message)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(FitlogPalette.canvas)
        .navigationTitle(ConsistencyLockCopy.featureTitle)
        .navigationBarTitleDisplayMode(.large)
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

    private func activeSection(_ active: ConsistencyLockWindow) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(ConsistencyLockCopy.activeStatus)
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
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityLabel(ConsistencyLockCopy.resume)
                .accessibilityHint("Ends the current pause so training counts normally again")
                .accessibilityAddTraits(.isButton)
            }
            .padding(.vertical, 12)
            hairline
        }
    }

    private var startSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Start a pause")

            hairlineRow {
                Picker(ConsistencyLockCopy.reasonLabel, selection: $reason) {
                    ForEach(ConsistencyLockReason.allCases) { item in
                        Text(item.displayTitle).tag(item)
                    }
                }
                .accessibilityLabel(ConsistencyLockCopy.reasonLabel)
                .accessibilityHint("Chooses why training is paused")
            }

            hairlineRow {
                Toggle("Set a planned end date", isOn: $hasPlannedEnd)
                    .tint(FitlogPalette.accent)
                    .accessibilityLabel("Set a planned end date")
                    .accessibilityHint("Automatically resumes after the planned end date")
            }

            if hasPlannedEnd {
                hairlineRow {
                    DatePicker(
                        ConsistencyLockCopy.plannedEndLabel,
                        selection: $plannedEndDate,
                        in: Date()...,
                        displayedComponents: .date
                    )
                    .accessibilityLabel(ConsistencyLockCopy.plannedEndLabel)
                }
                .transition(reduceMotion ? .identity : .opacity)
            }

            hairlineRow {
                TextField(ConsistencyLockCopy.noteLabel, text: $note, axis: .vertical)
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityLabel(ConsistencyLockCopy.noteLabel)
                    .accessibilityHint("Optional note for this pause")
            }

            hairlineRow {
                Button(ConsistencyLockCopy.activate) {
                    model.start(
                        reason: reason,
                        plannedEndDate: hasPlannedEnd ? plannedEndDate : nil,
                        note: note
                    )
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityLabel(ConsistencyLockCopy.activate)
                .accessibilityHint("Pauses streak decay until you resume or the planned end date")
                .accessibilityAddTraits(.isButton)
            }

            Text(ConsistencyLockCopy.inactiveFooter)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(ConsistencyLockCopy.historyTitle)
            if model.history.isEmpty {
                Text(ConsistencyLockCopy.emptyHistory)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.vertical, 12)
                    .accessibilityLabel(ConsistencyLockCopy.emptyHistory)
                hairline
            } else {
                ForEach(model.history) { window in
                    hairlineRow {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(window.reason.displayTitle)
                                    .font(.body)
                                    .foregroundStyle(FitlogPalette.primaryText)
                                Text(ConsistencyLockCopy.historySubtitle(window: window))
                                    .font(.caption)
                                    .foregroundStyle(FitlogPalette.secondaryText)
                            }
                            Spacer(minLength: 8)
                            Button(ConsistencyLockCopy.deleteHistory, role: .destructive) {
                                pendingDelete = window
                            }
                            .font(.caption.weight(.semibold))
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("Delete pause")
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("\(window.reason.displayTitle), \(ConsistencyLockCopy.historySubtitle(window: window))")
                    }
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(FitlogPalette.secondaryText)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func hairlineRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            hairline
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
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

#Preview("Consistency Lock large type") {
    NavigationStack {
        ConsistencyLockView()
    }
    .environment(ConsistencyLockModel(store: InMemoryConsistencyLockStore()))
    .environment(\.dynamicTypeSize, .accessibility2)
}
#endif
