//
//  ProgramReviewPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ProgramReviewPresentationTests {
    @Test func looksGood_whenValidationAndSuggestionsAreClear() {
        let kind = ProgramReviewPresentation.statusKind(
            validation: .empty,
            suggestionCount: 0
        )
        #expect(kind == .looksGood)
        #expect(ProgramReviewPresentation.looksGoodTitle == "Looks good")
        #expect(
            ProgramReviewPresentation.noticeSummary(validation: .empty, suggestionCount: 0)
                == "Looks good"
        )
    }

    @Test func needsAttention_whenWarningsOrSuggestionsExist() {
        let warnings = ProgramValidationResult(
            blockingIssues: [],
            warningIssues: ["Push has a slot with no label or exercise — assign before logging."]
        )
        #expect(
            ProgramReviewPresentation.statusKind(validation: warnings, suggestionCount: 0)
                == .needsAttention
        )
        #expect(
            ProgramReviewPresentation.statusKind(validation: .empty, suggestionCount: 1)
                == .needsAttention
        )
        #expect(
            ProgramReviewPresentation.noticeSummary(validation: warnings, suggestionCount: 0)
                == "1 note"
        )
    }

    @Test func blockingIssues_useFixCopy() {
        let blocking = ProgramValidationResult(
            blockingIssues: ["Add a program name in the Essentials step before saving."],
            warningIssues: []
        )
        #expect(
            ProgramReviewPresentation.statusKind(validation: blocking, suggestionCount: 0)
                == .needsAttention
        )
        #expect(
            ProgramReviewPresentation.noticeSummary(validation: blocking, suggestionCount: 0)
                == "1 issue to fix"
        )
    }

    @Test func headerMetadata_usesAccurateRotationCadence() {
        let repeating = sampleProgram(templateCount: 4, sessionsPerWeek: 4, weeks: 8)
        #expect(
            ProgramReviewPresentation.headerMetadata(for: repeating)
                == "4 days/week · 8 weeks · Same workouts each week"
        )

        let rolling = sampleProgram(templateCount: 6, sessionsPerWeek: 4, weeks: 8)
        #expect(
            ProgramReviewPresentation.headerMetadata(for: rolling)
                == "4 days/week · 8 weeks · Rolling 6-workout rotation · 4 days/week"
        )
        #expect(ProgramReviewPresentation.viewFullCalendarTitle == "View full calendar")
        #expect(ProgramReviewPresentation.saveToPlanTitle == "Save to Plan")
        #expect(ProgramReviewPresentation.screenTitle == "Review program")
    }

    @Test func headerMetadata_pluralizesOneDayAndFlagsMixedRotations() {
        let oneDay = sampleProgram(templateCount: 1, sessionsPerWeek: 1, weeks: 1)
        #expect(
            ProgramReviewPresentation.headerMetadata(for: oneDay)
                == "1 day/week · 1 week · Same workouts each week"
        )

        var mixed = sampleProgram(templateCount: 4, sessionsPerWeek: 4, weeks: 4)
        mixed.blocks.append(
            ProgramBlock(
                name: "Peak",
                focus: BlockFocus(kind: .strength, emphasisLabel: ""),
                durationWeeks: 4,
                weeklyTemplates: (0 ..< 6).map { BlockWeeklyTemplate(dayName: "Day \($0 + 1)", focus: "", slots: []) },
                progressionStrategy: .doubleProgression
            )
        )
        #expect(
            ProgramReviewPresentation.headerMetadata(for: mixed)
                == "4 days/week · 8 weeks · Rotation varies by phase"
        )
    }

    @Test func noticeItems_includeValidationAndSuggestionMessages() {
        let validation = ProgramValidationResult(
            blockingIssues: ["Program has no training blocks."],
            warningIssues: ["Empty day"]
        )
        let suggestion = ProgramReviewSuggestion(
            id: "deload",
            message: "Programs 8+ weeks often benefit from a planned deload phase.",
            fixSummary: nil,
            action: .addDeloadPhase,
            blockIndex: nil,
            severity: .note
        )
        let items = ProgramReviewPresentation.noticeItems(
            validation: validation,
            suggestions: [suggestion]
        )
        #expect(items.contains("Program has no training blocks."))
        #expect(items.contains("Empty day"))
        #expect(items.contains(suggestion.message))
    }

    private func sampleProgram(templateCount: Int, sessionsPerWeek: Int, weeks: Int) -> DynamicProgram {
        let templates = (0 ..< templateCount).map { index in
            BlockWeeklyTemplate(dayName: "Day \(index + 1)", focus: "", slots: [])
        }
        return DynamicProgram(
            name: "Sample",
            blocks: [
                ProgramBlock(
                    name: "Build",
                    focus: BlockFocus(kind: .general, emphasisLabel: ""),
                    durationWeeks: weeks,
                    weeklyTemplates: templates,
                    progressionStrategy: .doubleProgression
                ),
            ],
            defaultSessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: [],
            busyDayPolicy: .skip
        )
    }
}
