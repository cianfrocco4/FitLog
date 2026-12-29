//
//  FirstRunTipID.swift
//  FitLog
//

import Foundation

enum FirstRunTab: String, Equatable, Sendable, CaseIterable {
    case home
    case plan
    case history
    case coach
    case more
}

enum FirstRunTipID: String, Equatable, Sendable, CaseIterable, Identifiable {
    case startFirstWorkout
    case logFirstSet
    case restBar
    case finishWorkout
    case homeTab
    case planTab
    case historyTab
    case coachTab
    case moreTab

    var id: String { rawValue }

    var isWorkoutSequenceTip: Bool {
        switch self {
        case .startFirstWorkout, .logFirstSet, .restBar, .finishWorkout:
            return true
        case .homeTab, .planTab, .historyTab, .coachTab, .moreTab:
            return false
        }
    }

    static func tabTip(for tab: FirstRunTab) -> FirstRunTipID {
        switch tab {
        case .home: return .homeTab
        case .plan: return .planTab
        case .history: return .historyTab
        case .coach: return .coachTab
        case .more: return .moreTab
        }
    }
}

enum FirstRunWorkoutStep: Int, Equatable, Sendable, Comparable {
    case start = 0
    case logSet = 1
    case restBar = 2
    case finish = 3

    static func < (lhs: FirstRunWorkoutStep, rhs: FirstRunWorkoutStep) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var tipID: FirstRunTipID {
        switch self {
        case .start: return .startFirstWorkout
        case .logSet: return .logFirstSet
        case .restBar: return .restBar
        case .finish: return .finishWorkout
        }
    }
}
