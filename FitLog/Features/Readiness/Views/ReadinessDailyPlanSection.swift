//
//  ReadinessDailyPlanSection.swift
//  FitLog
//
//  Free, reversible "why today is adjusted" block. Does not present a paywall.
//

import SwiftUI

struct ReadinessDailyPlanSection: View {
    let adjustment: ReadinessDailyPlanAdjustment
    var plannedExercises: [WorkoutExercise] = []
    var overlayActive: Bool = false
    var showsHeadline: Bool = true
    var showsConnectHealth: Bool = false
    var onConnectHealth: (() -> Void)?
    var onUseAdjustedTargets: () -> Void
    var onUsePlannedTargets: () -> Void
    var flaggedPlannedExercises: [FlaggedPlannedExercise] = []
    var onSwapFlaggedExercise: ((FlaggedPlannedExercise) -> Void)? = nil
    var canSwapFlaggedExercise: ((FlaggedPlannedExercise) -> Bool)? = nil
    var unavailableSwapMessage: (FlaggedPlannedExercise) -> String = { _ in "Start this workout to swap" }
    var onManageLimitations: (() -> Void)? = nil

    private var canToggle: Bool {
        adjustment.mode != .insufficientData
            && (adjustment.setMultiplier < 0.999 || adjustment.targetRPEDelta != 0 || adjustment.mode == .recoveryDay)
    }

    private var activeMultiplier: Double {
        overlayActive ? (ReadinessDailyPlanTargets.activeOverlay()?.setMultiplier ?? adjustment.setMultiplier) : adjustment.setMultiplier
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsHeadline {
                Text(adjustment.headline)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }

            if let sets = ReadinessDailyPlanAdjustment.totalSetsLine(
                exercises: plannedExercises,
                multiplier: overlayActive ? activeMultiplier : adjustment.setMultiplier
            ) {
                Text(overlayActive ? "Using adjusted targets · \(sets)" : "Suggested · \(sets)")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityLabel(overlayActive ? "Using adjusted targets. \(sets)" : "Suggested adjustment. \(sets)")
            }

            if let hint = ReadinessDailyPlanAdjustment.intensityHint(
                rpeDelta: overlayActive
                    ? (ReadinessDailyPlanTargets.activeOverlay()?.targetRPEDelta ?? adjustment.targetRPEDelta)
                    : adjustment.targetRPEDelta
            ) {
                Text(hint)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(hint)
            }

            Text("Why today is adjusted")
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if adjustment.reasons.isEmpty, adjustment.notes.isEmpty, adjustment.missingHealthNote == nil {
                Text(adjustment.headline)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(adjustment.reasons.enumerated()), id: \.offset) { _, reason in
                Label(reason.signalText, systemImage: reason.component.systemImage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(reason.component.displayTitle). \(reason.signalText)")
            }

            ForEach(Array(adjustment.notes.enumerated()), id: \.offset) { _, note in
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(note)
            }

            if let missing = adjustment.missingHealthNote {
                Text(missing)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(missing)
            }

            if canToggle {
                Button(overlayActive ? "Use planned targets" : "Use adjusted targets today") {
                    if overlayActive {
                        onUsePlannedTargets()
                    } else {
                        onUseAdjustedTargets()
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityHint(
                    overlayActive
                        ? "Restores today's planned set and effort targets"
                        : "Shows adjusted set and effort targets for today only. Does not change the saved workout."
                )
            }

            if !flaggedPlannedExercises.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Training Limitations")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(flaggedPlannedExercises.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .center, spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.subheadline)
                                LimitationBadge(
                                    model: item.mode == .avoid
                                        ? .avoid(regions: item.regions)
                                        : .modify(regions: item.regions)
                                )
                            }
                            Spacer(minLength: 8)
                            if item.mode == .avoid, let onSwapFlaggedExercise {
                                if canSwapFlaggedExercise?(item) ?? true {
                                    Button("Swap") {
                                        onSwapFlaggedExercise(item)
                                    }
                                    .buttonStyle(.bordered)
                                    .accessibilityLabel("Swap \(item.name)")
                                    .accessibilityHint("Opens the swap picker. Nothing changes until you confirm.")
                                    .accessibilityAddTraits(.isButton)
                                } else {
                                    Text(unavailableSwapMessage(item))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel("\(unavailableSwapMessage(item)) \(item.name)")
                                }
                            }
                        }
                    }
                    if let onManageLimitations {
                        Button("Manage limitations", action: onManageLimitations)
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Manage limitations")
                            .accessibilityHint("Opens Training Limitations")
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }

            if showsConnectHealth, let onConnectHealth {
                Button(action: onConnectHealth) {
                    Label("Connect Apple Health", systemImage: "heart.text.square.fill")
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Requests permission to read sleep, heart rate, and HRV from Apple Health")
            }

            Text(ReadinessDailyPlanAdjustment.medicalFooter)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .accessibilityLabel(ReadinessDailyPlanAdjustment.medicalFooter)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
    }
}

#Preview("Moderate adjustment") {
    List {
        Section("Today's plan") {
            ReadinessDailyPlanSection(
                adjustment: ReadinessDailyPlanAdjustment(
                    mode: .moderateIntensity,
                    setMultiplier: 0.75,
                    targetRPEDelta: -1,
                    headline: "Adjusted for moderate readiness.",
                    reasons: [
                        AdjustmentReason(
                            component: .sleep,
                            signalText: "You slept 5h 30m — shorter than the 7–8h target for lifters.",
                            direction: .drag
                        )
                    ],
                    missingHealthSignals: [],
                    dataBasis: .fullHealth,
                    confidence: .high,
                    notes: []
                ),
                plannedExercises: [
                    WorkoutExercise(
                        id: UUID(),
                        resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench")),
                        recommendedSets: 4,
                        recommendedReps: "8"
                    ),
                    WorkoutExercise(
                        id: UUID(),
                        resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Row")),
                        recommendedSets: 4,
                        recommendedReps: "8"
                    ),
                    WorkoutExercise(
                        id: UUID(),
                        resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Squat")),
                        recommendedSets: 4,
                        recommendedReps: "8"
                    )
                ],
                overlayActive: false,
                onUseAdjustedTargets: {},
                onUsePlannedTargets: {}
            )
        }
    }
}

#Preview("Training load only") {
    List {
        ReadinessDailyPlanSection(
            adjustment: ReadinessDailyPlanAdjustment(
                mode: .asPlanned,
                setMultiplier: 1.0,
                targetRPEDelta: 0,
                headline: "Train as planned.",
                reasons: [
                    AdjustmentReason(
                        component: .trainingLoad,
                        signalText: "Normal training load: 10 hard sets in the 72 hours before today, vs a typical 12.",
                        direction: .support
                    )
                ],
                missingHealthSignals: [],
                dataBasis: .trainingLoadOnly,
                confidence: .low,
                notes: [
                    ReadinessDailyPlanAdjustment.trainingLoadOnlyNote,
                    ReadinessDailyPlanAdjustment.limitedDataNote
                ]
            ),
            showsConnectHealth: true,
            onConnectHealth: {},
            onUseAdjustedTargets: {},
            onUsePlannedTargets: {}
        )
    }
    .preferredColorScheme(.dark)
}
