import SwiftUI

struct KitInput: View {
    var placeholder: String
    @Binding var text: String
    var label: String
    @FocusState private var focused: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .foregroundStyle(KitTokens.foreground)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(KitTokens.background)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 1, y: 1)
            .overlay(
                RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous)
                    .stroke(hovering ? KitTokens.zinc500.opacity(0.45) : KitTokens.input, lineWidth: KitTokens.hairline)
            )
            .overlay {
                RoundedRectangle(cornerRadius: KitTokens.radiusMd + 2, style: .continuous)
                    .stroke(KitTokens.ring.opacity(focused ? 0.9 : 0), lineWidth: 2)
                    .padding(-3)
            }
            .focused($focused)
            .focusEffectDisabled()
            .onHover { hovering = $0 }
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.5)
            .accessibilityLabel(label)
    }
}
