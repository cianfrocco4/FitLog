//
//  InjuryLimitationModels.swift
//  FitLog
//
//  Compact injury & limitation profile records. Persisted through the existing
//  UserDefaults training-limitations envelope so Schema V6 stays untouched.
//

import Foundation

enum InjuryLimitationRegion: String, Codable, CaseIterable, Sendable, Identifiable {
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
        case .wrist: return "Wrist"
        case .upperBack: return "Upper back"
        case .lowerBack: return "Lower back"
        case .hip: return "Hip"
        case .knee: return "Knee"
        case .ankle: return "Ankle"
        case .other: return "Other"
        }
    }

    var limitationRegion: LimitationBodyRegion {
        switch self {
        case .neck: return .neck
        case .shoulder: return .shoulder
        case .elbow: return .elbow
        case .wrist: return .wrist
        case .upperBack: return .upperBack
        case .lowerBack: return .lowerBack
        case .hip: return .hip
        case .knee: return .knee
        case .ankle: return .ankle
        case .other: return .other
        }
    }

    init(_ region: LimitationBodyRegion) {
        switch region {
        case .neck: self = .neck
        case .shoulder: self = .shoulder
        case .elbow: self = .elbow
        case .wrist: self = .wrist
        case .upperBack: self = .upperBack
        case .lowerBack: self = .lowerBack
        case .hip: self = .hip
        case .knee: self = .knee
        case .ankle: self = .ankle
        case .other: self = .other
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = InjuryLimitationRegion(rawValue: raw) ?? .other
    }
}

enum InjuryLimitationSeverity: String, Codable, CaseIterable, Sendable {
    case avoid
    case modifyLighten = "modify_lighten"

    var displayTitle: String {
        switch self {
        case .avoid: return "Avoid"
        case .modifyLighten: return "Modify / Lighten"
        }
    }

    var limitationMode: LimitationMode {
        switch self {
        case .avoid: return .avoid
        case .modifyLighten: return .modifyCapLoad
        }
    }

    init(_ mode: LimitationMode) {
        switch mode {
        case .avoid: self = .avoid
        case .modifyCapLoad: self = .modifyLighten
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        if raw == "modifyCapLoad" || raw == "modify" {
            self = .modifyLighten
            return
        }
        self = InjuryLimitationSeverity(rawValue: raw) ?? .modifyLighten
    }
}

struct InjuryLimitation: Codable, Equatable, Sendable, Identifiable {
    static let maxNoteGraphemes = TrainingLimitation.maxNoteGraphemes

    var id: UUID
    var region: InjuryLimitationRegion
    var severity: InjuryLimitationSeverity
    var note: String?
    var isActive: Bool
    /// Preserves a resolved Training Limitations record through the compact facade.
    var isResolved: Bool
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        region: InjuryLimitationRegion,
        severity: InjuryLimitationSeverity,
        note: String? = nil,
        isActive: Bool = true,
        isResolved: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.region = region
        self.severity = severity
        self.note = LimitationNoteSanitizer.clean(note)
        self.isActive = isActive
        self.isResolved = isActive ? false : isResolved
        self.updatedAt = updatedAt
    }

    init(_ limitation: TrainingLimitation) {
        self.id = limitation.id
        self.region = InjuryLimitationRegion(limitation.region)
        self.severity = InjuryLimitationSeverity(limitation.mode)
        self.note = LimitationNoteSanitizer.clean(limitation.note)
        self.isActive = limitation.status == .active
        self.isResolved = limitation.status == .resolved
        self.updatedAt = limitation.updatedAt
    }

    func asTrainingLimitation(merging existing: TrainingLimitation? = nil) -> TrainingLimitation {
        let resolved = !isActive && (isResolved || existing?.status == .resolved)
        let status: LimitationStatus = isActive ? .active : (resolved ? .resolved : .paused)
        var next = existing ?? TrainingLimitation(
            id: id,
            region: region.limitationRegion,
            mode: severity.limitationMode,
            note: note,
            status: status,
            createdAt: updatedAt,
            updatedAt: updatedAt,
            resolvedAt: resolved ? (existing?.resolvedAt ?? updatedAt) : nil
        )
        next.id = id
        next.region = region.limitationRegion
        next.mode = severity.limitationMode
        next.note = LimitationNoteSanitizer.clean(note)
        next.status = status
        next.updatedAt = updatedAt
        if isActive {
            next.resolvedAt = nil
        } else if resolved {
            next.resolvedAt = existing?.resolvedAt ?? next.resolvedAt ?? updatedAt
        } else {
            next.resolvedAt = nil
        }
        return next
    }
}

enum InjuryLimitationCopy {
    static let settingsRowTitle = "Injuries & limitations"
    static let featureTitle = "Injuries & limitations"
    static let moreRowHint = "Opens saved injuries and training limitations"
    static let chipHint = "Opens injuries and limitations"
    static let emptyState = "No injuries or limitations saved."
    static let modifyCue = "Modify / Lighten — keep load moderate and range of motion controlled."
    static let removedAvoidPrefix = "Removed for Avoid limitation:"
    static func removedAvoidNote(exerciseName: String) -> String {
        "\(removedAvoidPrefix) \(exerciseName) conflicts with an active Avoid limitation and no similar safe substitute was available."
    }
    static let avoidCue = "This movement conflicts with an active limitation."
    static let advisoryFooter = "Advisory only. You can still start this workout."
    static let clinicianNotice = LimitationCopy.clinicianNotice
}
