//
//  GettingStartedChecklistView.swift
//  FitLog
//
//  Dismissible Home checklist. Hairline rows, 44pt targets.
//

import SwiftUI

struct GettingStartedChecklistView: View {
    let state: GettingStartedChecklistState
    var onDismiss: () -> Void
    var onSelect: (GettingStartedChecklistItem) -> Void
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: CarbideSpacing.sm) {
                Text(FirstRunGuidanceCopy.checklistTitle)
                    .carbideSectionHeader()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: CarbideSpacing.xs)
                Button(FirstRunGuidanceCopy.checklistDismiss, action: onDismiss)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .carbideTapTarget()
                    .accessibilityHint(FirstRunGuidanceCopy.checklistDismissHint)
                    .accessibilityIdentifier(FitLogA11yID.gettingStartedDismiss)
            }
            .padding(.bottom, CarbideSpacing.xs)

            ForEach(GettingStartedChecklistItem.allCases) { item in
                checklistRow(item)
            }
        }
        .padding(CarbideSpacing.cardPadding)
        .carbideCardChrome()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.gettingStartedChecklist)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: state)
    }

    private func checklistRow(_ item: GettingStartedChecklistItem) -> some View {
        let complete = state.isComplete(item)
        return Button {
            onSelect(item)
        } label: {
            HStack(alignment: .center, spacing: CarbideSpacing.sm) {
                Image(systemName: complete ? "checkmark.circle.fill" : "circle")
                    .carbideRowTitle()
                    .foregroundStyle(complete ? FitlogPalette.success : FitlogPalette.secondaryText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                    Text(item.title)
                        .carbideRowTitle()
                        .foregroundStyle(FitlogPalette.primaryText)
                        .strikethrough(complete, color: FitlogPalette.secondaryText)
                    if let detail = item.detail {
                        Text(detail)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                }
                Spacer(minLength: CarbideSpacing.xs)
            }
            .frame(minHeight: CarbideHitTarget.minimum)
            .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: CarbideSpacing.hairlineDividerHeight(displayScale: displayScale))
        }
        .accessibilityLabel(item.title)
        .accessibilityValue(complete ? "Done" : "Not done")
        .accessibilityHint(item.detail ?? FirstRunGuidanceCopy.checklistItemHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(FitLogA11yID.gettingStartedItem(item.rawValue))
    }
}

#Preview("Getting started dark") {
    GettingStartedChecklistView(
        state: GettingStartedChecklistState(
            dismissed: false,
            startedWorkout: true,
            loggedSet: false,
            finishedWorkout: false,
            triedPlan: false,
            openedCoach: false,
            triedRampIn: false
        ),
        onDismiss: {},
        onSelect: { _ in }
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}

#Preview("Getting started light") {
    GettingStartedChecklistView(
        state: GettingStartedChecklistState(
            dismissed: false,
            startedWorkout: true,
            loggedSet: true,
            finishedWorkout: true,
            triedPlan: true,
            openedCoach: false,
            triedRampIn: false
        ),
        onDismiss: {},
        onSelect: { _ in }
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.light)
}
