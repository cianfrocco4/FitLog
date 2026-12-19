//
//  CoachSnapshot.swift
//  FitLog
//
//  Compact v1.3 Coach action-card grounding: catalog UUIDs, session loads, mesocycle days.
//

import Foundation

struct CoachSnapshotExerciseRef: Equatable, Sendable {
    var exerciseId: UUID
    var name: String

    init(exerciseId: UUID, name: String) {
        self.exerciseId = exerciseId
        self.name = name
    }
}

struct CoachSnapshotSessionLoad: Equatable, Sendable {
    var exerciseId: UUID
    var name: String
    var workingWeightLb: Double?
    var workingSets: Int
    var reps: Int?
    var targetReps: String
    var recommendedSets: Int

    init(
        exerciseId: UUID,
        name: String,
        workingWeightLb: Double? = nil,
        workingSets: Int,
        reps: Int? = nil,
        targetReps: String,
        recommendedSets: Int
    ) {
        self.exerciseId = exerciseId
        self.name = name
        self.workingWeightLb = workingWeightLb
        self.workingSets = workingSets
        self.reps = reps
        self.targetReps = targetReps
        self.recommendedSets = recommendedSets
    }
}

struct CoachSnapshotMesocycleDay: Equatable, Sendable {
    var dayIndex: Int
    var dayKey: String
    var focusLabel: String
    var isRestDay: Bool
    var exerciseIds: [UUID]
    var setsCount: Int

    init(
        dayIndex: Int,
        dayKey: String,
        focusLabel: String,
        isRestDay: Bool,
        exerciseIds: [UUID] = [],
        setsCount: Int = 0
    ) {
        self.dayIndex = dayIndex
        self.dayKey = dayKey
        self.focusLabel = focusLabel
        self.isRestDay = isRestDay
        self.exerciseIds = exerciseIds
        self.setsCount = setsCount
    }
}

/// Grounding payload serialized into the live Coach snapshot volatile tail.
struct CoachSnapshotGrounding: Equatable, Sendable {
    var catalog: [CoachSnapshotExerciseRef]
    var swapCandidates: [CoachSnapshotExerciseRef]
    var todayExerciseIds: [UUID]
    var activeSessionLoads: [CoachSnapshotSessionLoad]?
    var mesocycleDays: [CoachSnapshotMesocycleDay]?

    init(
        catalog: [CoachSnapshotExerciseRef] = [],
        swapCandidates: [CoachSnapshotExerciseRef] = [],
        todayExerciseIds: [UUID] = [],
        activeSessionLoads: [CoachSnapshotSessionLoad]? = nil,
        mesocycleDays: [CoachSnapshotMesocycleDay]? = nil
    ) {
        self.catalog = catalog
        self.swapCandidates = swapCandidates
        self.todayExerciseIds = todayExerciseIds
        self.activeSessionLoads = activeSessionLoads
        self.mesocycleDays = mesocycleDays
    }

    var isEmpty: Bool {
        catalog.isEmpty
            && swapCandidates.isEmpty
            && todayExerciseIds.isEmpty
            && activeSessionLoads == nil
            && mesocycleDays == nil
    }
}

enum CoachSnapshotPOSIX {
    static let locale = Locale(identifier: "en_US_POSIX")

    static func gregorianCalendar(timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        return calendar
    }

    /// Strict `yyyy-MM-dd` using Gregorian calendar + `en_US_POSIX`.
    static func isoDayKey(for date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar(timeZone: timeZone)
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func formatPounds(_ value: Double) -> String {
        CoachActionPOSIX.formatDecimal(value)
    }
}

enum CoachSnapshotGroundingCodec {
    static let sectionHeader = "## Action grounding"

    static func serialize(_ grounding: CoachSnapshotGrounding, maxCharacters: Int) -> String {
        guard !grounding.isEmpty else { return "" }

        var catalog = grounding.catalog
        var swaps = grounding.swapCandidates
        var sessionLoads = grounding.activeSessionLoads
        var mesoDays = grounding.mesocycleDays
        var todayIds = grounding.todayExerciseIds

        func render() -> String {
            var lines: [String] = [sectionHeader]
            if !catalog.isEmpty {
                lines.append("Ex: " + catalog.map(renderRef).joined(separator: "; "))
            }
            if !swaps.isEmpty {
                lines.append("Swap: " + swaps.map(renderRef).joined(separator: "; "))
            }
            if !todayIds.isEmpty {
                lines.append("Today: " + todayIds.map(\.uuidString).joined(separator: ","))
            }
            if let sessionLoads {
                for load in sessionLoads {
                    lines.append(renderSession(load))
                }
            }
            if let mesoDays {
                for day in mesoDays {
                    lines.append(renderMeso(day))
                }
            }
            return lines.joined(separator: "\n")
        }

        var text = render()
        if text.count <= maxCharacters { return text }

        swaps = []
        text = render()
        if text.count <= maxCharacters { return text }

        let requiredIds = requiredCatalogIds(
            sessionLoads: sessionLoads,
            todayIds: todayIds,
            mesoDays: mesoDays
        )
        catalog = catalog.filter { requiredIds.contains($0.exerciseId) }
        text = render()
        if text.count <= maxCharacters { return text }

        if var days = mesoDays {
            days = days.map { day in
                var trimmed = day
                trimmed.exerciseIds = Array(day.exerciseIds.prefix(2))
                return trimmed
            }
            mesoDays = days
            text = render()
            if text.count <= maxCharacters { return text }

            mesoDays = days.map { day in
                var trimmed = day
                trimmed.exerciseIds = []
                return trimmed
            }
            text = render()
            if text.count <= maxCharacters { return text }
        }

        if let loads = sessionLoads, loads.count > 8 {
            sessionLoads = Array(loads.prefix(8))
            text = render()
            if text.count <= maxCharacters { return text }
        }

        todayIds = Array(todayIds.prefix(8))
        catalog = Array(catalog.prefix(8))
        text = render()
        if text.count <= maxCharacters { return text }

        // Session loads and mesocycle dayKeys stay even if the cap is tight.
        return render()
    }

    static func parse(_ text: String) -> CoachSnapshotGrounding? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let start = lines.firstIndex(of: sectionHeader) else { return nil }

        var catalog: [CoachSnapshotExerciseRef] = []
        var swaps: [CoachSnapshotExerciseRef] = []
        var todayIds: [UUID] = []
        var sessionLoads: [CoachSnapshotSessionLoad] = []
        var mesoDays: [CoachSnapshotMesocycleDay] = []
        var sawSession = false
        var sawMeso = false

        for line in lines[(start + 1)...] {
            if line.hasPrefix("## ") { break }
            if line.hasPrefix("Ex: ") {
                catalog = parseRefs(String(line.dropFirst(4)))
            } else if line.hasPrefix("Swap: ") {
                swaps = parseRefs(String(line.dropFirst(6)))
            } else if line.hasPrefix("Today: ") {
                todayIds = parseUUIDList(String(line.dropFirst(7)))
            } else if line.hasPrefix("Sess: ") {
                sawSession = true
                if let load = parseSession(String(line.dropFirst(6))) {
                    sessionLoads.append(load)
                }
            } else if line.hasPrefix("Meso: ") {
                sawMeso = true
                if let day = parseMeso(String(line.dropFirst(6))) {
                    mesoDays.append(day)
                }
            }
        }

        return CoachSnapshotGrounding(
            catalog: catalog,
            swapCandidates: swaps,
            todayExerciseIds: todayIds,
            activeSessionLoads: sawSession ? sessionLoads : nil,
            mesocycleDays: sawMeso ? mesoDays : nil
        )
    }

    // MARK: - Render

    private static func renderRef(_ ref: CoachSnapshotExerciseRef) -> String {
        "\(ref.exerciseId.uuidString)|\(sanitize(ref.name))"
    }

    private static func renderSession(_ load: CoachSnapshotSessionLoad) -> String {
        let weight = load.workingWeightLb.map { CoachSnapshotPOSIX.formatPounds($0) } ?? "-"
        let reps = load.reps.map(String.init) ?? "-"
        return "Sess: \(load.exerciseId.uuidString)|w=\(weight)|n=\(load.workingSets)|r=\(reps)|t=\(sanitize(load.targetReps))|s=\(load.recommendedSets)"
    }

    private static func renderMeso(_ day: CoachSnapshotMesocycleDay) -> String {
        let ids = day.exerciseIds.map(\.uuidString).joined(separator: ",")
        let rest = day.isRestDay ? "1" : "0"
        return "Meso: \(day.dayIndex)|\(day.dayKey)|\(sanitize(day.focusLabel))|rest=\(rest)|n=\(day.setsCount)|x=\(ids)"
    }

    private static func sanitize(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "|", with: "/")
            .replacingOccurrences(of: ";", with: ",")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func requiredCatalogIds(
        sessionLoads: [CoachSnapshotSessionLoad]?,
        todayIds: [UUID],
        mesoDays: [CoachSnapshotMesocycleDay]?
    ) -> Set<UUID> {
        var ids = Set(todayIds)
        if let sessionLoads {
            ids.formUnion(sessionLoads.map(\.exerciseId))
        }
        if let mesoDays {
            for day in mesoDays {
                ids.formUnion(day.exerciseIds)
            }
        }
        return ids
    }

    // MARK: - Parse

    private static func parseRefs(_ raw: String) -> [CoachSnapshotExerciseRef] {
        raw.split(separator: ";").compactMap { part in
            let token = part.trimmingCharacters(in: .whitespacesAndNewlines)
            let pieces = token.split(separator: "|", maxSplits: 1).map(String.init)
            guard pieces.count == 2, let id = UUID(uuidString: pieces[0]) else { return nil }
            return CoachSnapshotExerciseRef(exerciseId: id, name: pieces[1])
        }
    }

    private static func parseUUIDList(_ raw: String) -> [UUID] {
        raw.split(separator: ",").compactMap { UUID(uuidString: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    private static func parseSession(_ raw: String) -> CoachSnapshotSessionLoad? {
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 6, let id = UUID(uuidString: parts[0]) else { return nil }
        let weight = fieldValue(parts[1], key: "w").flatMap { $0 == "-" ? nil : Double($0) }
        let sets = fieldValue(parts[2], key: "n").flatMap(Int.init) ?? 0
        let reps = fieldValue(parts[3], key: "r").flatMap { $0 == "-" ? nil : Int($0) }
        let target = fieldValue(parts[4], key: "t") ?? "8-12"
        let recommended = fieldValue(parts[5], key: "s").flatMap(Int.init) ?? 3
        return CoachSnapshotSessionLoad(
            exerciseId: id,
            name: "",
            workingWeightLb: weight,
            workingSets: sets,
            reps: reps,
            targetReps: target,
            recommendedSets: recommended
        )
    }

    private static func parseMeso(_ raw: String) -> CoachSnapshotMesocycleDay? {
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 6,
              let dayIndex = Int(parts[0]),
              (0...6).contains(dayIndex)
        else { return nil }
        let dayKey = parts[1]
        guard CoachActionPOSIX.isValidISODayKey(dayKey) else { return nil }
        let rest = fieldValue(parts[3], key: "rest") == "1"
        let sets = fieldValue(parts[4], key: "n").flatMap(Int.init) ?? 0
        let ids = parseUUIDList(fieldValue(parts[5], key: "x") ?? "")
        return CoachSnapshotMesocycleDay(
            dayIndex: dayIndex,
            dayKey: dayKey,
            focusLabel: parts[2],
            isRestDay: rest,
            exerciseIds: ids,
            setsCount: sets
        )
    }

    private static func fieldValue(_ raw: String, key: String) -> String? {
        let prefix = key + "="
        guard raw.hasPrefix(prefix) else { return nil }
        return String(raw.dropFirst(prefix.count))
    }
}
