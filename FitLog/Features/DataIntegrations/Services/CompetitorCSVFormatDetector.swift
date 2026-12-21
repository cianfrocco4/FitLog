//
//  CompetitorCSVFormatDetector.swift
//  FitLog
//
//  Auto-detects Fitbod, JEFIT, and Boostcamp CSVs from headers and section markers.
//  Strong / Hevy / FitLog detection stays in DataTransferService and is consulted
//  after competitor markers so existing files keep their current path.
//

import Foundation

enum CompetitorCSVFormatDetector {
    static func inspect(in data: Data) -> CSVSourceDetection {
        guard let text = utf8Text(from: data) else {
            return CSVSourceDetection(source: nil, candidates: [], needsWeightUnitChoice: false)
        }
        return inspect(text: text)
    }

    static func inspect(text: String) -> CSVSourceDetection {
        var candidates: [CSVWorkoutLogSource] = []
        if isJEFITSectioned(text) {
            candidates.append(.jefit)
        }

        let document = RFC4180CSVReader.read(text)
        let header = document.records.first?.fields ?? []
        let names = Set(header.map(RFC4180CSVReader.normalizeHeader))

        if isFitbod(names) { candidates.append(.fitbod) }
        if isJEFITFlat(names), !candidates.contains(.jefit) { candidates.append(.jefit) }
        if isBoostcamp(names) { candidates.append(.boostcamp) }

        // Preserve Strong / Hevy / FitLog as candidates when their headers also match,
        // so an overlapping Boostcamp/Strong file can be resolved in the UI.
        if isHevy(names) { candidates.append(.hevy) }
        if isStrong(names) { candidates.append(.strong) }
        if isFitLog(names) { candidates.append(.fitlog) }

        let unique = uniqued(candidates)
        let preferred = preferredSource(from: unique, names: names, text: text)
        let needsUnit = preferred == .jefit && !jefitFileDeclaresUnit(text: text, names: names)
        return CSVSourceDetection(
            source: preferred,
            candidates: unique,
            needsWeightUnitChoice: needsUnit
        )
    }

    static func detectCompetitor(in data: Data) -> CSVWorkoutLogSource? {
        let detection = inspect(in: data)
        switch detection.source {
        case .fitbod, .jefit, .boostcamp:
            return detection.source
        case .fitlog, .hevy, .strong, nil:
            return nil
        }
    }

    // MARK: - Markers

    static func isJEFITSectioned(_ text: String) -> Bool {
        let upper = text.uppercased()
        return upper.contains("### WORKOUT SESSIONS ###")
            || upper.contains("### EXERCISE LOGS ###")
    }

    static func isFitbod(_ names: Set<String>) -> Bool {
        // FitLog CSV also has date/exercise/reps/weight/isWarmup. Fitbod is
        // distinguished by parenthetical unit headers, multiplier, or duration(s).
        if names.contains("workout") || names.contains("type") { return false }
        let hasExercise = names.contains("exercise")
        let hasReps = names.contains("reps")
        let hasWeight = names.contains("weight(kg)")
            || names.contains("weight (kg)")
            || names.contains("weight(lbs)")
            || names.contains("weight (lbs)")
            || names.contains("weight(lb)")
            || names.contains("weight (lb)")
            || names.contains("weight")
        let fitbodMarkers = names.contains("multiplier")
            || names.contains("duration(s)")
            || names.contains("duration (s)")
            || names.contains("distance(m)")
            || names.contains("distance (m)")
            || names.contains("weight(kg)")
            || names.contains("weight (kg)")
            || names.contains("weight(lbs)")
            || names.contains("weight (lbs)")
        return names.contains("date") && hasExercise && hasReps && hasWeight && fitbodMarkers
    }

    static func isJEFITFlat(_ names: Set<String>) -> Bool {
        let hasName = names.contains("ename") || names.contains("exercise") || names.contains("exercise name")
        let hasDate = names.contains("date") || names.contains("mydate")
        let packedLogs = names.contains("logs")
        let tabular = (names.contains("weight") || names.contains("weight_kg") || names.contains("weight_lbs"))
            && names.contains("reps")
        let jefitHints = names.contains("ename")
            || names.contains("mydate")
            || packedLogs
            || names.contains("unit")
            || names.contains("weight_unit")
            || names.contains("note")
        return hasName && hasDate && (packedLogs || tabular) && jefitHints && !names.contains("workout")
    }

    static func isBoostcamp(_ names: Set<String>) -> Bool {
        let hasExercise = names.contains("exercise") || names.contains("exercise name")
        let hasReps = names.contains("reps")
        let hasWeight = names.contains("weight")
            || names.contains("weight (kg)")
            || names.contains("weight (lbs)")
            || names.contains("weight(kg)")
            || names.contains("weight(lbs)")
        let hasDate = names.contains("date") || names.contains("workout date")
        guard hasExercise, hasReps, hasWeight, hasDate else { return false }

        if names.contains("program") || names.contains("workout date") || names.contains("rir") {
            return true
        }
        // Chrome-extension flatten: workout,date,week,day,exercise,set,weight,unit,reps
        if names.contains("week"), names.contains("day"), names.contains("unit"), names.contains("exercise") {
            return true
        }
        // Distinct from Strong: Boostcamp uses `Set` rather than `Set Order`, and
        // usually carries `Weight Unit` / `Unit` without Strong's Duration column.
        let boostcampSet = names.contains("set") && !names.contains("set order")
        let hasUnit = names.contains("weight unit") || names.contains("unit")
        let strongDuration = names.contains("duration")
            || names.contains("duration (sec)")
            || names.contains("duration (seconds)")
        if boostcampSet, hasUnit, !strongDuration {
            return true
        }
        if names.contains("workout name") || names.contains("program") {
            if hasUnit, !strongDuration, names.contains("exercise name") || names.contains("exercise") {
                return names.contains("notes") || names.contains("rpe") || names.contains("rir")
            }
        }
        return false
    }

    static func isHevy(_ names: Set<String>) -> Bool {
        let hevyWeight = names.contains("weight_kg") || names.contains("weight_lbs")
        return names.contains("title")
            && names.contains("start_time")
            && names.contains("exercise_title")
            && hevyWeight
            && names.contains("reps")
    }

    static func isStrong(_ names: Set<String>) -> Bool {
        let strongWeight = names.contains("weight")
            || names.contains("weight (kg)")
            || names.contains("weight (lbs)")
            || names.contains("weight (lb)")
        return names.contains("workout name")
            && names.contains("exercise name")
            && names.contains("set order")
            && names.contains("date")
            && strongWeight
            && names.contains("reps")
    }

    static func isFitLog(_ names: Set<String>) -> Bool {
        names.contains("date")
            && names.contains("workout")
            && names.contains("exercise")
            && names.contains("weight")
            && names.contains("reps")
    }

    // MARK: - Preference

    private static func preferredSource(
        from candidates: [CSVWorkoutLogSource],
        names: Set<String>,
        text: String
    ) -> CSVWorkoutLogSource? {
        if candidates.contains(.jefit), isJEFITSectioned(text) || names.contains("ename") || names.contains("logs") {
            return .jefit
        }
        if candidates.contains(.fitbod) { return .fitbod }
        if candidates.contains(.boostcamp), !candidates.contains(.strong) { return .boostcamp }
        if candidates.contains(.hevy) { return .hevy }
        if candidates.contains(.strong) { return .strong }
        if candidates.contains(.boostcamp) { return .boostcamp }
        if candidates.contains(.jefit) { return .jefit }
        if candidates.contains(.fitlog) { return .fitlog }
        return candidates.first
    }

    private static func jefitFileDeclaresUnit(text: String, names: Set<String>) -> Bool {
        if names.contains("unit") || names.contains("weight_unit") || names.contains("weight unit") {
            return true
        }
        let upper = text.lowercased()
        return upper.contains("weight_unit") || upper.contains("weight unit")
    }

    private static func uniqued(_ sources: [CSVWorkoutLogSource]) -> [CSVWorkoutLogSource] {
        var seen = Set<CSVWorkoutLogSource>()
        var ordered: [CSVWorkoutLogSource] = []
        for source in sources where seen.insert(source).inserted {
            ordered.append(source)
        }
        return ordered
    }

    private static func utf8Text(from data: Data) -> String? {
        guard var text = String(data: data, encoding: .utf8) else { return nil }
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }
        return text
    }
}
