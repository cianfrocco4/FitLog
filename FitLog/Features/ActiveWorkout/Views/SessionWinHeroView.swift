//
//  SessionWinHeroView.swift
//  FitLog
//
//  Full-bleed Session Win Hero for the workout completion sheet.
//

import SwiftUI

struct SessionWinHeroView: View {
    let presentation: SessionWinHeroPresentation
    let displayUnit: WeightDisplayUnit
    var onShare: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burstTick = 0
    @State private var prHapticTick = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            heroBlock
            hairlineStats
            if let skipCaption = presentation.skipCaption {
                skipSection(skipCaption)
            }
            if let onShare {
                shareButton(onShare)
            }
            if !presentation.prCallouts.isEmpty {
                prSection
            }
            if !presentation.progressionWins.isEmpty {
                progressionSection
            }
            if !presentation.muscleStimulus.isEmpty {
                muscleSection
            }
            if let nextUp = presentation.nextUp {
                nextUpSection(nextUp)
            }
        }
        .sensoryFeedback(.success, trigger: prHapticTick)
        .onAppear {
            if !presentation.prCallouts.isEmpty {
                prHapticTick += 1
            }
            guard !reduceMotion else { return }
            burstTick += 1
        }
    }

    private var heroBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(FitlogPalette.secondaryText)
            Text(presentation.volumeDisplay(unit: displayUnit))
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .foregroundStyle(FitlogPalette.primaryText)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityHidden(true)
            Text(presentation.volumeCaption(unit: displayUnit))
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .accessibilityHidden(true)
            Text(presentation.deltaCaption(unit: displayUnit))
                .font(.body.weight(.semibold))
                .foregroundStyle(deltaColor)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(FitLogA11yID.completionSessionWinHero)
        .accessibilityLabel(heroAccessibilityLabel)
        .accessibilityAddTraits(.isHeader)
    }

    private var hairlineStats: some View {
        HStack(spacing: 0) {
            statColumn(title: "Duration", value: presentation.durationFormatted)
            hairline
            statColumn(title: "Sets", value: "\(presentation.workingSetCount)")
            hairline
            statColumn(
                title: "PRs",
                value: presentation.prCallouts.isEmpty ? "—" : "\(presentation.prCallouts.count)"
            )
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Duration \(presentation.durationFormatted), \(presentation.workingSetCount) working sets, \(presentation.prCallouts.count) personal records"
        )
    }

    private func shareButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("Share this win", systemImage: "square.and.arrow.up")
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.carbideProminent)
        .accessibilityIdentifier(FitLogA11yID.completionShareWin)
        .accessibilityLabel("Share this win")
        .accessibilityHint("Opens a preview to share a workout card")
    }

    private var prSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("Personal records")
            ForEach(Array(presentation.prCallouts.enumerated()), id: \.element.id) { index, callout in
                prBadge(callout, index: index)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func prBadge(_ callout: SessionWinPRCallout, index: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "trophy.fill")
                .foregroundStyle(FitlogPalette.caution)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Text(callout.displayLine)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: 1)
        }
        .scaleEffect(prScale)
        .opacity(prOpacity)
        .animation(prAnimation(index: index), value: burstTick)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(callout.accessibilityLabel)
    }

    private var progressionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("Progression wins")
            ForEach(presentation.progressionWins) { win in
                HStack(alignment: .firstTextBaseline) {
                    Text(win.exerciseName)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FitlogPalette.primaryText)
                    Spacer(minLength: 8)
                    Text(win.side.map { "\($0.shortLabel) · \(win.detail(unit: displayUnit))" } ?? win.detail(unit: displayUnit))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(FitlogPalette.success)
                        .multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(FitlogPalette.cardBorder)
                        .frame(height: 1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Progression win, \(win.displayLine(unit: displayUnit))")
            }
        }
    }

    private var muscleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("Muscles trained")
            ForEach(presentation.muscleStimulus) { row in
                HStack(alignment: .firstTextBaseline) {
                    Text(row.muscle.rawValue)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FitlogPalette.primaryText)
                    Spacer(minLength: 8)
                    Text(presentation.muscleLine(row, unit: displayUnit))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(FitlogPalette.cardBorder)
                        .frame(height: 1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    "\(row.muscle.rawValue), \(presentation.muscleLine(row, unit: displayUnit))"
                )
            }
        }
    }

    private func nextUpSection(_ nextUp: SessionWinNextUp) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionEyebrow("Next up")
            Text(nextUp.workoutName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
            Text(nextUp.dayLabel)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next up, \(nextUp.workoutName), \(nextUp.dayLabel)")
    }

    private func sectionEyebrow(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.1)
            .foregroundStyle(FitlogPalette.secondaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func statColumn(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
            Text(title)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(width: 1, height: 36)
    }

    private var eyebrow: String {
        let name = presentation.workoutName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return "SESSION WIN" }
        return name.uppercased()
    }

    private var deltaColor: Color {
        switch presentation.displayedDeltaDirection(unit: displayUnit) {
        case .up: return FitlogPalette.success
        case .down: return FitlogPalette.caution
        case .flat, .firstSession: return FitlogPalette.secondaryText
        }
    }

    private var heroAccessibilityLabel: String {
        var parts = [
            "Workout complete",
            presentation.workoutName,
            presentation.volumeDisplay(unit: displayUnit),
            presentation.deltaCaption(unit: displayUnit),
            "Duration \(presentation.durationFormatted)",
            "\(presentation.workingSetCount) working sets"
        ]
        if let skipCaption = presentation.skipCaption, !skipCaption.isEmpty {
            parts.append(skipCaption)
        }
        if presentation.prCallouts.isEmpty {
            parts.append("No personal records")
        } else {
            parts.append("\(presentation.prCallouts.count) personal records")
        }
        return parts.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: ", ")
    }

    private func skipSection(_ caption: String) -> some View {
        Text(caption)
            .font(CarbideTypography.caption)
            .foregroundStyle(FitlogPalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(FitLogA11yID.completionSkipReason)
            .accessibilityLabel(caption)
    }

    private var prScale: CGFloat {
        if reduceMotion { return 1 }
        return burstTick > 0 ? 1 : 0.86
    }

    private var prOpacity: Double {
        if reduceMotion { return 1 }
        return burstTick > 0 ? 1 : 0
    }

    private func prAnimation(index: Int) -> Animation? {
        if reduceMotion { return nil }
        return .spring(response: 0.42, dampingFraction: 0.72).delay(Double(index) * 0.06)
    }
}

#Preview("Session Win Hero · Dark") {
    SessionWinHeroView(
        presentation: SessionWinHeroPresentation.previewSample,
        displayUnit: .pounds,
        onShare: {}
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}

#Preview("Session Win Hero · Light") {
    SessionWinHeroView(
        presentation: SessionWinHeroPresentation.previewSample,
        displayUnit: .kilograms,
        onShare: {}
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.light)
}

#Preview("First session") {
    SessionWinHeroView(
        presentation: SessionWinHeroPresentation.previewFirstSession,
        displayUnit: .pounds
    )
    .padding()
    .carbideScreen()
}

extension SessionWinHeroPresentation {
    static var previewSample: SessionWinHeroPresentation {
        SessionWinHeroPresentation(
            workoutName: "Push A",
            durationFormatted: "48:12",
            workingSetCount: 18,
            volume: SessionWinVolumeDelta(
                currentVolumePounds: 12_420,
                previousVolumePounds: 12_000,
                comparableSessionName: "Push A",
                direction: .up
            ),
            prCallouts: [
                SessionWinPRCallout(
                    id: "bench",
                    exerciseName: "Barbell Bench Press",
                    title: "New weight PR",
                    side: nil,
                    kind: .maxWeight
                )
            ],
            progressionWins: [
                SessionWinProgressionWin(
                    id: "ohp",
                    exerciseName: "Overhead Press",
                    previousWeightPounds: 95,
                    previousReps: 6,
                    currentWeightPounds: 95,
                    currentReps: 8,
                    side: nil
                )
            ],
            muscleStimulus: [
                SessionWinMuscleStimulus(muscle: .chest, workingSets: 8, volumePounds: 6400),
                SessionWinMuscleStimulus(muscle: .triceps, workingSets: 6, volumePounds: 2800)
            ],
            nextUp: SessionWinNextUp(
                workoutName: "Pull A",
                date: Date(),
                dayLabel: "Tomorrow"
            ),
            isCardioOnly: false,
            cardioDurationSeconds: 0,
            cardioDistanceMeters: 0,
            previousCardioDurationSeconds: nil,
            skipCaption: nil
        )
    }

    static var previewFirstSession: SessionWinHeroPresentation {
        SessionWinHeroPresentation(
            workoutName: "Push A",
            durationFormatted: "41:00",
            workingSetCount: 12,
            volume: SessionWinVolumeDelta(
                currentVolumePounds: 8_400,
                previousVolumePounds: nil,
                comparableSessionName: nil,
                direction: .firstSession
            ),
            prCallouts: [],
            progressionWins: [],
            muscleStimulus: [
                SessionWinMuscleStimulus(muscle: .chest, workingSets: 6, volumePounds: 4200)
            ],
            nextUp: nil,
            isCardioOnly: false,
            cardioDurationSeconds: 0,
            cardioDistanceMeters: 0,
            previousCardioDurationSeconds: nil,
            skipCaption: nil
        )
    }
}
