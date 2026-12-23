//
//  HomeAppleHealthConnectPolicyTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct HomeAppleHealthConnectPolicyTests {
    @Test func undeterminedAuthorization_requestsTheSystemSheet() {
        #expect(
            HomeAppleHealthConnectPolicy.actionOnTap(
                isHealthDataAvailable: true,
                requestStatus: .shouldRequest
            ) == .requestAuthorization
        )
    }

    @Test func unavailableHealthKit_explainsThatHealthDataCannotBeRead() {
        #expect(
            HomeAppleHealthConnectPolicy.actionOnTap(
                isHealthDataAvailable: false,
                requestStatus: .unavailable
            ) == .presentUnavailableGuidance
        )
        #expect(
            HomeAppleHealthConnectPolicy.actionOnTap(
                isHealthDataAvailable: true,
                requestStatus: .unavailable
            ) == .presentPermissionGuidance
        )
    }

    @Test func previouslyRequestedAccess_refreshesThenGuidesWhenStillUnauthorized() {
        #expect(
            HomeAppleHealthConnectPolicy.actionOnTap(
                isHealthDataAvailable: true,
                requestStatus: .alreadyRequested
            ) == .refreshThenGuideIfNeeded
        )
        #expect(
            HomeAppleHealthConnectPolicy.outcomeAfterConnectAttempt(
                didPresentSystemSheet: false,
                hasHealthMetrics: false
            ) == .presentPermissionGuidance
        )
        #expect(
            HomeAppleHealthConnectPolicy.outcomeAfterConnectAttempt(
                didPresentSystemSheet: false,
                hasHealthMetrics: true
            ) == .connected
        )
    }

    @Test func firstSystemSheetWithoutSamples_isConnectedNoDataRatherThanDenial() {
        #expect(
            HomeAppleHealthConnectPolicy.outcomeAfterConnectAttempt(
                didPresentSystemSheet: true,
                hasHealthMetrics: false
            ) == .connected
        )
        #expect(
            HomeAppleHealthConnectPolicy.outcomeAfterConnectAttempt(
                didPresentSystemSheet: true,
                hasHealthMetrics: true
            ) == .connected
        )
    }

    @Test func guidanceCopy_pointsAtHealthSharingAndCarbide() {
        #expect(HomeAppleHealthConnectPolicy.guidanceMessage.contains("Health app"))
        #expect(HomeAppleHealthConnectPolicy.guidanceMessage.contains("Sharing"))
        #expect(HomeAppleHealthConnectPolicy.guidanceMessage.contains("Carbide"))
        #expect(HomeAppleHealthConnectPolicy.guidanceMessage.contains("Settings"))
        #expect(!HomeAppleHealthConnectPolicy.guidanceMessage.contains("dismissed or denied"))
        #expect(!HomeAppleHealthConnectPolicy.guidanceMessage.contains("Workout Log AI"))
        #expect(HomeAppleHealthConnectPolicy.unavailableMessage.contains("can’t read Apple Health"))
        #expect(!HomeAppleHealthConnectPolicy.unavailableMessage.contains("Sharing"))
        #expect(HomeAppleHealthConnectPolicy.openSettingsTitle == "Open Settings")
        #expect(HomeAppleHealthConnectPolicy.dismissTitle == "Dismiss")
    }
}
