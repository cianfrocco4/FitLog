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

    /// Stamps session logs from the library workout’s sidecar, matching by exercise identity when present.
    func apply(to session: inout WorkoutSession, libraryWorkoutID: UUID) {
        let assignments = assignments(forWorkoutID: libraryWorkoutID)
        guard !assignments.isEmpty else { return }
        for assignment in assignments {
            guard let index = Self.logIndex(for: assignment, in: session) else { continue }
            session.exerciseLogs[index].supersetTag = ExerciseSupersetTag(
                groupId: assignment.groupId,
                orderInGroup: assignment.orderInGroup,
                kind: assignment.kind
            )
        }
    }

    static func logIndex(for assignment: RoutineSupersetAssignment, in session: WorkoutSession) -> Int? {
        if let exerciseID = assignment.workoutExerciseID {
            return session.exerciseLogs.firstIndex { $0.workoutExercise.id == exerciseID }
        }
        guard session.exerciseLogs.indices.contains(assignment.exerciseIndex) else { return nil }
        return assignment.exerciseIndex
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
    static func assignments(
        from exercises: [RoutineSharingExercise],
        workoutExercises: [WorkoutExercise] = []
    ) -> [RoutineSupersetAssignment] {
        var memberCounts: [String: Int] = [:]
        for exercise in exercises {
            guard let label = exercise.supersetGroup, !label.isEmpty else { continue }
            memberCounts[label, default: 0] += 1
        }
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
                    kind: sessionKind(label: label, memberCount: memberCounts[label] ?? 1),
                    workoutExerciseID: workoutExercises[safe: index]?.id
                )
            )
        }
        return result
    }

    static func sessionKind(label: String, memberCount: Int) -> String {
        switch label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "circuit", "triset", "giantset", "giant set":
            return "circuit"
        default:
            return memberCount >= 3 ? "circuit" : "superset"
        }
    }
}
