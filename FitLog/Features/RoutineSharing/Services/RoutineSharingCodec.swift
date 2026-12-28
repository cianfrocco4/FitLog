//
//  RoutineSharingCodec.swift
//  FitLog
//
//  Encode, decode, and validate schemaVersion 1 routine / program JSON.
//

import Foundation

enum RoutineSharingCodec {
    static let maxJSONBytes = 65_536

    static func encode(_ document: RoutineSharingDocument) throws -> Data {
        let validated = try validate(document)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(validated)
    }

    static func decode(_ data: Data) throws -> RoutineSharingDocument {
        guard !data.isEmpty else { throw RoutineSharingError.malformedJSON }
        guard data.count <= maxJSONBytes else { throw RoutineSharingError.oversizedShareLink }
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
                    weekIndex: week.weekIndex > 0 ? week.weekIndex : offset + 1,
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
}
