//
//  StoreKitAppStoreReviewRequester.swift
//  FitLog
//
//  StoreKit 2 `AppStore.requestReview` for the foreground window scene.
//

import StoreKit
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class StoreKitAppStoreReviewRequester: AppStoreReviewRequesting {
    func requestReview() -> Bool {
        #if canImport(UIKit)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            return false
        }
        AppStore.requestReview(in: scene)
        return true
        #else
        return false
        #endif
    }
}
