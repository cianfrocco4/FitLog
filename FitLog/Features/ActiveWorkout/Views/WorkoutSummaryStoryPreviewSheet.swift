//
//  WorkoutSummaryStoryPreviewSheet.swift
//  FitLog
//
//  Half-sheet preview for full-workout story cards. Swipe templates, pick a theme, share a PNG.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct WorkoutSummaryStoryPreviewSheet: View {
    let summary: WorkoutCompletionSummary
    let displayUnit: WeightDisplayUnit

    @State private var template: WorkoutSummaryStoryTemplate = .totals
    @State private var theme: WorkoutSummaryStoryTheme
    @State private var shareHapticTick = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    #if canImport(UIKit)
    @State private var activityItems: [Any] = []
    @State private var showActivitySheet = false
    #endif

    private let locksInitialTheme: Bool

    init(summary: WorkoutCompletionSummary, displayUnit: WeightDisplayUnit, initialTheme: WorkoutSummaryStoryTheme? = nil) {
        self.summary = summary
        self.displayUnit = displayUnit
        self.locksInitialTheme = initialTheme != nil
        _theme = State(initialValue: initialTheme ?? .dark)
    }

    private var model: WorkoutSummaryStoryCardModel {
        WorkoutSummaryStoryCardModel.make(from: summary, unit: displayUnit)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                        cardPager
                        themeToggle
                    }
                    .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
                    .padding(.bottom, CarbideSpacing.xs)
                }
                shareButton
                    .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
                    .padding(.top, CarbideSpacing.xs)
                    .padding(.bottom, CarbideSpacing.sm)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Share summary")
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(FitLogA11yID.storySharePreview)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier(FitLogA11yID.storyShareClose)
                        .accessibilityHint("Closes the summary card preview")
                        .carbideToolbarTextButton()
                }
            }
            .sensoryFeedback(.selection, trigger: template)
            .sensoryFeedback(.selection, trigger: theme)
            .onAppear {
                if !locksInitialTheme {
                    theme = WorkoutSummaryStoryTheme.preferred(for: colorScheme)
                }
                ShareFunnelAnalytics.recordPreviewOpened(variant: .summary, format: .story9x16)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #if canImport(UIKit)
        .sheet(isPresented: $showActivitySheet) {
            ActivityShareSheet(
                items: activityItems,
                variant: .summary,
                format: .story9x16,
                channel: .image
            )
            .ignoresSafeArea()
        }
        #endif
    }

    private var cardPager: some View {
        VStack(spacing: CarbideSpacing.xs) {
            TabView(selection: $template) {
                ForEach(WorkoutSummaryStoryTemplate.allCases) { choice in
                    scaledCard(template: choice)
                        .tag(choice)
                        .accessibilityLabel(choice.accessibilityName)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .frame(height: 320)
            Text(template.chipTitle)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        }
        .accessibilityHint("Swipe to switch between Totals and Exercises")
    }

    private func scaledCard(template: WorkoutSummaryStoryTemplate) -> some View {
        let size = WorkoutSummaryStoryCardModel.exportPointSize
        let scale = min(1, 280 / size.height, 300 / size.width)
        return Color.clear
            .frame(width: size.width * scale, height: size.height * scale)
            .overlay(alignment: .top) {
                WorkoutSummaryStoryCardView(model: model, template: template, theme: theme)
                    .scaleEffect(scale, anchor: .top)
            }
            .clipped()
            .frame(maxWidth: .infinity)
    }

    private var themeToggle: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text("Theme")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
            HStack(spacing: CarbideSpacing.xs) {
                ForEach(WorkoutSummaryStoryTheme.allCases) { choice in
                    Button {
                        theme = choice
                    } label: {
                        Text(choice.chipTitle)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                            .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                            .frame(minHeight: CarbideHitTarget.minimum)
                            .foregroundStyle(theme == choice ? FitlogPalette.obsidian : FitlogPalette.primaryText)
                            .background(
                                Capsule().fill(theme == choice ? FitlogPalette.ice : FitlogPalette.card)
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    theme == choice ? Color.clear : FitlogPalette.cardBorder,
                                    lineWidth: CarbideSpacing.hairlineDividerHeight
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(
                        choice == .dark ? FitLogA11yID.storyShareThemeDark : FitLogA11yID.storyShareThemeLight
                    )
                    .accessibilityLabel("\(choice.chipTitle) Mode")
                    .accessibilityHint("Renders the story card in \(choice.chipTitle) Mode")
                    .accessibilityAddTraits(theme == choice ? .isSelected : AccessibilityTraits())
                }
            }
        }
    }

    private var shareButton: some View {
        Button {
            shareImage()
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
                .carbideRowTitle()
                .frame(maxWidth: .infinity)
                .padding(.vertical, CarbideSpacing.rowVerticalPadding)
        }
        .buttonStyle(.carbideProminent)
        .controlSize(.large)
        .accessibilityIdentifier(FitLogA11yID.storyShareSend)
        .accessibilityLabel("Share summary image")
        .accessibilityHint("Opens the share sheet with this story card")
        .sensoryFeedback(.success, trigger: shareHapticTick)
    }

    #if canImport(UIKit)
    @MainActor
    private func shareImage() {
        guard let image = WorkoutSummaryStoryCardRenderer.image(
            model: model,
            template: template,
            theme: theme
        ) else { return }
        activityItems = [
            image,
            WorkoutSummaryStoryCardModel.shareCaption(from: summary, unit: displayUnit)
        ]
        shareHapticTick += 1
        showActivitySheet = true
    }
    #else
    private func shareImage() {}
    #endif
}

#Preview("Story preview") {
    WorkoutSummaryStoryPreviewSheet(
        summary: WorkoutShareCardPreviewData.withPRs,
        displayUnit: .pounds,
        initialTheme: .dark
    )
}
