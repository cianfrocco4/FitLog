//
//  CarbideChrome.swift
//  FitLog
//
//  Shared Carbide surfaces: wordmark, machined hex, and the ice primary button.
//

import SwiftUI

struct ChamferedHexagon: Shape {
    func path(in rect: CGRect) -> Path {
        let cut = min(rect.width, rect.height) * 0.28
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

struct CarbideWordmark: View {
    var markSize: CGFloat = 22
    var titleSize: CGFloat = 15

    var body: some View {
        HStack(spacing: 8) {
            Image("CarbideMark")
                .resizable()
                .scaledToFit()
                .frame(width: markSize, height: markSize)
                .accessibilityHidden(true)
            Text(AppBrand.wordmark)
                .font(.system(size: titleSize, weight: .semibold))
                .tracking(titleSize * 0.22)
                .foregroundStyle(FitlogPalette.primaryText)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppBrand.name)
    }
}

struct CarbideProminentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(FitlogPalette.obsidian)
            .background(FitlogPalette.ice)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

extension ButtonStyle where Self == CarbideProminentButtonStyle {
    static var carbideProminent: CarbideProminentButtonStyle { CarbideProminentButtonStyle() }
}

/// Dark-glass toolbar and capsule text contrast. Enabled labels use primary
/// foreground (titanium on dark glass, obsidian on light canvas). Disabled
/// labels stay on secondary text so they remain intentional and readable.
enum CarbideToolbarContrast {
    static let minimumContrastRatio: Double = 4.5
    static let enabledForegroundToken = "primaryText"
    static let disabledForegroundToken = "secondaryText"

    static var enabledForeground: Color { FitlogPalette.primaryText }
    static var disabledForeground: Color { FitlogPalette.secondaryText }
}

/// High-contrast Edit / Done control for dark-glass navigation bars.
/// Replaces `EditButton()` so enabled text never falls back to dim gray.
struct CarbideToolbarEditButton: View {
    @Environment(\.editMode) private var editMode
    var isEnabled: Bool = true

    private var isEditing: Bool {
        editMode?.wrappedValue.isEditing == true
    }

    var body: some View {
        Button(isEditing ? "Done" : "Edit") {
            withAnimation {
                editMode?.wrappedValue = isEditing ? .inactive : .active
            }
        }
        .disabled(!isEnabled)
        .carbideToolbarTextButton(isEnabled: isEnabled)
        .accessibilityLabel(isEditing ? "Done" : "Edit")
        .accessibilityHint(isEditing ? "Finishes editing" : "Edits the current list")
        .accessibilityAddTraits(.isButton)
    }
}

extension View {
    func carbideScreen() -> some View {
        background(FitlogPalette.canvas.ignoresSafeArea())
    }

    func carbideCardChrome(cornerRadius: CGFloat = 16) -> some View {
        background(FitlogPalette.card, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(FitlogPalette.cardBorder, lineWidth: 1)
            )
    }

    /// Toolbar and capsule text on dark glass. Keep enabled labels at primary contrast.
    func carbideToolbarTextButton(isEnabled: Bool = true) -> some View {
        font(.body.weight(.semibold))
            .foregroundStyle(
                isEnabled
                    ? CarbideToolbarContrast.enabledForeground
                    : CarbideToolbarContrast.disabledForeground
            )
            .tint(CarbideToolbarContrast.enabledForeground)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }

    /// Keyboard accessory text. Same contrast rule without the 44pt nav-bar frame.
    func carbideKeyboardToolbarTextButton(isEnabled: Bool = true) -> some View {
        font(.body.weight(.semibold))
            .foregroundStyle(
                isEnabled
                    ? CarbideToolbarContrast.enabledForeground
                    : CarbideToolbarContrast.disabledForeground
            )
            .tint(CarbideToolbarContrast.enabledForeground)
    }
}
