//
//  RampInModels.swift
//  FitLog
//
//  Standalone Ramp-in training mode. UserDefaults JSON only — not SwiftData —
//  so Schema V6 stays unchanged.
//

import Foundation

enum RampInSessionCount: Int, Codable, CaseIterable, Sendable, Identifiable {
    case three = 3
    case six = 6

    var id: Int { rawValue }

    var displayTitle: String {
        switch self {
        case .three:
            return RampInCopy.threeSessions
        case .six:
            return RampInCopy.sixSessions
        }
    }

    static let `default`: RampInSessionCount = .three

    static func clamped(_ value: Int) -> RampInSessionCount {
        RampInSessionCount(rawValue: value) ?? .default
    }
}

enum RampInCopy {
    static let featureTitle = "Ramp-in"
    static let subtitle =
        "Lighter loads and fewer sets for your first 3–6 sessions to manage soreness — for new lifters, new programs, or coming back from time off."
    static let threeSessions = "3 sessions"
    static let sixSessions = "6 sessions"
    static let turnOn = "Turn on Ramp-in"
    static let turnOff = "Turn off"
    static let sessionCountTitle = "Ramp length"
    static let recommendOnlyHint =
        "Recommend-only. Suggested loads stay around 80–85% with an RPE 6–7 cap. Logged sets stay as you entered them."
    static let disclaimer = "General fitness guidance — not medical advice."
    static let offerTitle = "Ramp-in"
    static let offerBody =
        "It's been a couple of weeks since your last session. Ramp-in can suggest lighter loads and fewer sets for your first few workouts."
    static let offerEnable = "Turn on Ramp-in"
    static let offerDismiss = "Not now"
    static var builderToggleTitle: String { ProgramBuilderCopy.rampInToggleTitle() }
    static let builderToggleHint =
        "Optional. First 3–6 sessions use fewer working sets and easier effort targets. Saved program volume stays intact."
    static let whyPrefix = "Ramp-in"
    static let setsHint = "Optional: 1–2 fewer working sets while Ramp-in is on."
    static let loadHint = "Suggested load around 80–85% of your usual working weight."
    static let effortHint = "Keep effort at RPE 6–7."

    static func progressLine(completedSessions: Int, plannedSessions: Int) -> String {
        let planned = max(1, plannedSessions)
        let completed = min(max(0, completedSessions), planned)
        let current = min(completed + 1, planned)
        let remaining = max(0, planned - completed)
        let leftWord = remaining == 1 ? "session" : "sessions"
        return "Session \(current) of \(planned) · \(remaining) \(leftWord) left"
    }

    static func remainingLine(remainingSessions: Int) -> String {
        let remaining = max(0, remainingSessions)
        let word = remaining == 1 ? "session" : "sessions"
        return "\(remaining) \(word) left"
    }

    static func headline() -> String {
        "Ramp-in — about 80–85% load, RPE 6–7."
    }

    static func whyLine(remainingSessions: Int) -> String {
        "\(whyPrefix) · \(remainingLine(remainingSessions: remainingSessions))"
    }

    static func athleteStatusActive(progressLine: String) -> String {
        "Ramp-in is on. \(progressLine)"
    }

    static let athleteStatusOff = "Ramp-in is off."
}

struct RampInEnvelopeV1: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var isEnabled: Bool
    var sessionCount: RampInSessionCount
    var completedSessions: Int
    var countedSessionIDs: [UUID]
    var startedAt: Date?
    var completedAt: Date?
    var dismissedInactivityGapKey: String?

    static let empty = RampInEnvelopeV1(
        schemaVersion: currentSchemaVersion,
        isEnabled: false,
        sessionCount: .default,
        completedSessions: 0,
        countedSessionIDs: [],
        startedAt: nil,
        completedAt: nil,
        dismissedInactivityGapKey: nil
    )

    var remainingSessions: Int {
        max(0, sessionCount.rawValue - completedSessions)
    }

    var isActive: Bool {
        isEnabled && remainingSessions > 0 && completedAt == nil
    }

    init(
        schemaVersion: Int = currentSchemaVersion,
        isEnabled: Bool,
        sessionCount: RampInSessionCount,
        completedSessions: Int,
        countedSessionIDs: [UUID],
        startedAt: Date?,
        completedAt: Date?,
        dismissedInactivityGapKey: String?
    ) {
        self.schemaVersion = schemaVersion
        self.isEnabled = isEnabled
        self.sessionCount = sessionCount
        self.completedSessions = max(0, completedSessions)
        self.countedSessionIDs = countedSessionIDs
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.dismissedInactivityGapKey = dismissedInactivityGapKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decode(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion
        isEnabled = (try? container.decode(Bool.self, forKey: .isEnabled)) ?? false
        let rawCount = (try? container.decode(Int.self, forKey: .sessionCount)) ?? RampInSessionCount.default.rawValue
        sessionCount = RampInSessionCount.clamped(rawCount)
        completedSessions = max(0, (try? container.decode(Int.self, forKey: .completedSessions)) ?? 0)
        countedSessionIDs = (try? container.decode([UUID].self, forKey: .countedSessionIDs)) ?? []
        startedAt = try? container.decodeIfPresent(Date.self, forKey: .startedAt)
        completedAt = try? container.decodeIfPresent(Date.self, forKey: .completedAt)
        dismissedInactivityGapKey = try? container.decodeIfPresent(String.self, forKey: .dismissedInactivityGapKey)
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, isEnabled, sessionCount, completedSessions
        case countedSessionIDs, startedAt, completedAt, dismissedInactivityGapKey
    }
}

struct RampInNotice: Equatable, Sendable {
    var headline: String
    var whyLine: String
    var detail: String
    var accessibilityLabel: String
}
