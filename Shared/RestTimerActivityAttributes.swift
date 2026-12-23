//
//  RestTimerActivityAttributes.swift
//  FitLog
//
//  Shared between the app and the Live Activity widget extension (ActivityKit type identity).
//  Live Activity intents, command types, and the in-app command bridge live here so both
//  targets compile the same definitions without adding files to this PBXGroup.
//

import Foundation
import UserNotifications

#if canImport(ActivityKit)
import ActivityKit
#endif

#if canImport(AppIntents)
import AppIntents
#endif

extension Notification.Name {
    /// Posted after a Live Activity rest-timer command is recorded in `UserDefaults.standard`.
    static let fitlogLiveActivityRestCommand = Notification.Name("fitlog.liveActivity.restCommand")
}

/// Shared identifier for the local "rest over" notification so Live Activity intents
/// can reschedule or cancel it from the main app process.
enum RestTimerNotification {
    static let completeIdentifier = "com.fitlog.restTimer.complete"
    static let dontInterruptAudioDefaultsKey = "fitlog.restTimer.dontInterruptAudio"
    static let hapticsOnlyDefaultsKey = "fitlog.restTimer.hapticsOnly"

    /// iOS notification sounds cannot mix or duck another app's audio.
    /// `UNNotificationSound.default` interrupts Spotify and Apple Music, so rest-complete
    /// notifications stay silent when Don't interrupt audio (default on) or Haptics only is on.
    static func restCompleteSound(defaults: UserDefaults = .standard) -> UNNotificationSound? {
        if storedBool(defaults: defaults, key: hapticsOnlyDefaultsKey, default: false) {
            return nil
        }
        if storedBool(defaults: defaults, key: dontInterruptAudioDefaultsKey, default: true) {
            return nil
        }
        return .default
    }

    private static func storedBool(defaults: UserDefaults, key: String, default defaultValue: Bool) -> Bool {
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.bool(forKey: key)
    }
}

enum RestTimerLiveActivityFormatting {
    /// Formats a next-set target such as `"185 lb × 8"` or `"85 kg × 8"`.
    static func nextSetTarget(displayWeight: String, unitLabel: String, reps: Int) -> String? {
        let weight = displayWeight.trimmingCharacters(in: .whitespacesAndNewlines)
        let unit = unitLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !weight.isEmpty, !unit.isEmpty, reps > 0 else { return nil }
        return "\(weight) \(unit) × \(reps)"
    }

    static func setProgressLabel(completedSets: Int, targetSets: Int) -> String {
        let target = max(targetSets, completedSets, 1)
        let completed = min(max(completedSets, 1), target)
        return "Set \(completed) of \(target)"
    }

    static func supersetProgressLabel(fromLetter: String, toLetter: String) -> String {
        "Superset \(fromLetter)→\(toLetter)"
    }

    static func supersetLetter(at index: Int) -> String {
        let scalars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        guard index >= 0 else { return "A" }
        if index < scalars.count {
            return String(scalars[index])
        }
        return "\(index + 1)"
    }
}

enum RestTimerControlAction: Codable, Equatable, Sendable {
    case addSeconds(Int)
    case skip
    case done

    private enum CodingKeys: String, CodingKey {
        case kind
        case seconds
    }

    private enum Kind: String, Codable {
        case addSeconds
        case skip
        case done
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(Kind.self, forKey: .kind)
        switch kind {
        case .addSeconds:
            self = .addSeconds(try container.decode(Int.self, forKey: .seconds))
        case .skip:
            self = .skip
        case .done:
            self = .done
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .addSeconds(let seconds):
            try container.encode(Kind.addSeconds, forKey: .kind)
            try container.encode(seconds, forKey: .seconds)
        case .skip:
            try container.encode(Kind.skip, forKey: .kind)
        case .done:
            try container.encode(Kind.done, forKey: .kind)
        }
    }
}

struct RestTimerControlCommand: Codable, Equatable, Sendable {
    var id: UUID
    var action: RestTimerControlAction
    var issuedAt: Date
    var newEndDate: Date?

    init(
        id: UUID = UUID(),
        action: RestTimerControlAction,
        issuedAt: Date = Date(),
        newEndDate: Date? = nil
    ) {
        self.id = id
        self.action = action
        self.issuedAt = issuedAt
        self.newEndDate = newEndDate
    }
}

/// Wall-clock helpers shared by the Live Activity UI, coordinator, and unit tests.
enum RestTimerLiveActivityClock {
    static let addSecondsStep = 15
    static let maxRemainingSeconds = 600
    static let staleDatePadding: TimeInterval = 30
    static let completedDismissalDelay: TimeInterval = 8

    static func extendedEndDate(
        currentEndDate: Date,
        now: Date = Date(),
        seconds: Int = addSecondsStep
    ) -> Date {
        let extended = max(now, currentEndDate).addingTimeInterval(TimeInterval(seconds))
        let cap = now.addingTimeInterval(TimeInterval(maxRemainingSeconds))
        return min(extended, cap)
    }

    static func staleDate(for endDate: Date) -> Date {
        endDate.addingTimeInterval(staleDatePadding)
    }

    static func completedDismissalDate(for endDate: Date) -> Date {
        endDate.addingTimeInterval(completedDismissalDelay)
    }

    /// Returns a countdown range only when the native timer APIs can render it safely.
    static func safeTimerInterval(
        startedAt: Date,
        endDate: Date,
        isCompleted: Bool
    ) -> ClosedRange<Date>? {
        guard !isCompleted, endDate > startedAt else { return nil }
        return startedAt...endDate
    }

    static func shouldShowCompleted(
        isCompleted: Bool,
        endDate: Date,
        now: Date = Date()
    ) -> Bool {
        isCompleted || now >= endDate
    }
}

#if canImport(ActivityKit)
struct RestTimerActivityAttributes: ActivityAttributes {
    /// Workout name shown on the Lock Screen / Dynamic Island.
    var workoutName: String

    struct ContentState: Codable, Hashable, Sendable {
        var startedAt: Date
        var endDate: Date
        var exerciseName: String
        var nextSetTarget: String?
        var setProgressLabel: String
        var isCompleted: Bool

        init(
            startedAt: Date,
            endDate: Date,
            exerciseName: String,
            nextSetTarget: String?,
            setProgressLabel: String,
            isCompleted: Bool
        ) {
            self.startedAt = startedAt
            self.endDate = endDate
            self.exerciseName = exerciseName
            self.nextSetTarget = nextSetTarget
            self.setProgressLabel = setProgressLabel
            self.isCompleted = isCompleted
        }

        var safeTimerInterval: ClosedRange<Date>? {
            RestTimerLiveActivityClock.safeTimerInterval(
                startedAt: startedAt,
                endDate: endDate,
                isCompleted: isCompleted
            )
        }

        func shouldShowCompleted(at now: Date = Date()) -> Bool {
            RestTimerLiveActivityClock.shouldShowCompleted(
                isCompleted: isCompleted,
                endDate: endDate,
                now: now
            )
        }

        func addingTime(
            seconds: Int,
            now: Date = Date()
        ) -> ContentState {
            var updated = self
            updated.endDate = RestTimerLiveActivityClock.extendedEndDate(
                currentEndDate: endDate,
                now: now,
                seconds: seconds
            )
            updated.isCompleted = false
            return updated
        }

        func completed() -> ContentState {
            var updated = self
            updated.isCompleted = true
            return updated
        }

        private enum CodingKeys: String, CodingKey {
            case startedAt
            case endDate
            case exerciseName
            case nextSetTarget
            case setProgressLabel
            case isCompleted
            case remainingSeconds
            case headline
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt),
               let endDate = try container.decodeIfPresent(Date.self, forKey: .endDate) {
                self.startedAt = startedAt
                self.endDate = endDate
                self.exerciseName = try container.decodeIfPresent(String.self, forKey: .exerciseName)
                    ?? container.decodeIfPresent(String.self, forKey: .headline)
                    ?? "Rest"
                self.nextSetTarget = try container.decodeIfPresent(String.self, forKey: .nextSetTarget)
                self.setProgressLabel = try container.decodeIfPresent(String.self, forKey: .setProgressLabel) ?? ""
                self.isCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
                return
            }

            // Decode compatibility for Live Activities started before the wall-clock upgrade.
            let remaining = max(0, try container.decodeIfPresent(Int.self, forKey: .remainingSeconds) ?? 0)
            let now = Date()
            self.startedAt = now
            self.endDate = now.addingTimeInterval(TimeInterval(remaining))
            self.exerciseName = try container.decodeIfPresent(String.self, forKey: .headline) ?? "Rest"
            self.nextSetTarget = nil
            self.setProgressLabel = ""
            self.isCompleted = remaining <= 0
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(startedAt, forKey: .startedAt)
            try container.encode(endDate, forKey: .endDate)
            try container.encode(exerciseName, forKey: .exerciseName)
            try container.encodeIfPresent(nextSetTarget, forKey: .nextSetTarget)
            try container.encode(setProgressLabel, forKey: .setProgressLabel)
            try container.encode(isCompleted, forKey: .isCompleted)
        }
    }
}
#endif

/// Records Live Activity rest commands in the main app's `UserDefaults` and applies
/// Lock Screen updates immediately from `LiveActivityIntent.perform()`.
final class RestTimerLiveActivityCommandBridge: @unchecked Sendable {
    static let shared = RestTimerLiveActivityCommandBridge()

    static let commandDefaultsKey = "fitlog.liveActivity.restCommand"
    static let commandQueueDefaultsKey = "fitlog.liveActivity.restCommand.queue"
    static let processedIDsDefaultsKey = "fitlog.liveActivity.restCommand.processedIds"
    private static let maxProcessedIDs = 32

    private let lock = NSLock()
    private var defaults: UserDefaults
    private var handler: (@MainActor (RestTimerControlCommand) -> Void)?
    private var performTail: Task<Void, Never>?
    private var actionGeneration: UInt64 = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func useDefaults(_ defaults: UserDefaults) {
        lock.lock()
        self.defaults = defaults
        lock.unlock()
    }

    @MainActor
    func registerHandler(_ handler: @escaping @MainActor (RestTimerControlCommand) -> Void) {
        lock.lock()
        self.handler = handler
        lock.unlock()
    }

    func persist(_ command: RestTimerControlCommand) {
        enqueue(command)
    }

    func enqueue(_ command: RestTimerControlCommand) {
        lock.lock()
        var queue = loadQueueLocked()
        queue.append(command)
        saveQueueLocked(queue)
        if let data = try? JSONEncoder().encode(command) {
            defaults.set(data, forKey: Self.commandDefaultsKey)
        }
        lock.unlock()
    }

    func loadPendingCommand() -> RestTimerControlCommand? {
        lock.lock()
        defer { lock.unlock() }
        if let queued = loadQueueLocked().first {
            return queued
        }
        guard let data = defaults.data(forKey: Self.commandDefaultsKey) else { return nil }
        return try? JSONDecoder().decode(RestTimerControlCommand.self, from: data)
    }

    func drainPendingCommands() -> [RestTimerControlCommand] {
        lock.lock()
        defer { lock.unlock() }
        var queue = loadQueueLocked()
        if queue.isEmpty,
           let data = defaults.data(forKey: Self.commandDefaultsKey),
           let command = try? JSONDecoder().decode(RestTimerControlCommand.self, from: data) {
            queue = [command]
        }
        defaults.removeObject(forKey: Self.commandQueueDefaultsKey)
        defaults.removeObject(forKey: Self.commandDefaultsKey)
        return queue.sorted { $0.issuedAt < $1.issuedAt }
    }

    func clearPendingCommand() {
        lock.lock()
        defaults.removeObject(forKey: Self.commandDefaultsKey)
        defaults.removeObject(forKey: Self.commandQueueDefaultsKey)
        lock.unlock()
    }

    func removeQueuedCommand(id: UUID) {
        lock.lock()
        var queue = loadQueueLocked().filter { $0.id != id }
        if queue.isEmpty {
            defaults.removeObject(forKey: Self.commandQueueDefaultsKey)
            defaults.removeObject(forKey: Self.commandDefaultsKey)
        } else {
            saveQueueLocked(queue)
            if let data = try? JSONEncoder().encode(queue.last) {
                defaults.set(data, forKey: Self.commandDefaultsKey)
            }
        }
        lock.unlock()
    }

    /// Returns `true` the first time `id` is seen, then records it so later reconciles are no-ops.
    @discardableResult
    func markProcessedIfNeeded(_ id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        var processed = processedIDsLocked()
        if processed.contains(id.uuidString) {
            return false
        }
        processed.append(id.uuidString)
        if processed.count > Self.maxProcessedIDs {
            processed.removeFirst(processed.count - Self.maxProcessedIDs)
        }
        defaults.set(processed, forKey: Self.processedIDsDefaultsKey)
        return true
    }

    func hasProcessed(_ id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return processedIDsLocked().contains(id.uuidString)
    }

    func resetProcessedIDs() {
        lock.lock()
        defaults.removeObject(forKey: Self.processedIDsDefaultsKey)
        lock.unlock()
    }

    /// Applies a Live Activity button tap: update/end the activity, persist the command,
    /// keep the local rest notification accurate, then notify the in-app session.
    func perform(action: RestTimerControlAction) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            let previous = performTail
            let task = Task {
                await previous?.value
                await self.performSerialized(action: action)
                continuation.resume()
            }
            performTail = task
            lock.unlock()
        }
    }

    private func performSerialized(action: RestTimerControlAction) async {
        let now = Date()
        var newEndDate: Date?
        let generation = nextActionGeneration()

        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            switch action {
            case .addSeconds(let seconds):
                newEndDate = await extendRunningActivities(by: seconds, now: now)
                if currentActionGeneration() != generation {
                    return
                }
            case .skip, .done:
                await endRunningActivitiesImmediately()
            }
        }
        #endif

        switch action {
        case .addSeconds:
            if currentActionGeneration() != generation {
                return
            }
            if let newEndDate {
                rescheduleRestCompleteNotification(fireAt: newEndDate, now: now)
            }
        case .skip, .done:
            cancelRestCompleteNotification()
        }

        let command = RestTimerControlCommand(
            action: action,
            issuedAt: now,
            newEndDate: newEndDate
        )
        persist(command)
        await deliver(command)
    }

    private func nextActionGeneration() -> UInt64 {
        lock.lock()
        actionGeneration &+= 1
        let value = actionGeneration
        lock.unlock()
        return value
    }

    private func currentActionGeneration() -> UInt64 {
        lock.lock()
        let value = actionGeneration
        lock.unlock()
        return value
    }

    @MainActor
    func reconcilePendingCommand() -> RestTimerControlCommand? {
        reconcilePendingCommands().first
    }

    @MainActor
    func reconcilePendingCommands() -> [RestTimerControlCommand] {
        drainPendingCommands().filter { !hasProcessed($0.id) }
    }

    private func processedIDsLocked() -> [String] {
        defaults.stringArray(forKey: Self.processedIDsDefaultsKey) ?? []
    }

    private func loadQueueLocked() -> [RestTimerControlCommand] {
        guard let data = defaults.data(forKey: Self.commandQueueDefaultsKey) else { return [] }
        return (try? JSONDecoder().decode([RestTimerControlCommand].self, from: data)) ?? []
    }

    private func saveQueueLocked(_ queue: [RestTimerControlCommand]) {
        guard let data = try? JSONEncoder().encode(queue) else { return }
        defaults.set(data, forKey: Self.commandQueueDefaultsKey)
    }

    private func deliver(_ command: RestTimerControlCommand) async {
        await MainActor.run {
            self.lock.lock()
            let handler = self.handler
            self.lock.unlock()
            handler?(command)
            NotificationCenter.default.post(
                name: .fitlogLiveActivityRestCommand,
                object: command
            )
        }
    }

    #if canImport(ActivityKit)
    @available(iOS 16.2, *)
    private func extendRunningActivities(by seconds: Int, now: Date) async -> Date? {
        var latestEndDate: Date?
        for activity in Activity<RestTimerActivityAttributes>.activities {
            let updated = activity.content.state.addingTime(seconds: seconds, now: now)
            latestEndDate = updated.endDate
            let content = ActivityContent(
                state: updated,
                staleDate: RestTimerLiveActivityClock.staleDate(for: updated.endDate)
            )
            await activity.update(content)
        }
        return latestEndDate
    }

    @available(iOS 16.2, *)
    private func endRunningActivitiesImmediately() async {
        for activity in Activity<RestTimerActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
    #endif

    private func rescheduleRestCompleteNotification(fireAt endDate: Date, now: Date) {
        let interval = endDate.timeIntervalSince(now)
        let center = UNUserNotificationCenter.current()
        let id = RestTimerNotification.completeIdentifier
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
        guard interval > 0.5 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Rest Over! 💪"
        content.body = "Time for the next set"
        content.sound = RestTimerNotification.restCompleteSound()
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.add(request)
    }

    private func cancelRestCompleteNotification() {
        let center = UNUserNotificationCenter.current()
        let id = RestTimerNotification.completeIdentifier
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}

#if canImport(AppIntents)
struct AddRestTimeLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Add 15 Seconds"
    static var description = IntentDescription("Add 15 seconds to the rest timer")
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        await RestTimerLiveActivityCommandBridge.shared.perform(action: .addSeconds(15))
        return .result()
    }
}

struct SkipRestTimerLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Skip Rest"
    static var description = IntentDescription("Skip the rest timer")
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        await RestTimerLiveActivityCommandBridge.shared.perform(action: .skip)
        return .result()
    }
}

struct CompleteRestTimerLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Finish Rest"
    static var description = IntentDescription("Finish rest and log the next set")
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        await RestTimerLiveActivityCommandBridge.shared.perform(action: .done)
        return .result()
    }
}
#endif
