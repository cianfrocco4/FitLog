//
//  DataManagerTestSupport.swift
//  FitLogTests
//
//  Shared helpers for DataManager characterization tests (Phase 1 PR 0).
//

import Foundation
import SwiftData
@testable import FitLog

enum DataManagerTestSupport {
    /// Matches the app: V6 schema + migration plan (`FitLogApp.openContainerWithRecovery`).
    @MainActor
    static func inMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: schema,
            migrationPlan: FitLogMigrationPlan.self,
            configurations: config
        )
    }

    /// Disk-backed temp store for true cold-reopen tests. Caller removes the directory.
    @MainActor
    static func diskContainer() throws -> (container: ModelContainer, directory: URL, storeURL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FitLogDMChar_\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let storeURL = directory.appending(path: "FitLogData.store")
        let container = try openDiskContainer(storeURL: storeURL)
        return (container, directory, storeURL)
    }

    @MainActor
    static func openDiskContainer(storeURL: URL) throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
        return try ModelContainer(
            for: schema,
            migrationPlan: FitLogMigrationPlan.self,
            configurations: config
        )
    }

    @MainActor
    static func makeManager(container: ModelContainer) -> DataManager {
        let suite = "fitlog.tests.dm.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return DataManager(
            modelContainer: container,
            limitationStore: UserDefaultsLimitationStore(defaults: defaults)
        )
    }

    /// Body metrics and progress photos live in Application Support, shared across tests.
    static func resetSharedBodyMetricsDisk() {
        BodyMetricsStore().eraseAll()
    }

    static func removeItem(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func rotatingBackupDirectory() -> URL {
        URL.applicationSupportDirectory.appending(path: "Backups", directoryHint: .isDirectory)
    }

    static func rotatingBackupFileNames() -> [String] {
        rotatingBackupFileURLs().map(\.lastPathComponent).sorted()
    }

    static func rotatingBackupFileURLs() -> [URL] {
        let dir = rotatingBackupDirectory()
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return urls.filter { $0.lastPathComponent.hasPrefix("backup_") && $0.pathExtension.lowercased() == "json" }
    }

    /// Name + mtime + size so a same-second overwrite is still visible.
    static func rotatingBackupFingerprints() -> [String: String] {
        var fingerprints: [String: String] = [:]
        for url in rotatingBackupFileURLs() {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let mtime = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
            let size = values?.fileSize ?? -1
            fingerprints[url.lastPathComponent] = "\(mtime)|\(size)"
        }
        return fingerprints
    }

    static func decodeRotatingBackups() -> [BackupSnapshot] {
        rotatingBackupFileURLs().compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(BackupSnapshot.self, from: data)
        }
    }

    static func sampleSplitDays() -> [SplitBuilderEditableDay] {
        [
            SplitBuilderEditableDay(
                name: "Push",
                focus: "Chest",
                slots: [
                    SplitBuilderEditableSlot(
                        label: "Bench Press",
                        targetMuscleNames: ["chest"],
                        sets: 3,
                        reps: "5"
                    )
                ]
            )
        ]
    }

    static func sampleDynamicProgramState(
        name: String = "Characterization Block",
        sessionsPerWeek: Int = 4
    ) -> DynamicProgramState {
        let slot = SplitBuilderEditableSlot(
            label: "Bench Press",
            targetMuscleNames: ["chest"],
            sets: 3,
            reps: "8"
        )
        let template = BlockWeeklyTemplate(dayName: "Push", focus: "Chest", slots: [slot])
        let block = ProgramBlock(
            name: "Base",
            focus: BlockFocus(kind: .general, emphasisLabel: ""),
            durationWeeks: 4,
            weeklyTemplates: [template],
            progressionStrategy: .doubleProgression
        )
        let program = DynamicProgram(
            name: name,
            blocks: [block],
            defaultSessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: [2, 4, 6],
            busyDayPolicy: .skip
        )
        return DynamicProgramState(program: program, anchorDate: Date())
    }

    static func completedSession(
        id: UUID = UUID(),
        workout: Workout,
        startTime: Date,
        endTime: Date? = nil
    ) -> WorkoutSession {
        WorkoutSession(
            id: id,
            workout: workout,
            startTime: startTime,
            endTime: endTime ?? startTime.addingTimeInterval(3600),
            exerciseLogs: []
        )
    }

    static func inProgressSession(
        id: UUID = UUID(),
        workout: Workout,
        startTime: Date
    ) -> WorkoutSession {
        WorkoutSession(
            id: id,
            workout: workout,
            startTime: startTime,
            endTime: nil,
            exerciseLogs: []
        )
    }

    static func samplePersonalRecord(exerciseId: UUID) -> BackupPersonalRecord {
        BackupPersonalRecord(
            prId: UUID(),
            exerciseId: exerciseId,
            kindRaw: PRKind.maxWeight.rawValue,
            value: 185,
            setId: UUID(),
            sessionId: UUID(),
            achievedAt: Date()
        )
    }

    static func datesMatch(_ lhs: Date, _ rhs: Date, tolerance: TimeInterval = 1.0) -> Bool {
        abs(lhs.timeIntervalSince1970 - rhs.timeIntervalSince1970) <= tolerance
    }
}
