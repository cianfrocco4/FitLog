//
//  UITestSurfaceReviewRequester.swift
//  FitLog
//
//  Stand-in for StoreKit when a UI test asks to observe the review prompt.
//  Returns success without presenting the system dialog, which can hang XCUITest.
//

import Foundation

@MainActor
final class UITestSurfaceReviewRequester: AppStoreReviewRequesting {
    func requestReview() -> Bool {
        true
    }
}
