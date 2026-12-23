//
//  ShareFunnelAnalytics.swift
//  FitLog
//
//  On-device share funnel. Cancelled shares are ignored.
//

import Foundation

enum ShareFunnelChannel: String, Sendable {
    case image
    case text
}

enum ShareFunnelAnalytics {
    @MainActor
    static func recordPreviewOpened(
        variant: ShareCardVariant,
        format: ShareCardFormat,
        analytics: AnalyticsService = .shared
    ) {
        analytics.track(
            .sharePreviewOpened,
            properties: [
                "variant": variant.analyticsToken,
                "format": format.analyticsToken,
                "channel": ShareFunnelChannel.image.rawValue
            ]
        )
    }

    /// Records `share_completed` only when the system share sheet reports success.
    @MainActor
    static func recordShareCompleted(
        completed: Bool,
        variant: ShareCardVariant,
        format: ShareCardFormat?,
        channel: ShareFunnelChannel,
        analytics: AnalyticsService = .shared
    ) {
        guard completed else { return }
        var properties = [
            "variant": variant.analyticsToken,
            "channel": channel.rawValue
        ]
        if let format {
            properties["format"] = format.analyticsToken
        }
        analytics.track(.shareCompleted, properties: properties)
    }
}
