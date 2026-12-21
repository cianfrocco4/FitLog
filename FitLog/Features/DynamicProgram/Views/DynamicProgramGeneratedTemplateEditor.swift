//
//  DynamicProgramGeneratedTemplateEditor.swift
//  FitLog
//
//  Post-generation workout rows for Review program. Tap a day to open the editor.
//

import SwiftUI

struct DynamicProgramGeneratedTemplateEditor: View {
    @Bindable var viewModel: DynamicProgramBuilderViewModel
    let onRequestEdit: (Int, Int?) -> Void
    let onBalanceAction: (SplitProposalProgramWarning) -> Void

    var body: some View {
        Group {
            if let prog = viewModel.generatedProgram, !prog.blocks.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(prog.blocks.enumerated()), id: \.element.id) { index, block in
                        blockReviewSection(blockIndex: index, block: block, showsBlockHeader: prog.blocks.count > 1)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func blockReviewSection(blockIndex: Int, block: ProgramBlock, showsBlockHeader: Bool) -> some View {
        let warnings = viewModel.balanceWarningsForBlock(at: blockIndex)

        VStack(alignment: .leading, spacing: 0) {
            if showsBlockHeader {
                Button {
                    viewModel.selectEditableBlock(blockIndex)
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(block.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FitlogPalette.primaryText)
                        Spacer(minLength: 8)
                        Text("\(block.durationWeeks) wk")
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                    .padding(.bottom, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(block.name), \(block.durationWeeks) weeks")
                .accessibilityHint("Selects this phase for goals and manual tools")
                .accessibilityAddTraits(viewModel.editableBlockIndex == blockIndex ? [.isButton, .isSelected] : .isButton)
            }

            blockDaySummaryRows(blockIndex: blockIndex)

            if !warnings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(warnings) { warning in
                        BalanceSuggestionRow(
                            warning: warning,
                            onAction: {
                                viewModel.selectEditableBlock(blockIndex)
                                onBalanceAction(warning)
                            }
                        )
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    @ViewBuilder
    private func blockDaySummaryRows(blockIndex: Int) -> some View {
        if viewModel.perBlockEditableDays.indices.contains(blockIndex) {
            let days = viewModel.perBlockEditableDays[blockIndex]
            VStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.element.id) { dayIndex, day in
                    if dayIndex > 0 {
                        ProgramHairlineDivider()
                    }
                    Button {
                        viewModel.selectEditableBlock(blockIndex)
                        viewModel.selectEditableDay(dayIndex)
                        onRequestEdit(blockIndex, dayIndex)
                    } label: {
                        ProgramHairlineRow(
                            title: day.name.isEmpty ? "Untitled day" : day.name,
                            value: day.slots.count.slotsLabel,
                            subtitle: daySubtitle(day)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(day.name.isEmpty ? "Untitled day" : day.name), \(day.slots.count.slotsLabel)")
                    .accessibilityHint("Opens the workout editor")
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    private func daySubtitle(_ day: SplitBuilderEditableDay) -> String {
        if !day.focus.isEmpty {
            return day.focus
        }
        return dayExercisePreview(day)
    }

    private func dayExercisePreview(_ day: SplitBuilderEditableDay) -> String {
        let names = day.slots.map { slot -> String in
            if let n = slot.suggestedExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
                return n
            }
            let label = slot.label.trimmingCharacters(in: .whitespacesAndNewlines)
            return label.isEmpty ? "Slot" : label
        }
        return names.isEmpty ? "No exercises yet" : names.joined(separator: ", ")
    }
}

/// Actionable balance suggestion row for program review.
struct BalanceSuggestionRow: View {
    let warning: SplitProposalProgramWarning
    let onAction: () -> Void

    var body: some View {
        Button(action: onAction) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: warning.severity == .caution ? "exclamationmark.triangle.fill" : "info.circle")
                    .font(.caption)
                    .foregroundStyle(warning.severity == .caution ? Color.orange : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(warning.message)
                        .font(.caption2)
                        .foregroundStyle(warning.severity == .caution ? Color.orange : Color.secondary)
                        .multilineTextAlignment(.leading)
                    if let title = actionTitle {
                        Text(title)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .disabled(warning.suggestion == nil)
        .accessibilityLabel(warning.message)
        .accessibilityHint(actionTitle.map { "\($0)" } ?? "Informational suggestion")
    }

    private var actionTitle: String? {
        ProgramReviewSuggestion.actionTitle(for: warning.suggestion)
    }
}
