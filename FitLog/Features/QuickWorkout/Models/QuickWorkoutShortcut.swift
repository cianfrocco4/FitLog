//
//  QuickWorkoutShortcut.swift
//  FitLog
//
//  Home Screen quick action routing for an empty Carbide session.
//

import Foundation

enum QuickWorkoutShortcut {
    static let typeIdentifier = "com.carbide.quickWorkout"
    static let title = "Quick workout"
    static let subtitle = "Start an empty session"
    static let symbolName = "bolt.fill"
}

enum QuickWorkoutShortcutRoute: Equatable, Sendable {
    case startEmptyWorkout
    case resumeActiveWorkout
    case ignored
}

enum QuickWorkoutShortcutRouter {
    static func route(type: String, isWorkoutInProgress: Bool) -> QuickWorkoutShortcutRoute {
        guard type == QuickWorkoutShortcut.typeIdentifier else { return .ignored }
        return isWorkoutInProgress ? .resumeActiveWorkout : .startEmptyWorkout
    }
}

extension Notification.Name {
    static let fitlogQuickWorkoutShortcut = Notification.Name("fitlogQuickWorkoutShortcut")
}

/// Queues a shortcut until MainTabView can start or resume a session.
@MainActor
final class QuickWorkoutShortcutInbox {
    static let shared = QuickWorkoutShortcutInbox()

    private(set) var pendingType: String?

    func enqueue(type: String) {
        pendingType = type
        guard self === QuickWorkoutShortcutInbox.shared else { return }
        NotificationCenter.default.post(name: .fitlogQuickWorkoutShortcut, object: type)
    }

    func consume() -> String? {
        let type = pendingType
        pendingType = nil
        return type
    }
}
