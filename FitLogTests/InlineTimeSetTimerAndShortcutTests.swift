//
//  InlineTimeSetTimerAndShortcutTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor struct InlineTimeSetTimerAndShortcutTests {
    @Test func timer_startPauseResume_usesDateDelta() {
        let logId = UUID()
        var timer = InlineTimeSetTimerState()
        let t0 = Date(timeIntervalSince1970: 1_000)

        timer.start(at: t0, logId: logId)
        #expect(timer.isRunning)
        #expect(timer.elapsedSeconds(at: t0.addingTimeInterval(42)) == 42)

        timer.pause(at: t0.addingTimeInterval(42))
        #expect(!timer.isRunning)
        #expect(timer.elapsedSeconds(at: t0.addingTimeInterval(90)) == 42)

        timer.resume(at: t0.addingTimeInterval(90), logId: logId)
        #expect(timer.elapsedSeconds(at: t0.addingTimeInterval(100)) == 52)
    }

    @Test func timer_backgroundDateDelta_doesNotTickCount() {
        let logId = UUID()
        var timer = InlineTimeSetTimerState()
        let start = Date(timeIntervalSince1970: 5_000)
        timer.start(at: start, logId: logId)

        // App was backgrounded; wall-clock advanced 75s with no ticks delivered.
        let resumed = start.addingTimeInterval(75)
        #expect(timer.elapsedSeconds(at: resumed) == 75)
        #expect(timer.formattedElapsed(at: resumed) == "01:15")
    }

    @Test func timer_logInPlace_prefersElapsedSeconds() {
        let logId = UUID()
        var timer = InlineTimeSetTimerState()
        let start = Date(timeIntervalSince1970: 2_000)
        timer.start(at: start, logId: logId)
        timer.pause(at: start.addingTimeInterval(42))

        #expect(timer.loggedSeconds(at: start.addingTimeInterval(50), manualDraftSeconds: 10) == 42)
        #expect(timer.loggedSeconds(at: start.addingTimeInterval(50), manualDraftSeconds: 0) == 42)
    }

    @Test func timer_manualDraftUsedWhenHoldNeverStarted() {
        let timer = InlineTimeSetTimerState()
        #expect(timer.loggedSeconds(at: Date(timeIntervalSince1970: 10), manualDraftSeconds: 30) == 30)
    }

    @Test func timer_resetOnLogExerciseSwitchAndWorkoutEnd() {
        let first = UUID()
        let second = UUID()
        var timer = InlineTimeSetTimerState()
        let start = Date(timeIntervalSince1970: 3_000)
        timer.start(at: start, logId: first)
        timer.pause(at: start.addingTimeInterval(12))

        timer.reset()
        #expect(timer.elapsedSeconds(at: start.addingTimeInterval(20)) == 0)
        #expect(timer.logId == nil)
        #expect(!timer.isRunning)

        timer.start(at: start, logId: first)
        timer.resetIfSwitching(to: second)
        #expect(timer.logId == nil)
        #expect(!timer.isRunning)
        #expect(timer.accumulatedSeconds == 0)

        timer.start(at: start, logId: first)
        timer.reset()
        #expect(timer.snapshot().elapsedSeconds(at: start.addingTimeInterval(8)) == 0)
    }

    @Test func timer_formatsMinutesAndHoursWithoutWrappingTokens() {
        #expect(InlineTimeSetTimerFormatting.formatHoldDuration(seconds: 0) == "00:00")
        #expect(InlineTimeSetTimerFormatting.formatHoldDuration(seconds: 42) == "00:42")
        #expect(InlineTimeSetTimerFormatting.formatHoldDuration(seconds: 12 * 60 + 34) == "12:34")
        #expect(InlineTimeSetTimerFormatting.formatHoldDuration(seconds: 3_725) == "1:02:05")
    }

    @Test func timer_displayAndLogShareTheTimedSecondsCap() {
        var timer = InlineTimeSetTimerState()
        let start = Date(timeIntervalSince1970: 8_000)
        timer.start(at: start, logId: UUID())
        let pastCap = start.addingTimeInterval(TimeInterval(InlineSetStepperMath.maxTimedSeconds + 125))
        #expect(timer.elapsedSeconds(at: pastCap) == InlineSetStepperMath.maxTimedSeconds)
        #expect(timer.formattedElapsed(at: pastCap) == "1:00:00")
        #expect(timer.loggedSeconds(at: pastCap, manualDraftSeconds: 0) == InlineSetStepperMath.maxTimedSeconds)
    }

    @Test func timer_ownsOnlyTheLogThatStartedTheHold() {
        let owner = UUID()
        var timer = InlineTimeSetTimerState()
        timer.start(at: Date(timeIntervalSince1970: 9_000), logId: owner)
        #expect(timer.owns(owner))
        #expect(!timer.owns(UUID()))
    }

    @Test func timer_manualEditorSeedMatchesLoggedHoldWhenDraftIsStale() {
        let logId = UUID()
        var timer = InlineTimeSetTimerState()
        let start = Date(timeIntervalSince1970: 6_000)
        let priorDraft = 60

        timer.start(at: start, logId: logId)
        timer.pause(at: start.addingTimeInterval(25))
        timer.beginManualEditing(at: start.addingTimeInterval(25))

        let editorSeconds = timer.manualEditSeconds(
            at: start.addingTimeInterval(25),
            logId: logId,
            draftSeconds: priorDraft
        )
        timer.applyManualSeconds(editorSeconds, logId: logId)

        #expect(editorSeconds == 25)
        #expect(timer.elapsedSeconds(at: start.addingTimeInterval(40)) == 25)
        #expect(
            timer.loggedSeconds(
                at: start.addingTimeInterval(40),
                manualDraftSeconds: editorSeconds
            ) == 25
        )
        #expect(editorSeconds != priorDraft)
    }

    @Test func timer_stepperSecondsReplaceElapsedHold() {
        let logId = UUID()
        var timer = InlineTimeSetTimerState()
        let start = Date(timeIntervalSince1970: 4_000)
        timer.start(at: start, logId: logId)
        timer.applyStepperSeconds(18, logId: logId)
        #expect(!timer.isRunning)
        #expect(timer.elapsedSeconds(at: start.addingTimeInterval(40)) == 18)
        #expect(timer.loggedSeconds(at: start.addingTimeInterval(40), manualDraftSeconds: 18) == 18)
    }

    @Test func shortcut_coldLaunchQueuesUntilConsumed() {
        let inbox = QuickWorkoutShortcutInbox()
        inbox.enqueue(type: QuickWorkoutShortcut.typeIdentifier)
        #expect(inbox.pendingType == QuickWorkoutShortcut.typeIdentifier)
        #expect(inbox.consume() == QuickWorkoutShortcut.typeIdentifier)
        #expect(inbox.pendingType == nil)
        #expect(inbox.consume() == nil)
    }

    @Test func shortcut_warmLaunchRoutesImmediately() {
        #expect(
            QuickWorkoutShortcutRouter.route(
                type: QuickWorkoutShortcut.typeIdentifier,
                isWorkoutInProgress: false
            ) == .startEmptyWorkout
        )
    }

    @Test func shortcut_activeWorkoutIsIdempotentResume() {
        #expect(
            QuickWorkoutShortcutRouter.route(
                type: QuickWorkoutShortcut.typeIdentifier,
                isWorkoutInProgress: true
            ) == .resumeActiveWorkout
        )
    }

    @Test func shortcut_unknownTypeIsIgnored() {
        #expect(
            QuickWorkoutShortcutRouter.route(
                type: "com.carbide.unknown",
                isWorkoutInProgress: false
            ) == .ignored
        )
        #expect(
            QuickWorkoutShortcutRouter.route(
                type: "com.carbide.unknown",
                isWorkoutInProgress: true
            ) == .ignored
        )
    }

    @Test func shortcut_emptyWorkoutStartsAndDoesNotClobberActiveSession() throws {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataManager = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataManager)

        vm.startEmptyWorkout()
        #expect(vm.isInProgress)
        #expect(vm.currentSession?.workout.name == "Quick workout")
        #expect(vm.currentSession?.exerciseLogs.isEmpty == true)
        let sessionId = vm.currentSession?.id

        vm.startEmptyWorkout()
        #expect(vm.currentSession?.id == sessionId)

        let exercise = Exercise(
            id: UUID(),
            name: "Plank",
            description: "Hold",
            targetedMuscles: [.core]
        )
        vm.appendExerciseToSession(
            exercise: exercise,
            recommendedSets: 3,
            recommendedReps: "45",
            configurationFields: [],
            recommendedConfigBySet: [[:], [:], [:]]
        )
        #expect(vm.currentSession?.exerciseLogs.count == 1)
        #expect(vm.currentSession?.activeExerciseIds == [exercise.id])
    }

    @Test func pullUpSheet_isolatesInlineTimeSetTimerTicks() throws {
        guard let sheet = try sourceFile("FitLog/CurrentWorkoutPullUpSheet.swift") else { return }
        guard let leaf = try sourceFile("FitLog/Features/ActiveWorkout/Views/IsolatedInlineTimeSetTimerButton.swift") else { return }

        #expect(!sheet.contains("Timer.publish"))
        #expect(sheet.contains("IsolatedInlineTimeSetTimerButton"))
        #expect(sheet.contains("InlineTimeSetTimerState"))
        #expect(leaf.contains("TimelineView"))
        #expect(leaf.contains(".periodic("))
        #expect(leaf.contains(".monospacedDigit()"))
        #expect(leaf.contains(".lineLimit(1)"))
        #expect(leaf.contains(".fixedSize(horizontal: true, vertical: false)"))
        #expect(leaf.contains(".carbideTapTarget()"))
        #expect(leaf.contains("ignoreToggleAfterLongPress"))
        #expect(sheet.contains("timeSetTimer.owns(logId)"))
        #expect(sheet.contains("applyStepperSeconds"))
        #expect(sheet.contains("manualEditSeconds"))
    }

    private func sourceFile(_ relativePath: String) throws -> String? {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }
}
