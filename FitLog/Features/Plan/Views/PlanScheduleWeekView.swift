//
//  PlanScheduleWeekView.swift
//  FitLog
//
//  Week-first Plan schedule with drag-to-reschedule and accessible move actions.
//

import SwiftUI

struct PlanScheduleWeekView: View {
    let days: [PlanScheduleDayPresentation]
    var weekOffset: Int
    var onPreviousWeek: () -> Void
    var onNextWeek: () -> Void
    var onThisWeek: () -> Void
    var onSelectDay: (Date) -> Void
    var onMove: (String, String) -> Void
    var onEditWeek: (Date) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                PlanScheduleDayRow(
                    day: day,
                    otherDays: days.filter { $0.dayKey != day.dayKey && $0.canDrop },
                    onSelect: { onSelectDay(day.date) },
                    onMoveTo: { targetKey in onMove(day.dayKey, targetKey) },
                    onDropFrom: { sourceKey in onMove(sourceKey, day.dayKey) },
                    onEditWeek: { onEditWeek(day.date) }
                )
                if index < days.count - 1 {
                    Rectangle()
                        .fill(FitlogPalette.cardBorder)
                        .frame(height: 1)
                        .padding(.leading, 16)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityIdentifier(FitLogA11yID.planWeekList)
    }

    private var header: some View {
        HStack {
            Text(PlanSchedulePresentation.weekTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
            Spacer()
            HStack(spacing: 4) {
                Button(action: onPreviousWeek) {
                    Image(systemName: "chevron.left")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(PlanSchedulePresentation.previousWeek)

                Button(action: onThisWeek) {
                    Text(PlanSchedulePresentation.weekTitle)
                        .font(.caption.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .accessibilityLabel(PlanSchedulePresentation.weekTitle)

                Button(action: onNextWeek) {
                    Image(systemName: "chevron.right")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(PlanSchedulePresentation.nextWeek)
            }
            .foregroundStyle(FitlogPalette.secondaryText)
        }
        .padding(.horizontal)
        .padding(.top, 4)
    }
}

private struct PlanScheduleDayRow: View {
    let day: PlanScheduleDayPresentation
    let otherDays: [PlanScheduleDayPresentation]
    var onSelect: () -> Void
    var onMoveTo: (String) -> Void
    var onDropFrom: (String) -> Void
    var onEditWeek: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.weekdayLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(day.isToday ? FitlogPalette.accent : FitlogPalette.secondaryText)
                    Text(day.dayNumber)
                        .font(.title3.weight(day.isToday ? .bold : .semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                }
                .frame(width: 52, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text(day.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .lineLimit(2)
                    Text(day.statusLabel)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
                Spacer(minLength: 8)
                if day.canDrag {
                    Image(systemName: "line.3.horizontal")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(day.isPast ? 0.72 : 1)
        .modifier(PlanDayDragDropModifier(day: day, onDropFrom: onDropFrom))
        .contextMenu { menu }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(day.accessibilityLabel)
        .accessibilityHint(day.accessibilityHint)
        .accessibilityAddTraits(.isButton)
        .modifier(PlanDayMoveActionsModifier(day: day, otherDays: otherDays, onMoveTo: onMoveTo))
    }

    @ViewBuilder
    private var menu: some View {
        Button("Edit this week", action: onEditWeek)
        if day.canDrag {
            Menu(PlanSchedulePresentation.moveAction) {
                ForEach(otherDays) { target in
                    Button(PlanSchedulePresentation.moveActionName(
                        weekdayLabel: target.weekdayLabel,
                        dayNumber: target.dayNumber
                    )) {
                        onMoveTo(target.dayKey)
                    }
                }
            }
        }
    }
}

private struct PlanDayDragDropModifier: ViewModifier {
    let day: PlanScheduleDayPresentation
    var onDropFrom: (String) -> Void

    func body(content: Content) -> some View {
        if day.canDrag {
            content
                .draggable(day.dayKey) {
                    Text(day.title)
                        .font(.subheadline.weight(.semibold))
                        .padding(8)
                }
                .modifier(PlanDayDropModifier(canDrop: day.canDrop, onDropFrom: onDropFrom))
        } else {
            content
                .modifier(PlanDayDropModifier(canDrop: day.canDrop, onDropFrom: onDropFrom))
        }
    }
}

private struct PlanDayDropModifier: ViewModifier {
    let canDrop: Bool
    var onDropFrom: (String) -> Void

    func body(content: Content) -> some View {
        if canDrop {
            content.dropDestination(for: String.self) { items, _ in
                guard let source = items.first else { return false }
                onDropFrom(source)
                return true
            }
        } else {
            content
        }
    }
}

private struct PlanDayMoveActionsModifier: ViewModifier {
    let day: PlanScheduleDayPresentation
    let otherDays: [PlanScheduleDayPresentation]
    var onMoveTo: (String) -> Void

    func body(content: Content) -> some View {
        if day.canDrag {
            content.accessibilityActions {
                ForEach(otherDays) { target in
                    Button(PlanSchedulePresentation.moveActionName(
                        weekdayLabel: target.weekdayLabel,
                        dayNumber: target.dayNumber
                    )) {
                        onMoveTo(target.dayKey)
                    }
                }
            }
        } else {
            content
        }
    }
}
