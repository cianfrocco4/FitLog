//
//  LimitationReviewHomeSection.swift
//  FitLog
//
//  Foreground check-in for due-for-review limitations. Status changes only
//  after an explicit Keep / Pause / Resolve / Later tap.
//

import SwiftUI

struct LimitationReviewHomeSection: View {
    @Environment(TrainingLimitationsModel.self) private var model
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel

    var body: some View {
        let due = model.dueForReview()
        if !due.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Training Limitations check-in")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                ForEach(due) { limitation in
                    LimitationReviewCard(
                        limitation: limitation,
                        onKeep: { weeks in
                            model.keepAndReschedule(id: limitation.id, weeks: weeks)
                        },
                        onPause: { model.pause(id: limitation.id) },
                        onResolve: {
                            model.resolve(id: limitation.id)
                            if let resolved = model.limitations.first(where: { $0.id == limitation.id }) {
                                easeBackInRampModel.offerAfterResolving(resolved)
                            }
                        },
                        onLater: { model.snoozeReview(id: limitation.id, days: 7) }
                    )
                }
            }
            .accessibilityElement(children: .contain)
        }
    }
}

#if DEBUG
#Preview("Due check-in") {
    LimitationReviewHomeSection()
        .environment(
            TrainingLimitationsModel(
                store: InMemoryLimitationStore(
                    envelope: TrainingLimitationEnvelopeV1(
                        limitations: [
                            TrainingLimitation(
                                region: .shoulder,
                                mode: .avoid,
                                reviewDate: Calendar.current.date(byAdding: .day, value: -1, to: Date())
                            )
                        ],
                        legacyNotesPromptDismissed: true
                    )
                )
            )
        )
        .environment(EaseBackInRampModel(store: InMemoryEaseBackInRampStore()))
        .environment(ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore()))
        .padding()
}
#endif
