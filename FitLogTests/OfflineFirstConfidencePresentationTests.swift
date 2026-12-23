//
//  OfflineFirstConfidencePresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct OfflineFirstConfidencePresentationTests {

    @Test func coreCopyMentionsOfflineLoggingHistoryPlanAndOnDeviceStorage() {
        for copy in OfflineFirstConfidencePresentation.allUserFacingCopy {
            #expect(copy.localizedCaseInsensitiveContains("offline"))
            #expect(copy.localizedCaseInsensitiveContains("History"))
            #expect(copy.localizedCaseInsensitiveContains("Plan"))
            #expect(
                copy.localizedCaseInsensitiveContains("log")
                    || copy.localizedCaseInsensitiveContains("logging")
            )
            #expect(
                copy.localizedCaseInsensitiveContains("this iPhone")
                    || copy.localizedCaseInsensitiveContains("on this device")
                    || copy.localizedCaseInsensitiveContains("stored on")
            )
        }

        #expect(
            OfflineFirstConfidencePresentation.onboardingFooter
                .localizedCaseInsensitiveContains("No account required")
        )
        #expect(
            OfflineFirstConfidencePresentation.dataAndIntegrationsNote
                .localizedCaseInsensitiveContains("No account is required")
        )
    }

    @Test func dataNoteNamesOptionalNetworkFeaturesWithoutBlanketOfflineClaims() {
        let note = OfflineFirstConfidencePresentation.dataAndIntegrationsNote
        #expect(note.localizedCaseInsensitiveContains("AI Coach"))
        #expect(note.localizedCaseInsensitiveContains("form guides"))
        #expect(note.localizedCaseInsensitiveContains("Apple Health"))
        #expect(note.localizedCaseInsensitiveContains("Premium"))
        #expect(note.localizedCaseInsensitiveContains("network"))
        #expect(note.localizedCaseInsensitiveContains("on launch"))
        #expect(!note.localizedCaseInsensitiveContains("only when you use them"))
        #expect(note.localizedCaseInsensitiveContains("Apple Health sync stays on this iPhone"))
    }

    @Test func copyDoesNotOverclaimPrivacyLabel() {
        for copy in OfflineFirstConfidencePresentation.allUserFacingCopy {
            #expect(!OfflineFirstConfidencePresentation.containsPrivacyOverclaim(copy))
            for phrase in OfflineFirstConfidencePresentation.forbiddenOverclaimPhrases {
                #expect(
                    !copy.localizedCaseInsensitiveContains(phrase),
                    "Copy must not contain overclaim '\(phrase)': \(copy)"
                )
            }
        }

        #expect(OfflineFirstConfidencePresentation.containsPrivacyOverclaim("We collect nothing."))
        #expect(OfflineFirstConfidencePresentation.containsPrivacyOverclaim("No data collected."))
        #expect(OfflineFirstConfidencePresentation.containsPrivacyOverclaim("Zero data ever leaves your device."))
        #expect(
            !OfflineFirstConfidencePresentation.containsPrivacyOverclaim(
                OfflineFirstConfidencePresentation.dataAndIntegrationsNote
            )
        )
    }

    @Test func visibilityStaysOffHomeAndOnTrustSurfaces() {
        #expect(!OfflineFirstConfidencePresentation.isVisible(on: .home))
        #expect(OfflineFirstConfidencePresentation.isVisible(on: .dataAndIntegrations))
        #expect(OfflineFirstConfidencePresentation.isVisible(on: .onboardingWelcome))
        #expect(OfflineFirstConfidencePresentation.isVisible(on: .home) == false)
        #expect(
            OfflineFirstConfidencePresentation.copy(for: .home) == nil
        )
        #expect(
            OfflineFirstConfidencePresentation.copy(for: .dataAndIntegrations)
                == OfflineFirstConfidencePresentation.dataAndIntegrationsNote
        )
        #expect(
            OfflineFirstConfidencePresentation.copy(for: .onboardingWelcome)
                == OfflineFirstConfidencePresentation.onboardingFooter
        )
    }
}
