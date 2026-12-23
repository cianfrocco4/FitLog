//
//  LocalDataSnapshotPresentation.swift
//  FitLog
//
//  Copy and formatting for Local Snapshots & Recovery. Free of SwiftUI so
//  unit tests can lock badges, empty-state copy, and confirmation text.
//

import Foundation

enum LocalDataSnapshotPresentation {
    static let sectionTitle = "Local Snapshots & Recovery"
    static let sectionCaption =
        "\(AppBrand.name) keeps a rolling set of JSON snapshots on this device. They work offline and never leave the phone. Restoring a snapshot replaces current workouts, history, programs, and settings after saving the live data first."

    static let recoveryRowTitle = "Local snapshots"
    static let recoveryRowHint = "Shows saved snapshots and restore tools"
    static let createSnapshotTitle = "Create snapshot now"
    static let createSnapshotHint = "Saves the current data on this device"
    static let undoLastImportTitle = "Undo last import"
    static let undoLastImportHint = "Restores the snapshot taken before the last CSV import"
    static let restoreTitle = "Restore"
    static let restoreConfirmTitle = "Restore this snapshot?"
    static let restoreConfirmAction = "Restore snapshot"
    static let deleteTitle = "Delete"
    static let deleteConfirmTitle = "Delete this snapshot?"
    static let deleteConfirmAction = "Delete snapshot"
    static let emptyTitle = "No local snapshots yet"
    static let emptyMessage =
        "Snapshots stay on this device and work offline. \(AppBrand.name) saves one before imports, restores, and other data changes. You can also create a snapshot now."
    static let sheetTitle = "Local Snapshots"
    static let offlineFooter =
        "Snapshots are stored only on this device. Restoring always saves the current data first so you can reverse it."

    static let eraseAllConfirmTitle = "Erase all app data?"
    static let eraseAllConfirmAction = "Erase everything"
    static let eraseAllConfirmMessage =
        "This removes workouts, history, programs, Coach chats, readiness history, body metrics, and progress photos from this device. A local recovery snapshot is saved on this device first. Restore it from Data & Integrations → Local Snapshots & Recovery, delete snapshots there, or use Delete Account to remove everything permanently. Workouts already written to Apple Health stay in Health until you delete them there. Export a backup first if you need one."
    static let eraseAllFooter =
        "Erase all app data removes workouts, history, programs, Coach chats, readiness, body metrics, and progress photos from this device. A local recovery snapshot stays on this device so you can restore from Data & Integrations → Local Snapshots & Recovery. Delete Account removes snapshots permanently."
    static let eraseAllAccessibilityHint =
        "Saves a local recovery snapshot, then deletes workouts, history, Coach chats, readiness, photos, and other local data from this device"

    static func snapshotCountLabel(_ count: Int) -> String {
        count == 1 ? "1 snapshot" : "\(count) snapshots"
    }

    static func latestSnapshotLabel(
        _ date: Date?,
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> String {
        guard let date else { return "None yet" }
        return formattedTimestamp(date, locale: locale, calendar: calendar, timeZone: timeZone)
    }

    static func recoveryRowValue(
        count: Int,
        latest: Date?,
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> String {
        guard count > 0 else { return "None yet" }
        let countText = snapshotCountLabel(count)
        let latestText = latestSnapshotLabel(latest, locale: locale, calendar: calendar, timeZone: timeZone)
        return "\(countText) · \(latestText)"
    }

    static func reasonBadge(_ reason: LocalDataSnapshotReason) -> String {
        switch reason {
        case .preImport(let sourceName):
            let trimmed = sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "Before import"
            }
            return "Before \(trimmed) import"
        case .preRestore:
            return "Before restore"
        case .preDestructiveAction(let label):
            let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "Before data change"
            }
            return "Before \(trimmed)"
        case .manual:
            return "Manual snapshot"
        }
    }

    static func workoutCountLabel(_ count: Int) -> String {
        count == 1 ? "1 workout" : "\(count) workouts"
    }

    static func exerciseCountLabel(_ count: Int) -> String {
        count == 1 ? "1 exercise" : "\(count) exercises"
    }

    static func fileSizeLabel(_ byteSize: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(max(0, byteSize)), countStyle: .file)
    }

    static func formattedTimestamp(
        _ date: Date,
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
        style.locale = locale
        style.calendar = calendar
        style.timeZone = timeZone
        return date.formatted(style)
    }

    static func restoreConfirmMessage(
        metadata: LocalDataSnapshotMetadata,
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let when = formattedTimestamp(metadata.createdAt, locale: locale, calendar: calendar, timeZone: timeZone)
        return "This replaces the data currently on this device with the snapshot from \(when) (\(workoutCountLabel(metadata.workoutCount)), \(exerciseCountLabel(metadata.exerciseCount))). A safety snapshot of the current data is saved first so you can reverse the restore."
    }

    static func undoConfirmTitle() -> String {
        "Undo last import?"
    }

    static func undoConfirmMessage(
        metadata: LocalDataSnapshotMetadata,
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let when = formattedTimestamp(metadata.createdAt, locale: locale, calendar: calendar, timeZone: timeZone)
        return "This restores the snapshot saved at \(when) with \(workoutCountLabel(metadata.workoutCount)). Imported workouts from the last CSV merge will be removed. A safety snapshot of the current data is saved first."
    }

    static func deleteConfirmMessage(
        metadata: LocalDataSnapshotMetadata,
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let when = formattedTimestamp(metadata.createdAt, locale: locale, calendar: calendar, timeZone: timeZone)
        return "The snapshot from \(when) will be removed from this device. Your current workouts and history stay as they are."
    }

    static func rowAccessibilityLabel(
        metadata: LocalDataSnapshotMetadata,
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let when = formattedTimestamp(metadata.createdAt, locale: locale, calendar: calendar, timeZone: timeZone)
        return "\(reasonBadge(metadata.reason)), \(when), \(workoutCountLabel(metadata.workoutCount)), \(exerciseCountLabel(metadata.exerciseCount)), \(fileSizeLabel(metadata.byteSize))"
    }
}

struct LocalDataSnapshotRowPresentation: Equatable, Identifiable {
    var id: UUID
    var timestampText: String
    var reasonBadge: String
    var workoutCountLabel: String
    var exerciseCountLabel: String
    var fileSizeLabel: String
    var accessibilityLabel: String

    init(
        metadata: LocalDataSnapshotMetadata,
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) {
        id = metadata.id
        timestampText = LocalDataSnapshotPresentation.formattedTimestamp(
            metadata.createdAt,
            locale: locale,
            calendar: calendar,
            timeZone: timeZone
        )
        reasonBadge = LocalDataSnapshotPresentation.reasonBadge(metadata.reason)
        workoutCountLabel = LocalDataSnapshotPresentation.workoutCountLabel(metadata.workoutCount)
        exerciseCountLabel = LocalDataSnapshotPresentation.exerciseCountLabel(metadata.exerciseCount)
        fileSizeLabel = LocalDataSnapshotPresentation.fileSizeLabel(metadata.byteSize)
        accessibilityLabel = LocalDataSnapshotPresentation.rowAccessibilityLabel(
            metadata: metadata,
            locale: locale,
            calendar: calendar,
            timeZone: timeZone
        )
    }
}
