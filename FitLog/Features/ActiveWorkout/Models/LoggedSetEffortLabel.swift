//
//  LoggedSetEffortLabel.swift
//  FitLog
//
//  Logged-set effort badge follows the user's RPE vs RIR preference.
//

import Foundation

enum LoggedSetEffortLabel {
    static func text(storedRPE: Double?, style: EffortInputStyle) -> String? {
        guard let storedRPE else { return nil }
        let display = style.displayValue(fromRPE: storedRPE)
        if abs(display.truncatingRemainder(dividingBy: 1)) < 0.001 {
            return "\(style.label) \(Int(display))"
        }
        return String(format: "%@ %.1f", style.label, display)
    }
}
