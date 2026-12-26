//
//  DataTransferService.swift
//  FitLog
//
//  Export/import helpers for app data portability.
//

import Foundation

enum DataTransferFormat: String, CaseIterable, Identifiable {
    case json
    case csv

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .json: return "json"
        case .csv: return "csv"
        }
    }
}

struct DataTransferPayload: Codable {
    let schemaVersion: Int
    let exportedAt: Date
    let backup: BackupSnapshot
}

/// Where a workout-log CSV came from. FitLog files still take the full-restore path.
enum CSVWorkoutLogSource: String, Equatable, Hashable, Sendable {
    case fitlog
    case hevy
    case strong
    case fitbod
    case jefit
    case boostcamp
}

/// One strength set normalized from a third-party CSV row. `weight` is stored pounds.
struct ImportedSetRow: Equatable, Sendable {
    var date: Date
    var endTime: Date?
    var workoutName: String
    var exerciseName: String
    /// Load in pounds (app storage unit).
    var weight: Double
    /// Unit the source file used for `weight` before conversion.
    var unit: WeightDisplayUnit
    var reps: Int
    var setType: ExerciseSetType
    var rpe: Double?
    var setOrder: Int?
    var notes: String = ""
    var cardioMetrics: CardioMetrics? = nil
}

/// Result of a Hevy or Strong CSV import. PR 3's summary sheet reads these fields directly.
struct ThirdPartyCSVImportSummary {
    var source: CSVWorkoutLogSource
    /// Completed sessions parsed from the file (not yet deduped against history).
    var sessions: [WorkoutSession]
    /// Distinct library exercises the file linked to.
    var linked: Int
    /// Distinct custom exercises created because no library name matched.
    var custom: Int
    /// Data rows dropped (invalid date, non-numeric load/reps, missing exercise).
    var skippedRows: Int
    /// Imported titles that became custom exercises, first-seen order.
    var unmatchedExerciseNames: [String]
    /// Distinct imported CSV exercise titles, first-seen order, before library linking.
    var importedExerciseNames: [String] = []
    /// Earliest session start through latest session end, when the file produced sessions.
    var dateRange: ClosedRange<Date>?

    var sessionCount: Int { sessions.count }
}

/// What `DataTransferServiceClient.importData` did with a file.
enum DataImportApplyResult {
    /// FitLog JSON, `.fitlog`, or FitLog CSV replaced the on-device snapshot.
    case fullRestore
    /// Hevy, Strong, Fitbod, JEFIT, or Boostcamp CSV was merged. Existing library, history, and programs stay.
    case thirdParty(ThirdPartyCSVImportSummary)
}

enum DataTransferError: LocalizedError {
    case unreadableFile
    case invalidJSON
    case invalidCSV
    case emptyImport
    case unsupportedFormat

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "Could not read the selected file."
        case .invalidJSON:
            return "The JSON file is not a valid \(AppBrand.name) export."
        case .invalidCSV:
            return "The CSV file format is invalid."
        case .emptyImport:
            return "The selected file contains no importable rows."
        case .unsupportedFormat:
            return "Unsupported file format."
        }
    }
}

@MainActor
final class DataTransferServiceClient {
    private weak var dataManager: DataManager?
    let localSnapshots: LocalDataSnapshotService
    private(set) var remapStore: any CSVExerciseRemapStoring

    init(
        dataManagerProvider: @escaping () -> DataManager?,
        localSnapshots: LocalDataSnapshotService? = nil,
        remapStore: (any CSVExerciseRemapStoring)? = nil
    ) {
        self.dataManager = dataManagerProvider()
        // Default arguments are evaluated in a nonisolated context, so construct
        // the MainActor snapshot service inside this initializer.
        self.localSnapshots = localSnapshots ?? LocalDataSnapshotService()
        self.remapStore = remapStore ?? UserDefaultsCSVExerciseRemapStore()
    }

    func attachDataManager(_ dataManager: DataManager) {
        self.dataManager = dataManager
        bindLocalSnapshots()
    }

    func useRemapStore(_ store: any CSVExerciseRemapStoring) {
        remapStore = store
    }

    func useLocalSnapshotDirectory(_ directoryURL: URL, retentionLimit: Int = LocalDataSnapshotStore.defaultRetentionLimit) {
        localSnapshots.useStore(
            LocalDataSnapshotStore(directoryURL: directoryURL, retentionLimit: retentionLimit)
        )
        bindLocalSnapshots()
    }

    func captureDestructiveActionSnapshot(label: String) {
        localSnapshots.captureBestEffort(reason: .preDestructiveAction(label: label))
        localSnapshots.clearUndoLastImport()
    }

    func purgeLocalSnapshots() {
        localSnapshots.deleteAllSnapshots()
    }

    func makeArchiveData() throws -> Data {
        guard let dm = dataManager else { throw DataTransferError.unreadableFile }
        return try DataTransferService.makeExportData(format: .json, snapshot: dm.backupSnapshot())
    }

    func makeSessionsCSV() throws -> String {
        guard let dm = dataManager else { throw DataTransferError.unreadableFile }
        let data = try DataTransferService.makeExportData(format: .csv, snapshot: dm.backupSnapshot())
        guard let text = String(data: data, encoding: .utf8) else { throw DataTransferError.invalidCSV }
        return text
    }

    func importArchiveData(_ data: Data) throws {
        guard let dm = dataManager else { throw DataTransferError.unreadableFile }
        let snapshot = try DataTransferService.importSnapshot(from: data, format: .json)
        localSnapshots.captureBestEffort(reason: .preRestore)
        dm.overwriteWithImportedSnapshot(snapshot)
        localSnapshots.clearUndoLastImport()
    }

    /// FitLog JSON and FitLog CSV replace the snapshot. Third-party CSV merges sessions.
    @discardableResult
    func importData(
        _ data: Data,
        format: DataTransferFormat,
        strongPlainWeightUnit: WeightDisplayUnit = .pounds,
        sourceOverride: CSVWorkoutLogSource? = nil,
        mappingOverrides: [CSVExerciseMappingOverride] = []
    ) throws -> DataImportApplyResult {
        guard let dm = dataManager else { throw DataTransferError.unreadableFile }
        switch format {
        case .json:
            let snapshot = try DataTransferService.importSnapshot(from: data, format: .json)
            localSnapshots.captureBestEffort(reason: .preRestore)
            dm.overwriteWithImportedSnapshot(snapshot)
            localSnapshots.clearUndoLastImport()
            return .fullRestore
        case .csv:
            let detected = sourceOverride ?? DataTransferService.detectCSVSource(in: data)
            if let source = detected, source != .fitlog {
                let libraryBeforeMerge = dm.globalExercises
                let summary = try DataTransferService.importThirdPartyCSV(
                    data,
                    library: libraryBeforeMerge,
                    strongPlainWeightUnit: strongPlainWeightUnit,
                    sourceOverride: source,
                    mappingOverrides: mappingOverrides,
                    remapStore: remapStore
                )
                localSnapshots.captureBestEffort(
                    reason: .preImport(sourceName: DataImportPresentation.sourceDisplayName(source))
                )
                dm.mergeImportedSessions(summary.sessions)
                persistConfirmedMappings(
                    importedNames: summary.importedExerciseNames,
                    library: dm.globalExercises,
                    mappingOverrides: mappingOverrides
                )
                return .thirdParty(summary)
            }
            let snapshot = try DataTransferService.importSnapshot(from: data, format: .csv)
            localSnapshots.captureBestEffort(reason: .preRestore)
            dm.overwriteWithImportedSnapshot(snapshot)
            localSnapshots.clearUndoLastImport()
            return .fullRestore
        }
    }

    private func persistConfirmedMappings(
        importedNames: [String],
        library: [Exercise],
        mappingOverrides: [CSVExerciseMappingOverride]
    ) {
        let rows = CSVExerciseMappingService.classify(
            importedNames: importedNames,
            library: library,
            remapStore: remapStore,
            overrides: mappingOverrides
        )
        CSVExerciseMappingService.persistConfirmedMappings(from: rows, store: remapStore, library: library)
    }

    func writeArchiveExportFile() throws -> URL {
        let data = try makeArchiveData()
        let name = "\(AppBrand.exportFilePrefix)-\(dateStamp()).fitlog"
        let url = temporaryExportURL(fileName: name)
        try data.write(to: url, options: .atomic)
        return url
    }

    func writeCSVExportFile() throws -> URL {
        let text = try makeSessionsCSV()
        let name = "\(AppBrand.exportFilePrefix)-Sessions-\(dateStamp()).csv"
        let url = temporaryExportURL(fileName: name)
        try Data(text.utf8).write(to: url, options: .atomic)
        return url
    }

    private func bindLocalSnapshots() {
        localSnapshots.bind(
            provider: { [weak self] in
                guard let snapshot = self?.dataManager?.backupSnapshot() else {
                    throw DataTransferError.unreadableFile
                }
                return snapshot
            },
            restorer: { [weak self] snapshot in
                guard let dm = self?.dataManager else { throw DataTransferError.unreadableFile }
                dm.overwriteWithImportedSnapshot(snapshot)
            }
        )
    }

    private func temporaryExportURL(fileName: String) -> URL {
        FileManager.default.temporaryDirectory.appending(path: fileName)
    }

    private func dateStamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}

enum DataTransferService {
    /// Picks JSON vs CSV from the file URL extension (nil if unknown).
    static func inferFormat(from url: URL) -> DataTransferFormat? {
        switch url.pathExtension.lowercased() {
        case "csv": return .csv
        case "json", "fitlog": return .json
        default: return nil
        }
    }

    static func makeExportData(
        format: DataTransferFormat,
        snapshot: BackupSnapshot
    ) throws -> Data {
        switch format {
        case .json:
            let payload = DataTransferPayload(
                schemaVersion: currentSchemaVersion,
                exportedAt: Date(),
                backup: snapshot
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return try encoder.encode(payload)
        case .csv:
            return try csvData(from: snapshot)
        }
    }

    static func importSnapshot(from data: Data, format: DataTransferFormat) throws -> BackupSnapshot {
        switch format {
        case .json:
            return try importJSONSnapshot(data)
        case .csv:
            return try importCSVSnapshot(data)
        }
    }

    // MARK: - JSON

    private static func importJSONSnapshot(_ data: Data) throws -> BackupSnapshot {
        let decoder = JSONDecoder()
        if let payload = try? decoder.decode(DataTransferPayload.self, from: data) {
            return payload.backup
        }
        if let backup = try? decoder.decode(BackupSnapshot.self, from: data) {
            return backup
        }
        throw DataTransferError.invalidJSON
    }

    // MARK: - CSV

    private static func csvData(from snapshot: BackupSnapshot) throws -> Data {
        var lines: [String] = []
        lines.append("type,id,date,workout,exercise,weight,reps,restTime,isWarmup,dropVolume,sessionVolume,sessionDurationSeconds,isUnilateral,leftWeight,leftReps,rightWeight,rightReps")

        for session in snapshot.sessions {
            let end = session.endTime ?? session.startTime
            let duration = Int(end.timeIntervalSince(session.startTime))
            let sessionVolume = session.exerciseLogs
                .flatMap(\.loggedSets)
                .reduce(0.0) { $0 + $1.totalVolumeLoad }

            for log in session.exerciseLogs {
                let exerciseName = displayNameForCSV(log.workoutExercise, exercises: snapshot.exercises)
                for set in log.loggedSets {
                    let row = [
                        "set",
                        session.id.uuidString,
                        isoDate(end),
                        csvEscape(session.workout.name),
                        csvEscape(exerciseName),
                        csvNumber(set.unilateral?.representativeWeight ?? set.weight),
                        "\(max(set.reps, set.unilateral?.representativeReps ?? 0))",
                        "\(set.restTime)",
                        set.isWarmup ? "1" : "0",
                        csvNumber(set.dropSegments.reduce(0.0) { $0 + ($1.weight * Double($1.reps)) }),
                        csvNumber(sessionVolume),
                        "\(max(0, duration))",
                        (log.isUnilateral || set.unilateral != nil) ? "1" : "0",
                        set.unilateral.map { csvNumber($0.leftWeight) } ?? "",
                        set.unilateral.map { "\($0.leftReps)" } ?? "",
                        set.unilateral.map { csvNumber($0.rightWeight) } ?? "",
                        set.unilateral.map { "\($0.rightReps)" } ?? ""
                    ].joined(separator: ",")
                    lines.append(row)
                }
            }
        }

        guard !lines.isEmpty else { throw DataTransferError.invalidCSV }
        let csv = lines.joined(separator: "\n")
        guard let data = csv.data(using: .utf8) else { throw DataTransferError.invalidCSV }
        return data
    }

    private static func importCSVSnapshot(_ data: Data) throws -> BackupSnapshot {
        guard String(data: data, encoding: .utf8) != nil else { throw DataTransferError.invalidCSV }
        guard let table = csvTable(from: data) else { throw DataTransferError.invalidCSV }
        let rows = table.rows
        guard rows.count > 1 else { throw DataTransferError.emptyImport }

        let header = rows[0].map { $0.lowercased() }
        guard let idxDate = header.firstIndex(of: "date"),
              let idxWorkout = header.firstIndex(of: "workout"),
              let idxExercise = header.firstIndex(of: "exercise"),
              let idxWeight = header.firstIndex(of: "weight"),
              let idxReps = header.firstIndex(of: "reps")
        else { throw DataTransferError.invalidCSV }

        let idxRest = header.firstIndex(of: "resttime")
        let idxWarm = header.firstIndex(of: "iswarmup")
        let idxUnilateral = header.firstIndex(of: "isunilateral")
        let idxLeftWeight = header.firstIndex(of: "leftweight")
        let idxLeftReps = header.firstIndex(of: "leftreps")
        let idxRightWeight = header.firstIndex(of: "rightweight")
        let idxRightReps = header.firstIndex(of: "rightreps")

        var exercisesByName: [String: Exercise] = [:]
        var workoutsByName: [String: Workout] = [:]
        var sessionsByDayAndWorkout: [String: WorkoutSession] = [:]

        for row in rows.dropFirst() {
            let cols = row
            let maxIndex = [idxDate, idxWorkout, idxExercise, idxWeight, idxReps].max() ?? 0
            guard cols.count > maxIndex else { continue }

            let dateText = cols[idxDate].trimmingCharacters(in: .whitespacesAndNewlines)
            let workoutName = cols[idxWorkout].trimmingCharacters(in: .whitespacesAndNewlines)
            let exerciseName = cols[idxExercise].trimmingCharacters(in: .whitespacesAndNewlines)
            let weight = Double(cols[idxWeight].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            let reps = Int(cols[idxReps].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            let rest = idxRest.flatMap { idx -> Int? in
                guard idx < cols.count else { return nil }
                return Int(cols[idx].trimmingCharacters(in: .whitespacesAndNewlines))
            } ?? 90
            let warm = idxWarm.flatMap { idx -> Int? in
                guard idx < cols.count else { return nil }
                return Int(cols[idx].trimmingCharacters(in: .whitespacesAndNewlines))
            } == 1
            let unilateralFlag = idxUnilateral.flatMap { idx -> Int? in
                guard idx < cols.count else { return nil }
                return Int(cols[idx].trimmingCharacters(in: .whitespacesAndNewlines))
            } == 1
            let leftWeight = idxLeftWeight.flatMap { idx -> Double? in
                guard idx < cols.count else { return nil }
                let text = cols[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : Double(text)
            }
            let leftReps = idxLeftReps.flatMap { idx -> Int? in
                guard idx < cols.count else { return nil }
                let text = cols[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : Int(text)
            }
            let rightWeight = idxRightWeight.flatMap { idx -> Double? in
                guard idx < cols.count else { return nil }
                let text = cols[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : Double(text)
            }
            let rightReps = idxRightReps.flatMap { idx -> Int? in
                guard idx < cols.count else { return nil }
                let text = cols[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : Int(text)
            }
            let unilateralEntry: UnilateralSetEntry? = {
                guard unilateralFlag || leftReps != nil || rightReps != nil else { return nil }
                return UnilateralSetEntry(
                    leftWeight: leftWeight ?? weight,
                    leftReps: leftReps ?? reps,
                    rightWeight: rightWeight ?? weight,
                    rightReps: rightReps ?? reps
                )
            }()

            let hasUnilateralWork = (unilateralEntry?.leftReps ?? 0) > 0 || (unilateralEntry?.rightReps ?? 0) > 0
            guard !workoutName.isEmpty, !exerciseName.isEmpty, reps > 0 || hasUnilateralWork else { continue }
            let setDate = parseDate(dateText) ?? Date()

            let exercise: Exercise = {
                if var existing = exercisesByName[exerciseName.lowercased()] {
                    if unilateralEntry != nil, !existing.isUnilateral {
                        existing.isUnilateral = true
                        exercisesByName[exerciseName.lowercased()] = existing
                    }
                    return existing
                }
                let ex = Exercise(
                    id: UUID(),
                    name: exerciseName,
                    description: "",
                    targetedMuscles: [.other],
                    isCustom: true,
                    configurationOptions: [],
                    isUnilateral: unilateralEntry != nil
                )
                exercisesByName[exerciseName.lowercased()] = ex
                return ex
            }()

            let workout: Workout = {
                if let existing = workoutsByName[workoutName.lowercased()] { return existing }
                let wk = Workout(id: UUID(), name: workoutName, exercises: [])
                workoutsByName[workoutName.lowercased()] = wk
                return wk
            }()

            let dayKey = dayStamp(setDate)
            let sessionKey = "\(dayKey)|\(workout.id.uuidString)"
            var session = sessionsByDayAndWorkout[sessionKey] ?? WorkoutSession(
                id: UUID(),
                workout: workout,
                startTime: setDate,
                endTime: setDate,
                exerciseLogs: [],
                activeExerciseIds: [],
                completedExerciseIds: []
            )

            let rowId: UUID
            if let existing = session.workout.exercises.first(where: { $0.snapshot?.exerciseId == exercise.id }) {
                rowId = existing.id
            } else {
                let we = WorkoutExercise(
                    id: UUID(),
                    exercise: exercise,
                    defaultRestTime: rest,
                    recommendedSets: 3,
                    recommendedReps: "8-12"
                )
                session.workout.exercises.append(we)
                session.exerciseLogs.append(
                    ExerciseLog(
                        id: UUID(),
                        workoutExercise: we,
                        loggedSets: [],
                        isUnilateral: unilateralEntry != nil
                    )
                )
                rowId = we.id
            }

            if let idx = session.exerciseLogs.firstIndex(where: { $0.workoutExercise.id == rowId }) {
                if unilateralEntry != nil {
                    session.exerciseLogs[idx].isUnilateral = true
                }
                session.exerciseLogs[idx].loggedSets.append(
                    LoggedSet(
                        id: UUID(),
                        weight: unilateralEntry?.representativeWeight ?? weight,
                        reps: max(reps, unilateralEntry?.representativeReps ?? 0),
                        restTime: rest,
                        timestamp: setDate,
                        isWarmup: warm,
                        configuration: [:],
                        dropSegments: [],
                        unilateral: unilateralEntry
                    )
                )
            }
            session.endTime = max(session.endTime ?? setDate, setDate)
            sessionsByDayAndWorkout[sessionKey] = session
            workoutsByName[workoutName.lowercased()] = session.workout
        }

        let sessions = sessionsByDayAndWorkout.values.sorted { ($0.endTime ?? $0.startTime) < ($1.endTime ?? $1.startTime) }
        guard !sessions.isEmpty else { throw DataTransferError.emptyImport }

        let workouts = Array(workoutsByName.values).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let exercises = Array(exercisesByName.values).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: exercises,
            workouts: workouts,
            sessions: sessions,
            program: TrainingProgramState.empty(anchorDayKey: TrainingProgramState.dayKey(for: Date())),
            displayNames: [:]
        )
    }

    // MARK: - Utilities

    private static func displayNameForCSV(_ we: WorkoutExercise, exercises: [Exercise]) -> String {
        switch we.resolution {
        case .concrete(let snap):
            if let ex = exercises.first(where: { $0.id == snap.exerciseId }) {
                return ex.name
            }
            return snap.nameAtTimeOfLog
        case .flexible(let b):
            if let eid = b.defaultExerciseId, let ex = exercises.first(where: { $0.id == eid }) {
                return ex.name
            }
            let label = b.label.trimmingCharacters(in: .whitespacesAndNewlines)
            return label.isEmpty ? "Open slot" : label
        }
    }

    static func parseCSVRow(_ line: String, delimiter: Character = ",") -> [String] {
        var out: [String] = []
        var current = ""
        var inQuotes = false
        var atFieldStart = true
        var i = line.startIndex
        while i < line.endIndex {
            let ch = line[i]
            if ch == "\"" {
                let next = line.index(after: i)
                if inQuotes, next < line.endIndex, line[next] == "\"" {
                    current.append("\"")
                    i = next
                } else if inQuotes {
                    inQuotes = false
                } else if atFieldStart {
                    inQuotes = true
                } else {
                    current.append(ch)
                }
                if !inQuotes { atFieldStart = false }
            } else if ch == delimiter, !inQuotes {
                out.append(current)
                current = ""
                atFieldStart = true
            } else {
                current.append(ch)
                if !(atFieldStart && ch.isWhitespace) {
                    atFieldStart = false
                }
            }
            i = line.index(after: i)
        }
        out.append(current)
        return out
    }

    private static func csvEscape(_ value: String) -> String {
        let needsQuotes = value.contains(",") || value.contains("\"") || value.contains("\n")
        guard needsQuotes else { return value }
        return "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    private static func csvNumber(_ value: Double) -> String {
        if value == floor(value) { return String(Int(value)) }
        return String(format: "%.2f", value)
    }

    private static func isoDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    /// ISO8601, `yyyy-MM-dd HH:mm:ss`, `yyyy-MM-dd`, and Hevy's `d/dd MMM yyyy, HH:mm`
    /// (`en_US_POSIX`, `en_US`, then the current locale). Nil when empty or unrecognized.
    /// FitLog CSV restore still substitutes `Date()` for nil. Third-party import counts a skip instead.
    static func parseDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: trimmed) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: trimmed) { return date }

        let formats = [
            "yyyy-MM-dd HH:mm:ss",
            "d MMM yyyy, HH:mm",
            "dd MMM yyyy, HH:mm",
            "yyyy-MM-dd",
        ]
        let locales = [
            Locale(identifier: "en_US_POSIX"),
            Locale(identifier: "en_US"),
            Locale.current,
        ]
        for locale in locales {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.isLenient = false
            for format in formats {
                if format == "yyyy-MM-dd", trimmed.count != 10 { continue }
                formatter.dateFormat = format
                if let date = formatter.date(from: trimmed) {
                    return date
                }
            }
        }
        return nil
    }

    // MARK: - CSV sniffing

    /// Header sniff. Accepts a UTF-8 BOM and either `,` or `;` as the delimiter.
    /// Fitbod, JEFIT, and Boostcamp are recognized before Strong / Hevy / FitLog.
    static func detectCSVSource(in data: Data) -> CSVWorkoutLogSource? {
        if let competitor = CompetitorCSVFormatDetector.detectCompetitor(in: data) {
            return competitor
        }
        guard let table = csvTable(from: data), let header = table.rows.first else { return nil }
        let names = Set(header.map(normalizeHeader))
        let hevyWeight = names.contains("weight_kg") || names.contains("weight_lbs")
        if names.contains("title"), names.contains("start_time"), names.contains("exercise_title"), hevyWeight, names.contains("reps") {
            return .hevy
        }
        let strongWeight = names.contains("weight") || names.contains("weight (kg)") || names.contains("weight (lbs)") || names.contains("weight (lb)")
        if names.contains("workout name"), names.contains("exercise name"), names.contains("set order"), names.contains("date"), strongWeight, names.contains("reps") {
            return .strong
        }
        if names.contains("date"), names.contains("workout"), names.contains("exercise"), names.contains("weight"), names.contains("reps") {
            return .fitlog
        }
        return nil
    }

    static func inspectCSVSource(in data: Data) -> CSVSourceDetection {
        CompetitorCSVFormatDetector.inspect(in: data)
    }

    struct CSVTable {
        var delimiter: Character
        var rows: [[String]]
    }

    static func csvTable(from data: Data) -> CSVTable? {
        guard var text = String(data: data, encoding: .utf8) else { return nil }
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }
        let headerProbe = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        let delimiter = detectDelimiter(in: headerProbe)
        let records = splitCSVRecords(text, delimiter: delimiter).filter {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !records.isEmpty else { return nil }
        let rows = records.map { parseCSVRow($0, delimiter: delimiter) }
        return CSVTable(delimiter: delimiter, rows: rows)
    }

    /// Splits records on newlines that sit outside quoted fields, so a note can contain a line break.
    /// Only `delimiter` starts a new field. The other separator is ordinary text.
    static func splitCSVRecords(_ text: String, delimiter: Character = ",") -> [String] {
        var records: [String] = []
        var current = ""
        var inQuotes = false
        var atFieldStart = true
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character == "\"" {
                current.append(character)
                let next = text.index(after: index)
                if inQuotes, next < text.endIndex, text[next] == "\"" {
                    current.append("\"")
                    index = next
                } else if inQuotes {
                    inQuotes = false
                    atFieldStart = false
                } else if atFieldStart {
                    inQuotes = true
                } else {
                    atFieldStart = false
                }
            } else if !inQuotes, character == "\n" || character == "\r" {
                if character == "\r" {
                    let next = text.index(after: index)
                    if next < text.endIndex, text[next] == "\n" {
                        index = next
                    }
                }
                records.append(current)
                current = ""
                atFieldStart = true
            } else {
                current.append(character)
                if !inQuotes {
                    if character == delimiter {
                        atFieldStart = true
                    } else if !(atFieldStart && character.isWhitespace) {
                        atFieldStart = false
                    }
                }
            }
            index = text.index(after: index)
        }
        if !current.isEmpty {
            records.append(current)
        }
        return records
    }

    static func detectDelimiter(in line: String) -> Character {
        var commas = 0
        var semicolons = 0
        var inQuotes = false
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if character == "\"" {
                let next = line.index(after: index)
                if inQuotes, next < line.endIndex, line[next] == "\"" {
                    index = next
                } else {
                    inQuotes.toggle()
                }
            } else if !inQuotes {
                if character == "," { commas += 1 }
                else if character == ";" { semicolons += 1 }
            }
            index = line.index(after: index)
        }
        return semicolons > commas ? ";" : ","
    }

    static func normalizeHeader(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    private static func dayStamp(_ date: Date) -> String {
        let c = Calendar.current
        let y = c.component(.year, from: date)
        let m = c.component(.month, from: date)
        let d = c.component(.day, from: date)
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}
