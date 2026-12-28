//
//  RoutineSupersetSidecarStore.swift
//  FitLog
//
//  UserDefaults sidecar for imported supersets. Schema V6 stays untouched.
//

import Foundation

protocol RoutineSupersetSidecarStoring {
    func assignments(forWorkoutID id: UUID) -> [RoutineSupersetAssignment]
    func save(_ assignments: [RoutineSupersetAssignment], forWorkoutID id: UUID)
    func remove(workoutID: UUID)
    func clear()
}

struct UserDefaultsRoutineSupersetSidecarStore: RoutineSupersetSidecarStoring {
    static let storageKey = "fitlog.routineSupersetSidecar.v1"

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func assignments(forWorkoutID id: UUID) -> [RoutineSupersetAssignment] {
        loadAll()[id.uuidString] ?? []
    }

    func save(_ assignments: [RoutineSupersetAssignment], forWorkoutID id: UUID) {
        var map = loadAll()
        if assignments.isEmpty {
            map.removeValue(forKey: id.uuidString)
        } else {
            map[id.uuidString] = assignments
        }
        persist(map)
    }

    func remove(workoutID: UUID) {
        var map = loadAll()
        map.removeValue(forKey: workoutID.uuidString)
        persist(map)
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }

    /// Stamps session logs from the library workout’s sidecar, matching by exercise order.
    func apply(to session: inout WorkoutSession, libraryWorkoutID: UUID) {
        let assignments = assignments(forWorkoutID: libraryWorkoutID)
        guard !assignments.isEmpty else { return }
        for assignment in assignments {
            guard session.exerciseLogs.indices.contains(assignment.exerciseIndex) else { continue }
            session.exerciseLogs[assignment.exerciseIndex].supersetTag = ExerciseSupersetTag(
                groupId: assignment.groupId,
                orderInGroup: assignment.orderInGroup,
                kind: assignment.kind
            )
        }
    }

    private func loadAll() -> [String: [RoutineSupersetAssignment]] {
        guard let data = defaults.data(forKey: Self.storageKey) else { return [:] }
        return (try? decoder.decode([String: [RoutineSupersetAssignment]].self, from: data)) ?? [:]
    }

    private func persist(_ map: [String: [RoutineSupersetAssignment]]) {
        guard let data = try? encoder.encode(map) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}

enum RoutineSupersetAssignmentBuilder {
    static func assignments(from exercises: [RoutineSharingExercise]) -> [RoutineSupersetAssignment] {
        var groups: [String: UUID] = [:]
        var result: [RoutineSupersetAssignment] = []
        for (index, exercise) in exercises.enumerated() {
            guard let label = exercise.supersetGroup, !label.isEmpty else { continue }
            let groupId = groups[label] ?? UUID()
            groups[label] = groupId
            result.append(
                RoutineSupersetAssignment(
                    exerciseIndex: index,
                    groupId: groupId,
                    orderInGroup: exercise.supersetOrder ?? result.filter { $0.groupId == groupId }.count,
                    kind: "superset"
                )
            )
        }
        return result
    }
}
