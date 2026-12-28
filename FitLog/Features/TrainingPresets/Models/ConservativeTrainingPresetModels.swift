//
//  ConservativeTrainingPresetModels.swift
//  FitLog
//
//  Optional non-medical training presets for pregnancy and postpartum.
//  UserDefaults JSON only — not SwiftData — so Schema V6 stays unchanged.
//

import Foundation

enum ConservativeTrainingPresetKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case off
    case pregnancyConservative = "pregnancy_conservative"
    case postpartumEaseBackIn = "postpartum_ease_back_in"

    var id: String { rawValue }

    var isActive: Bool { self != .off }

    var displayTitle: String {
        switch self {
        case .off:
            return ConservativeTrainingPresetCopy.offTitle
        case .pregnancyConservative:
            return ConservativeTrainingPresetCopy.pregnancyTitle
        case .postpartumEaseBackIn:
            return ConservativeTrainingPresetCopy.postpartumTitle
        }
    }

    var helperText: String {
        switch self {
        case .off:
            return ConservativeTrainingPresetCopy.offHelper
        case .pregnancyConservative:
            return ConservativeTrainingPresetCopy.pregnancyHelper
        case .postpartumEaseBackIn:
            return ConservativeTrainingPresetCopy.postpartumHelper
        }
    }

    /// Conservative load scale applied to suggested working weight while active.
    var loadMultiplier: Double {
        switch self {
        case .off:
            return 1.0
        case .pregnancyConservative:
            return 0.85
        case .postpartumEaseBackIn:
            return 0.90
        }
    }

    /// Suggested effort ceiling. Stored as RPE; RIR display still uses `10 − RPE`.
    var rpeCap: Double {
        switch self {
        case .off:
            return 10.0
        case .pregnancyConservative, .postpartumEaseBackIn:
            return 7.0
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = ConservativeTrainingPresetKind(rawValue: raw) ?? .off
    }
}

enum ConservativeTrainingPresetCopy {
    static let featureTitle = "Training presets"
    static let moreRowTitle = "Training presets"
    static let moreRowHint = "Opens optional conservative training presets"
    static let sectionTitle = "Optional conservative presets"
    static let offTitle = "Off / None"
    static let pregnancyTitle = "Pregnancy — Conservative"
    static let postpartumTitle = "Postpartum — Ease Back In"
    static let offHelper = "Standard targets, progression, and swap ranking."
    static let pregnancyHelper =
        "Lighter suggested loads, lower effort targets, gentler progression, and gentler swap suggestions."
    static let postpartumHelper =
        "Ease-back suggested loads, lower effort targets, gentler progression, and gentler swap suggestions."
    static let setupIntro =
        "Optional and reversible. Turning a preset off restores your usual targets and swap ranking."
    static let disclaimer =
        "General fitness guidance only — not medical advice. Consult your clinician before starting or changing exercise during pregnancy or postpartum."
    static let flaggedCue = "Preset suggests a gentler alternative"
    static let swapBanner = "This preset flags the current movement and suggests a gentler catalog alternative."
    static let flaggedSection = "Flagged by this preset"
    static let suggestedAlternative = "Gentler alternative for this preset"
    static let managePresets = "Manage training presets"
    static let athleteStatusOff = "Training presets are off."
    static let whyPrefix = "Conservative preset"

    static func whyLine(kind: ConservativeTrainingPresetKind) -> String {
        "\(whyPrefix): \(kind.displayTitle)"
    }

    static func headline(kind: ConservativeTrainingPresetKind) -> String {
        "\(kind.displayTitle) — lighter load, RPE 7 or lower."
    }

    static func athleteStatusActive(_ kind: ConservativeTrainingPresetKind) -> String {
        "\(kind.displayTitle) is on. Targets stay conservative until you turn it off."
    }

    static var allCopy: [String] {
        [
            featureTitle, moreRowTitle, moreRowHint, sectionTitle,
            offTitle, pregnancyTitle, postpartumTitle,
            offHelper, pregnancyHelper, postpartumHelper, setupIntro, disclaimer,
            flaggedCue, swapBanner, flaggedSection, suggestedAlternative, managePresets,
            athleteStatusOff, whyPrefix,
            whyLine(kind: .pregnancyConservative),
            whyLine(kind: .postpartumEaseBackIn),
            headline(kind: .pregnancyConservative),
            headline(kind: .postpartumEaseBackIn),
            athleteStatusActive(.pregnancyConservative),
            athleteStatusActive(.postpartumEaseBackIn)
        ]
    }
}

struct ConservativeTrainingPresetEnvelopeV1: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var kind: ConservativeTrainingPresetKind
    var activatedAt: Date?

    static let empty = ConservativeTrainingPresetEnvelopeV1(
        schemaVersion: currentSchemaVersion,
        kind: .off,
        activatedAt: nil
    )

    init(
        schemaVersion: Int = currentSchemaVersion,
        kind: ConservativeTrainingPresetKind,
        activatedAt: Date?
    ) {
        self.schemaVersion = schemaVersion
        self.kind = kind
        self.activatedAt = activatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decode(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion
        kind = (try? container.decode(ConservativeTrainingPresetKind.self, forKey: .kind)) ?? .off
        activatedAt = try? container.decodeIfPresent(Date.self, forKey: .activatedAt)
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, kind, activatedAt
    }
}

enum ConservativeTrainingPresetFlag: String, Equatable, Sendable {
    case supineFlatPress
    case highImpactPlyometric
    case maximalBraceLift
    case loadedCrunch
}

struct ConservativeTrainingPresetNotice: Equatable, Sendable {
    var headline: String
    var detail: String
    var suggestedAlternativeName: String?
    var accessibilityLabel: String
}

struct ConservativeTrainingPresetContrast: Equatable, Sendable {
    static let minimumContrastRatio = 4.5
    static let badgeForegroundToken = "primaryText"
    static let disclaimerForegroundToken = "secondaryText"
    static let cueForegroundToken = "caution"
}
