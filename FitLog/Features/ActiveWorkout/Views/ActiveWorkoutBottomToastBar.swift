//
//  ActiveWorkoutBottomToastBar.swift
//  FitLog
//
//  Single bottom toast for Active Workout undo snackbars and PR celebrations.
//

import SwiftUI

struct ActiveWorkoutBottomToastBar: View {
    let resolved: ActiveWorkoutResolvedToast
    var undoAccessibilityLabel: String? = nil
    var undoAccessibilityHint: String? = nil
    var onUndo: (() -> Void)? = nil
    var onOpenPersonalRecord: (() -> Void)? = nil
    var onDismissPersonalRecord: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: CarbideSpacing.sm) {
            if resolved.includesPersonalRecord {
                Button {
                    onOpenPersonalRecord?()
                } label: {
                    toastTitle
                }
                .buttonStyle(.plain)
                .accessibilityLabel(resolved.title)
                .accessibilityHint("Shows the personal record comparison")
            } else {
                toastTitle
                    .accessibilityLabel(resolved.title)
            }

            if resolved.showsUndo, let onUndo {
                Button("Undo", action: onUndo)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .carbideTapTarget()
                    .accessibilityLabel(undoAccessibilityLabel ?? "Undo")
                    .accessibilityHint(undoAccessibilityHint ?? "Reverses the last set change")
            }

            if resolved.includesPersonalRecord, let onDismissPersonalRecord {
                Button(action: onDismissPersonalRecord) {
                    Image(systemName: "xmark")
                        .carbideRowTitle()
                        .foregroundStyle(FitlogPalette.primaryText)
                        .carbideTapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(FitLogA11yID.prDismiss)
                .accessibilityLabel("Dismiss PR notification")
                .accessibilityHint("Hides the personal record banner")
            }
        }
        .padding(.horizontal, CarbideSpacing.sm)
        .padding(.vertical, CarbideSpacing.xs)
        .carbideCardChrome(cornerRadius: CarbideRadius.cardCompact)
        .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
        .padding(.vertical, CarbideSpacing.xs)
        .accessibilityElement(children: .contain)
    }

    private var toastTitle: some View {
        Text(resolved.title)
            .carbideBody()
            .fontWeight(.semibold)
            .foregroundStyle(FitlogPalette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, alignment: .leading)
            .carbideTapTarget()
    }
}

#Preview("Marked done") {
    ActiveWorkoutBottomToastBar(
        resolved: ActiveWorkoutToastArbitration.resolve(
            undoTitle: ActiveWorkoutExerciseAutoDoneCopy.markedDoneTitle,
            personalRecordTitle: nil
        )!,
        undoAccessibilityLabel: "Undo mark done",
        onUndo: {}
    )
    .padding(.vertical)
    .background(FitlogPalette.canvas)
}

#Preview("Set logged") {
    ActiveWorkoutBottomToastBar(
        resolved: ActiveWorkoutToastArbitration.resolve(
            undoTitle: "Set logged",
            personalRecordTitle: nil
        )!,
        onUndo: {}
    )
}

#Preview("Coalesced PR dark") {
    ActiveWorkoutBottomToastBar(
        resolved: ActiveWorkoutToastArbitration.resolve(
            undoTitle: "Set logged",
            personalRecordTitle: "New weight PR"
        )!,
        onUndo: {},
        onOpenPersonalRecord: {},
        onDismissPersonalRecord: {}
    )
    .preferredColorScheme(.dark)
}
