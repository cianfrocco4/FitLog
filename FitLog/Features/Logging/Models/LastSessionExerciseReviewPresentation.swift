//
//  LastSessionExerciseReviewPresentation.swift
//  FitLog
//
//  Compact last-session line for the Active Workout logger. Empty history
//  is omitted so Set 1 stays above the fold.
//

import Foundation

enum LastSessionExerciseReviewPresentation: Equatable, Sendable {
    case omitted
    case compact(line: String)

    var isVisible: Bool {
        switch self {
        case .omitted:
            return false
        case .compact:
            return true
        }
    }

    var compactLine: String? {
        switch self {
        case .omitted:
            return nil
        case .compact(let line):
            return line
        }
    }

    static func make(
        relativeTitle: String?,
        setCount: Int,
        topSetSummary: String?
    ) -> LastSessionExerciseReviewPresentation {
        guard setCount > 0 else { return .omitted }
        let title = (relativeTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            $0.isEmpty ? nil : $0
        } ?? "Last time"
        let setsLabel = setCount == 1 ? "1 set" : "\(setCount) sets"
        var parts = [title, setsLabel]
        if let summary = topSetSummary?.trimmingCharacters(in: .whitespacesAndNewlines),
           !summary.isEmpty {
            parts.append(summary)
        }
        return .compact(line: parts.joined(separator: " · "))
    }
}
