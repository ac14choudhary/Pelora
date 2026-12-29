import SwiftUI

struct KitTooltipModifier: ViewModifier {
    var text: String
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering = $0 }
            .popover(isPresented: $hovering, arrowEdge: .bottom) {
                Text(text)
                    .font(.system(size: 12))
                    .foregroundStyle(KitTokens.primaryForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(KitTokens.primary)
                    .presentationBackground(KitTokens.primary)
            }
            .help(text)
            .accessibilityHint(text)
    }
}

extension View {
    func kitTooltip(_ text: String) -> some View {
        modifier(KitTooltipModifier(text: text))
    }
}
