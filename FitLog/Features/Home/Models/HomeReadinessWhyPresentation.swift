//
//  HomeReadinessWhyPresentation.swift
//  FitLog
//
//  Home "Adjusted for readiness" opens a half-sheet. The pill, subtitle, and
//  Start button stay on the today hero so the layout does not jump.
//

import Foundation

struct HomeReadinessWhyFactor: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var detail: String
}

struct HomeReadinessWhyPresentation: Equatable, Sendable {
    static let pillTitle = "Adjusted for readiness"
    static let sheetTitle = "Why today is adjusted"
    static let doneTitle = "Done"
    static let pillAccessibilityHint = "Opens why today is adjusted"
    static let sheetAccessibilityIdentifier = "home.readiness.whySheet"
    static let pillAccessibilityIdentifier = "home.readiness.adjustedPill"

    /// Home keeps the explanation in a sheet. An inline accordion would hide
    /// the pill and push Start down the screen.
    static let usesInlineAccordion = false

    let showsPill: Bool
    let summary: String
    let factors: [HomeReadinessWhyFactor]
    let notes: [String]
    let missingHealthNote: String?
    let medicalFooter: String

    var sheetAccessibilityLabel: String {
        var parts = [Self.sheetTitle, summary]
        parts.append(contentsOf: factors.map { "\($0.title). \($0.detail)" })
        parts.append(contentsOf: notes)
        if let missingHealthNote {
            parts.append(missingHealthNote)
        }
        parts.append(medicalFooter)
        return parts.joined(separator: " ")
    }

    static func make(
        adjustment: ReadinessDailyPlanAdjustment,
        summary: String
    ) -> HomeReadinessWhyPresentation {
        HomeReadinessWhyPresentation(
            showsPill: adjustment.mode != .insufficientData,
            summary: summary,
            factors: adjustment.reasons.enumerated().map { index, reason in
                HomeReadinessWhyFactor(
                    id: "\(reason.component.rawValue)-\(index)",
                    title: reason.component.displayTitle,
                    detail: reason.signalText
                )
            },
            notes: adjustment.notes,
            missingHealthNote: adjustment.missingHealthNote,
            medicalFooter: ReadinessDailyPlanAdjustment.medicalFooter
        )
    }

    /// Pill tap always opens the sheet. Home chrome does not collapse.
    static func shouldPresentSheet(fromPillTap tapped: Bool) -> Bool {
        tapped && !usesInlineAccordion
    }

    /// The Adjusted for readiness pill, subtitle, and Start button stay put
    /// whether the half-sheet is open or closed.
    static func homeHeroRemainsSteady(isSheetPresented: Bool) -> Bool {
        _ = isSheetPresented
        return !usesInlineAccordion
    }

    /// Keep the captured sheet session if the live Home banner disappears
    /// while the half-sheet is still presented.
    static func shouldKeepSheetContent(hasSnapshot: Bool, hasLiveBanner: Bool) -> Bool {
        hasSnapshot || hasLiveBanner
    }

    /// Prefer the live Home banner so an in-sheet Health connect or readiness
    /// refresh updates the why sheet. Keep the open-time snapshot if the live
    /// banner disappears or belongs to a different workout.
    static func resolvedSheetSession(
        live: HomeReadinessWhySheetSession?,
        snapshot: HomeReadinessWhySheetSession?
    ) -> HomeReadinessWhySheetSession? {
        if let live, let snapshot {
            return live.id == snapshot.id ? live : snapshot
        }
        return live ?? snapshot
    }
}

struct HomeReadinessWhySheetSession: Equatable, Sendable, Identifiable {
    var id: UUID
    var dayKey: String
    var presentation: HomeReadinessWhyPresentation
    var adjustment: ReadinessDailyPlanAdjustment
    var plannedExercises: [WorkoutExercise]
    var showsConnectHealth: Bool
    var connectHealthTitle: String

    static func make(
        workoutID: UUID,
        dayKey: String,
        bannerLine: String,
        adjustment: ReadinessDailyPlanAdjustment,
        plannedExercises: [WorkoutExercise],
        showsConnectHealth: Bool,
        connectHealthTitle: String
    ) -> HomeReadinessWhySheetSession {
        HomeReadinessWhySheetSession(
            id: workoutID,
            dayKey: dayKey,
            presentation: HomeReadinessWhyPresentation.make(
                adjustment: adjustment,
                summary: bannerLine
            ),
            adjustment: adjustment,
            plannedExercises: plannedExercises,
            showsConnectHealth: showsConnectHealth,
            connectHealthTitle: connectHealthTitle
        )
    }
}
