import SwiftUI

struct KitCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .background(KitTokens.card)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusXl, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KitTokens.radiusXl, style: .continuous)
                    .stroke(KitTokens.border, lineWidth: KitTokens.hairline)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 2, y: 1)
    }
}

struct KitPopoverSurface<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(8)
            .background(KitTokens.popover)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous)
                    .stroke(KitTokens.border, lineWidth: KitTokens.hairline)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 8, y: 4)
    }
}
