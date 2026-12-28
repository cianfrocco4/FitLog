//
//  RoutineSharingPasteLinkSheet.swift
//  FitLog
//

import SwiftUI

struct RoutineSharingPasteLinkSheet: View {
    var onSubmit: (String) -> Void
    var onCancel: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                Text("Paste a Carbide share link or payload. Carbide validates the link before showing a preview.")
                    .carbideBody()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                TextField("carbide://import?payload=…", text: $text, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .carbideBody()
                    .padding(CarbideSpacing.sm)
                    .background(
                        FitlogPalette.card,
                        in: RoundedRectangle(cornerRadius: CarbideRadius.input, style: .continuous)
                    )
                    .accessibilityLabel("Share link")
                Button {
                    onSubmit(text)
                    dismiss()
                } label: {
                    Text("Preview import")
                        .frame(maxWidth: .infinity)
                        .carbideTapTarget()
                }
                .buttonStyle(.carbideProminent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
            }
            .padding(CarbideSpacing.screenHorizontalMargin)
            .background(FitlogPalette.canvas)
            .navigationTitle("Paste share link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                        dismiss()
                    }
                    .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
