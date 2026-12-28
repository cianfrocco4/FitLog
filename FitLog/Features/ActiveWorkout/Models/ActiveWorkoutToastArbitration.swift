//
//  ActiveWorkoutToastArbitration.swift
//  FitLog
//
//  Active Workout shows at most one bottom toast. Undo snackbars and PR
//  celebrations coalesce into a single resolved banner.
//

import Foundation

struct ActiveWorkoutResolvedToast: Equatable, Sendable {
    let title: String
    let showsUndo: Bool
    let includesPersonalRecord: Bool
    let undoTitle: String?
    let personalRecordTitle: String?
}

struct ActiveWorkoutToastSlot: Equatable, Sendable {
    private(set) var undoTitle: String?
    private(set) var personalRecordTitle: String?

    var resolved: ActiveWorkoutResolvedToast? {
        ActiveWorkoutToastArbitration.resolve(
            undoTitle: undoTitle,
            personalRecordTitle: personalRecordTitle
        )
    }

    var visibleBannerCount: Int {
        ActiveWorkoutToastArbitration.visibleBannerCount(
            undoTitle: undoTitle,
            personalRecordTitle: personalRecordTitle
        )
    }

    mutating func presentUndo(title: String) {
        undoTitle = title
    }

    mutating func presentPersonalRecord(title: String) {
        personalRecordTitle = title
    }

    mutating func dismissUndo() {
        undoTitle = nil
    }

    mutating func dismissPersonalRecord() {
        personalRecordTitle = nil
    }

    mutating func clear() {
        undoTitle = nil
        personalRecordTitle = nil
    }
}

enum ActiveWorkoutToastArbitration {
    static let maxVisibleBanners = 1
    static let minimumContrastRatio: Double = 4.5
    static let coalescedSeparator = " · "

    static func resolve(
        undoTitle: String?,
        personalRecordTitle: String?
    ) -> ActiveWorkoutResolvedToast? {
        let undo = normalized(undoTitle)
        let personalRecord = normalized(personalRecordTitle)

        switch (undo, personalRecord) {
        case (nil, nil):
            return nil
        case (let undo?, nil):
            return ActiveWorkoutResolvedToast(
                title: undo,
                showsUndo: true,
                includesPersonalRecord: false,
                undoTitle: undo,
                personalRecordTitle: nil
            )
        case (nil, let personalRecord?):
            return ActiveWorkoutResolvedToast(
                title: personalRecord,
                showsUndo: false,
                includesPersonalRecord: true,
                undoTitle: nil,
                personalRecordTitle: personalRecord
            )
        case (let undo?, let personalRecord?):
            return ActiveWorkoutResolvedToast(
                title: "\(undo)\(coalescedSeparator)\(personalRecord)",
                showsUndo: true,
                includesPersonalRecord: true,
                undoTitle: undo,
                personalRecordTitle: personalRecord
            )
        }
    }

    static func visibleBannerCount(
        undoTitle: String?,
        personalRecordTitle: String?
    ) -> Int {
        resolve(undoTitle: undoTitle, personalRecordTitle: personalRecordTitle) == nil
            ? 0
            : maxVisibleBanners
    }

    private static func normalized(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else { return nil }
        return trimmed
    }
}
