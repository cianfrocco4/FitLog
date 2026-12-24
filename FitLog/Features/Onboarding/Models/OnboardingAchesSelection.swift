//
//  OnboardingAchesSelection.swift
//  FitLog
//
//  Optional first-run "Any nagging aches?" drafts. Skipping writes nothing.
//  Selected regions become real TrainingLimitation records with side defaulting
//  to Both. Persistence stays in the existing UserDefaults limitation envelope.
//

import Foundation

struct OnboardingAcheDraft: Equatable, Sendable, Identifiable {
    var region: LimitationBodyRegion
    var side: LimitationSide

    var id: String { region.rawValue }

    init(region: LimitationBodyRegion, side: LimitationSide = .both) {
        self.region = region
        self.side = side
    }
}

enum OnboardingAchesLimitationFactory {
    /// `.other` needs explicit exercises, so first-run chips stay on named regions.
    static let selectableRegions: [LimitationBodyRegion] = LimitationBodyRegion.allCases.filter { $0 != .other }

    static let defaultMode: LimitationMode = .modifyCapLoad

    static func toggling(
        region: LimitationBodyRegion,
        in drafts: [OnboardingAcheDraft]
    ) -> [OnboardingAcheDraft] {
        guard selectableRegions.contains(region) else { return drafts }
        if let index = drafts.firstIndex(where: { $0.region == region }) {
            var next = drafts
            next.remove(at: index)
            return next
        }
        return drafts + [OnboardingAcheDraft(region: region, side: .both)]
    }

    static func settingSide(
        _ side: LimitationSide,
        for region: LimitationBodyRegion,
        in drafts: [OnboardingAcheDraft]
    ) -> [OnboardingAcheDraft] {
        drafts.map { draft in
            guard draft.region == region else { return draft }
            var next = draft
            next.side = side
            return next
        }
    }

    /// Skip leaves the saved list untouched.
    static func limitations(
        from drafts: [OnboardingAcheDraft],
        skipping: Bool,
        now: Date = Date()
    ) -> [TrainingLimitation] {
        guard !skipping else { return [] }
        return drafts.compactMap { draft in
            guard selectableRegions.contains(draft.region) else { return nil }
            let limitation = TrainingLimitation(
                region: draft.region,
                side: draft.side,
                mode: defaultMode,
                status: .active,
                createdAt: now,
                updatedAt: now
            )
            return limitation.canSave ? limitation : nil
        }
    }
}
