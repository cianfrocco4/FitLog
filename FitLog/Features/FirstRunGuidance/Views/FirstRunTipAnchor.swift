//
//  FirstRunTipAnchor.swift
//  FitLog
//
//  Attaches one TipKit popover when the coordinator says that tip is active.
//  Popovers never intercept logging taps on the underlying control.
//

import SwiftUI
import TipKit

struct FirstRunTipAnchorModifier<T: Tip>: ViewModifier {
    let tip: T
    let tipID: FirstRunTipID
    var arrowEdge: Edge = .top
    @Environment(\.firstRunGuidance) private var guidance
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let enabled = guidance?.shouldPresent(tipID) == true
        content
            .popoverTip(enabled ? tip : nil, arrowEdge: arrowEdge)
            .transaction { transaction in
                if reduceMotion {
                    transaction.animation = nil
                }
            }
            .task(id: enabled) {
                guard enabled else { return }
                for await status in tip.statusUpdates {
                    if case .invalidated = status {
                        guidance?.markTipDismissed(tipID, preferences: userPreferences)
                        break
                    }
                }
            }
    }
}

extension View {
    func firstRunTip<T: Tip>(_ tip: T, id: FirstRunTipID, arrowEdge: Edge = .top) -> some View {
        modifier(FirstRunTipAnchorModifier(tip: tip, tipID: id, arrowEdge: arrowEdge))
    }

    @ViewBuilder
    func firstRunTabTip(for tab: FirstRunTab) -> some View {
        switch tab {
        case .home:
            firstRunTip(FirstRunHomeTabTip(), id: .homeTab)
        case .plan:
            firstRunTip(FirstRunPlanTabTip(), id: .planTab)
        case .history:
            firstRunTip(FirstRunHistoryTabTip(), id: .historyTab)
        case .coach:
            firstRunTip(FirstRunCoachTabTip(), id: .coachTab)
        case .more:
            firstRunTip(FirstRunMoreTabTip(), id: .moreTab)
        }
    }
}

/// Inline TipKit view for dense workout chrome so the tip never covers Set 1 or Finish.
struct FirstRunInlineTipView<T: Tip>: View {
    let tip: T
    let tipID: FirstRunTipID
    @Environment(\.firstRunGuidance) private var guidance
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if guidance?.shouldPresent(tipID) == true {
            TipView(tip)
                .transaction { transaction in
                    if reduceMotion {
                        transaction.animation = nil
                    }
                }
                .task {
                    for await status in tip.statusUpdates {
                        if case .invalidated = status {
                            guidance?.markTipDismissed(tipID, preferences: userPreferences)
                            break
                        }
                    }
                }
        }
    }
}

/// Records a tab visit so the matching first-open tip can appear in context.
struct FirstRunTabVisitModifier: ViewModifier {
    let tab: FirstRunTab
    @Environment(\.firstRunGuidance) private var guidance

    func body(content: Content) -> some View {
        content
            .firstRunTabTip(for: tab)
            .onAppear {
                _ = guidance
            }
    }
}

extension View {
    func firstRunTabVisit(_ tab: FirstRunTab) -> some View {
        modifier(FirstRunTabVisitModifier(tab: tab))
    }
}
