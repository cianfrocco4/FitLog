//
//  BYOAIAnalysisExportModels.swift
//  FitLog
//
//  Value types for the local bring-your-own-AI training export.
//  Local value types only. No network or SwiftData schema changes.
//

import Foundation

enum BYOAIAnalysisExportFormat: String, CaseIterable, Identifiable, Sendable {
    case markdown
    case json

    var id: String { rawValue }

    var pickerTitle: String {
        switch self {
        case .markdown: return "Markdown"
        case .json: return "JSON"
        }
    }
}

enum BYOAIAnalysisLookbackWindow: Int, CaseIterable, Identifiable, Sendable {
    case fourWeeks = 4
    case eightWeeks = 8
    case twelveWeeks = 12

    var id: Int { rawValue }

    var weeks: Int { rawValue }

    var pickerTitle: String {
        "\(weeks) Weeks"
    }
}

struct BYOAIAnalysisExportOptions: Equatable, Sendable {
    var format: BYOAIAnalysisExportFormat
    var window: BYOAIAnalysisLookbackWindow
    var includeActiveLimitations: Bool

    static let `default` = BYOAIAnalysisExportOptions(
        format: .markdown,
        window: .fourWeeks,
        includeActiveLimitations: false
    )
}

struct BYOAIAnalysisExportResult: Equatable, Sendable {
    var text: String
    var format: BYOAIAnalysisExportFormat
    var window: BYOAIAnalysisLookbackWindow
    var sessionCount: Int
    var setCount: Int
    var characterCount: Int
    var isEmpty: Bool
    var previewSnippet: String
}

/// Decodable JSON document written by `BYOAIAnalysisExporter`.
struct BYOAIAnalysisExportDocument: Codable, Equatable, Sendable {
    var schemaVersion: Int
    var app: String
    var exportedAt: String
    var timeframe: BYOAIAnalysisTimeframeDocument
    var unit: String
    var disclaimer: String
    var emptyState: String?
    var summary: BYOAIAnalysisSummaryDocument
    var personalRecords: [BYOAIAnalysisPRDocument]
    var sessions: [BYOAIAnalysisSessionDocument]
    var activeLimitations: [BYOAIAnalysisLimitationDocument]?
}

struct BYOAIAnalysisTimeframeDocument: Codable, Equatable, Sendable {
    var weeks: Int
    var start: String
    var end: String
}

struct BYOAIAnalysisSummaryDocument: Codable, Equatable, Sendable {
    var sessions: Int
    var sets: Int
    var volume: Double
    var volumeUnit: String
    var weekly: [BYOAIAnalysisWeekDocument]
    var muscleGroups: [BYOAIAnalysisMuscleDocument]
}

struct BYOAIAnalysisWeekDocument: Codable, Equatable, Sendable {
    var weekStart: String
    var sessions: Int
    var sets: Int
    var volume: Double
}

struct BYOAIAnalysisMuscleDocument: Codable, Equatable, Sendable {
    var muscle: String
    var sets: Int
}

struct BYOAIAnalysisPRDocument: Codable, Equatable, Sendable {
    var exercise: String
    var weight: Double
    var reps: Int
    var unit: String
    var date: String
}

struct BYOAIAnalysisSessionDocument: Codable, Equatable, Sendable {
    var date: String
    var name: String
    var exercises: [BYOAIAnalysisExerciseDocument]
}

struct BYOAIAnalysisExerciseDocument: Codable, Equatable, Sendable {
    var name: String
    var sets: [BYOAIAnalysisSetDocument]
}

struct BYOAIAnalysisSetDocument: Codable, Equatable, Sendable {
    var reps: Int
    var weight: Double
    var unit: String
    var setType: String?
    var rpe: Double?
    var detail: String?
    var drops: [BYOAIAnalysisDropDocument]?
}

struct BYOAIAnalysisDropDocument: Codable, Equatable, Sendable {
    var reps: Int
    var weight: Double
    var unit: String
}

struct BYOAIAnalysisLimitationDocument: Codable, Equatable, Sendable {
    var region: String
    var mode: String
    var note: String?
}
