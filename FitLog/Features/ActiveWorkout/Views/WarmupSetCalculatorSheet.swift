//
//  WarmupSetCalculatorSheet.swift
//  FitLog
//
//  Compact preview + one-tap insert sheet for generated warm-up sets.
//

import SwiftUI

struct WarmupSetCalculatorSheet: View {
    let exercise: Exercise
    let displayUnit: WeightDisplayUnit
    let initialWorkingWeightLb: Double?
    let needsManualTarget: Bool
    let replaceExisting: Bool
    let onInsert: ([WarmupSetPrescription], Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var workingDisplay: Double
    @State private var equipment: WarmupEquipmentKind

    init(
        exercise: Exercise,
        displayUnit: WeightDisplayUnit,
        initialWorkingWeightLb: Double?,
        needsManualTarget: Bool,
        replaceExisting: Bool,
        onInsert: @escaping ([WarmupSetPrescription], Bool) -> Void
    ) {
        self.exercise = exercise
        self.displayUnit = displayUnit
        self.initialWorkingWeightLb = initialWorkingWeightLb
        self.needsManualTarget = needsManualTarget
        self.replaceExisting = replaceExisting
        self.onInsert = onInsert
        let display = initialWorkingWeightLb.map {
            WeightStoreConversion.displayValue(storedPounds: $0, unit: displayUnit)
        } ?? 0
        _workingDisplay = State(initialValue: max(0, display))
        let stored = initialWorkingWeightLb ?? 0
        _equipment = State(
            initialValue: WarmupSetCalculator.equipmentKind(for: exercise, workingWeightLb: stored > 0 ? stored : nil)
        )
    }

    private var workingStoredLb: Double {
        WeightStoreConversion.storedPounds(displayValue: workingDisplay, unit: displayUnit)
    }

    private var calculation: WarmupCalculation {
        WarmupSetCalculator.calculate(
            workingWeightLb: workingStoredLb,
            equipment: equipment,
            displayUnit: displayUnit
        )
    }

    private var prescribedSets: [WarmupSetPrescription] {
        calculation.sets
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
                targetWeightRow
                equipmentChips
                previewList
                Spacer(minLength: 0)
                insertButton
            }
            .padding()
            .navigationTitle("Warm-up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityLabel("Close warm-up calculator")
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.fraction(0.42), .medium])
        .presentationDragIndicator(.visible)
    }

    private var targetWeightRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(needsManualTarget ? "Target working weight" : "Working weight")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: CarbideSpacing.sm) {
                Button {
                    adjustWorking(by: -WeightStoreConversion.stepperStep(unit: displayUnit))
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .carbideTapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Decrease working weight")
                .accessibilityHint("Lowers the target by \(WeightStoreConversion.formatDisplay(WeightStoreConversion.stepperStep(unit: displayUnit))) \(displayUnit.shortLabel)")

                Text("\(WeightStoreConversion.formatDisplay(workingDisplay)) \(displayUnit.shortLabel)")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Target working weight \(WeightStoreConversion.formatDisplay(workingDisplay)) \(displayUnit.shortLabel)")

                Button {
                    adjustWorking(by: WeightStoreConversion.stepperStep(unit: displayUnit))
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .carbideTapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Increase working weight")
                .accessibilityHint("Raises the target by \(WeightStoreConversion.formatDisplay(WeightStoreConversion.stepperStep(unit: displayUnit))) \(displayUnit.shortLabel)")
            }
        }
    }

    private var equipmentChips: some View {
        HStack(spacing: CarbideSpacing.xs) {
            equipmentChip(.barbell, title: "Barbell")
            equipmentChip(.dumbbellOrKettlebell, title: "DB / KB")
            equipmentChip(.machineOrCable, title: "Machine / Cable")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Warm-up equipment")
    }

    private func equipmentChip(_ kind: WarmupEquipmentKind, title: String) -> some View {
        let selected = equipment == kind
        return Button {
            equipment = kind
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .frame(minHeight: 32)
                .background(selected ? Color.accentColor.opacity(0.2) : Color(.systemGray5), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(selected ? "Selected equipment" : "Use this equipment for the warm-up ramp")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var previewList: some View {
        switch calculation {
        case .prescribed(let sets):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(sets.enumerated()), id: \.offset) { _, set in
                    warmupPreviewRow(set)
                }
            }
        case .unavailable:
            Text("Warm-up sets need a loaded working weight. Bodyweight and cardio stay on the working sets.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .lowWorkingWeight(let hint):
            Text(hint ?? "Working load is light — skip the ramp and start with the working sets.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func warmupPreviewRow(_ set: WarmupSetPrescription) -> some View {
        let display = WeightStoreConversion.displayValue(storedPounds: set.weightLb, unit: displayUnit)
        return HStack(spacing: CarbideSpacing.xs) {
            Text("W")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.orange)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.orange.opacity(0.16), in: Capsule())
            Text("\(WeightStoreConversion.formatPlateDisplay(display)) \(displayUnit.shortLabel) × \(set.reps)")
                .font(.subheadline.weight(.medium))
            Spacer()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Warm-up, \(WeightStoreConversion.formatPlateDisplay(display)) \(displayUnit.shortLabel), \(set.reps) reps")
    }

    private var insertButton: some View {
        let count = prescribedSets.count
        let title: String = {
            if count == 0 { return "No warm-up sets" }
            if replaceExisting { return "Replace Warm-up Sets" }
            return count == 1 ? "Insert 1 Warm-up Set" : "Insert \(count) Warm-up Sets"
        }()
        return Button {
            onInsert(prescribedSets, replaceExisting)
            dismiss()
        } label: {
            Text(title)
                .carbideSectionHeader()
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .disabled(count == 0)
        .accessibilityLabel(title)
        .accessibilityHint("Adds these warm-up sets above the working sets")
    }

    private func adjustWorking(by delta: Double) {
        workingDisplay = WeightStoreConversion.clampNonNegativeDisplay(workingDisplay + delta, unit: displayUnit)
        if equipment == .bodyweight, workingDisplay > 0 {
            equipment = WarmupSetCalculator.equipmentKind(for: exercise, workingWeightLb: workingStoredLb)
        }
    }
}

#Preview("Barbell warm-up") {
    WarmupSetCalculatorSheet(
        exercise: Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest]
        ),
        displayUnit: .pounds,
        initialWorkingWeightLb: 225,
        needsManualTarget: false,
        replaceExisting: false,
        onInsert: { _, _ in }
    )
}
