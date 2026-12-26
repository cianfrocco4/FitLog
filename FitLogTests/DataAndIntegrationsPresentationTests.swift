//
//  DataAndIntegrationsPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct DataAndIntegrationsPresentationTests {

    @Test func switchCopyUsesCarbideAndNamesTheFiveApps() {
        #expect(DataAndIntegrationsPresentation.switchTitle == "Switch to Carbide")
        #expect(DataAndIntegrationsPresentation.switchSectionTitle.contains("Switch to Carbide"))
        #expect(DataAndIntegrationsPresentation.switchDetail.contains("Hevy"))
        #expect(DataAndIntegrationsPresentation.switchDetail.contains("Strong"))
        #expect(DataAndIntegrationsPresentation.switchDetail.contains("Fitbod"))
        #expect(DataAndIntegrationsPresentation.switchDetail.contains("JEFIT"))
        #expect(DataAndIntegrationsPresentation.switchDetail.contains("Boostcamp"))
        #expect(!DataAndIntegrationsPresentation.switchTitle.contains("Workout Log AI"))
        #expect(!DataAndIntegrationsPresentation.switchDetail.contains("FitLog"))
    }

    @Test func sectionTitlesMatchHairlineLayout() {
        #expect(DataAndIntegrationsPresentation.exportSectionTitle == "Export")
        #expect(DataAndIntegrationsPresentation.backupsSectionTitle == "Local backups & snapshots")
        #expect(DataAndIntegrationsPresentation.integrationsSectionTitle == "Integrations / HealthKit")
        #expect(DataAndIntegrationsPresentation.accountSectionTitle == "Account / Reset")
        #expect(DataAndIntegrationsPresentation.healthReadCaption.localizedCaseInsensitiveContains("reads"))
        #expect(DataAndIntegrationsPresentation.resetCaption.contains("Account"))
    }

    @Test func aiAnalysisExportCopyIsFreeAndLocal() {
        #expect(BYOAIAnalysisExportPresentation.rowTitle == "AI Analysis Export")
        #expect(BYOAIAnalysisExportPresentation.localCaption.localizedCaseInsensitiveContains("iphone"))
        #expect(!BYOAIAnalysisExportPresentation.rowTitle.contains("Workout Log AI"))
        #expect(!BYOAIAnalysisExportPresentation.rowDetail.contains("FitLog"))
    }
}
