//
//  CoachContextSheet.swift
//  FitLog
//
//  Shows what data the Coach can see.
//

import SwiftUI

struct CoachContextSheet: View {
    let summary: CoachContextSummary
    var exerciseLibrary: [Exercise] = []
    var displayName: (Exercise) -> String = { $0.name }
    @Environment(\.dismiss) private var dismiss
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @State private var showTrainingLimitations = false

    var body: some View {
        NavigationStack {
            List {
                Section("Today's plan") {
                    Text(summary.todayPlan)
                }
                Section("Training limitations") {
                    if summary.limitationsSummary.isEmpty {
                        Text("None saved")
                            .foregroundStyle(.secondary)
                    } else {
                        LimitationsSummaryPill(text: summary.limitationsSummary) {
                            showTrainingLimitations = true
                        }
                    }
                    Button("Manage limitations") {
                        showTrainingLimitations = true
                    }
                    .accessibilityLabel("Manage limitations")
                    .accessibilityHint("Opens Training Limitations")
                    .accessibilityAddTraits(.isButton)
                }
                Section("Training program") {
                    Text(summary.programSummary)
                }
                Section("Workout library") {
                    LabeledContent("Templates", value: "\(summary.workoutCount)")
                }
                Section("Recent training") {
                    LabeledContent("Sessions in snapshot", value: "\(summary.recentSessionCount)")
                    LabeledContent("Completed last 7 days", value: "\(summary.sessionsThisWeek)")
                }
                if summary.wasTruncated {
                    Section {
                        Label("Some details were shortened to fit the coach context limit.", systemImage: "exclamationmark.triangle")
                            .carbideCaption()
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Text("The coach only uses this \(AppBrand.name) data. It does not browse the web or access data outside your app.")
                        .carbideCaption()
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("What your coach sees")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
            .sheet(isPresented: $showTrainingLimitations) {
                NavigationStack {
                    TrainingLimitationsView(exerciseLibrary: exerciseLibrary, displayName: displayName)
                }
                .environment(trainingLimitationsModel)
                .environment(easeBackInRampModel)
                .environment(conservativeTrainingPresetModel)
            }
        }
    }
}
