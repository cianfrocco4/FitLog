import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutSetTableColumnsTests {
    @Test func weightColumnFitsWideSamples() {
        let inner = ActiveWorkoutSetTableColumns.weightFieldMinWidth
        let padded = ActiveWorkoutSetTableColumns.weightMinWidth
        #expect(padded >= inner + ActiveWorkoutSetTableColumns.inlineNumericHorizontalPadding * 2)

        for sample in ActiveWorkoutSetTableColumns.weightDisplaySamples {
            let width = ActiveWorkoutSetTableColumns.measuredTabularPillTextWidth(for: [sample])
            #expect(inner >= width)
        }
    }

    @Test func repsColumnFitsPlaceholder() {
        let placeholder = ActiveWorkoutSetTableColumns.repsPlaceholder
        let inner = ActiveWorkoutSetTableColumns.repsFieldMinWidth
        let padded = ActiveWorkoutSetTableColumns.repsWidth
        let textWidth = ActiveWorkoutSetTableColumns.measuredTabularPillTextWidth(for: [placeholder])

        #expect(inner >= textWidth)
        #expect(padded >= inner + ActiveWorkoutSetTableColumns.inlineNumericHorizontalPadding * 2)
    }
}