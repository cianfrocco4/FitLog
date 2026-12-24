//
//  TrainingLimitationModels.swift
//  FitLog
//
//  Saved training limitations and movement preferences. UserDefaults JSON only —
//  not SwiftData — so templates, programs, and logged workouts stay untouched.
//

import Foundation

enum LimitationBodyRegion: String, Codable, CaseIterable, Sendable, Identifiable {
    case neck
    case shoulder
    case elbow
    case wrist
    case upperBack = "upper_back"
    case lowerBack = "lower_back"
    case hip
    case knee
    case ankle
    case other

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .neck: return "Neck"
        case .shoulder: return "Shoulder"
        case .elbow: return "Elbow"
        case .wrist: return "Wrist / hand"
        case .upperBack: return "Upper back"
        case .lowerBack: return "Lower back"
        case .hip: return "Hip"
        case .knee: return "Knee"
        case .ankle: return "Ankle / foot"
        case .other: return "Other (specific exercises)"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = LimitationBodyRegion(rawValue: raw) ?? .other
    }
}

/// Affected side for a saved limitation. Distinct from `ExerciseSide` (left / right
/// logging) because a limitation can also apply to both sides. Missing or unknown
/// JSON values decode as `.both` so legacy stores and backups keep prior behavior.
enum LimitationSide: String, Codable, CaseIterable, Sendable, Identifiable {
    case left
    case right
    case both

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .both: return "Both"
        }
    }

    /// Whether this limitation applies to a unilateral logged side.
    func affects(_ side: ExerciseSide) -> Bool {
        switch self {
        case .both: return true
        case .left: return side == .left
        case .right: return side == .right
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = LimitationSide(rawValue: raw) ?? .both
    }
}

enum LimitationMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case avoid
    case modifyCapLoad

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .avoid: return "Avoid"
        case .modifyCapLoad: return "Modify / cap load"
        }
    }

    var helperText: String {
        switch self {
        case .avoid:
            return "Carbide will suggest alternatives that avoid these flagged movements."
        case .modifyCapLoad:
            return "Modify / cap load — keep matching movements conservative."
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = LimitationMode(rawValue: raw) ?? .modifyCapLoad
    }
}

enum LimitationStatus: String, Codable, Sendable {
    case active
    case paused
    case resolved

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = LimitationStatus(rawValue: raw) ?? .paused
    }
}

enum LimitationReviewInterval: Int, Codable, CaseIterable, Sendable {
    case none = 0
    case twoWeeks = 2
    case fourWeeks = 4
    case eightWeeks = 8

    var displayTitle: String {
        switch self {
        case .none: return "None"
        case .twoWeeks: return "2 weeks"
        case .fourWeeks: return "4 weeks"
        case .eightWeeks: return "8 weeks"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let raw = try? container.decode(Int.self),
           let value = LimitationReviewInterval(rawValue: raw) {
            self = value
            return
        }
        self = .none
    }
}

struct TrainingLimitation: Codable, Equatable, Sendable, Identifiable {
    static let maxExplicitExercises = 10
    static let maxNonResolved = 12
    static let maxNoteGraphemes = 120

    var id: UUID
    var region: LimitationBodyRegion
    /// Defaults to `.both` so existing limitations keep flagging every matching side.
    var side: LimitationSide
    var movementPatterns: [MovementPattern]
    var mode: LimitationMode
    var excludedExerciseIDs: [UUID]
    var excludedExerciseNames: [String]
    /// Per-exercise "Don't flag" allow-list. Defaults to `[]` when missing on decode.
    var allowedExerciseIDs: [UUID]
    var note: String?
    var status: LimitationStatus
    var createdAt: Date
    var updatedAt: Date
    /// Local start-of-day. Prompt only — never auto-expires `status`.
    var reviewDate: Date?
    var reviewSnoozedUntil: Date?
    var resolvedAt: Date?

    init(
        id: UUID = UUID(),
        region: LimitationBodyRegion,
        side: LimitationSide = .both,
        movementPatterns: [MovementPattern] = [],
        mode: LimitationMode,
        excludedExerciseIDs: [UUID] = [],
        excludedExerciseNames: [String] = [],
        allowedExerciseIDs: [UUID] = [],
        note: String? = nil,
        status: LimitationStatus = .active,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        reviewDate: Date? = nil,
        reviewSnoozedUntil: Date? = nil,
        resolvedAt: Date? = nil
    ) {
        self.id = id
        self.region = region
        self.side = side
        self.movementPatterns = Self.normalizedPatterns(movementPatterns)
        self.mode = mode
        self.excludedExerciseIDs = Self.normalizedIDs(excludedExerciseIDs, cap: Self.maxExplicitExercises)
        self.excludedExerciseNames = Self.normalizedNames(excludedExerciseNames, cap: Self.maxExplicitExercises)
        self.allowedExerciseIDs = Self.normalizedIDs(allowedExerciseIDs, cap: nil)
        self.note = LimitationNoteSanitizer.clean(note)
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.reviewDate = reviewDate
        self.reviewSnoozedUntil = reviewSnoozedUntil
        self.resolvedAt = resolvedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        region = try container.decode(LimitationBodyRegion.self, forKey: .region)
        side = (try? container.decodeIfPresent(LimitationSide.self, forKey: .side)) ?? .both
        let decodedPatterns = (try? container.decode([MovementPattern].self, forKey: .movementPatterns)) ?? []
        movementPatterns = Self.normalizedPatterns(decodedPatterns)
        mode = try container.decode(LimitationMode.self, forKey: .mode)
        excludedExerciseIDs = Self.normalizedIDs(
            (try? container.decode([UUID].self, forKey: .excludedExerciseIDs)) ?? [],
            cap: Self.maxExplicitExercises
        )
        excludedExerciseNames = Self.normalizedNames(
            (try? container.decode([String].self, forKey: .excludedExerciseNames)) ?? [],
            cap: Self.maxExplicitExercises
        )
        allowedExerciseIDs = Self.normalizedIDs(
            (try? container.decodeIfPresent([UUID].self, forKey: .allowedExerciseIDs)) ?? [],
            cap: nil
        )
        note = LimitationNoteSanitizer.clean(try container.decodeIfPresent(String.self, forKey: .note))
        status = (try? container.decode(LimitationStatus.self, forKey: .status)) ?? .paused
        createdAt = (try? container.decode(Date.self, forKey: .createdAt)) ?? Date()
        updatedAt = (try? container.decode(Date.self, forKey: .updatedAt)) ?? createdAt
        reviewDate = try container.decodeIfPresent(Date.self, forKey: .reviewDate)
        reviewSnoozedUntil = try container.decodeIfPresent(Date.self, forKey: .reviewSnoozedUntil)
        resolvedAt = try container.decodeIfPresent(Date.self, forKey: .resolvedAt)
    }

    var isNonResolved: Bool { status != .resolved }

    var explicitExerciseCount: Int {
        max(excludedExerciseIDs.count, excludedExerciseNames.count)
    }

    var canSave: Bool {
        if region == .other {
            return explicitExerciseCount >= 1
        }
        return true
    }

    static func normalizedPatterns(_ patterns: [MovementPattern]) -> [MovementPattern] {
        var seen = Set<String>()
        var unique: [MovementPattern] = []
        for pattern in patterns {
            if seen.insert(pattern.rawValue).inserted {
                unique.append(pattern)
            }
        }
        return unique.sorted { $0.rawValue < $1.rawValue }
    }

    static func normalizedIDs(_ ids: [UUID], cap: Int?) -> [UUID] {
        var seen = Set<UUID>()
        var unique: [UUID] = []
        for id in ids where seen.insert(id).inserted {
            unique.append(id)
        }
        if let cap {
            return Array(unique.prefix(cap))
        }
        return unique
    }

    static func normalizedNames(_ names: [String], cap: Int) -> [String] {
        var seen = Set<String>()
        var unique: [String] = []
        for name in names {
            let normalized = LimitationExerciseMatcher.normalize(name)
            guard !normalized.isEmpty, seen.insert(normalized).inserted else { continue }
            unique.append(normalized)
        }
        return Array(unique.prefix(cap))
    }

    private enum CodingKeys: String, CodingKey {
        case id, region, side, movementPatterns, mode
        case excludedExerciseIDs, excludedExerciseNames, allowedExerciseIDs
        case note, status, createdAt, updatedAt, reviewDate, reviewSnoozedUntil, resolvedAt
    }
}

struct TrainingLimitationEnvelopeV1: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var limitations: [TrainingLimitation]
    var legacyNotesPromptDismissed: Bool

    static let empty = TrainingLimitationEnvelopeV1(
        schemaVersion: currentSchemaVersion,
        limitations: [],
        legacyNotesPromptDismissed: false
    )

    init(
        schemaVersion: Int = currentSchemaVersion,
        limitations: [TrainingLimitation],
        legacyNotesPromptDismissed: Bool
    ) {
        self.schemaVersion = schemaVersion
        self.limitations = limitations
        self.legacyNotesPromptDismissed = legacyNotesPromptDismissed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decode(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion
        let decoded = (try? container.decode([LossyTrainingLimitation].self, forKey: .limitations)) ?? []
        limitations = decoded.compactMap(\.value)
        legacyNotesPromptDismissed = (try? container.decode(Bool.self, forKey: .legacyNotesPromptDismissed)) ?? false
    }

    /// Backup import requires a real `limitations` array. Missing or mistyped
    /// values throw so restore can preserve the on-device store.
    static func decodeBackupEnvelope(from decoder: Decoder) throws -> TrainingLimitationEnvelopeV1 {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard container.contains(.limitations) else {
            throw DecodingError.keyNotFound(
                CodingKeys.limitations,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Backup trainingLimitations envelope is missing limitations."
                )
            )
        }
        let decoded = try container.decode([LossyTrainingLimitation].self, forKey: .limitations)
        return TrainingLimitationEnvelopeV1(
            schemaVersion: (try? container.decode(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion,
            limitations: try readableBackupLimitations(from: decoded, codingPath: decoder.codingPath),
            legacyNotesPromptDismissed: (try? container.decode(Bool.self, forKey: .legacyNotesPromptDismissed)) ?? false
        )
    }

    static func decodeBackupLimitationList(from decoder: Decoder) throws -> [TrainingLimitation] {
        let decoded = try [LossyTrainingLimitation](from: decoder)
        return try readableBackupLimitations(from: decoded, codingPath: decoder.codingPath)
    }

    /// A non-empty array whose records are all unreadable is hostile/corrupt, not
    /// an intentional empty backup. Mixed arrays still keep the readable rows.
    private static func readableBackupLimitations(
        from decoded: [LossyTrainingLimitation],
        codingPath: [CodingKey]
    ) throws -> [TrainingLimitation] {
        let values = decoded.compactMap(\.value)
        if !decoded.isEmpty && values.isEmpty {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: codingPath,
                    debugDescription: "Backup limitations array contained no readable records."
                )
            )
        }
        return values
    }
}

/// Skips a single corrupt limitation instead of dropping the whole saved list.
private struct LossyTrainingLimitation: Decodable {
    let value: TrainingLimitation?

    init(from decoder: Decoder) throws {
        value = try? TrainingLimitation(from: decoder)
    }
}

enum LimitationCopy {
    static let settingsRowTitle = InjuryLimitationCopy.settingsRowTitle
    static let featureTitle = InjuryLimitationCopy.featureTitle
    static let preferencesFooter =
        "Carbide uses these preferences to suggest alternatives and keep recommendations conservative. General fitness guidance — not medical advice."
    static let clinicianNotice =
        "If pain is sharp, new, or getting worse, stop and talk to a qualified clinician."
    static let matchesSavedLimitation = "Matches your saved limitation"
    static let alternativeAvoidsFlagged = "Alternative that avoids your flagged movements"
    static let modifyCapLoad = "Modify / cap load"
    static let firstSaveNoticeShownKey = "fitlog.trainingLimitations.firstSaveNoticeShown.v1"

    static func checkInPrompt(region: LimitationBodyRegion) -> String {
        checkInPrompt(region: region, side: .both)
    }

    static func checkInPrompt(region: LimitationBodyRegion, side: LimitationSide) -> String {
        "Check-in: you asked to revisit your \(displayTitle(region: region, side: side)) limitation. Keep it, pause it, or mark it resolved?"
    }

    /// UI title. `.both` stays the bare region so existing rows stay uncluttered.
    static func displayTitle(region: LimitationBodyRegion, side: LimitationSide) -> String {
        switch side {
        case .both:
            return region.displayTitle
        case .left, .right:
            return "\(side.displayTitle) \(region.displayTitle)"
        }
    }

    /// Compact coach-prompt label, e.g. `"Left shoulder"` / `"Right knee"`.
    static func promptTitle(region: LimitationBodyRegion, side: LimitationSide) -> String {
        switch side {
        case .both:
            return region.displayTitle
        case .left, .right:
            return "\(side.displayTitle) \(region.displayTitle.lowercased())"
        }
    }

    /// Pairs each matched limitation's region with its own side so a left-only
    /// knee plus a both-side shoulder never becomes "Left Knee, Shoulder".
    static func joinedFlaggedTitles(from limitations: [TrainingLimitation]) -> String {
        var seen = Set<String>()
        var titles: [String] = []
        for limitation in limitations {
            let title = displayTitle(region: limitation.region, side: limitation.side)
            if seen.insert(title).inserted {
                titles.append(title)
            }
        }
        return titles.joined(separator: ", ")
    }

    static func joinedFlaggedTitles(
        regions: [LimitationBodyRegion],
        sides: [LimitationSide]
    ) -> String {
        if regions.count == sides.count, !regions.isEmpty {
            return joinedFlaggedTitles(
                from: zip(regions, sides).map { region, side in
                    TrainingLimitation(region: region, side: side, mode: .modifyCapLoad)
                }
            )
        }
        if sides.contains(.both) || Set(sides.filter { $0 != .both }).count != 1 {
            return joinedRegionTitles(regions)
        }
        if let side = sides.first(where: { $0 != .both }), regions.count == 1, let region = regions.first {
            return displayTitle(region: region, side: side)
        }
        return joinedRegionTitles(regions)
    }

    static func flagsLibraryCount(_ count: Int) -> String {
        "Flags \(count) exercises in your library"
    }

    static let previewSectionTitle = "Affected exercises"
    static let previewEmptyLibrary = "No exercises in your library to preview."
    static let previewNoMatches = "No library exercises match this selection."
    static let previewNoActiveLimitations = "No active limitations to preview."
    static let previewOtherNeedsExercises = "Choose specific exercises to preview an Other limitation."
    static let previewRegionHint = "Selects a body area to preview matching exercises"
    static let previewSideHint = "Selects Left, Right, or Both for the live preview"
    static let previewModeHint = "Selects Avoid or Modify / cap load for the live preview"
    static let addLimitation = "Add limitation"
    static let manageLimitations = "Manage limitations"

    static func joinedRegionTitles(_ regions: [LimitationBodyRegion]) -> String {
        regions.map(\.displayTitle).joined(separator: ", ")
    }
}

struct LimitationBadgeModel: Equatable, Sendable {
    var mode: LimitationMode
    var regions: [LimitationBodyRegion]
    var label: String
    var accessibilityLabel: String

    static func avoid(
        regions: [LimitationBodyRegion],
        sides: [LimitationSide] = [],
        matching limitations: [TrainingLimitation] = []
    ) -> LimitationBadgeModel {
        let titles = limitations.isEmpty
            ? LimitationCopy.joinedFlaggedTitles(regions: regions, sides: sides)
            : LimitationCopy.joinedFlaggedTitles(from: limitations)
        let regionWord = regions.count == 1 ? "limitation" : "limitations"
        return LimitationBadgeModel(
            mode: .avoid,
            regions: regions,
            label: "Avoid (\(titles))",
            accessibilityLabel: "Flagged to avoid, \(titles) \(regionWord)"
        )
    }

    static func modify(
        regions: [LimitationBodyRegion],
        sides: [LimitationSide] = [],
        matching limitations: [TrainingLimitation] = []
    ) -> LimitationBadgeModel {
        let titles = limitations.isEmpty
            ? LimitationCopy.joinedFlaggedTitles(regions: regions, sides: sides)
            : LimitationCopy.joinedFlaggedTitles(from: limitations)
        let regionWord = regions.count == 1 ? "limitation" : "limitations"
        return LimitationBadgeModel(
            mode: .modifyCapLoad,
            regions: regions,
            label: LimitationCopy.modifyCapLoad,
            accessibilityLabel: "Modify / cap load, \(titles) \(regionWord)"
        )
    }
}
