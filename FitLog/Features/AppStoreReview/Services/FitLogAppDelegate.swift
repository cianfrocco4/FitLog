//
//  FitLogAppDelegate.swift
//  FitLog
//
//  Marks a clean process exit so the next launch can tell a crash from a normal quit.
//  Also wires Home Screen quick actions into the SwiftUI scene lifecycle.
//

import UIKit

final class FitLogAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if let shortcutItem = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            MainActor.assumeIsolated {
                QuickWorkoutShortcutInbox.shared.enqueue(type: shortcutItem.type)
            }
        }
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let shortcutItem = options.shortcutItem {
            MainActor.assumeIsolated {
                QuickWorkoutShortcutInbox.shared.enqueue(type: shortcutItem.type)
            }
        }
        let configuration = UISceneConfiguration(
            name: nil,
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = FitLogSceneDelegate.self
        return configuration
    }

    func application(
        _ application: UIApplication,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        MainActor.assumeIsolated {
            QuickWorkoutShortcutInbox.shared.enqueue(type: shortcutItem.type)
        }
        completionHandler(true)
    }

    func applicationWillTerminate(_ application: UIApplication) {
        ReviewPromptSuppressionRecorder.recordCleanLaunchExit()
    }
}
