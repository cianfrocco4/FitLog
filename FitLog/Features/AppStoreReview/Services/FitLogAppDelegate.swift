//
//  FitLogAppDelegate.swift
//  FitLog
//
//  Marks a clean process exit so the next launch can tell a crash from a normal quit.
//

import UIKit

final class FitLogAppDelegate: NSObject, UIApplicationDelegate {
    func applicationWillTerminate(_ application: UIApplication) {
        ReviewPromptSuppressionRecorder.recordCleanLaunchExit()
    }
}
