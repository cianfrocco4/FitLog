//
//  LimitationReviewTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@MainActor
struct LimitationReviewTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()

    @Test func r1_reviewDateYesterdayStaysActiveAndIsDue() {
        let now = date(year: 2026, month: 12, day: 20)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        let store = InMemoryLimitationStore()
        let model = TrainingLimitationsModel(store: store)
        let limitation = TrainingLimitation(
            region: .shoulder,
            mode: .avoid,
            reviewDate: yesterday
        )
        model.upsert(limitation)

        #expect(model.limitations.first?.status == .active)
        #expect(model.dueForReview(asOf: now, calendar: calendar).map(\.id) == [limitation.id])
        #expect(model.active.map(\.id) == [limitation.id])
    }

    @Test func r2_snoozedUntilTomorrowIsNotDue() {
        let now = date(year: 2026, month: 12, day: 20)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let store = InMemoryLimitationStore()
        let model = TrainingLimitationsModel(store: store)
        var limitation = TrainingLimitation(
            region: .knee,
            mode: .modifyCapLoad,
            reviewDate: yesterday
        )
        limitation.reviewSnoozedUntil = tomorrow
        model.upsert(limitation)

        #expect(model.dueForReview(asOf: now, calendar: calendar).isEmpty)
        #expect(model.limitations.first?.status == .active)
    }

    @Test func r3_keepPlusFourWeeksSetsReviewDateToTodayPlus28Days() {
        let now = date(year: 2026, month: 12, day: 20)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        let store = InMemoryLimitationStore()
        let model = TrainingLimitationsModel(store: store)
        let limitation = TrainingLimitation(
            region: .hip,
            mode: .avoid,
            reviewDate: yesterday
        )
        model.upsert(limitation)
        model.keepAndReschedule(id: limitation.id, weeks: 4, asOf: now, calendar: calendar)

        let expected = calendar.date(byAdding: .day, value: 28, to: calendar.startOfDay(for: now))
        #expect(model.limitations.first?.reviewDate == expected)
        #expect(model.limitations.first?.status == .active)
        #expect(model.dueForReview(asOf: now, calendar: calendar).isEmpty)
    }

    @Test func r4_pauseAndResolveRemoveFromActiveMatching() {
        let squat = StrengthExerciseSeed.allExercises().first { $0.name == "Back Squat (High Bar)" }!
        let store = InMemoryLimitationStore()
        let model = TrainingLimitationsModel(store: store)
        let limitation = TrainingLimitation(region: .knee, mode: .avoid)
        model.upsert(limitation)
        #expect(
            LimitationExerciseMatcher.match(exercise: squat, limitations: model.active)
                == .avoid(regions: [.knee])
        )

        model.pause(id: limitation.id)
        #expect(model.active.isEmpty)
        #expect(LimitationExerciseMatcher.match(exercise: squat, limitations: model.limitations) == .none)

        model.resume(id: limitation.id)
        model.resolve(id: limitation.id)
        #expect(model.active.isEmpty)
        #expect(LimitationExerciseMatcher.match(exercise: squat, limitations: model.limitations) == .none)
        #expect(model.limitations.first?.status == .resolved)
    }

    private func date(year: Int, month: Int, day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return calendar.date(from: components) ?? Date()
    }
}
