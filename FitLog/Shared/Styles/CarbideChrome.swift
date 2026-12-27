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

/// Owns list edit mode for a screen whose toolbar and editable `List` share
/// one ancestor. Pair with `CarbideToolbarEditButton`.
private struct CarbideOwnedEditModeModifier: ViewModifier {
    @State private var editMode: EditMode = .inactive

    func body(content: Content) -> some View {
        content.environment(\.editMode, $editMode)
    }
}

/// High-contrast Edit / Done control for dark-glass navigation bars.
/// Uses an explicit `Text` label so toolbar contrast does not depend on
/// the system edit control, which can ignore foreground overrides on dark glass.
struct CarbideToolbarEditButton: View {
    @Environment(\.editMode) private var editMode
    var isEnabled: Bool = true

    private var isEditing: Bool {
        editMode?.wrappedValue.isEditing == true
    }

    var body: some View {
        Button {
            withAnimation {
                editMode?.wrappedValue = isEditing ? .inactive : .active
            }
        } label: {
            Text(isEditing ? "Done" : "Edit")
                .multilineTextAlignment(.center)
                .frame(
                    minWidth: CarbideHitTarget.minimum,
                    minHeight: CarbideHitTarget.minimum,
                    alignment: .center
                )
                .contentShape(Rectangle())
        }
        .carbideToolbarTextButton()
        .disabled(!isEnabled)
        .accessibilityLabel(isEditing ? "Done" : "Edit")
        .accessibilityHint(isEditing ? "Finishes editing" : "Edits the current list")
        .accessibilityAddTraits(.isButton)
    }
}

private struct CarbideToolbarTextButtonModifier: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .font(.body.weight(.semibold))
            .foregroundStyle(
                isEnabled
                    ? CarbideToolbarContrast.enabledForeground
                    : CarbideToolbarContrast.disabledForeground
            )
            .tint(
                isEnabled
                    ? CarbideToolbarContrast.enabledForeground
                    : CarbideToolbarContrast.disabledForeground
            )
            .frame(
                minWidth: CarbideHitTarget.minimum,
                minHeight: CarbideHitTarget.minimum,
                alignment: .center
            )
            .contentShape(Rectangle())
    }
}

private struct CarbideKeyboardToolbarTextButtonModifier: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .font(.body.weight(.semibold))
            .foregroundStyle(
                isEnabled
                    ? CarbideToolbarContrast.enabledForeground
                    : CarbideToolbarContrast.disabledForeground
            )
            .tint(
                isEnabled
                    ? CarbideToolbarContrast.enabledForeground
                    : CarbideToolbarContrast.disabledForeground
            )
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

    /// Inject a writable edit-mode binding shared by the toolbar Edit control and lists.
    /// Apply this on the list screen itself, not on a parent `NavigationStack`, so
    /// pushed destinations and sheets do not inherit an active editing session.
    func carbideOwnedEditMode() -> some View {
        modifier(CarbideOwnedEditModeModifier())
    }

    /// Keep presented sheets and destinations out of a parent list's edit mode.
    func carbideInactiveEditMode() -> some View {
        environment(\.editMode, .constant(.inactive))
    }

    /// Toolbar and capsule text on dark glass. Keep enabled labels at primary contrast.
    /// Apply this before `.disabled(...)` so unavailable actions pick up secondary text.
    func carbideToolbarTextButton() -> some View {
        modifier(CarbideToolbarTextButtonModifier())
    }

    /// Keyboard accessory text. Same contrast rule without the 44pt nav-bar frame.
    /// Apply this before `.disabled(...)` so unavailable actions pick up secondary text.
    func carbideKeyboardToolbarTextButton() -> some View {
        modifier(CarbideKeyboardToolbarTextButtonModifier())
    }
}
