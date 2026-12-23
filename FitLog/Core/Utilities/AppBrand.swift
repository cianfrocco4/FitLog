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

    /// App Store Connect provider token. Nil until a real `pt` is configured — never guess one.
    static let appStoreCampaignProviderToken: String? = nil

    static let imageShareCampaign = "pr-share-card"
    static let textShareCampaign = "workout-share-text"

    /// Campaign-tagged listing URL. Falls back to the plain product page when `pt` is missing.
    static func appStoreCampaignURL(
        campaign: String,
        providerToken: String? = appStoreCampaignProviderToken
    ) -> URL {
        let token = providerToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !token.isEmpty else { return appStoreURL }
        let sanitized = sanitizedCampaignToken(campaign)
        guard !sanitized.isEmpty else { return appStoreURL }
        return URL(string: "https://apps.apple.com/app/id6759616774?pt=\(token)&ct=\(sanitized)&mt=8")
            ?? appStoreURL
    }

    /// Lowercase `[a-z0-9-]`, capped at 40 characters.
    static func sanitizedCampaignToken(_ campaign: String) -> String {
        let allowed = campaign.lowercased().unicodeScalars.filter { scalar in
            (scalar >= "a" && scalar <= "z")
                || (scalar >= "0" && scalar <= "9")
                || scalar == "-"
        }
        return String(String.UnicodeScalarView(allowed).prefix(40))
    }

    /// One-line credit appended to text and image share captions.
    static var storeCreditLine: String {
        storeCreditLine(campaign: nil)
    }

    static func storeCreditLine(campaign: String?) -> String {
        let url: URL
        if let campaign {
            url = appStoreCampaignURL(campaign: campaign)
        } else {
            url = appStoreURL
        }
        return "Logged with \(name): \(url.absoluteString)"
    }

    /// Second line of the plain-text share, after `storeCreditLine`.
    static var storeSearchLine: String {
        "(Search \"\(appStoreSearchHint)\" on the App Store)"
    }
}
