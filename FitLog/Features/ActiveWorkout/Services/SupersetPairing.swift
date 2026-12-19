//
//  SupersetPairing.swift
//  FitLog
//
//  Persistent A/B supersets and A/B/C circuits stamped on ExerciseLog.supersetTag.
//

import Foundation

struct SupersetAdvanceNotice: Equatable, Sendable {
    var message: String
    var nextExerciseIndex: Int
    var isEndOfRound: Bool
}

enum SupersetPairing {
    static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")

    static func letter(orderInGroup: Int) -> String {
        guard orderInGroup >= 0, orderInGroup < letters.count else { return "•" }
        return String(letters[orderInGroup])
    }

    static func letter(for log: ExerciseLog, in session: WorkoutSession) -> String? {
        if let tag = log.supersetTag {
            let members = session.supersetMembers(for: tag.groupId)
            guard members.count >= 2 else { return nil }
            return letter(orderInGroup: tag.orderInGroup)
        }
        let legacy = legacyMembers(containing: log, in: session)
        guard legacy.count >= 2,
              let idx = legacy.firstIndex(where: { $0.id == log.id })
        else { return nil }
        return letter(orderInGroup: idx)
    }

    static func members(containing log: ExerciseLog, in session: WorkoutSession) -> [ExerciseLog] {
        if let groupId = log.supersetTag?.groupId {
            let tagged = session.supersetMembers(for: groupId)
            if tagged.count >= 2 { return tagged }
        }
        return legacyMembers(containing: log, in: session)
    }

    /// Untagged rounds keep workout-log order so focusing the next exercise cannot rotate A/B/C.
    static func legacyMembers(containing log: ExerciseLog, in session: WorkoutSession) -> [ExerciseLog] {
        guard session.activeExerciseIds.count > 1,
              let exerciseId = log.workoutExercise.exerciseId,
              session.activeExerciseIds.contains(exerciseId)
        else { return [] }
        var seen = Set<UUID>()
        var members: [ExerciseLog] = []
        for member in session.exerciseLogs {
            guard let id = member.workoutExercise.exerciseId,
                  session.activeExerciseIds.contains(id),
                  seen.insert(id).inserted
            else { continue }
            members.append(member)
        }
        return members
    }

    static func isLastMember(_ log: ExerciseLog, in session: WorkoutSession) -> Bool {
        let group = members(containing: log, in: session)
        guard group.count >= 2 else { return true }
        guard group.contains(where: { $0.id == log.id }) else { return true }
        return group.last?.id == log.id
    }

    static func stampLegacyActiveRoundIfNeeded(
        in session: inout WorkoutSession,
        loggedExerciseId: UUID
    ) {
        guard session.activeExerciseIds.count > 1,
              session.activeExerciseIds.contains(loggedExerciseId)
        else { return }
        var seen = Set<UUID>()
        let indices = session.exerciseLogs.indices.filter { index in
            guard let id = session.exerciseLogs[index].workoutExercise.exerciseId,
                  session.activeExerciseIds.contains(id),
                  seen.insert(id).inserted
            else { return false }
            return true
        }
        guard indices.count >= 2 else { return }
        let alreadyTagged = session.exerciseLogs.contains { log in
            guard let id = log.workoutExercise.exerciseId else { return false }
            return session.activeExerciseIds.contains(id) && log.supersetTag != nil
        }
        guard !alreadyTagged else { return }
        stamp(memberIndices: Array(indices), in: &session)
    }

    static func restampOrderByLogIndex(in session: inout WorkoutSession) {
        let grouped = Dictionary(grouping: session.exerciseLogs.indices) { index in
            session.exerciseLogs[index].supersetTag?.groupId
        }
        for (groupId, indices) in grouped {
            guard groupId != nil else { continue }
            if indices.count >= 2 {
                stamp(memberIndices: indices.sorted(), in: &session)
            }
        }
        cleanupOrphans(in: &session)
    }

    static func groupKey(for log: ExerciseLog, in session: WorkoutSession) -> String? {
        guard letter(for: log, in: session) != nil else { return nil }
        return log.supersetTag?.groupId.uuidString
            ?? session.activeExerciseIds.first?.uuidString
            ?? log.id.uuidString
    }

    static func historyGroupLabel(for logs: [ExerciseLog]) -> String? {
        guard logs.count >= 2 else { return nil }
        let letters = logs.enumerated().map { index, log in
            letter(orderInGroup: log.supersetTag?.orderInGroup ?? index)
        }
        return "Superset · \(letters.joined(separator: " / "))"
    }

    static func taggedMemberCount(for log: ExerciseLog, in logs: [ExerciseLog]) -> Int {
        guard let groupId = log.supersetTag?.groupId else { return 0 }
        return logs.filter { $0.supersetTag?.groupId == groupId }.count
    }

    /// Contiguous runs of logs that share a `supersetTag.groupId`.
    static func contiguousHistoryGroups(in logs: [ExerciseLog]) -> [[ExerciseLog]] {
        var groups: [[ExerciseLog]] = []
        var current: [ExerciseLog] = []
        var currentGroupId: UUID?

        func flush() {
            if !current.isEmpty {
                groups.append(current)
                current = []
                currentGroupId = nil
            }
        }

        for log in logs {
            if let groupId = log.supersetTag?.groupId {
                if currentGroupId == groupId {
                    current.append(log)
                } else {
                    flush()
                    currentGroupId = groupId
                    current = [log]
                }
            } else {
                flush()
                groups.append([log])
            }
        }
        flush()
        return groups
    }

    static func pair(
        sourceIndex: Int,
        partnerIndex: Int,
        in session: inout WorkoutSession
    ) {
        guard sourceIndex != partnerIndex,
              session.exerciseLogs.indices.contains(sourceIndex),
              session.exerciseLogs.indices.contains(partnerIndex)
        else { return }

        unlink(
            exerciseIndex: partnerIndex,
            in: &session,
            persistOrphanCleanup: true,
            updateActiveIds: false
        )

        var memberIndices = Set<Int>([sourceIndex, partnerIndex])
        if let groupId = session.exerciseLogs[sourceIndex].supersetTag?.groupId {
            for (index, log) in session.exerciseLogs.enumerated() where log.supersetTag?.groupId == groupId {
                memberIndices.insert(index)
            }
        }

        stamp(memberIndices: memberIndices.sorted(), in: &session)
        syncActiveExerciseIds(focusIndex: sourceIndex, in: &session)
    }

    static func unlink(
        exerciseIndex: Int,
        in session: inout WorkoutSession,
        persistOrphanCleanup: Bool = true,
        updateActiveIds: Bool = true
    ) {
        guard session.exerciseLogs.indices.contains(exerciseIndex) else { return }
        let groupId = session.exerciseLogs[exerciseIndex].supersetTag?.groupId
        session.exerciseLogs[exerciseIndex].supersetTag = nil

        var remainingMemberIds: [UUID] = []
        var dissolvedPartnerId: UUID?
        if persistOrphanCleanup, let groupId {
            let remaining = session.exerciseLogs.indices.filter {
                session.exerciseLogs[$0].supersetTag?.groupId == groupId
            }
            if remaining.count == 1, let last = remaining.first {
                dissolvedPartnerId = session.exerciseLogs[last].workoutExercise.exerciseId
                session.exerciseLogs[last].supersetTag = nil
            } else if remaining.count >= 2 {
                stamp(memberIndices: remaining, in: &session)
                remainingMemberIds = remaining.compactMap {
                    session.exerciseLogs[$0].workoutExercise.exerciseId
                }
            }
        }

        guard updateActiveIds else { return }

        if remainingMemberIds.count >= 2 {
            session.activeExerciseIds = remainingMemberIds
        } else if let dissolvedPartnerId {
            session.activeExerciseIds = [dissolvedPartnerId]
        } else if let focusId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            session.activeExerciseIds.removeAll { $0 == focusId }
            if session.activeExerciseIds.isEmpty {
                session.activeExerciseIds = [focusId]
            }
        }
    }

    static func clearAllGroups(in session: inout WorkoutSession, focusExerciseId: UUID?) {
        for index in session.exerciseLogs.indices {
            session.exerciseLogs[index].supersetTag = nil
        }
        if let focusExerciseId {
            session.activeExerciseIds = [focusExerciseId]
        } else if let primary = session.activeExerciseIds.first {
            session.activeExerciseIds = [primary]
        }
    }

    static func clearGroup(containing exerciseIndex: Int, in session: inout WorkoutSession) {
        let focusId = session.exerciseLogs.indices.contains(exerciseIndex)
            ? session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId
            : session.activeExerciseIds.first
        clearAllGroups(in: &session, focusExerciseId: focusId)
    }

    static func cleanupOrphans(in session: inout WorkoutSession) {
        let grouped = Dictionary(grouping: session.exerciseLogs.indices) { index in
            session.exerciseLogs[index].supersetTag?.groupId
        }
        for (groupId, indices) in grouped {
            guard groupId != nil else { continue }
            if indices.count == 1, let only = indices.first {
                session.exerciseLogs[only].supersetTag = nil
            }
        }
    }

    static func nextAdvance(
        afterLogging exerciseIndex: Int,
        setType: ExerciseSetType,
        in session: WorkoutSession
    ) -> (notice: SupersetAdvanceNotice, restSeconds: Int?)? {
        guard setType != .warmup,
              session.exerciseLogs.indices.contains(exerciseIndex)
        else { return nil }

        let log = session.exerciseLogs[exerciseIndex]
        let members = members(containing: log, in: session)
        guard members.count >= 2 else { return nil }

        guard let position = members.firstIndex(where: { $0.id == log.id })
        else { return nil }

        let isEndOfRound = position == members.count - 1
        let nextMember: ExerciseLog
        if isEndOfRound {
            nextMember = members.first(where: { member in
                let rec = member.workoutExercise.recommendedSets
                return rec <= 0 || member.workingSetCount < rec
            }) ?? members[0]
        } else {
            nextMember = members[position + 1]
        }

        guard let nextIndex = session.exerciseLogs.firstIndex(where: { $0.id == nextMember.id }) else {
            return nil
        }

        let fromLetter = letter(for: log, in: session) ?? letter(orderInGroup: position)
        let toLetter = letter(for: nextMember, in: session)
            ?? letter(orderInGroup: nextMember.supersetTag?.orderInGroup ?? 0)
        let nextName = nextMember.workoutExercise.snapshot?.nameAtTimeOfLog
            ?? "next exercise"
        let message = "Superset \(fromLetter)→\(toLetter) · Up next: \(nextName)"
        let notice = SupersetAdvanceNotice(
            message: message,
            nextExerciseIndex: nextIndex,
            isEndOfRound: isEndOfRound
        )
        return (notice, isEndOfRound ? nil : 0)
    }

    private static func stamp(memberIndices: [Int], in session: inout WorkoutSession) {
        let ordered = memberIndices.sorted()
        guard ordered.count >= 2 else {
            for index in ordered {
                session.exerciseLogs[index].supersetTag = nil
            }
            return
        }
        let existingGroup = ordered.compactMap { session.exerciseLogs[$0].supersetTag?.groupId }.first
        let groupId = existingGroup ?? UUID()
        let kind = ordered.count >= 3 ? "circuit" : "superset"
        for (order, index) in ordered.enumerated() {
            session.exerciseLogs[index].supersetTag = ExerciseSupersetTag(
                groupId: groupId,
                orderInGroup: order,
                kind: kind
            )
        }
    }

    private static func syncActiveExerciseIds(focusIndex: Int, in session: inout WorkoutSession) {
        guard session.exerciseLogs.indices.contains(focusIndex) else { return }
        let focus = session.exerciseLogs[focusIndex]
        let memberIds = members(containing: focus, in: session).compactMap(\.workoutExercise.exerciseId)
        guard memberIds.count >= 2 else { return }
        var ids = memberIds
        if let focusId = focus.workoutExercise.exerciseId {
            ids.removeAll { $0 == focusId }
            ids.insert(focusId, at: 0)
        }
        session.activeExerciseIds = ids
    }
}
