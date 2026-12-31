import SwiftUI

struct KitButtonStyle: ButtonStyle {
    var variant: KitButtonVariant = .default
    var size: KitButtonSize = .default

    func makeBody(configuration: Configuration) -> some View {
        KitButtonChrome(configuration: configuration, variant: variant, size: size)
    }
}

struct KitButtonChrome: View {
    var configuration: ButtonStyleConfiguration
    var variant: KitButtonVariant
    var size: KitButtonSize
    @Environment(\.isEditorInspector) private var inspector
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: size.fontSize, weight: .medium))
            .padding(.horizontal, size.horizontalPadding)
            .frame(minWidth: size == .icon ? size.height : nil,
                   maxWidth: inspector && size == .sm && variant == .outline ? .infinity : nil,
                   minHeight: size.height)
            .contentShape(Rectangle())
            .foregroundStyle(foreground)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous)
                    .stroke(variant == .outline ? KitTokens.input : Color.clear, lineWidth: KitTokens.hairline)
            )
            .shadow(color: shadowColor, radius: 1, y: 1)
            .overlay {
                KitFocusRing(cornerRadius: KitTokens.radiusMd + 2)
            }
            .opacity(isEnabled ? 1 : 0.5)
            .focusEffectDisabled()
            .onHover { hovering = $0 }
    }

    private var foreground: Color {
        switch variant {
        case .default: return KitTokens.primaryForeground
        case .destructive: return KitTokens.destructiveForeground
        case .secondary: return KitTokens.secondaryForeground
        case .outline, .ghost: return KitTokens.foreground
        }
    }

    private var shadowColor: Color {
        switch variant {
        case .default, .destructive, .outline: return Color.black.opacity(0.06)
        case .secondary, .ghost: return .clear
        }
    }

    private var background: Color {
        switch variant {
        case .default:
            if configuration.isPressed { return KitTokens.primary.opacity(0.82) }
            return hovering ? KitTokens.primary.opacity(0.9) : KitTokens.primary
        case .destructive:
            if configuration.isPressed { return KitTokens.destructive.opacity(0.82) }
            return hovering ? KitTokens.destructive.opacity(0.9) : KitTokens.destructive
        case .secondary:
            if configuration.isPressed { return KitTokens.secondary.opacity(0.7) }
            return hovering ? KitTokens.secondary.opacity(0.8) : KitTokens.secondary
        case .outline:
            if configuration.isPressed { return KitTokens.zinc200 }
            return hovering ? KitTokens.accent : KitTokens.background
        case .ghost:
            if configuration.isPressed { return KitTokens.zinc200 }
            return hovering ? KitTokens.accent : Color.clear
        }
    }
}

struct KitButton<Label: View>: View {
    var variant: KitButtonVariant = .default
    var size: KitButtonSize = .default
    var action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) { label }
            .buttonStyle(KitButtonStyle(variant: variant, size: size))
    }
}
