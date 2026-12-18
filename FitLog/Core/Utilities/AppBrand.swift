//
//  AppBrand.swift
//  FitLog
//
//  User-facing app name (matches CFBundleDisplayName in Info.plist).
//

import Foundation

enum AppBrand {
    /// User-facing display name (matches CFBundleDisplayName and the App Store title).
    static let name = "Workout Log AI"
    static let tagline = "Train smarter. Recover better. Progress sustainably."

    /// Hyphenated prefix for exported backup filenames (no spaces).
    static let exportFilePrefix = "Workout-Log-AI"

    /// Canonical App Store product page. Share text and cards cite this URL.
    static let appStoreURL = URL(string: "https://apps.apple.com/us/app/workout-log-ai/id6759616774")!

    /// App Store search string, without spaces, so a recipient can find the app if the link is stripped.
    static let appStoreSearchHint = "WorkoutLogAI"

    /// One-line credit appended to text and image share captions.
    static var storeCreditLine: String {
        "Logged with \(name): \(appStoreURL.absoluteString)"
    }

    /// Second line of the plain-text share, after `storeCreditLine`.
    static var storeSearchLine: String {
        "(Search \"\(appStoreSearchHint)\" on the App Store)"
    }
}
