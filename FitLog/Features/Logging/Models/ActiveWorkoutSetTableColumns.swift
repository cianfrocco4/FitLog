//
//  ActiveWorkoutSetTableColumns.swift
//  FitLog
//
//  Shared column widths and spacing for Active Workout set rows (upcoming logger
//  and logged Sets table) so headers stay centered on their fields.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum ActiveWorkoutSetTableColumns {
    static let rowSpacing: CGFloat = 6

    static let setNumberWidth: CGFloat = 28
    /// Matches `InlineSetTypeBadge` ("Work" + pill padding) on small phones.
    static let setTypeBadgeWidth: CGFloat = 48

    static let previousMinWidth: CGFloat = 52
    static let previousMaxWidth: CGFloat = 68

    /// Horizontal padding inside upcoming weight and reps pills (tighter than default pills).
    static let inlineNumericHorizontalPadding: CGFloat = CarbideSpacing.xs

    static let weightDisplaySamples = ["1000", "102.5", "61.23", "135"]
    static let repsPlaceholder = "Reps"

    /// Inner numeric field width before pill padding.
    static var weightFieldMinWidth: CGFloat {
        max(44, measuredTabularPillTextWidth(for: weightDisplaySamples))
    }

    static var weightMinWidth: CGFloat {
        weightFieldMinWidth + inlineNumericHorizontalPadding * 2
    }

    static var repsFieldMinWidth: CGFloat {
        max(36, measuredTabularPillTextWidth(for: [repsPlaceholder, "00:00"]))
    }

    /// Padded reps pill: field min width plus horizontal pill padding.
    static var repsWidth: CGFloat {
        repsFieldMinWidth + inlineNumericHorizontalPadding * 2
    }

    /// Timed hold timer: `00:00` + play/pause icon + pill padding.
    static let timedRepsWidth: CGFloat = 96

    /// Fits `RPE 8.5` / `RIR 4.5` and the 44pt tap target.
    static let effortColumnWidth: CGFloat = 56

    static let completeWidth: CGFloat = CarbideHitTarget.minimum

    static func setNumberColumnWidth(dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 34 : setNumberWidth
    }

    static func repsWidth(timed: Bool) -> CGFloat {
        timed ? timedRepsWidth : repsWidth
    }

    static func inlineNumericFieldPadding() -> EdgeInsets {
        EdgeInsets(
            top: CarbideSpacing.pillVerticalPadding,
            leading: inlineNumericHorizontalPadding,
            bottom: CarbideSpacing.pillVerticalPadding,
            trailing: inlineNumericHorizontalPadding
        )
    }

    #if canImport(UIKit)
  private static var tabularPillUIFont: UIFont {
        let base = UIFont.systemFont(ofSize: 17, weight: .semibold)
        let descriptor = base.fontDescriptor.addingAttributes([
            UIFontDescriptor.AttributeName.featureSettings: [
                [
                    UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                    UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector,
                ],
            ],
        ])
        return UIFont(descriptor: descriptor, size: 17)
    }

    static func measuredTabularPillTextWidth(for texts: [String]) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: tabularPillUIFont]
        return texts
            .map { ceil(($0 as NSString).size(withAttributes: attributes).width) }
            .max() ?? 0
    }
    #else
    static func measuredTabularPillTextWidth(for texts: [String]) -> CGFloat {
        _ = texts
        return 52
    }
    #endif
}

extension View {
    func activeWorkoutSetNumberColumn(alignment: Alignment = .leading) -> some View {
        modifier(ActiveWorkoutSetNumberColumnModifier(alignment: alignment))
    }

    func activeWorkoutSetTypeColumn() -> some View {
        fixedSize(horizontal: true, vertical: false)
            .frame(
                minWidth: ActiveWorkoutSetTableColumns.setTypeBadgeWidth,
                alignment: .center
            )
    }

    func activeWorkoutPreviousColumn() -> some View {
        frame(
            minWidth: ActiveWorkoutSetTableColumns.previousMinWidth,
            maxWidth: ActiveWorkoutSetTableColumns.previousMaxWidth,
            alignment: .center
        )
    }

    func activeWorkoutWeightColumn(contentAlignment: Alignment = .center) -> some View {
        modifier(ActiveWorkoutWeightColumnModifier(contentAlignment: contentAlignment))
    }

    func activeWorkoutRepsColumn(timed: Bool = false, contentAlignment: Alignment = .center) -> some View {
        fixedSize(horizontal: true, vertical: false)
            .frame(
                minWidth: ActiveWorkoutSetTableColumns.repsWidth(timed: timed),
                alignment: contentAlignment
            )
    }

    func activeWorkoutEffortColumn() -> some View {
        frame(width: ActiveWorkoutSetTableColumns.effortColumnWidth, alignment: .center)
    }

    func activeWorkoutCompleteColumn() -> some View {
        frame(width: ActiveWorkoutSetTableColumns.completeWidth, alignment: .center)
    }

    /// Keeps dense set rows usable at Accessibility sizes without clipping columns.
    func activeWorkoutSetRowDynamicTypeLimit() -> some View {
        modifier(ActiveWorkoutSetRowDynamicTypeLimitModifier())
    }
}

private struct ActiveWorkoutSetRowDynamicTypeLimitModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize >= .accessibility1 {
            content.dynamicTypeSize(.xxxLarge)
        } else {
            content
        }
    }
}

private struct ActiveWorkoutSetNumberColumnModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let alignment: Alignment

    func body(content: Content) -> some View {
        content.frame(
            width: ActiveWorkoutSetTableColumns.setNumberColumnWidth(dynamicTypeSize: dynamicTypeSize),
            alignment: alignment
        )
    }
}

private struct ActiveWorkoutWeightColumnModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let contentAlignment: Alignment

    func body(content: Content) -> some View {
        let columnWidth = ActiveWorkoutSetTableColumns.weightMinWidth
        if dynamicTypeSize.isAccessibilitySize {
            content.frame(width: columnWidth, alignment: contentAlignment)
        } else {
            content.frame(
                minWidth: columnWidth,
                maxWidth: .infinity,
                alignment: contentAlignment
            )
        }
    }
}