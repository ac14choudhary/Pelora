import SwiftUI

struct KitSwitch: View {
    @Environment(\.isEditorInspector) private var inspector
    var title: String
    @Binding var isOn: Bool
    @Environment(\.beforeInspectorEdit) private var beforeEdit
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            beforeEdit()
            isOn.toggle()
        } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KitTokens.foreground)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Capsule()
                    .fill(isOn ? (inspector ? PeloraTheme.lagoon : KitTokens.primary) : KitTokens.input)
                    .frame(width: 36, height: 20)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle()
                            .fill(KitTokens.background)
                            .frame(width: 16, height: 16)
                            .shadow(color: Color.black.opacity(0.12), radius: 1, y: 1)
                            .padding(2)
                    }
                    .overlay {
                        KitCapsuleFocusRing()
                    }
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
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}
