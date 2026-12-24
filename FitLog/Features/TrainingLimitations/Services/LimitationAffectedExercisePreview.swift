//
//  LimitationAffectedExercisePreview.swift
//  FitLog
//
//  Live catalog preview of exercises a limitation would flag.
//  Matching stays in LimitationExerciseMatcher so side-aware rules cannot drift.
//

import Foundation

enum LimitationAffectedLogging: Equatable, Sendable {
    case bilateral
    case left
    case right
    case bothSides

    var caption: String {
        switch self {
        case .bilateral: return "Flags this exercise"
        case .left: return "Flags left-side sets"
        case .right: return "Flags right-side sets"
        case .bothSides: return "Flags left and right sets"
        }
    }
}

struct LimitationAffectedExerciseItem: Equatable, Sendable, Identifiable {
    var id: UUID
    var name: String
    var isUnilateral: Bool
    var match: LimitationMatch
    var logging: LimitationAffectedLogging
    var modeTitle: String
    var accessibilityLabel: String
}

struct LimitationAffectedExercisePreview: Equatable, Sendable {
    var items: [LimitationAffectedExerciseItem]
    var avoidCount: Int
    var modifyCount: Int
    var headline: String
    var emptyMessage: String
    var accessibilitySummary: String

    var isEmpty: Bool { items.isEmpty }
    var flaggedCount: Int { items.count }

    static let emptyLibrary = LimitationAffectedExercisePreview(
        items: [],
        avoidCount: 0,
        modifyCount: 0,
        headline: LimitationCopy.flagsLibraryCount(0),
        emptyMessage: LimitationCopy.previewEmptyLibrary,
        accessibilitySummary: LimitationCopy.previewEmptyLibrary
    )

    static func draftLimitation(
        region: LimitationBodyRegion,
        side: LimitationSide,
        mode: LimitationMode,
        movementPatterns: [MovementPattern] = [],
        excludedExerciseIDs: [UUID] = [],
        excludedExerciseNames: [String] = [],
        allowedExerciseIDs: [UUID] = []
    ) -> TrainingLimitation {
        TrainingLimitation(
            region: region,
            side: side,
            movementPatterns: movementPatterns,
            mode: mode,
            excludedExerciseIDs: excludedExerciseIDs,
            excludedExerciseNames: excludedExerciseNames,
            allowedExerciseIDs: allowedExerciseIDs,
            status: .active
        )
    }

    static func make(
        library: [Exercise],
        limitations: [TrainingLimitation],
        displayName: ((Exercise) -> String)? = nil
    ) -> LimitationAffectedExercisePreview {
        guard !library.isEmpty else { return .emptyLibrary }

        let active = limitations.filter { $0.status == .active }
        guard !active.isEmpty else {
            return LimitationAffectedExercisePreview(
                items: [],
                avoidCount: 0,
                modifyCount: 0,
                headline: LimitationCopy.flagsLibraryCount(0),
                emptyMessage: LimitationCopy.previewNoActiveLimitations,
                accessibilitySummary: LimitationCopy.previewNoActiveLimitations
            )
        }

        if active.allSatisfy({ $0.region == .other && $0.explicitExerciseCount == 0 }) {
            return LimitationAffectedExercisePreview(
                items: [],
                avoidCount: 0,
                modifyCount: 0,
                headline: LimitationCopy.flagsLibraryCount(0),
                emptyMessage: LimitationCopy.previewOtherNeedsExercises,
                accessibilitySummary: LimitationCopy.previewOtherNeedsExercises
            )
        }

        var items: [LimitationAffectedExerciseItem] = []
        for exercise in library {
            guard let item = item(
                for: exercise,
                limitations: active,
                displayName: displayName?(exercise)
            ) else { continue }
            items.append(item)
        }
        items.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        let avoidCount = items.filter {
            if case .avoid = $0.match { return true }
            return false
        }.count
        let modifyCount = items.count - avoidCount
        let headline = LimitationCopy.flagsLibraryCount(items.count)
        let emptyMessage = LimitationCopy.previewNoMatches
        let accessibilitySummary: String
        if items.isEmpty {
            accessibilitySummary = emptyMessage
        } else {
            accessibilitySummary = "\(headline). \(avoidCount) avoid, \(modifyCount) modify or cap load."
        }

        return LimitationAffectedExercisePreview(
            items: items,
            avoidCount: avoidCount,
            modifyCount: modifyCount,
            headline: headline,
            emptyMessage: emptyMessage,
            accessibilitySummary: accessibilitySummary
        )
    }

    static func make(
        library: [Exercise],
        region: LimitationBodyRegion,
        side: LimitationSide,
        mode: LimitationMode,
        movementPatterns: [MovementPattern] = [],
        excludedExerciseIDs: [UUID] = [],
        excludedExerciseNames: [String] = [],
        allowedExerciseIDs: [UUID] = [],
        displayName: ((Exercise) -> String)? = nil
    ) -> LimitationAffectedExercisePreview {
        make(
            library: library,
            limitations: [
                draftLimitation(
                    region: region,
                    side: side,
                    mode: mode,
                    movementPatterns: movementPatterns,
                    excludedExerciseIDs: excludedExerciseIDs,
                    excludedExerciseNames: excludedExerciseNames,
                    allowedExerciseIDs: allowedExerciseIDs
                )
            ],
            displayName: displayName
        )
    }

    private static func item(
        for exercise: Exercise,
        limitations: [TrainingLimitation],
        displayName: String?
    ) -> LimitationAffectedExerciseItem? {
        let name = displayName ?? exercise.name
        if exercise.isUnilateral {
            let left = LimitationExerciseMatcher.match(
                exercise: exercise,
                displayName: displayName,
                limitations: limitations,
                loggedSide: .left,
                isUnilateral: true
            )
            let right = LimitationExerciseMatcher.match(
                exercise: exercise,
                displayName: displayName,
                limitations: limitations,
                loggedSide: .right,
                isUnilateral: true
            )
            let logging: LimitationAffectedLogging
            let match: LimitationMatch
            switch (left == .none, right == .none) {
            case (true, true):
                return nil
            case (false, true):
                logging = .left
                match = left
            case (true, false):
                logging = .right
                match = right
            case (false, false):
                logging = .bothSides
                match = stronger(left, right)
            }
            return LimitationAffectedExerciseItem(
                id: exercise.id,
                name: name,
                isUnilateral: true,
                match: match,
                logging: logging,
                modeTitle: modeTitle(for: match),
                accessibilityLabel: "\(name), \(modeTitle(for: match)), \(logging.caption)"
            )
        }

        let match = LimitationExerciseMatcher.match(
            exercise: exercise,
            displayName: displayName,
            limitations: limitations,
            isUnilateral: false
        )
        guard match != .none else { return nil }
        return LimitationAffectedExerciseItem(
            id: exercise.id,
            name: name,
            isUnilateral: false,
            match: match,
            logging: .bilateral,
            modeTitle: modeTitle(for: match),
            accessibilityLabel: "\(name), \(modeTitle(for: match)), \(LimitationAffectedLogging.bilateral.caption)"
        )
    }

    private static func stronger(_ lhs: LimitationMatch, _ rhs: LimitationMatch) -> LimitationMatch {
        switch (lhs, rhs) {
        case (.avoid, _), (_, .avoid):
            let regions: [LimitationBodyRegion]
            switch (lhs, rhs) {
            case (.avoid(let left), .avoid(let right)):
                regions = Array(Set(left + right))
            case (.avoid(let left), _):
                regions = left
            case (_, .avoid(let right)):
                regions = right
            default:
                regions = []
            }
            return .avoid(regions: LimitationBodyRegion.allCases.filter { regions.contains($0) })
        case (.modifyCapLoad(let left), .modifyCapLoad(let right)):
            let regions = Array(Set(left + right))
            return .modifyCapLoad(regions: LimitationBodyRegion.allCases.filter { regions.contains($0) })
        case (.modifyCapLoad(let regions), .none), (.none, .modifyCapLoad(let regions)):
            return .modifyCapLoad(regions: regions)
        case (.none, .none):
            return .none
        }
    }

    private static func modeTitle(for match: LimitationMatch) -> String {
        switch match {
        case .none: return ""
        case .avoid: return LimitationMode.avoid.displayTitle
        case .modifyCapLoad: return LimitationMode.modifyCapLoad.displayTitle
        }
    }
}
