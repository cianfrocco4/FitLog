//
//  WorkoutSessionCompactChrome.swift
//  FitLog
//
//  Collapsible session header to maximize vertical space for set logging.
//

import SwiftUI

struct WorkoutSessionCompactChrome: View {
    let workoutName: String
    let elapsedFormatted: String
    let isPaused: Bool
    let setsLogged: Int
    let volumeSummary: String
    @Binding var detailsExpanded: Bool
    let sessionNotes: Binding<String>
    let onPauseResume: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        detailsExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(workoutName)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(FitlogPalette.primaryText)
                                .lineLimit(1)
                            HStack(spacing: CarbideSpacing.xs) {
                                Text("\(setsLogged) sets")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(FitlogPalette.secondaryText)
                                if !volumeSummary.isEmpty {
                                    Text("·")
                                        .foregroundStyle(FitlogPalette.steel)
                                    Text(volumeSummary)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(FitlogPalette.secondaryText)
                                        .lineLimit(1)
                                }
                            }
                        }
                        Spacer(minLength: CarbideSpacing.xxs)
                        Image(systemName: detailsExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    WorkoutSessionCompactChromeAccessibility.detailsToggleLabel(
                        detailsExpanded: detailsExpanded
                    )
                )
                .accessibilityValue(
                    WorkoutSessionCompactChromeAccessibility.detailsToggleValue(
                        workoutName: workoutName,
                        elapsedFormatted: elapsedFormatted,
                        setsLogged: setsLogged,
                        volumeSummary: volumeSummary
                    )
                )
                .accessibilityHint(
                    WorkoutSessionCompactChromeAccessibility.detailsToggleHint(
                        detailsExpanded: detailsExpanded
                    )
                )

                Text(elapsedFormatted)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(FitlogPalette.obsidian)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(FitlogPalette.ice, in: Capsule())
                    .accessibilityLabel("Elapsed \(elapsedFormatted)")

                Button(action: onPauseResume) {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                        .carbideRowTitle()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(isPaused ? FitlogPalette.emerald : FitlogPalette.ice)
                .accessibilityLabel(
                    WorkoutSessionCompactChromeAccessibility.pauseResumeLabel(isPaused: isPaused)
                )
                .accessibilityHint(
                    WorkoutSessionCompactChromeAccessibility.pauseResumeHint(isPaused: isPaused)
                )
            }
            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
            .padding(.vertical, 10)

            if detailsExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Workout notes (optional)", text: sessionNotes, axis: .vertical)
                        .lineLimit(2...5)
                        .textFieldStyle(.roundedBorder)
                        .font(.subheadline)
                }
                .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
        .padding(.top, CarbideSpacing.xxs)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: CarbideSpacing.hairlineDividerHeight)
        }
    }
}
