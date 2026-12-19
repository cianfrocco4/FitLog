//
//  PreviousSetColumnLookupTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct PreviousSetColumnLookupTests {

    @Test func matchingPreviousSet_alignsByChronologicalWorkingIndex() {
        let previous = [
            makeSet(weight: 135, reps: 8),
            makeSet(weight: 135, reps: 8),
            makeSet(weight: 135, reps: 7),
        ]
        let match = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: 1,
            currentSets: [makeSet(weight: 135, reps: 8)],
            previousSets: previous
        )
        #expect(match?.weight == 135)
        #expect(match?.reps == 8)
    }

    @Test func matchingPreviousSet_returnsNilWhenCurrentHasMoreSets() {
        let previous = [
            makeSet(weight: 95, reps: 10),
            makeSet(weight: 95, reps: 10),
        ]
        let match = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: 2,
            currentSets: [
                makeSet(weight: 95, reps: 10),
                makeSet(weight: 95, reps: 10),
            ],
            previousSets: previous
        )
        #expect(match == nil)
        #expect(PreviousSetColumnLookup.compactLabel(for: match, unit: .pounds) == "—")
    }

    @Test func matchingPreviousSet_alignsWarmupsSeparatelyFromWorkingSets() {
        let previous = [
            makeSet(weight: 45, reps: 10, type: .warmup),
            makeSet(weight: 95, reps: 5, type: .warmup),
            makeSet(weight: 135, reps: 8),
            makeSet(weight: 135, reps: 8),
        ]
        let current = [
            makeSet(weight: 45, reps: 10, type: .warmup),
        ]

        let warmup = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: 0,
            currentSets: current,
            previousSets: previous
        )
        #expect(warmup?.weight == 45)
        #expect(warmup?.setType == .warmup)

        let firstWorking = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: 1,
            currentSets: current,
            previousSets: previous,
            upcomingSetType: .working
        )
        #expect(firstWorking?.weight == 135)
        #expect(firstWorking?.reps == 8)
        #expect(firstWorking?.setType == .working)
    }

    @Test func matchingPreviousSet_upcomingWarmupUsesPreviousWarmupSlot() {
        let previous = [
            makeSet(weight: 65, reps: 8, type: .warmup),
            makeSet(weight: 185, reps: 5),
        ]
        let match = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: 0,
            currentSets: [],
            previousSets: previous,
            upcomingSetType: .warmup
        )
        #expect(match?.weight == 65)
        #expect(match?.reps == 8)
    }

    @Test func compactLabel_formatsPoundsAndKilograms() {
        let set = makeSet(weight: 135, reps: 8)
        #expect(PreviousSetColumnLookup.compactLabel(for: set, unit: .pounds) == "135×8")

        let kgSet = makeSet(
            weight: WeightStoreConversion.storedPounds(displayValue: 60, unit: .kilograms),
            reps: 10
        )
        #expect(PreviousSetColumnLookup.compactLabel(for: kgSet, unit: .kilograms) == "60×10")
    }

    @Test func compactLabel_bodyweightAndEmpty() {
        let bw = makeSet(weight: 0, reps: 12)
        #expect(PreviousSetColumnLookup.compactLabel(for: bw, unit: .pounds) == "BW×12")
        #expect(PreviousSetColumnLookup.compactLabel(for: nil, unit: .pounds) == "—")
    }

    @Test func fillValues_appliesStoredWeightAndReps() {
        let set = makeSet(weight: 185, reps: 5)
        let fill = PreviousSetColumnLookup.fillValues(from: set)
        #expect(fill == PreviousSetColumnLookup.FillValues(storedPounds: 185, reps: 5, setType: .working))
        #expect(PreviousSetColumnLookup.fillValues(from: nil) == nil)
    }

    @Test func fillValues_preservesTimedSetTypeAndSeconds() {
        let timed = makeSet(weight: 0, reps: 45, type: .timed)
        let fill = PreviousSetColumnLookup.fillValues(from: timed)
        #expect(fill == PreviousSetColumnLookup.FillValues(storedPounds: 0, reps: 45, setType: .timed))
        #expect(PreviousSetColumnLookup.repsColumnLabel(for: timed) == "45s")
        let longHold = makeSet(weight: 0, reps: 90, type: .timed)
        #expect(PreviousSetColumnLookup.repsColumnLabel(for: longHold) == "1:30")
        #expect(PreviousSetColumnLookup.compactLabel(for: timed, unit: .pounds) == "45s")
    }

    @Test func resolvedFillSetType_preservesDropAndSetClass() {
        #expect(
            PreviousSetColumnLookup.resolvedFillSetType(current: .dropSet, previous: .working) == .dropSet
        )
        #expect(
            PreviousSetColumnLookup.resolvedFillSetType(current: .warmup, previous: .working) == .warmup
        )
        #expect(
            PreviousSetColumnLookup.resolvedFillSetType(current: .working, previous: .warmup) == .working
        )
        #expect(
            PreviousSetColumnLookup.resolvedFillSetType(current: .working, previous: .timed) == .timed
        )
        #expect(
            PreviousSetColumnLookup.resolvedFillSetType(current: .timed, previous: .working) == .working
        )
    }

    @Test func fillValues_keepsAssistedNegativeLoad() {
        let assisted = makeSet(weight: -20, reps: 8)
        let fill = PreviousSetColumnLookup.fillValues(from: assisted)
        #expect(fill?.storedPounds == -20)
        #expect(fill?.reps == 8)
        #expect(PreviousSetColumnLookup.compactLabel(for: assisted, unit: .pounds) == "−20×8")
    }

    @Test func fillValues_skipsCardioRows() {
        var set = makeSet(weight: 0, reps: 0)
        set.cardioMetrics = CardioMetrics(durationSec: 600)
        #expect(PreviousSetColumnLookup.fillValues(from: set) == nil)
        #expect(PreviousSetColumnLookup.compactLabel(for: set, unit: .pounds) == "—")
    }

    @Test func accessibilityCopy_describesFillAndEmptyStates() {
        #expect(
            PreviousSetColumnAccessibility.label(
                setNumber: 2,
                compactValue: "135×8",
                unitLabel: "lb",
                isFillable: true
            ) == "Previous set 2, 135 lb × 8"
        )
        #expect(
            PreviousSetColumnAccessibility.hint(isFillable: true)
                == "Fills this set with the previous weight and reps"
        )
        #expect(
            PreviousSetColumnAccessibility.label(
                setNumber: 3,
                compactValue: "—",
                unitLabel: "lb",
                isFillable: false
            ) == "Previous set 3, none"
        )
    }

    private func makeSet(
        weight: Double,
        reps: Int,
        type: ExerciseSetType = .working
    ) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: weight,
            reps: reps,
            restTime: 90,
            timestamp: Date(),
            setType: type
        )
    }
}
