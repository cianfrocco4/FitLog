//
//  CSVExerciseRemapStore.swift
//  FitLog
//
//  Local-first remap memory for competitor CSV exercise names.
//  UserDefaults JSON only — Schema V6 stays untouched.
//

import Foundation

protocol CSVExerciseRemapStoring {
    func record(forImportedName name: String) -> CSVExerciseRemapRecord?
    func allRecords() -> [CSVExerciseRemapRecord]
    func save(_ records: [CSVExerciseRemapRecord])
    func clear()
}

struct UserDefaultsCSVExerciseRemapStore: CSVExerciseRemapStoring {
    static let storageKey = "fitlog.csvExerciseRemap.v1"

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func record(forImportedName name: String) -> CSVExerciseRemapRecord? {
        let key = ExerciseNameResolution.normalizationKey(name)
        guard !key.isEmpty else { return nil }
        return loadAll()[key]
    }

    func allRecords() -> [CSVExerciseRemapRecord] {
        loadAll().values.sorted { $0.importedNameKey < $1.importedNameKey }
    }

    func save(_ records: [CSVExerciseRemapRecord]) {
        var map = loadAll()
        for record in records {
            let key = record.importedNameKey.isEmpty
                ? ExerciseNameResolution.normalizationKey(record.importedDisplayName)
                : record.importedNameKey
            guard !key.isEmpty else { continue }
            var stored = record
            stored.importedNameKey = key
            map[key] = stored
        }
        persist(map)
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }

    private func loadAll() -> [String: CSVExerciseRemapRecord] {
        guard let data = defaults.data(forKey: Self.storageKey) else { return [:] }
        do {
            let records = try decoder.decode([CSVExerciseRemapRecord].self, from: data)
            var map: [String: CSVExerciseRemapRecord] = [:]
            for record in records {
                let key = record.importedNameKey.isEmpty
                    ? ExerciseNameResolution.normalizationKey(record.importedDisplayName)
                    : record.importedNameKey
                guard !key.isEmpty else { continue }
                map[key] = record
            }
            return map
        } catch {
            return [:]
        }
    }

    private func persist(_ map: [String: CSVExerciseRemapRecord]) {
        let records = map.values.sorted { $0.importedNameKey < $1.importedNameKey }
        guard let data = try? encoder.encode(records) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
