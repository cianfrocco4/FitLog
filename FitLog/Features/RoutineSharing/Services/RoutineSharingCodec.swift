//
//  RoutineSharingCodec.swift
//  FitLog
//
//  Encode, decode, and validate schemaVersion 1 routine / program JSON.
//

import Foundation

enum RoutineSharingCodec {
    static let maxJSONBytes = 65_536
    static let maxFileJSONBytes = 1_048_576
    static let maxWeightPounds = 10_000.0
    static let maxWeightKilograms = 5_000.0

    static func encode(_ document: RoutineSharingDocument) throws -> Data {
        let validated = try validate(document)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(validated)
    }

    /// Reads a JSON file only after its on-disk size is within the file-import cap.
    static func data(fromFile url: URL) throws -> Data {
        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: [.fileSizeKey])
        } catch {
            throw RoutineSharingError.unreadableFile
        }
        if let size = values.fileSize, size > maxFileJSONBytes {
            throw RoutineSharingError.oversizedFile
        }
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw RoutineSharingError.unreadableFile
        }
        defer { try? handle.close() }
        let data: Data
        do {
            data = try handle.read(upToCount: maxFileJSONBytes + 1) ?? Data()
        } catch {
            throw RoutineSharingError.unreadableFile
        }
        guard data.count <= maxFileJSONBytes else {
            throw RoutineSharingError.oversizedFile
        }
        return data
    }

    static func decode(_ data: Data) throws -> RoutineSharingDocument {
        guard !data.isEmpty else { throw RoutineSharingError.malformedJSON }
        guard data.count <= maxFileJSONBytes else { throw RoutineSharingError.oversizedFile }
        let decoded: RoutineSharingDocument
        do {
            decoded = try JSONDecoder().decode(RoutineSharingDocument.self, from: data)
        } catch {
            throw RoutineSharingError.malformedJSON
        }
        return try validate(decoded)
    }

    static func decode(json: String) throws -> RoutineSharingDocument {
        guard let data = json.data(using: .utf8) else { throw RoutineSharingError.malformedJSON }
        return try decode(data)
    }

    static func validate(_ document: RoutineSharingDocument) throws -> RoutineSharingDocument {
        guard document.schemaVersion == RoutineSharingDocument.currentSchemaVersion else {
            throw RoutineSharingError.unsupportedSchemaVersion(document.schemaVersion)
        }

        var copy = document
        copy.name = document.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !copy.name.isEmpty else {
            throw RoutineSharingError.invalidStructure("This routine or program is missing a name.")
        }

        if let sessions = copy.sessionsPerWeek {
            copy.sessionsPerWeek = min(max(1, sessions), 7)
        }

        guard !copy.weeks.isEmpty else { throw RoutineSharingError.emptyStructure }

        var weeks: [RoutineSharingWeek] = []
        for (offset, week) in copy.weeks.enumerated() {
            guard !week.days.isEmpty else { throw RoutineSharingError.emptyStructure }
            var days: [RoutineSharingDay] = []
            for day in week.days {
                let dayName = day.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !dayName.isEmpty else {
                    throw RoutineSharingError.invalidStructure("A workout day is missing a name.")
                }
                guard !day.exercises.isEmpty else { throw RoutineSharingError.emptyStructure }
                var exercises: [RoutineSharingExercise] = []
                for exercise in day.exercises {
                    let name = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else {
                        throw RoutineSharingError.invalidStructure("An exercise is missing a name.")
                    }
                    guard (RoutineSharingDocument.minSets...RoutineSharingDocument.maxSets).contains(exercise.sets) else {
                        throw RoutineSharingError.invalidStructure("“\(name)” has an invalid set count.")
                    }
                    let reps = exercise.reps.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !reps.isEmpty else {
                        throw RoutineSharingError.invalidStructure("“\(name)” is missing a rep target.")
                    }
                    var cleaned = exercise
                    cleaned.name = name
                    cleaned.reps = reps
                    if let rest = cleaned.restSeconds {
                        cleaned.restSeconds = min(max(0, rest), 600)
                    }
                    try validateWeight(cleaned)
                    if let group = cleaned.supersetGroup?.trimmingCharacters(in: .whitespacesAndNewlines), !group.isEmpty {
                        cleaned.supersetGroup = group
                    } else {
                        cleaned.supersetGroup = nil
                        cleaned.supersetOrder = nil
                    }
                    exercises.append(cleaned)
                }
                days.append(RoutineSharingDay(name: dayName, exercises: exercises))
            }
            weeks.append(
                RoutineSharingWeek(
                    weekIndex: offset + 1,
                    name: week.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                    days: days
                )
            )
        }
        copy.weeks = weeks

        switch copy.kind {
        case .routine:
            guard copy.weeks.count == 1, copy.weeks[0].days.count == 1 else {
                throw RoutineSharingError.invalidStructure("A routine export must contain exactly one workout.")
            }
        case .program:
            break
        }

        return copy
    }

    static func isShareableWeight(_ weight: Double, unit: RoutineSharingWeightUnit) -> Bool {
        guard weight.isFinite, weight >= 0 else { return false }
        switch unit {
        case .lb:
            return weight <= maxWeightPounds
        case .kg:
            return weight <= maxWeightKilograms
        }
    }

    private static func validateWeight(_ exercise: RoutineSharingExercise) throws {
        guard let weight = exercise.weight else { return }
        let unit = exercise.weightUnit ?? .lb
        guard isShareableWeight(weight, unit: unit) else {
            throw RoutineSharingError.invalidStructure("“\(exercise.name)” has an invalid target weight.")
        }
    }
}
