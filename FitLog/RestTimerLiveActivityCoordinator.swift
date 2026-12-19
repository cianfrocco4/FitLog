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

    private init() {
        cleanupOrphanedActivities()
    }

    #if canImport(ActivityKit)
    private var activity: Activity<RestTimerActivityAttributes>?
    #endif

    func startOrUpdate(_ snapshot: RestTimerLiveActivitySnapshot) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard snapshot.endDate > snapshot.startedAt || snapshot.isCompleted else {
            endRestActivity()
            return
        }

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

        var completedSnapshot = snapshot
        completedSnapshot.endDate = endDate
        completedSnapshot.isCompleted = true
        let state = RestTimerActivityAttributes.ContentState(
            startedAt: completedSnapshot.startedAt,
            endDate: completedSnapshot.endDate,
            exerciseName: completedSnapshot.exerciseName,
            nextSetTarget: completedSnapshot.nextSetTarget,
            setProgressLabel: completedSnapshot.setProgressLabel,
            isCompleted: true
        )
        let content = ActivityContent(state: state, staleDate: nil)
        activity = nil
        Task { @MainActor in
            await existing.end(
                content,
                dismissalPolicy: .after(RestTimerLiveActivityClock.completedDismissalDate(for: endDate))
            )
        }
        #endif
    }

    func endRestActivity() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let running = Activity<RestTimerActivityAttributes>.activities
        activity = nil
        guard !running.isEmpty else { return }
        Task { @MainActor in
            for act in running {
                await act.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    func cleanupOrphanedActivities() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let running = Activity<RestTimerActivityAttributes>.activities
        if activity == nil {
            activity = running.first
        }
        let keepID = activity?.id
        let extras = running.filter { $0.id != keepID }
        guard !extras.isEmpty else { return }
        Task { @MainActor in
            for extra in extras {
                await extra.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    #if canImport(ActivityKit)
    @available(iOS 16.2, *)
    private func resolvedActivity() -> Activity<RestTimerActivityAttributes>? {
        if let activity, Activity<RestTimerActivityAttributes>.activities.contains(where: { $0.id == activity.id }) {
            return activity
        }
        return Activity<RestTimerActivityAttributes>.activities.first
    }
    #endif
}
