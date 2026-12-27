//
//  WorkoutSetTypeCycleButton.swift
//  FitLog
//
//  One-tap set-type cycle for the active logger: Working → W → D → F.
//

import SwiftUI

struct WorkoutSetTypeCycleButton: View {
    @Binding var selection: ExerciseSetType
    var dropSetEnabled: Bool = true

    var body: some View {
        Button {
            selection = WorkoutSetTypeCycle.next(after: selection, dropSetEnabled: dropSetEnabled)
        } label: {
            HStack(spacing: 6) {
                if let badge = WorkoutSetTypeCycle.compactBadge(for: selection) {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.18), in: Capsule())
                        .foregroundStyle(badgeColor)
                }
                Text(WorkoutSetTypeCycle.cycleLabel(for: selection))
                    .font(.caption.weight(.semibold))
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.caption2.weight(.semibold))
            }
            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
            .frame(minHeight: CarbideHitTarget.minimum)
            .background(Color(.systemGray5), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Set type \(WorkoutSetTypeCycle.cycleLabel(for: selection))")
        .accessibilityHint("Cycles Working, Warm-up, Drop-Set, Failure, AMRAP, and Timed")
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var badgeColor: Color {
        switch selection {
        case .warmup: return .orange
        case .dropSet: return .purple
        case .failure: return .red
        default: return .secondary
        }
    }
}

#Preview {
    struct Host: View {
        @State private var type = ExerciseSetType.working
        var body: some View {
            WorkoutSetTypeCycleButton(selection: $type)
                .padding()
        }
    }
    return Host()
}
