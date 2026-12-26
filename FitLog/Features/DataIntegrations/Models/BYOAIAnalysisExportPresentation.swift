//
//  BYOAIAnalysisExportPresentation.swift
//  FitLog
//
//  Copy for the free, on-device AI analysis export sheet.
//

import Foundation

enum BYOAIAnalysisExportPresentation {
    static let rowTitle = "AI Analysis Export"
    static let rowDetail = "Copy or share a compact training summary for ChatGPT, Claude, or Grok."
    static let rowHint = "Opens a local export you can paste into an AI app. Nothing is uploaded."
    static let sheetTitle = "AI Analysis Export"
    static let formatPickerTitle = "Format"
    static let windowPickerTitle = "Window"
    static let limitationsToggleTitle = "Include active limitations"
    static let limitationsToggleHint =
        "Off by default. When on, adds general fitness limitation preferences to the export."
    static let copyTitle = "Copy for AI"
    static let copiedTitle = "Copied"
    static let shareTitle = "Share"
    static let closeTitle = "Close"
    static let previewTitle = "Preview"
    static let localCaption =
        "Built on this iPhone. Carbide does not send this export anywhere."
    static let fitnessDisclaimer =
        "General fitness training context for personal analysis. Not medical advice."
    static let emptyWindowTitle = "No workouts in this window"
    static let copyHint = "Copies the current export to the clipboard"
    static let shareHint = "Opens the share sheet for the current export"

    static func estimateLabel(sessionCount: Int, characterCount: Int) -> String {
        let sessions = sessionCount == 1 ? "1 session" : "\(sessionCount) sessions"
        let characters = characterCount.formatted(.number.grouping(.automatic))
        return "\(sessions) · \(characters) characters"
    }

    static func emptyWindowMessage(weeks: Int) -> String {
        "No completed workouts in the last \(weeks) weeks. You can still copy or share this empty export."
    }

    static func emptyExportMessage(weeks: Int) -> String {
        "No completed workouts in the last \(weeks) weeks. Log a session in Carbide, then export again."
    }
}
