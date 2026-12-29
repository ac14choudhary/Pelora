import SwiftUI

enum KitBadgeVariant {
    case `default`
    case secondary
    case outline
    case destructive
}

struct KitBadge: View {
    var text: String
    var variant: KitBadgeVariant = .secondary

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KitTokens.radiusMd, style: .continuous)
                    .stroke(variant == .outline ? KitTokens.border : Color.clear, lineWidth: KitTokens.hairline)
            )
            .accessibilityLabel(text)
    }

    private var foreground: Color {
        switch variant {
        case .default: return KitTokens.primaryForeground
        case .destructive: return KitTokens.destructiveForeground
        case .secondary, .outline: return KitTokens.foreground
        }
    }

    private var background: Color {
        switch variant {
        case .default: return KitTokens.primary
        case .destructive: return KitTokens.destructive
        case .secondary: return KitTokens.secondary
        case .outline: return KitTokens.background
        }
    }
}
