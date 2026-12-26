//
//  ThirdPartyCSVImport.swift
//  FitLog
//
//  Hevy and Strong CSV → completed sessions. FitLog CSV stays on the snapshot path.
//

import Foundation

extension DataTransferService {
    /// Parses a Hevy or Strong CSV against `library` without mutating app state.
    /// Unparseable dates are skipped and counted. They are never replaced with `Date()`.
    static func importThirdPartyCSV(
        _ data: Data,
        library: [Exercise],
        strongPlainWeightUnit: WeightDisplayUnit = .pounds,
        sourceOverride: CSVWorkoutLogSource? = nil,
        mappingOverrides: [CSVExerciseMappingOverride] = [],
        remapStore: (any CSVExerciseRemapStoring)? = nil
    ) throws -> ThirdPartyCSVImportSummary {
        guard let source = sourceOverride ?? detectCSVSource(in: data), source != .fitlog else {
            throw DataTransferError.invalidCSV
        }
        switch source {
        case .fitbod, .jefit, .boostcamp:
            return try CompetitorCSVImportService.importSummary(
                data: data,
                library: library,
                defaultUnit: strongPlainWeightUnit,
                sourceOverride: source,
                mappingOverrides: mappingOverrides,
                remapStore: remapStore
            )
        case .hevy, .strong:
            break
        case .fitlog:
            throw DataTransferError.invalidCSV
        }
        let parsed = try parseHevyOrStrongRows(
            data,
            source: source,
            strongPlainWeightUnit: strongPlainWeightUnit
        )
        let summary = assembleImportedSessions(
            source: source,
            rows: parsed.rows,
            skippedRows: parsed.skippedRows,
            library: library,
            mappingOverrides: mappingOverrides,
            remapStore: remapStore
        )
        guard !summary.sessions.isEmpty else { throw DataTransferError.emptyImport }
        return summary
    }

    /// Hevy / Strong rows without assembling sessions, so preview mapping can run first.
    static func parseHevyOrStrongRows(
        _ data: Data,
        source: CSVWorkoutLogSource,
        strongPlainWeightUnit: WeightDisplayUnit
    ) throws -> (rows: [ImportedSetRow], skippedRows: Int) {
        guard source == .hevy || source == .strong else {
            throw DataTransferError.invalidCSV
        }
        guard let table = csvTable(from: data), table.rows.count > 1 else {
            throw DataTransferError.emptyImport
        }

        let header = headerMap(table.rows[0])
        var skippedRows = 0
        var parsed: [ImportedSetRow] = []
        for row in table.rows.dropFirst() {
            let result: RowParse
            switch source {
            case .hevy:
                result = parseHevyRow(row, header: header)
            case .strong:
                result = parseStrongRow(row, header: header, plainUnit: strongPlainWeightUnit)
            case .fitlog, .fitbod, .jefit, .boostcamp:
                throw DataTransferError.invalidCSV
            }
            switch result {
            case .row(let imported):
                parsed.append(imported)
            case .skip:
                skippedRows += 1
            }
        }
        return (parsed, skippedRows)
    }

    /// Identity used to group rows and to dedupe a re-import: start timestamp + workout name.
    static func importedSessionIdentity(start: Date, workoutName: String) -> String {
        let seconds = Int(start.timeIntervalSince1970.rounded())
        let name = ExerciseNameResolution.normalizationKey(workoutName)
        return "\(seconds)|\(name)"
    }

    // MARK: - Rows

    private enum RowParse {
        case row(ImportedSetRow)
        case skip
    }

    private static func parseHevyRow(_ row: [String], header: [String: Int]) -> RowParse {
        let exerciseName = column(row, header, "exercise_title")
        let dateText = column(row, header, "start_time")
        guard !exerciseName.isEmpty, let date = parseDate(dateText) else { return .skip }
        guard let reps = parseReps(column(row, header, "reps")) else { return .skip }
        guard let load = hevyWeight(row: row, header: header) else { return .skip }

        let title = column(row, header, "title")
        let workoutName = title.isEmpty ? "Imported Workout" : title
        let endTime = parseDate(column(row, header, "end_time"))
        let setType = hevySetType(column(row, header, "set_type"))
        let orderText = column(row, header, "set_index")
        return .row(
            ImportedSetRow(
                date: date,
                endTime: endTime,
                workoutName: workoutName,
                exerciseName: exerciseName,
                weight: load.pounds,
                unit: load.unit,
                reps: reps,
                setType: setType,
                rpe: parseRPE(column(row, header, "rpe")),
                setOrder: Int(orderText)
            )
        )
    }

    private static func parseStrongRow(
        _ row: [String],
        header: [String: Int],
        plainUnit: WeightDisplayUnit
    ) -> RowParse {
        let exerciseName = column(row, header, "exercise name")
        let dateText = column(row, header, "date")
        guard !exerciseName.isEmpty, let date = parseDate(dateText) else { return .skip }
        guard let reps = parseReps(column(row, header, "reps")) else { return .skip }
        guard let load = strongWeight(row: row, header: header, plainUnit: plainUnit) else { return .skip }

        let title = column(row, header, "workout name")
        let workoutName = title.isEmpty ? "Imported Workout" : title
        let order = strongSetOrder(column(row, header, "set order"))
        let endTime = strongEndTime(start: date, row: row, header: header)
        return .row(
            ImportedSetRow(
                date: date,
                endTime: endTime,
                workoutName: workoutName,
                exerciseName: exerciseName,
                weight: load.pounds,
                unit: load.unit,
                reps: reps,
                setType: order.setType,
                rpe: parseRPE(column(row, header, "rpe")),
                setOrder: order.setOrder
            )
        )
    }

    /// Strong repeats the workout start on every row. Duration, when present, is the session length.
    private static func strongEndTime(start: Date, row: [String], header: [String: Int]) -> Date? {
        let secondsHeader = header["duration (sec)"] != nil || header["duration (seconds)"] != nil
        let raw: String
        if header["duration (sec)"] != nil {
            raw = column(row, header, "duration (sec)")
        } else if header["duration (seconds)"] != nil {
            raw = column(row, header, "duration (seconds)")
        } else if header["duration"] != nil {
            raw = column(row, header, "duration")
        } else {
            return nil
        }
        guard let seconds = parseStrongDuration(raw, numericMeansSeconds: secondsHeader), seconds > 0 else {
            return nil
        }
        return start.addingTimeInterval(seconds)
    }

    private static func parseStrongDuration(_ raw: String, numericMeansSeconds: Bool) -> TimeInterval? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }
        if numericMeansSeconds {
            guard let seconds = Double(text.replacingOccurrences(of: ",", with: ".")), seconds.isFinite, seconds >= 0 else {
                return nil
            }
            return seconds
        }
        if text.contains(":") {
            let parts = text.split(separator: ":").compactMap { Double($0) }
            guard parts.count == 2 || parts.count == 3, parts.allSatisfy({ $0 >= 0 }) else { return nil }
            if parts.count == 3 {
                return parts[0] * 3600 + parts[1] * 60 + parts[2]
            }
            return parts[0] * 60 + parts[1]
        }

        var seconds: TimeInterval = 0
        var matched = false
        let pattern = #"(\d+(?:[.,]\d+)?)\s*(hours|hour|hrs|hr|h|minutes|minute|mins|min|m|seconds|second|secs|sec|s)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        regex.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let match,
                  let valueRange = Range(match.range(at: 1), in: text),
                  let unitRange = Range(match.range(at: 2), in: text),
                  let value = Double(text[valueRange].replacingOccurrences(of: ",", with: "."))
            else { return }
            matched = true
            let unit = String(text[unitRange])
            if unit.hasPrefix("h") {
                seconds += value * 3600
            } else if unit.hasPrefix("m") {
                seconds += value * 60
            } else {
                seconds += value
            }
        }
        return matched ? seconds : nil
    }

    private static func hevyWeight(row: [String], header: [String: Int]) -> (pounds: Double, unit: WeightDisplayUnit)? {
        let hasKg = header["weight_kg"] != nil
        let hasLb = header["weight_lbs"] != nil
        let kgCell = column(row, header, "weight_kg")
        let lbCell = column(row, header, "weight_lbs")
        if hasKg, !kgCell.isEmpty {
            return storedPounds(from: kgCell, unit: .kilograms)
        }
        if hasLb, !lbCell.isEmpty {
            return storedPounds(from: lbCell, unit: .pounds)
        }
        if hasKg || hasLb {
            let unit: WeightDisplayUnit = (hasKg && !hasLb) ? .kilograms : .pounds
            return (0, unit)
        }
        return nil
    }

    private static func strongWeight(
        row: [String],
        header: [String: Int],
        plainUnit: WeightDisplayUnit
    ) -> (pounds: Double, unit: WeightDisplayUnit)? {
        if header["weight (kg)"] != nil {
            return storedPounds(from: column(row, header, "weight (kg)"), unit: .kilograms)
        }
        if header["weight (lbs)"] != nil {
            return storedPounds(from: column(row, header, "weight (lbs)"), unit: .pounds)
        }
        if header["weight (lb)"] != nil {
            return storedPounds(from: column(row, header, "weight (lb)"), unit: .pounds)
        }
        if header["weight"] != nil {
            let unit = strongRowWeightUnit(row: row, header: header) ?? plainUnit
            return storedPounds(from: column(row, header, "weight"), unit: unit)
        }
        return nil
    }

    /// Older Strong exports put `kg` or `lbs` in a per-row `Weight Unit` column beside plain `Weight`.
    private static func strongRowWeightUnit(row: [String], header: [String: Int]) -> WeightDisplayUnit? {
        let raw: String
        if header["weight unit"] != nil {
            raw = column(row, header, "weight unit")
        } else if header["weight units"] != nil {
            raw = column(row, header, "weight units")
        } else if header["unit"] != nil {
            raw = column(row, header, "unit")
        } else {
            return nil
        }
        switch raw.lowercased() {
        case "kg", "kgs", "kilogram", "kilograms":
            return .kilograms
        case "lb", "lbs", "pound", "pounds":
            return .pounds
        default:
            return nil
        }
    }

    /// Blank cells are bodyweight (0). Non-numeric text returns nil so the row is skipped.
    private static func storedPounds(from cell: String, unit: WeightDisplayUnit) -> (pounds: Double, unit: WeightDisplayUnit)? {
        if cell.isEmpty { return (0, unit) }
        guard let amount = parseStrictWeight(cell) else { return nil }
        let pounds: Double
        switch unit {
        case .pounds:
            pounds = amount
        case .kilograms:
            pounds = amount * WeightStoreConversion.poundsPerKilogram
        }
        return (pounds, unit)
    }

    private static func parseStrictWeight(_ raw: String) -> Double? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        let lower = text.lowercased()
        if lower == "bw" || lower == "bodyweight" || lower == "body weight" { return 0 }
        for suffix in ["lbs", "lb", "kgs", "kg"] where lower.hasSuffix(suffix) {
            text = String(text.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value >= 0 else { return nil }
        return value
    }

    private static func parseReps(_ raw: String) -> Int? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        if let whole = Int(text), whole > 0 { return whole }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value > 0, value == value.rounded() else { return nil }
        guard value <= Double(Int.max) else { return nil }
        return Int(value)
    }

    /// RPE is kept only inside the closed 1...10 range.
    private static func parseRPE(_ raw: String) -> Double? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, (1.0...10.0).contains(value) else { return nil }
        return value
    }

    private static func hevySetType(_ raw: String) -> ExerciseSetType {
        let key = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
        switch key {
        case "warmup": return .warmup
        case "failure", "fail": return .failure
        case "dropset": return .dropSet
        default: return .working
        }
    }

    private static func strongSetOrder(_ raw: String) -> (setType: ExerciseSetType, setOrder: Int?) {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch token {
        case "W": return (.warmup, nil)
        case "F": return (.failure, nil)
        case "D": return (.dropSet, nil)
        default: return (.working, Int(token))
        }
    }

    private static func headerMap(_ header: [String]) -> [String: Int] {
        var map: [String: Int] = [:]
        for (index, raw) in header.enumerated() {
            let key = normalizeHeader(raw)
            if !key.isEmpty, map[key] == nil {
                map[key] = index
            }
        }
        return map
    }

    private static func column(_ row: [String], _ header: [String: Int], _ name: String) -> String {
        guard let index = header[name], index < row.count else { return "" }
        return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Sessions

    private struct ResolvedImportExercise {
        var exercise: Exercise
        var linkedToLibrary: Bool
    }

    /// Groups normalized rows into completed sessions and links exercise names.
    static func assembleImportedSessions(
        source: CSVWorkoutLogSource,
        rows: [ImportedSetRow],
        skippedRows: Int,
        library: [Exercise],
        mappingOverrides: [CSVExerciseMappingOverride] = [],
        remapStore: (any CSVExerciseRemapStoring)? = nil
    ) -> ThirdPartyCSVImportSummary {
        makeSummary(
            source: source,
            rows: rows,
            skippedRows: skippedRows,
            library: library,
            mappingOverrides: mappingOverrides,
            remapStore: remapStore
        )
    }

    private static func makeSummary(
        source: CSVWorkoutLogSource,
        rows: [ImportedSetRow],
        skippedRows: Int,
        library: [Exercise],
        mappingOverrides: [CSVExerciseMappingOverride] = [],
        remapStore: (any CSVExerciseRemapStoring)? = nil
    ) -> ThirdPartyCSVImportSummary {
        var resolvedByName: [String: ResolvedImportExercise] = [:]
        var linkedIDs = Set<UUID>()
        var customIDs = Set<UUID>()
        var unmatched: [String] = []
        let importedNames = CSVExerciseMappingService.uniqueImportedNames(from: rows)
        let mappingRows = CSVExerciseMappingService.classify(
            importedNames: importedNames,
            library: library,
            remapStore: remapStore,
            overrides: mappingOverrides
        )
        let decisions = CSVExerciseMappingService.decisionsByKey(from: mappingRows)
        let libraryByID = Dictionary(uniqueKeysWithValues: library.map { ($0.id, $0) })
        var libraryByName: [String: Exercise] = [:]
        for exercise in library {
            let nameKey = ExerciseNameResolution.normalizationKey(exercise.name)
            if libraryByName[nameKey] == nil {
                libraryByName[nameKey] = exercise
            }
        }
        var createdCustomByName: [String: Exercise] = [:]

        func resolveExercise(_ importedName: String) -> ResolvedImportExercise {
            let key = ExerciseNameResolution.normalizationKey(importedName)
            if let cached = resolvedByName[key] { return cached }
            let resolved: ResolvedImportExercise
            if let decision = decisions[key] {
                resolved = resolve(
                    decision: decision,
                    importedName: importedName,
                    libraryByID: libraryByID,
                    libraryByName: libraryByName,
                    createdCustomByName: &createdCustomByName
                )
            } else {
                let outcome = ImportedExerciseLinking.resolve(importedName: importedName, library: library)
                    ?? .createCustom(displayName: importedName)
                switch outcome {
                case .linked(let exercise):
                    resolved = ResolvedImportExercise(exercise: exercise, linkedToLibrary: true)
                case .createCustom(let displayName):
                    resolved = resolve(
                        decision: .createCustom(displayName: displayName),
                        importedName: importedName,
                        libraryByID: libraryByID,
                        libraryByName: libraryByName,
                        createdCustomByName: &createdCustomByName
                    )
                }
            }
            if resolved.linkedToLibrary {
                linkedIDs.insert(resolved.exercise.id)
            } else {
                customIDs.insert(resolved.exercise.id)
                unmatched.append(resolved.exercise.name)
            }
            resolvedByName[key] = resolved
            return resolved
        }

        var groupOrder: [String] = []
        var groups: [String: [ImportedSetRow]] = [:]
        for row in rows {
            let key = importedSessionIdentity(start: row.date, workoutName: row.workoutName)
            if groups[key] == nil {
                groupOrder.append(key)
            }
            groups[key, default: []].append(row)
        }

        let sessions = groupOrder.compactMap { key -> WorkoutSession? in
            guard let group = groups[key], !group.isEmpty else { return nil }
            return makeSession(from: group, resolve: resolveExercise)
        }

        let dateRange: ClosedRange<Date>? = {
            let starts = sessions.map(\.startTime)
            let ends = sessions.map { $0.endTime ?? $0.startTime }
            guard let start = starts.min(), let end = ends.max() else { return nil }
            if start <= end { return start...end }
            return start...start
        }()

        return ThirdPartyCSVImportSummary(
            source: source,
            sessions: sessions,
            linked: linkedIDs.count,
            custom: customIDs.count,
            skippedRows: skippedRows,
            unmatchedExerciseNames: unmatched,
            importedExerciseNames: importedNames,
            dateRange: dateRange
        )
    }

    private static func resolve(
        decision: CSVExerciseMappingDecision,
        importedName: String,
        libraryByID: [UUID: Exercise],
        libraryByName: [String: Exercise],
        createdCustomByName: inout [String: Exercise]
    ) -> ResolvedImportExercise {
        switch decision {
        case .link(let exerciseID, _):
            if let exercise = libraryByID[exerciseID] {
                return ResolvedImportExercise(exercise: exercise, linkedToLibrary: true)
            }
            return resolve(
                decision: .createCustom(displayName: importedName),
                importedName: importedName,
                libraryByID: libraryByID,
                libraryByName: libraryByName,
                createdCustomByName: &createdCustomByName
            )
        case .createCustom(let displayName):
            let nameKey = ExerciseNameResolution.normalizationKey(displayName)
            if let existing = libraryByName[nameKey] {
                return ResolvedImportExercise(exercise: existing, linkedToLibrary: true)
            }
            if let created = createdCustomByName[nameKey] {
                return ResolvedImportExercise(exercise: created, linkedToLibrary: false)
            }
            let exercise = Exercise(
                id: UUID(),
                name: displayName,
                description: "",
                targetedMuscles: [.other],
                isCustom: true
            )
            createdCustomByName[nameKey] = exercise
            return ResolvedImportExercise(exercise: exercise, linkedToLibrary: false)
        }
    }

    private static func makeSession(
        from rows: [ImportedSetRow],
        resolve: (String) -> ResolvedImportExercise
    ) -> WorkoutSession {
        let start = rows.map(\.date).min() ?? rows[0].date
        let explicitEnds = rows.compactMap(\.endTime)
        let end: Date
        if let latestEnd = explicitEnds.max() {
            end = max(start, latestEnd)
        } else {
            end = max(start, rows.map(\.date).max() ?? start)
        }

        var exerciseOrder: [UUID] = []
        var workoutExercises: [UUID: WorkoutExercise] = [:]
        var setsByExercise: [UUID: [(order: Int?, set: LoggedSet)]] = [:]
        var notesByExercise: [UUID: [String]] = [:]

        for row in rows {
            let resolved = resolve(row.exerciseName)
            let exerciseID = resolved.exercise.id
            if workoutExercises[exerciseID] == nil {
                exerciseOrder.append(exerciseID)
                workoutExercises[exerciseID] = WorkoutExercise(
                    id: UUID(),
                    exercise: resolved.exercise,
                    defaultRestTime: 90,
                    recommendedSets: 3,
                    recommendedReps: "8-12"
                )
            }
            let logged = LoggedSet(
                id: UUID(),
                weight: row.weight,
                reps: row.reps,
                restTime: 90,
                timestamp: row.date,
                setType: row.setType,
                rpe: row.rpe,
                cardioMetrics: row.cardioMetrics
            )
            setsByExercise[exerciseID, default: []].append((row.setOrder, logged))
            let note = row.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !note.isEmpty, !(notesByExercise[exerciseID] ?? []).contains(note) {
                notesByExercise[exerciseID, default: []].append(note)
            }
        }

        let exercises = exerciseOrder.compactMap { workoutExercises[$0] }
        let logs: [ExerciseLog] = exerciseOrder.compactMap { id in
            guard let workoutExercise = workoutExercises[id] else { return nil }
            let ordered = orderedSets(setsByExercise[id] ?? [])
            let notes = (notesByExercise[id] ?? []).joined(separator: "\n")
            return ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: ordered, notes: notes)
        }
        let workout = Workout(id: UUID(), name: rows[0].workoutName, exercises: exercises)
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: start,
            endTime: end,
            exerciseLogs: logs,
            completedExerciseIds: exercises.compactMap(\.exerciseId)
        )
    }

    /// Numeric Hevy indexes are sorted. Mixed Strong markers (`W`, `1`, `F`) keep file order.
    private static func orderedSets(_ sets: [(order: Int?, set: LoggedSet)]) -> [LoggedSet] {
        if sets.allSatisfy({ $0.order != nil }) {
            return sets.sorted { ($0.order ?? 0) < ($1.order ?? 0) }.map(\.set)
        }
        return sets.map(\.set)
    }
}
