import SwiftUI

struct KitSelect<Value: Hashable>: View {
    @Environment(\.isEditorInspector) private var inline
    @Environment(\.beforeInspectorEdit) private var beforeEdit
    var title: String
    @Binding var selection: Value
    var options: [(Value, String)]
    @State private var open = false
    @State private var hovering = false
    @State private var highlight: Value?
    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var focused: Bool

    var body: some View {
        let layout = inline ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        layout {
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KitTokens.foreground)
                    .lineLimit(inline ? 2 : 1)
                    .frame(width: inline ? 84 : nil, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                open.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(currentLabel)
                        .font(.system(size: inline ? 12 : 14))
                        .foregroundStyle(KitTokens.foreground)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(KitTokens.mutedForeground)
                }
                .padding(.horizontal, inline ? 8 : 12)
                .frame(maxWidth: .infinity, minHeight: inline ? 32 : 36, alignment: .leading)
                .background(hovering ? KitTokens.accent : KitTokens.background)
                .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous)
                        .stroke(KitTokens.input, lineWidth: KitTokens.hairline)
                )
                .shadow(color: Color.black.opacity(0.04), radius: 1, y: 1)
                .overlay {
                    RoundedRectangle(cornerRadius: KitTokens.radiusMd + 2, style: .continuous)
                        .stroke(KitTokens.ring.opacity(focused || open ? 0.9 : 0), lineWidth: 2)
                        .padding(-3)
                }
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .focused($focused)
            .focusable()
            .onHover { hovering = $0 }
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.5)
            .onKeyPress(.downArrow) {
                step(1)
                return .handled
            }
            .onKeyPress(.upArrow) {
                step(-1)
                return .handled
            }
            .onKeyPress(.return) {
                commitHighlight()
                return .handled
            }
            .onKeyPress(.space) {
                open.toggle()
                if open { highlight = selection }
                return .handled
            }
            .onKeyPress(.escape) {
                open = false
                highlight = nil
                return .handled
            }
            .popover(isPresented: $open, arrowEdge: .bottom) {
                KitSelectMenu(selection: Binding(get: { selection }, set: { value in
                    if value != selection { beforeEdit(); selection = value }
                }), options: options, highlight: highlight ?? selection, open: $open)
            }
            .accessibilityLabel(title.isEmpty ? "Select" : title)
            .accessibilityValue(currentLabel)
            .help(currentLabel)
        }
    }

    private var currentLabel: String {
        options.first(where: { $0.0 == selection })?.1 ?? ""
    }

    private func step(_ delta: Int) {
        guard !options.isEmpty else { return }
        if !open {
            open = true
            highlight = selection
        }
        let current = highlight ?? selection
        guard let index = options.firstIndex(where: { $0.0 == current }) else { return }
        let next = min(max(index + delta, 0), options.count - 1)
        highlight = options[next].0
    }

    private func commitHighlight() {
        if open, let highlight {
            if selection != highlight { beforeEdit() }
            selection = highlight
            open = false
            self.highlight = nil
        } else {
            open = true
            highlight = selection
        }
    }
}

private struct KitSelectMenu<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [(Value, String)]
    var highlight: Value
    @Binding var open: Bool

    var body: some View {
        KitPopoverSurface {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(options, id: \.0) { option in
                    KitSelectItem(
                        title: option.1,
                        selected: option.0 == selection,
                        highlighted: option.0 == highlight
                    ) {
                        selection = option.0
                        open = false
                    }
                }
            }
            .frame(minWidth: 168)
        }
    }
}

private struct KitSelectItem: View {
    var title: String
    var selected: Bool
    var highlighted: Bool
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 14))
                    .foregroundStyle(KitTokens.popoverForeground)
                Spacer(minLength: 12)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KitTokens.foreground)
                }
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 32)
            .background(selected || highlighted || hovering ? KitTokens.accent : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusSm, style: .continuous))
            .overlay {
                KitFocusRing(cornerRadius: KitTokens.radiusSm + 2, inset: -2)
            }
        }
        .buttonStyle(.plain)
        .focusable()
        .focusEffectDisabled()
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
