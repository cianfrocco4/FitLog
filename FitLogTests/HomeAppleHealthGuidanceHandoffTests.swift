//
//  HomeAppleHealthGuidanceHandoffTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct HomeAppleHealthGuidanceHandoffTests {
    @Test func connectedOutcome_doesNotPresentGuidance() {
        #expect(HomeAppleHealthGuidanceHandoff.guidanceKind(from: .connected) == nil)
        #expect(
            HomeAppleHealthGuidanceHandoff.guidanceKind(from: .presentPermissionGuidance) == .permissions
        )
        #expect(
            HomeAppleHealthGuidanceHandoff.guidanceKind(from: .presentUnavailableGuidance) == .unavailable
        )
    }

    @Test func homeHost_presentsGuidanceOnHomeWhenNoSheetIsUp() {
        #expect(
            HomeAppleHealthGuidanceHandoff.host(
                isDailyAdjustPresented: false,
                isReadinessWhyPresented: false
            ) == .home
        )
        #expect(
            HomeAppleHealthGuidanceHandoff.presentsOnHome(
                isDailyAdjustPresented: false,
                isReadinessWhyPresented: false
            )
        )
    }

    @Test func adjustSheet_ownsGuidanceSoHomeCannotDropIt() {
        var state = HomeAppleHealthGuidanceHandoffState()
        state.presentDailyAdjust()
        state.requestGuidance(.permissions)

        #expect(state.presentedHost == .dailyAdjust)
        #expect(state.dailyAdjustGuidance == .permissions)
        #expect(state.homeGuidance == nil)
        #expect(state.guidanceIsVisibleOnPresentedHost)
        #expect(
            !HomeAppleHealthGuidanceHandoff.presentsOnHome(
                isDailyAdjustPresented: true,
                isReadinessWhyPresented: false
            )
        )
    }

    @Test func adjustSheet_unavailableGuidanceAlsoStaysOnAdjust() {
        var state = HomeAppleHealthGuidanceHandoffState()
        state.presentDailyAdjust()
        state.requestGuidance(.unavailable)

        #expect(state.dailyAdjustGuidance == .unavailable)
        #expect(state.homeGuidance == nil)
        #expect(state.guidanceIsVisibleOnPresentedHost)
    }

    @Test func dismissingAdjust_clearsNestedGuidance() {
        var state = HomeAppleHealthGuidanceHandoffState()
        state.presentDailyAdjust()
        state.requestGuidance(.permissions)
        state.dismissDailyAdjust()

        #expect(!state.isDailyAdjustPresented)
        #expect(state.dailyAdjustGuidance == nil)
        #expect(state.presentedHost == .home)
    }

    @Test func readinessWhySheet_ownsGuidanceWhilePresented() {
        var state = HomeAppleHealthGuidanceHandoffState()
        state.presentReadinessWhy()
        state.requestGuidance(.permissions)

        #expect(state.presentedHost == .readinessWhy)
        #expect(state.readinessWhyGuidance == .permissions)
        #expect(state.homeGuidance == nil)
        #expect(state.guidanceIsVisibleOnPresentedHost)
    }
}
