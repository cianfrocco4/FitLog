//
//  AppBrand.swift
//  FitLog
//
//  User-facing app name (matches CFBundleDisplayName in Info.plist).
//  Internal module, bundle id, and persistence keys stay FitLog.
//

import Foundation

enum AppBrand {
    /// Prose name. Tracked caps live in `wordmark`, not in sentences.
    static let name = "Carbide"
    /// Header and share-card footer lockup only.
    static let wordmark = "CARBIDE"
    static let tagline = "Hardened under pressure."

    /// Hyphenated prefix for exported backup filenames (no spaces).
    static let exportFilePrefix = "Carbide"

    /// Slug-free App Store product page. The id is permanent across the rename.
    static let appStoreURL = URL(string: "https://apps.apple.com/app/id6759616774")!

    /// Write-review page for the same permanent App Store id.
    static let appStoreReviewURL = URL(string: "https://apps.apple.com/app/id6759616774?action=write-review")!

    /// App Store search string shown to people who receive a share.
    static let appStoreSearchHint = "Carbide"

    /// One-line credit appended to text and image share captions.
    static var storeCreditLine: String {
        "Logged with \(name): \(appStoreURL.absoluteString)"
    }

    /// Second line of the plain-text share, after `storeCreditLine`.
    static var storeSearchLine: String {
        "(Search \"\(appStoreSearchHint)\" on the App Store)"
    }
}
