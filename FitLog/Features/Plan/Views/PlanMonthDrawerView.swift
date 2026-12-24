//
//  PlanMonthDrawerView.swift
//  FitLog
//
//  Expandable month calendar under the week-first Plan schedule.
//

import SwiftUI

struct PlanMonthDrawerView: View {
    let isExpanded: Bool
    let monthTitle: String
    let weekdaySymbols: [String]
    let cells: [PlanMonthDrawerCell]
    var onToggle: () -> Void
    var onPreviousMonth: () -> Void
    var onNextMonth: () -> Void
    var onSelectDay: (Date) -> Void
    var onMove: (String, String) -> Void
    var onEditWeek: (Date) -> Void
    var droppableDays: [PlanScheduleDayPresentation] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onToggle) {
                HStack {
                    Text(PlanSchedulePresentation.monthDrawerTitle(isExpanded: isExpanded))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
            .accessibilityLabel(PlanSchedulePresentation.monthDrawerTitle(isExpanded: isExpanded))
            .accessibilityHint(PlanSchedulePresentation.monthDrawerHint)
            .accessibilityIdentifier(FitLogA11yID.planMonthDrawer)
            .accessibilityAddTraits(.isButton)

            if isExpanded {
                monthHeader
                weekdayHeader
                grid
            }
        }
        .padding(.bottom, 8)
    }

    private func monthCellStroke(_ day: PlanScheduleDayPresentation) -> Color {
        if day.status == .logged {
            return FitlogPalette.success.opacity(0.55)
        }
        if day.isToday {
            return FitlogPalette.accent.opacity(0.45)
        }
        return .clear
    }

    private var monthHeader: some View {
        HStack {
            Button(action: onPreviousMonth) {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous month")
            Spacer()
            Text(monthTitle)
                .font(.title3.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
            Spacer()
            Button(action: onNextMonth) {
                Image(systemName: "chevron.right")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Next month")
        }
        .padding(.horizontal)
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7)) {
            ForEach(weekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
        }
        .padding(.horizontal, 4)
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(cells) { cell in
                if let day = cell.day {
                    monthCell(day)
                } else {
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                }
            }
        }
        .padding(8)
    }

    private func monthCell(_ day: PlanScheduleDayPresentation) -> some View {
        Button {
            onSelectDay(day.date)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 2) {
                    Text(day.dayNumber)
                        .font(.subheadline.weight(day.isToday ? .bold : .regular))
                        .foregroundStyle(day.isToday ? FitlogPalette.accent : FitlogPalette.primaryText)
                    Spacer(minLength: 0)
                    if day.status == .logged || day.status == .missedWorkout {
                        Image(systemName: PlanSchedulePresentation.statusSystemImage(day.status))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PlanScheduleStatusChrome.color(day.status))
                            .accessibilityHidden(true)
                    }
                }
                Text(day.title)
                    .font(.caption2)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
            .padding(6)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(monthCellStroke(day), lineWidth: day.isToday || day.status == .logged ? 1.5 : 0)
            )
        }
        .buttonStyle(.plain)
        .modifier(PlanMonthDragDropModifier(day: day, onDropFrom: { source in
            onMove(source, day.dayKey)
        }))
        .contextMenu {
            Button("Edit this week") { onEditWeek(day.date) }
            if day.canDrag {
                Menu(PlanSchedulePresentation.moveAction) {
                    ForEach(droppableDays.filter { $0.dayKey != day.dayKey && $0.canDrop }) { target in
                        Button(PlanSchedulePresentation.moveActionName(
                            weekdayLabel: target.weekdayLabel,
                            dayNumber: target.dayNumber
                        )) {
                            onMove(day.dayKey, target.dayKey)
                        }
                    }
                }
            }
        }
        .accessibilityLabel(day.accessibilityLabel)
        .accessibilityHint(day.accessibilityHint)
        .accessibilityAddTraits(day.status == .logged ? .isSelected : [])
        .modifier(PlanMonthMoveActionsModifier(
            day: day,
            otherDays: droppableDays.filter { $0.dayKey != day.dayKey && $0.canDrop },
            onMoveTo: { targetKey in onMove(day.dayKey, targetKey) }
        ))
    }
}

private struct PlanMonthMoveActionsModifier: ViewModifier {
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

struct PlanMonthDrawerCell: Identifiable, Equatable {
    var id: String
    var day: PlanScheduleDayPresentation?
}

private struct PlanMonthDragDropModifier: ViewModifier {
    let day: PlanScheduleDayPresentation
    var onDropFrom: (String) -> Void

    func body(content: Content) -> some View {
        Group {
            if day.canDrag {
                content.draggable(day.dayKey)
            } else {
                content
            }
        }
        .modifier(PlanMonthDropModifier(canDrop: day.canDrop, onDropFrom: onDropFrom))
    }
}

private struct PlanMonthDropModifier: ViewModifier {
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
