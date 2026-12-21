//
//  HomeProgramSetupPresentation.swift
//  FitLog
//
//  Home shows at most one program-setup prompt when the week is unscheduled.
//

import Foundation

enum HomeProgramSetupPrompt: Equatable, Sendable {
    case none
    case assignWeek
    case buildProgram
}

enum HomeProgramSetupPresentation {
    /// Picks a single Home setup prompt. Assignment and Build Program never stack.
    static func prompt(
        isFirstRunHome: Bool,
        hasLibraryWorkouts: Bool,
        hasScheduledWeek: Bool,
        hasDynamicProgram: Bool,
        assignmentBannerDismissed: Bool
    ) -> HomeProgramSetupPrompt {
        if isFirstRunHome || hasDynamicProgram {
            return .none
        }
        if hasLibraryWorkouts, !hasScheduledWeek, !assignmentBannerDismissed {
            return .assignWeek
        }
        return .buildProgram
    }
}
