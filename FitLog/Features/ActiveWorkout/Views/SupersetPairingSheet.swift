//
//  SupersetPairingSheet.swift
//  FitLog
//
//  Compact pairing list for remaining exercises in today's workout.
//

import SwiftUI

struct SupersetPairingCandidate: Identifiable, Equatable {
    var id: Int { index }
    let index: Int
    let name: String
    let isNext: Bool
    let isPaired: Bool
}

struct SupersetPairingSheet: View {
    let sourceName: String
    let sourceIsPaired: Bool
    let candidates: [SupersetPairingCandidate]
    let onPair: (Int) -> Void
    let onUnlink: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if sourceIsPaired {
                    Section {
                        Button("Unlink \(sourceName)", role: .destructive) {
                            onUnlink()
                            dismiss()
                        }
                        .accessibilityHint("Clears this exercise from its superset and removes a leftover partner if only one would remain")
                    }
                }
                Section {
                    if candidates.isEmpty {
                        Text("Add another exercise to pair a superset.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(candidates) { candidate in
                            Button {
                                onPair(candidate.index)
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(candidate.name)
                                            .foregroundStyle(.primary)
                                        if candidate.isNext {
                                            Text("Pair with next")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(Color.accentColor)
                                        } else if candidate.isPaired {
                                            Text("Already in a superset")
                                                .carbideCaption()
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "link")
                                        .foregroundStyle(candidate.isNext ? Color.accentColor : Color.secondary)
                                }
                            }
                            .accessibilityLabel(
                                candidate.isNext
                                    ? "Pair with next, \(candidate.name)"
                                    : "Pair with \(candidate.name)"
                            )
                            .accessibilityHint("Links these exercises as a superset for this workout")
                        }
                    }
                } header: {
                    Text("Pair \(sourceName)")
                }
            }
            .navigationTitle("Superset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

#Preview {
    SupersetPairingSheet(
        sourceName: "Bench Press",
        sourceIsPaired: false,
        candidates: [
            SupersetPairingCandidate(index: 1, name: "Barbell Row", isNext: true, isPaired: false),
            SupersetPairingCandidate(index: 2, name: "Curl", isNext: false, isPaired: false)
        ],
        onPair: { _ in },
        onUnlink: {}
    )
}
