//
//  PlanProgramsRoutinesPresentation.swift
//  FitLog
//
//  Hairline-row copy for the Programs & Routines Plan segment.
//

import Foundation

enum PlanProgramsRowKind: String, Equatable, Sendable {
    case activeProgram
    case weeklyLineup
    case split
    case template
    case buildProgram
}

struct PlanProgramsRowPresentation: Equatable, Identifiable, Sendable {
    var id: String
    var kind: PlanProgramsRowKind
    var title: String
    var subtitle: String
    var systemImage: String
    var workoutId: UUID?
    var splitPresetId: UUID? = nil
    var accessibilityLabel: String
    var accessibilityHint: String
}

struct PlanProgramsRoutinesPresentation: Equatable, Sendable {
    var isEmpty: Bool
    var emptyTitle: String
    var emptyMessage: String
    var programRows: [PlanProgramsRowPresentation]
    var splitRows: [PlanProgramsRowPresentation]
    var templateRows: [PlanProgramsRowPresentation]
    var weeklySets: PlanWeeklySetsPresentation

    static let emptyTitle = "No program yet"
    static let emptyMessage = "Build a weekly program, or save a workout template to assign later."

    static func make(
        dynamicProgramName: String?,
        dynamicBlockSummary: String?,
        cycleWorkoutNames: [(id: UUID, name: String)],
        splitPresets: [(id: UUID, name: String, dayCount: Int)],
        templates: [(id: UUID, name: String, exerciseCount: Int)],
        weeklySets: PlanWeeklySetsPresentation
    ) -> PlanProgramsRoutinesPresentation {
        var programRows: [PlanProgramsRowPresentation] = []

        if let dynamicProgramName, !dynamicProgramName.isEmpty {
            programRows.append(
                PlanProgramsRowPresentation(
                    id: "active-program",
                    kind: .activeProgram,
                    title: dynamicProgramName,
                    subtitle: dynamicBlockSummary ?? "Active program",
                    systemImage: "rectangle.stack.badge.checkmark",
                    workoutId: nil,
                    accessibilityLabel: "Active program, \(dynamicProgramName)",
                    accessibilityHint: "Opens your active program details"
                )
            )
            // Unified entry moved Plan's toolbar off the schedule sheet, so keep
            // Weekly lineup reachable even while a generated program owns the calendar.
            if ProgramBuilderUnifiedEntryFlag.isEnabled() {
                programRows.append(
                    weeklyLineupRow(
                        dayCount: cycleWorkoutNames.count,
                        programOwnsCalendar: true
                    )
                )
            }
        } else if !cycleWorkoutNames.isEmpty {
            programRows.append(weeklyLineupRow(dayCount: cycleWorkoutNames.count))
        } else if ProgramBuilderUnifiedEntryFlag.isEnabled() {
            programRows.append(weeklyLineupRow(dayCount: 0))
        }

        programRows.append(
            PlanProgramsRowPresentation(
                id: "build-program",
                kind: .buildProgram,
                title: ProgramBuilderCopy.planProgramsRowTitle,
                subtitle: "Create or edit a training program",
                systemImage: "calendar.badge.clock",
                workoutId: nil,
                accessibilityLabel: ProgramBuilderCopy.planProgramsRowTitle,
                accessibilityHint: ProgramBuilderUnifiedEntryFlag.isEnabled()
                    ? "Opens Build a program"
                    : "Opens the program builder"
            )
        )

        let lineupRows = cycleWorkoutNames.enumerated().map { index, item in
            PlanProgramsRowPresentation(
                id: "cycle-\(item.id.uuidString)-\(index)",
                kind: .weeklyLineup,
                title: item.name,
                subtitle: "Day \(index + 1) in your split",
                systemImage: "dumbbell",
                workoutId: item.id,
                accessibilityLabel: "\(item.name), day \(index + 1) in your split",
                accessibilityHint: "Opens this workout template"
            )
        }

        let splitRows = splitPresets.map { preset in
            PlanProgramsRowPresentation(
                id: "split-\(preset.id.uuidString)",
                kind: .split,
                title: preset.name,
                subtitle: "\(preset.dayCount) days",
                systemImage: "square.stack.3d.up",
                workoutId: nil,
                splitPresetId: preset.id,
                accessibilityLabel: "\(preset.name), \(preset.dayCount) days",
                accessibilityHint: "Loads this saved split"
            )
        }

        let templateRows = templates.map { template in
            PlanProgramsRowPresentation(
                id: "template-\(template.id.uuidString)",
                kind: .template,
                title: template.name,
                subtitle: template.exerciseCount == 1 ? "1 exercise" : "\(template.exerciseCount) exercises",
                systemImage: "list.bullet.rectangle",
                workoutId: template.id,
                accessibilityLabel: "\(template.name), \(template.exerciseCount) exercises",
                accessibilityHint: "Opens this workout template"
            )
        }

        let isEmpty = dynamicProgramName == nil
            && cycleWorkoutNames.isEmpty
            && splitPresets.isEmpty
            && templates.isEmpty

        return PlanProgramsRoutinesPresentation(
            isEmpty: isEmpty,
            emptyTitle: emptyTitle,
            emptyMessage: emptyMessage,
            programRows: programRows + lineupRows,
            splitRows: splitRows,
            templateRows: templateRows,
            weeklySets: weeklySets
        )
    }

    private static func weeklyLineupRow(
        dayCount: Int,
        programOwnsCalendar: Bool = false
    ) -> PlanProgramsRowPresentation {
        let subtitle: String
        if dayCount == 0 {
            subtitle = programOwnsCalendar
                ? "Your generated program controls this lineup"
                : "Schedule training days"
        } else {
            subtitle = "\(dayCount) training days"
        }
        let accessibilityLabel = dayCount == 0
            ? ProgramBuilderCopy.weeklyLineupTitle
            : "Weekly lineup, \(dayCount) training days"
        return PlanProgramsRowPresentation(
            id: "weekly-lineup",
            kind: .weeklyLineup,
            title: ProgramBuilderCopy.weeklyLineupTitle,
            subtitle: subtitle,
            systemImage: "calendar",
            workoutId: nil,
            accessibilityLabel: accessibilityLabel,
            accessibilityHint: "Opens your weekly schedule and program"
        )
    }
}
