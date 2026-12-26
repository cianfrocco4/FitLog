//
//  HomeWeekStripView.swift
//  FitLog
//
//  Weekly Rhythm dot strip: one day per current-week column with distinct states.
//

import SwiftUI

struct HomeWeekStripView: View {
    let days: [HomeWeeklyRhythmDayPresentation]
    var streakDays: Int = 0
    var athleteStatus: AthleteStatusPresentation = .hidden
    var onAthleteStatusTap: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            HStack(alignment: .center, spacing: CarbideSpacing.sm) {
                Text("This week")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 0)

                if streakDays > 0 {
                    Text("\(streakDays)d streak")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityLabel("\(streakDays) day workout streak")
                }

                if let onAthleteStatusTap {
                    HomeAthleteStatusPill(
                        presentation: athleteStatus,
                        action: onAthleteStatusTap
                    )
                }
            }

            HStack(spacing: 0) {
                ForEach(days) { day in
                    HomeWeeklyRhythmDayColumn(day: day, reduceMotion: reduceMotion)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(HomeWeeklyRhythmPresentation.stripAccessibilityLabel(days: days))
        }
        .accessibilityIdentifier(FitLogA11yID.homeWeeklyRhythmStrip)
    }
}

private struct HomeWeeklyRhythmDayColumn: View {
    let day: HomeWeeklyRhythmDayPresentation
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: 6) {
            Text(day.weekdayLabel)
                .font(.caption2.weight(day.state.isToday ? .bold : .regular))
                .foregroundStyle(day.state.isToday ? FitlogPalette.primaryText : FitlogPalette.secondaryText)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            ZStack {
                if day.state.isToday {
                    Circle()
                        .stroke(FitlogPalette.accent, lineWidth: 1.5)
                        .frame(width: 26, height: 26)
                }
                dayGlyph
            }
            .frame(width: 28, height: 28)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: day.state)
        }
        .frame(minHeight: CarbideHitTarget.minimum)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.accessibilityLabel)
        .accessibilityAddTraits(day.state == .completed || day.state == .todayCompleted ? .isSelected : [])
        .accessibilityValue(day.state.statusPhrase)
    }

    @ViewBuilder
    private var dayGlyph: some View {
        switch day.state {
        case .completed, .todayCompleted:
            Image(systemName: "checkmark.circle.fill")
                .carbideBody()
                .foregroundStyle(FitlogPalette.success)
                .accessibilityHidden(true)
        case .planned:
            Circle()
                .stroke(FitlogPalette.accent, lineWidth: 1.5)
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)
        case .todayPlanned:
            Circle()
                .fill(FitlogPalette.accent)
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
        case .paused, .todayPaused:
            Image(systemName: "pause.circle.fill")
                .carbideBody()
                .foregroundStyle(FitlogPalette.caution)
                .accessibilityHidden(true)
        case .todayRest:
            Circle()
                .stroke(FitlogPalette.secondaryText, lineWidth: 1.5)
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)
        case .rest:
            Circle()
                .stroke(FitlogPalette.hairline, lineWidth: 1.5)
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
        }
    }
}

#if DEBUG
#Preview("Weekly rhythm") {
    HomeWeekStripView(
        days: previewDays,
        streakDays: 4,
        athleteStatus: AthleteStatusPresentation.make(activeLimitationCount: 1, lockReason: .travel),
        onAthleteStatusTap: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
}

#Preview("Weekly rhythm dark") {
    HomeWeekStripView(
        days: previewDays,
        streakDays: 2
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

#Preview("Weekly rhythm large type") {
    HomeWeekStripView(days: previewDays, streakDays: 0)
        .padding()
        .background(FitlogPalette.canvas)
        .environment(\.dynamicTypeSize, .accessibility2)
}

private var previewDays: [HomeWeeklyRhythmDayPresentation] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    calendar.firstWeekday = 2
    let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21)) ?? Date()
    let states: [HomeWeeklyRhythmDayState] = [
        .completed, .planned, .paused, .todayPlanned, .rest, .rest, .rest
    ]
    return (0..<7).compactMap { offset in
        guard let date = calendar.date(byAdding: .day, value: offset, to: monday) else { return nil }
        let weekday = calendar.component(.weekday, from: date)
        let state = states[offset]
        return HomeWeeklyRhythmDayPresentation(
            date: date,
            weekday: weekday,
            state: state,
            weekdayLabel: HomeWeeklyRhythmPresentation.shortWeekdayLabel(weekday: weekday, calendar: calendar),
            accessibilityLabel: HomeWeeklyRhythmPresentation.accessibilityLabel(
                date: date,
                weekday: weekday,
                state: state,
                calendar: calendar
            )
        )
    }
}
#endif
