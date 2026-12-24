//
//  HistoryChartScrubOverlay.swift
//  FitLog
//
//  Horizontal scrub gesture, hairline highlight, selection haptics, and
//  VoiceOver stepping for History charts. Vertical pans stay with the List.
//

import Charts
import SwiftUI

struct HistoryChartScrubOverlay: View {
    let proxy: ChartProxy
    let dates: [Date]
    @Binding var selectedIndex: Int?
    var onIndexChange: (Int?) -> Void

    var body: some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(Color.clear)
                .contentShape(Rectangle())
                .simultaneousGesture(scrubGesture(proxy: proxy, geometry: geometry))
        }
    }

    private func scrubGesture(proxy: ChartProxy, geometry: GeometryProxy) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { drag in
                guard HistoryChartScrubSelection.isHorizontalScrub(translation: drag.translation) else {
                    return
                }
                let plotFrame = geometry[proxy.plotAreaFrame]
                let x = drag.location.x - plotFrame.origin.x
                let next: Int?
                if let date = proxy.value(atX: x, as: Date.self) {
                    next = HistoryChartScrubSelection.nearestIndex(for: date, in: dates)
                } else {
                    next = HistoryChartScrubSelection.nearestIndex(
                        x: Double(x),
                        plotWidth: Double(plotFrame.width),
                        count: dates.count
                    )
                }
                apply(next)
            }
            .onEnded { _ in
                apply(nil)
            }
    }

    private func apply(_ next: Int?) {
        guard selectedIndex != next else { return }
        onIndexChange(next)
        selectedIndex = next
    }
}

struct HistoryChartScrubInteractionModifier: ViewModifier {
    let dates: [Date]
    let accessibilitySummary: String
    let readout: HistoryChartScrubReadout
    @Binding var selectedIndex: Int?
    @Binding var hapticTick: Int
    var accessibilityIdentifier: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func body(content: Content) -> some View {
        content
            .chartOverlay { proxy in
                HistoryChartScrubOverlay(
                    proxy: proxy,
                    dates: dates,
                    selectedIndex: $selectedIndex,
                    onIndexChange: handleIndexChange
                )
            }
            .sensoryFeedback(.selection, trigger: hapticTick)
            .transaction { transaction in
                if reduceMotion {
                    transaction.animation = nil
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)
            .accessibilityValue(readout.accessibilityAnnouncement)
            .accessibilityHint("Swipe up or down to inspect each point")
            .accessibilityIdentifier(accessibilityIdentifier)
            .accessibilityAdjustableAction { direction in
                let step: HistoryChartScrubStep = direction == .increment ? .increment : .decrement
                let next = HistoryChartScrubSelection.steppedIndex(
                    from: selectedIndex,
                    count: dates.count,
                    step: step
                )
                handleIndexChange(next)
                selectedIndex = next
            }
            .onChange(of: dates) { _, _ in
                selectedIndex = nil
            }
            .onDisappear {
                if !voiceOverEnabled {
                    selectedIndex = nil
                }
            }
    }

    private func handleIndexChange(_ next: Int?) {
        if InteractionHapticPolicy.shouldConfirmChartScrubSelection(
            previousIndex: selectedIndex,
            newIndex: next
        ) {
            hapticTick += 1
        }
        selectedIndex = next
    }
}

extension View {
    func historyChartScrubInteraction(
        dates: [Date],
        accessibilitySummary: String,
        readout: HistoryChartScrubReadout,
        selectedIndex: Binding<Int?>,
        hapticTick: Binding<Int>,
        accessibilityIdentifier: String
    ) -> some View {
        modifier(
            HistoryChartScrubInteractionModifier(
                dates: dates,
                accessibilitySummary: accessibilitySummary,
                readout: readout,
                selectedIndex: selectedIndex,
                hapticTick: hapticTick,
                accessibilityIdentifier: accessibilityIdentifier
            )
        )
    }
}
