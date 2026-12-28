//
//  FitLogSceneDelegate.swift
//  FitLog
//
//  Receives Home Screen quick actions on cold launch and warm resume.
//  SwiftUI still owns the window; this delegate only queues the shortcut.
//

import UIKit

final class FitLogSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let shortcutItem = connectionOptions.shortcutItem else { return }
        MainActor.assumeIsolated {
            QuickWorkoutShortcutInbox.shared.enqueue(type: shortcutItem.type)
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        MainActor.assumeIsolated {
            QuickWorkoutShortcutInbox.shared.enqueue(type: shortcutItem.type)
        }
        completionHandler(true)
    }
}
