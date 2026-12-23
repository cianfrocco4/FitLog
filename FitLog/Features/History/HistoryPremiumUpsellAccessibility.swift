//
//  HistoryPremiumUpsellAccessibility.swift
//  FitLog
//
//  VoiceOver copy for the single History overview Premium entry.
//

import Foundation

enum HistoryPremiumUpsellKind: Equatable {
    case overviewPremium
}

enum HistoryPremiumUpsellAccessibility {
    static func unlockLabel(for kind: HistoryPremiumUpsellKind) -> String {
        switch kind {
        case .overviewPremium:
            return "See Premium for longer History ranges and deeper analytics"
        }
    }

    static func unlockHint(for kind: HistoryPremiumUpsellKind) -> String {
        switch kind {
        case .overviewPremium:
            return "Shows Premium options for 3 month, 1 year, and all-time ranges, the training heatmap, and advanced analytics"
        }
    }
}
