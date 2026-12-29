import SwiftUI

struct KitTabs<Value: Hashable>: View {
    var title: String
    @Binding var selection: Value
    var options: [(Value, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KitTokens.mutedForeground)
            }
            HStack(spacing: 4) {
                ForEach(options, id: \.0) { option in
                    Button(option.1) { selection = option.0 }
                        .buttonStyle(KitTabStyle(selected: selection == option.0))
                        .focusable()
                        .onMoveCommand { direction in
                            move(direction)
                        }
                        .accessibilityAddTraits(selection == option.0 ? .isSelected : [])
                }
            }
            .padding(4)
            .background(KitTokens.muted)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusLg, style: .continuous))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title.isEmpty ? "Tabs" : title)
    }

    private func move(_ direction: MoveCommandDirection) {
        guard let index = options.firstIndex(where: { $0.0 == selection }) else { return }
        switch direction {
        case .left:
            if index > 0 { selection = options[index - 1].0 }
        case .right:
            if index + 1 < options.count { selection = options[index + 1].0 }
        default:
            break
        }
    }
}

private struct KitTabStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        KitTabChrome(configuration: configuration, selected: selected)
    }
}

private struct KitTabChrome: View {
    var configuration: ButtonStyleConfiguration
    var selected: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .frame(maxWidth: .infinity, minHeight: 28)
            .foregroundStyle(selected ? KitTokens.foreground : KitTokens.mutedForeground)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous))
            .shadow(color: selected ? Color.black.opacity(0.06) : .clear, radius: 1, y: 1)
            .overlay {
                KitFocusRing(cornerRadius: KitTokens.radiusMd + 2, inset: -2)
            }
            .opacity(isEnabled ? 1 : 0.5)
            .focusEffectDisabled()
            .onHover { hovering = $0 }
    }

    private var background: Color {
        if selected { return KitTokens.background }
        if configuration.isPressed { return KitTokens.background.opacity(0.85) }
        if hovering { return KitTokens.background.opacity(0.6) }
        return Color.clear
    }
}
