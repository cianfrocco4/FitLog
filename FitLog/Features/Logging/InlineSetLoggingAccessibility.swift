//
//  InlineSetLoggingAccessibility.swift
//  FitLog
//
//  VoiceOver copy for inline steppers, set-type badge, and 1-tap completion.
//

import Foundation

enum InlineSetLoggingAccessibility {
    static func completeHint(canComplete: Bool, usedPreviousFallback: Bool) -> String {
        if !canComplete {
            return InlineLogSetAccessibility.logSetDisabledHint
        }
        if usedPreviousFallback {
            return "Logs this set using the previous weight and reps"
        }
        return "Logs the current weight and reps without opening the full log"
    }

    static func stepperWeightHint(unitLabel: String) -> String {
        "Adjusts load in \(unitLabel) without opening the full log"
    }
}
