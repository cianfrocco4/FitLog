//
//  OnboardingCSVImportTests.swift
//  FitLogTests
//
//  First-run competitor CSV routing: preview stays unsaved, cancel is a no-op,
//  and a confirmed import finishes onboarding onto Home.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite("Onboarding CSV import", .serialized)
@MainActor
struct OnboardingCSVImportTests {

    @Test func startChoiceCopy_surfacesCompetitorImportWithoutAnAccount() {
        #expect(OnboardingCopy.switchingAppsTitle == "Switching from Hevy, Strong, Fitbod…?")
        #expect(OnboardingCopy.switchingAppsDetail.localizedCaseInsensitiveContains("account"))
        #expect(OnboardingCopy.switchingAppsHint.localizedCaseInsensitiveContains("confirm"))
        #expect(FitLogA11yID.onboardingSwitchingApps == "onboarding.switchingApps")
        #expect(OnboardingTelemetryStep.csvImport.rawValue == "csv_import")
        #expect(OnboardingCompletionPath.csvImport.rawValue == "csv_import")
    }

    @Test func beginFileImport_opensPickerAndStaysOnOnboarding() {
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.beginFileImport()
        #expect(coordinator.isFileImporterPresented)
        #expect(coordinator.presentedPreview == nil)
        #expect(coordinator.staysOnOnboarding)
        #expect(!coordinator.didFinishImport)
    }

    @Test func cancelFilePicker_leavesHistoryUnchangedAndStaysOnOnboarding() throws {
        let dm = try makeDataManager()
        let prefs = makePreferences()
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.beginFileImport()
        coordinator.handleImporterCancellation()

        #expect(!coordinator.isFileImporterPresented)
        #expect(coordinator.presentedPreview == nil)
        #expect(coordinator.alertMessage == nil)
        #expect(coordinator.staysOnOnboarding)
        #expect(dm.completedSessions.isEmpty)
        #expect(dm.userWorkouts.isEmpty)
        #expect(!prefs.hasCompletedOnboarding)
    }

    @Test func previewFitbodCSV_doesNotSaveUntilConfirm() throws {
        let dm = try makeDataManager()
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.beginFileImport()
        coordinator.handlePickedData(
            Data(fitbodCSV().utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )

        let preview = try #require(coordinator.presentedPreview?.preview)
        #expect(preview.source == .fitbod)
        #expect(preview.workoutsToImport > 0)
        #expect(coordinator.hasPendingUnsavedImport)
        #expect(coordinator.staysOnOnboarding)
        #expect(dm.completedSessions.isEmpty)
        #expect(dm.userWorkouts.isEmpty)
        #expect(dm.prStore.loadAllForBackup().isEmpty)
    }

    @Test func cancelPreview_discardsPendingImportAndStaysOnOnboarding() throws {
        let dm = try makeDataManager()
        let prefs = makePreferences()
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.handlePickedData(
            Data(fitbodCSV().utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )
        #expect(coordinator.presentedPreview != nil)

        coordinator.cancelPreview()

        #expect(coordinator.presentedPreview == nil)
        #expect(!coordinator.hasPendingUnsavedImport)
        #expect(coordinator.staysOnOnboarding)
        #expect(dm.completedSessions.isEmpty)
        #expect(dm.userWorkouts.isEmpty)
        #expect(!prefs.hasCompletedOnboarding)
    }

    @Test func confirmImport_mergesHistoryRebuildsPRsAndFinishesOnboardingToHome() throws {
        let dm = try makeDataManager()
        let prefs = makePreferences()
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.handlePickedData(
            Data(fitbodCSV().utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )
        #expect(dm.completedSessions.isEmpty)

        let imported = coordinator.confirmImport { data, format, unit, source in
            try dm.dataTransferService.importData(
                data,
                format: format,
                strongPlainWeightUnit: unit,
                sourceOverride: source
            )
        }

        #expect(imported)
        #expect(coordinator.didFinishImport)
        #expect(!coordinator.staysOnOnboarding)
        #expect(coordinator.presentedPreview == nil)
        #expect(!dm.completedSessions.isEmpty)
        #expect(!dm.userWorkouts.isEmpty)
        #expect(!dm.prStore.loadAllForBackup().isEmpty)
        #expect(
            OnboardingCSVImportContinuation.landsOnHomeShowingImportedHistory(
                completedSessionCount: dm.completedSessions.count,
                libraryWorkoutCount: dm.userWorkouts.count
            )
        )

        prefs.markOnboardingComplete()
        #expect(prefs.hasCompletedOnboarding)
        #expect(OnboardingCSVImportContinuation.completionPath == .csvImport)
        #expect(OnboardingCSVImportContinuation.postAction == .homeImportedHistory)
    }

    @Test func hevyCSV_usesPreviewSheetAndDoesNotSaveOnCancel() throws {
        let dm = try makeDataManager()
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.handlePickedData(
            Data(hevyCSV().utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .kilograms
        )

        let preview = try #require(coordinator.presentedPreview?.preview)
        #expect(preview.source == .hevy)
        #expect(preview.selectedWeightUnit == .pounds)
        #expect(dm.completedSessions.isEmpty)

        coordinator.cancelPreview()
        #expect(dm.completedSessions.isEmpty)
        #expect(coordinator.staysOnOnboarding)
    }

    @Test func failedSourceSwitchKeepsPendingMappingOverrides() throws {
        let dm = try makeDataManager()
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.bindRemapStore(UserDefaultsCSVExerciseRemapStore(defaults: UserDefaults(suiteName: "fitlog.tests.onboarding.remap.\(UUID().uuidString)")!))
        coordinator.handlePickedData(
            Data(hevyCSV().utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )
        let preview = try #require(coordinator.presentedPreview?.preview)
        let row = try #require(preview.mappingRows.first)
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        coordinator.remapImportedExercise(
            row,
            to: bench,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm)
        )
        #expect(coordinator.pendingMappingOverrides.count == 1)

        coordinator.changePreviewSource(
            .fitbod,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm)
        )

        #expect(coordinator.presentedPreview?.preview.source == .hevy)
        #expect(coordinator.previewErrorMessage != nil)
        #expect(coordinator.pendingMappingOverrides.count == 1)
        #expect(coordinator.pendingMappingOverrides.first?.decision == CSVExerciseMappingDecision.link(
            exerciseID: bench.id,
            displayName: bench.name
        ))
        #expect(dm.completedSessions.isEmpty)
    }

    @Test func unsupportedAndInvalidFiles_reuseExistingImportMessaging() throws {
        let dm = try makeDataManager()
        let coordinator = OnboardingCSVImportCoordinator()

        coordinator.handlePickedData(
            Data("{}".utf8),
            format: .json,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )
        #expect(coordinator.presentedPreview == nil)
        #expect(coordinator.alertMessage == "Import failed: \(DataTransferError.unsupportedFormat.localizedDescription)")
        #expect(dm.completedSessions.isEmpty)
        #expect(coordinator.staysOnOnboarding)

        coordinator.alertMessage = nil
        coordinator.handlePickedData(
            Data(fitlogCSV().utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )
        #expect(coordinator.presentedPreview == nil)
        #expect(coordinator.alertMessage == "Import failed: \(DataTransferError.invalidCSV.localizedDescription)")
        #expect(dm.completedSessions.isEmpty)

        coordinator.alertMessage = nil
        coordinator.handlePickedData(
            Data("not,a,workout,file\n1,2,3,4".utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )
        #expect(coordinator.presentedPreview == nil)
        #expect(coordinator.alertMessage?.hasPrefix("Import failed:") == true)
        #expect(dm.completedSessions.isEmpty)
        #expect(coordinator.staysOnOnboarding)
    }

    @Test func ambiguousBoostcampStrongFile_keepsKilogramPreference() throws {
        let dm = try makeDataManager()
        let coordinator = OnboardingCSVImportCoordinator()
        let csv = """
        Date,Workout Name,Exercise Name,Set Order,Weight,Reps,RPE,Notes,RIR
        2026-12-18 07:30:00,Push,Barbell Bench Press,1,100,8,8,Top set,2
        """
        let detection = DataTransferService.inspectCSVSource(in: Data(csv.utf8))
        #expect(detection.isAmbiguous)

        coordinator.handlePickedData(
            Data(csv.utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .kilograms
        )

        let preview = try #require(coordinator.presentedPreview?.preview)
        if preview.source == .strong {
            #expect(preview.selectedWeightUnit == .pounds)
            let strongSet = try #require(preview.summary.sessions.first?.exerciseLogs.first?.loggedSets.first)
            #expect(strongSet.weight == 100)
        }
        #expect(coordinator.previewUnit(for: .boostcamp) == .kilograms)
        #expect(coordinator.previewUnit(for: .strong) == .pounds)

        coordinator.changePreviewWeightUnit(
            .kilograms,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm)
        )
        coordinator.changePreviewSource(
            .strong,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm)
        )
        #expect(coordinator.presentedPreview?.preview.source == .strong)
        #expect(coordinator.presentedPreview?.preview.selectedWeightUnit == .pounds)

        coordinator.changePreviewSource(
            .boostcamp,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm)
        )
        let boostcampPreview = try #require(coordinator.presentedPreview?.preview)
        #expect(boostcampPreview.source == .boostcamp)
        #expect(boostcampPreview.selectedWeightUnit == .kilograms)
        let set = try #require(boostcampPreview.summary.sessions.first?.exerciseLogs.first?.loggedSets.first)
        #expect(abs(set.weight - (100 * WeightStoreConversion.poundsPerKilogram)) < 0.05)
        #expect(dm.completedSessions.isEmpty)
        #expect(coordinator.staysOnOnboarding)
    }

    @Test func sourceChange_preservesChosenJEFITKilograms() throws {
        let dm = try makeDataManager()
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.handlePickedData(
            Data(jefitFlatCSV().utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )
        let preview = try #require(coordinator.presentedPreview?.preview)
        #expect(preview.source == .jefit)

        coordinator.changePreviewWeightUnit(
            .kilograms,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm)
        )
        #expect(coordinator.presentedPreview?.preview.selectedWeightUnit == .kilograms)

        coordinator.changePreviewSource(
            .boostcamp,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm)
        )
        coordinator.changePreviewSource(
            .jefit,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm)
        )
        #expect(coordinator.presentedPreview?.preview.source == .jefit)
        #expect(coordinator.presentedPreview?.preview.selectedWeightUnit == .kilograms)
        let set = try #require(
            coordinator.presentedPreview?.preview.summary.sessions.first?.exerciseLogs.first?.loggedSets.first
        )
        #expect(abs(set.weight - (80 * WeightStoreConversion.poundsPerKilogram)) < 0.05)
        #expect(dm.completedSessions.isEmpty)
    }

    @Test func failedPreviewImport_defersAlertUntilSheetDismissesAndSavesNothing() throws {
        let dm = try makeDataManager()
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.handlePickedData(
            Data(fitbodCSV().utf8),
            format: .csv,
            library: dm.globalExercises,
            existingSessionKeys: sessionKeys(dm),
            defaultUnit: .pounds
        )
        #expect(coordinator.presentedPreview != nil)

        let imported = coordinator.confirmImport { _, _, _, _ in
            throw DataTransferError.emptyImport
        }

        #expect(!imported)
        #expect(coordinator.alertMessage == nil)
        #expect(coordinator.presentedPreview == nil)
        #expect(coordinator.staysOnOnboarding)
        #expect(dm.completedSessions.isEmpty)

        coordinator.presentDeferredImportResult()
        #expect(coordinator.alertMessage == "Import failed: \(DataTransferError.emptyImport.localizedDescription)")
        #expect(dm.completedSessions.isEmpty)
        #expect(coordinator.staysOnOnboarding)
    }

    @Test func userCancelledPickerError_doesNotSurfaceAnAlert() {
        let coordinator = OnboardingCSVImportCoordinator()
        coordinator.beginFileImport()
        coordinator.handleImporterFailure(CocoaError(.userCancelled))
        #expect(coordinator.alertMessage == nil)
        #expect(coordinator.staysOnOnboarding)
        #expect(coordinator.presentedPreview == nil)
    }

    // MARK: - Fixtures

    private func makeDataManager() throws -> DataManager {
        let schema = Schema(FitLogSchemaV6.models)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return DataManager(modelContainer: container)
    }

    private func makePreferences() -> UserPreferences {
        let suite = UserDefaults(suiteName: "fitlog.tests.onboarding.csv.\(UUID().uuidString)")!
        return UserPreferences(defaults: suite)
    }

    private func sessionKeys(_ dm: DataManager) -> Set<String> {
        Set(
            dm.completedSessions.map {
                DataTransferService.importedSessionIdentity(start: $0.startTime, workoutName: $0.workout.name)
            }
        )
    }

    private func fitbodCSV() -> String {
        """
        Date,Exercise,Reps,Weight(kg),Duration(s),Distance(m),Incline,Resistance,isWarmup,Note,multiplier
        2026-12-18 12:30:52 +0000,Barbell Bench Press,10,40.8233133,0,0,0,0,TRUE,Warm-up,1
        2026-12-18 12:30:52 +0000,Barbell Bench Press,8,61.23496995,0,0,0,0,FALSE,,1
        2026-12-18 12:30:52 +0000,Pull Up,8,0,0,0,0,0,FALSE,Bodyweight,1
        2026-12-19 18:00:00 +0000,Barbell Squat,5,83.91458845,0,0,0,0,FALSE,,1
        not-a-date,Broken Lift,5,60,0,0,0,0,FALSE,,1
        """
    }

    private func hevyCSV() -> String {
        """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Bench Press (Barbell),0,normal,135,8,
        """
    }

    private func jefitFlatCSV() -> String {
        """
        date,ename,weight,reps,note
        2026-12-18,Barbell Bench Press,80,6,Paused
        2026-12-18,Pull Up,0,12,Bodyweight
        """
    }

    private func fitlogCSV() -> String {
        """
        type,id,date,workout,exercise,weight,reps,restTime,isWarmup,dropVolume,sessionVolume,sessionDurationSeconds
        set,11111111-1111-1111-1111-111111111111,2026-12-18T08:00:00Z,Push,Bench,135,8,90,0,0,1080,1800
        """
    }
}
