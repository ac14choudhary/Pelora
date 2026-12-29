import SwiftUI

struct KitCheckbox: View {
    var title: String
    @Binding var isOn: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: KitTokens.radiusSm, style: .continuous)
                        .fill(isOn ? KitTokens.primary : KitTokens.background)
                    RoundedRectangle(cornerRadius: KitTokens.radiusSm, style: .continuous)
                        .stroke(isOn ? KitTokens.primary : KitTokens.input, lineWidth: KitTokens.hairline)
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(KitTokens.primaryForeground)
                    }
                }
                .frame(width: 16, height: 16)
                .overlay {
                    KitFocusRing(cornerRadius: KitTokens.radiusSm + 2)
                }
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(KitTokens.foreground)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .background(hovering ? KitTokens.accent.opacity(0.7) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable()
        .focusEffectDisabled()
        .onHover { hovering = $0 }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "Checked" : "Unchecked")
        .accessibilityAddTraits(.isButton)
    }
}
