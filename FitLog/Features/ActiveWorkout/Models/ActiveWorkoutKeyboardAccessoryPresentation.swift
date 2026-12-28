//
//  ActiveWorkoutKeyboardAccessoryPresentation.swift
//  FitLog
//
//  Context-smart keyboard accessory: Weight shows Plates / ± / Next;
//  Reps shows RPE or RIR / ± / Log set.
//

import Foundation

enum ActiveWorkoutKeyboardFocusKind: Equatable, Sendable {
    case weight
    case reps
    case other
}

struct ActiveWorkoutKeyboardAccessoryPresentation: Equatable, Sendable {
    let focusKind: ActiveWorkoutKeyboardFocusKind
    let showsPlates: Bool
    let showsWeightIncrements: Bool
    let showsNext: Bool
    let showsEffort: Bool
    let effortLabel: String
    let showsRepIncrements: Bool
    let showsLogSet: Bool
    let weightIncrement: Double
    let minimumContrastRatio: Double
    let minimumHitTarget: Double

    static let minimumContrastRatio: Double = 4.5
    static let minimumHitTarget: Double = 44

    static func make(
        focusKind: ActiveWorkoutKeyboardFocusKind,
        effortStyle: EffortInputStyle,
        weightIncrement: Double,
        isBarbell: Bool,
        isEditing: Bool = false
    ) -> ActiveWorkoutKeyboardAccessoryPresentation {
        switch focusKind {
        case .weight:
            return ActiveWorkoutKeyboardAccessoryPresentation(
                focusKind: .weight,
                showsPlates: isBarbell && !isEditing,
                showsWeightIncrements: true,
                showsNext: true,
                showsEffort: false,
                effortLabel: effortStyle.label,
                showsRepIncrements: false,
                showsLogSet: false,
                weightIncrement: weightIncrement,
                minimumContrastRatio: minimumContrastRatio,
                minimumHitTarget: minimumHitTarget
            )
        case .reps:
            return ActiveWorkoutKeyboardAccessoryPresentation(
                focusKind: .reps,
                showsPlates: false,
                showsWeightIncrements: false,
                showsNext: false,
                showsEffort: !isEditing,
                effortLabel: effortStyle.label,
                showsRepIncrements: true,
                showsLogSet: !isEditing,
                weightIncrement: weightIncrement,
                minimumContrastRatio: minimumContrastRatio,
                minimumHitTarget: minimumHitTarget
            )
        case .other:
            return ActiveWorkoutKeyboardAccessoryPresentation(
                focusKind: .other,
                showsPlates: false,
                showsWeightIncrements: false,
                showsNext: false,
                showsEffort: false,
                effortLabel: effortStyle.label,
                showsRepIncrements: false,
                showsLogSet: false,
                weightIncrement: weightIncrement,
                minimumContrastRatio: minimumContrastRatio,
                minimumHitTarget: minimumHitTarget
            )
        }
    }
}
