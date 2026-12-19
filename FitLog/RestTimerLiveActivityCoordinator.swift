//
//  RestTimerLiveActivityCoordinator.swift
//  FitLog
//

import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Snapshot used to start or refresh the rest-timer Live Activity.
struct RestTimerLiveActivitySnapshot: Equatable, Sendable {
    var startedAt: Date
    var endDate: Date
    var exerciseName: String
    var nextSetTarget: String?
    var setProgressLabel: String
    var workoutName: String
    var isCompleted: Bool

    init(
        startedAt: Date,
        endDate: Date,
        exerciseName: String,
        nextSetTarget: String?,
        setProgressLabel: String,
        workoutName: String,
        isCompleted: Bool = false
    ) {
        self.startedAt = startedAt
        self.endDate = endDate
        self.exerciseName = exerciseName
        self.nextSetTarget = nextSetTarget
        self.setProgressLabel = setProgressLabel
        self.workoutName = workoutName
        self.isCompleted = isCompleted
    }
}

/// Drives the Lock Screen / Dynamic Island rest countdown via ActivityKit.
@MainActor
final class RestTimerLiveActivityCoordinator {
    static let shared = RestTimerLiveActivityCoordinator()

    private init() {}

    #if canImport(ActivityKit)
    private var activity: Activity<RestTimerActivityAttributes>?
    /// Activity IDs that have been asked to end but may still appear in `Activity.activities`.
    private var endingActivityIDs: Set<String> = []
    /// Completed activities waiting on ActivityKit's delayed dismissal.
    private var dismissingCompletedIDs: Set<String> = []
    private var contentGeneration: UInt64 = 0
    #endif

    func startOrUpdate(_ snapshot: RestTimerLiveActivitySnapshot) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard snapshot.endDate > snapshot.startedAt || snapshot.isCompleted else {
            endRestActivity()
            return
        }

        contentGeneration &+= 1
        let generation = contentGeneration
        endCompletedActivitiesImmediately()
        cleanupOrphanedActivities()

        let state = RestTimerActivityAttributes.ContentState(
            startedAt: snapshot.startedAt,
            endDate: snapshot.endDate,
            exerciseName: snapshot.exerciseName,
            nextSetTarget: snapshot.nextSetTarget,
            setProgressLabel: snapshot.setProgressLabel,
            isCompleted: snapshot.isCompleted
        )
        let content = ActivityContent(
            state: state,
            staleDate: RestTimerLiveActivityClock.staleDate(for: snapshot.endDate)
        )

        if let existing = resolvedActivity() {
            activity = existing
            Task { @MainActor in
                guard generation == self.contentGeneration else { return }
                await existing.update(content)
            }
            return
        }

        let attrs = RestTimerActivityAttributes(workoutName: snapshot.workoutName)
        do {
            activity = try Activity.request(
                attributes: attrs,
                content: content,
                pushType: nil
            )
        } catch {
            activity = nil
        }
        #endif
    }

    func markCompleted(endDate: Date, snapshot: RestTimerLiveActivitySnapshot) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        cleanupOrphanedActivities()
        guard let existing = resolvedActivity() else { return }

        contentGeneration &+= 1
        let generation = contentGeneration
        let state = RestTimerActivityAttributes.ContentState(
            startedAt: snapshot.startedAt,
            endDate: endDate,
            exerciseName: snapshot.exerciseName,
            nextSetTarget: snapshot.nextSetTarget,
            setProgressLabel: snapshot.setProgressLabel,
            isCompleted: true
        )
        let content = ActivityContent(state: state, staleDate: nil)
        activity = nil
        dismissingCompletedIDs.insert(existing.id)
        Task { @MainActor in
            guard generation == self.contentGeneration else { return }
            await existing.end(
                content,
                dismissalPolicy: .after(RestTimerLiveActivityClock.completedDismissalDate(for: endDate))
            )
            self.dismissingCompletedIDs.remove(existing.id)
        }
        #endif
    }

    func endRestActivity() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        contentGeneration &+= 1
        let running = Activity<RestTimerActivityAttributes>.activities
        activity = nil
        dismissingCompletedIDs.removeAll()
        guard !running.isEmpty else { return }
        let ids = Set(running.map(\.id))
        endingActivityIDs.formUnion(ids)
        Task { @MainActor in
            for act in running {
                await act.end(nil, dismissalPolicy: .immediate)
                endingActivityIDs.remove(act.id)
            }
        }
        #endif
    }

    private func endCompletedActivitiesImmediately() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let completed = Activity<RestTimerActivityAttributes>.activities.filter {
            dismissingCompletedIDs.contains($0.id) || $0.content.state.isCompleted
        }
        guard !completed.isEmpty else { return }
        activity = nil
        let ids = Set(completed.map(\.id))
        dismissingCompletedIDs.subtract(ids)
        endingActivityIDs.formUnion(ids)
        Task { @MainActor in
            for act in completed {
                await act.end(nil, dismissalPolicy: .immediate)
                endingActivityIDs.remove(act.id)
            }
        }
        #endif
    }

    /// Ends leftover Live Activities that the in-app rest timer is no longer driving.
    func endOrphanedActivitiesIfRestIdle() {
        endRestActivity()
    }

    func cleanupOrphanedActivities() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let running = liveActivities()
        if let current = activity, running.contains(where: { $0.id == current.id }) {
            // Keep the tracked activity.
        } else {
            activity = running.first
        }
        let keepID = activity?.id
        let extras = running.filter { $0.id != keepID }
        guard !extras.isEmpty else { return }
        let extraIDs = Set(extras.map(\.id))
        endingActivityIDs.formUnion(extraIDs)
        Task { @MainActor in
            for extra in extras {
                await extra.end(nil, dismissalPolicy: .immediate)
                endingActivityIDs.remove(extra.id)
            }
        }
        #endif
    }

    #if canImport(ActivityKit)
    @available(iOS 16.2, *)
    private func liveActivities() -> [Activity<RestTimerActivityAttributes>] {
        Activity<RestTimerActivityAttributes>.activities.filter {
            !endingActivityIDs.contains($0.id) && !dismissingCompletedIDs.contains($0.id)
        }
    }

    @available(iOS 16.2, *)
    private func resolvedActivity() -> Activity<RestTimerActivityAttributes>? {
        if let activity, liveActivities().contains(where: { $0.id == activity.id }) {
            return activity
        }
        return liveActivities().first
    }
    #endif
}
