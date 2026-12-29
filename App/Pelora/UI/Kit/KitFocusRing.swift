import SwiftUI

/// Draws the zinc focus ring from the focused control's own environment.
/// Button styles do not reliably receive `isFocused`, so the ring lives in a child view.
struct KitFocusRing: View {
    var cornerRadius: CGFloat
    var inset: CGFloat = -3
    @Environment(\.isFocused) private var focused

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(KitTokens.ring.opacity(focused ? 0.9 : 0), lineWidth: 2)
            .padding(inset)
            .allowsHitTesting(false)
    }
}

struct KitCircleFocusRing: View {
    @Environment(\.isFocused) private var focused

    var body: some View {
        Circle()
            .stroke(KitTokens.ring.opacity(focused ? 0.9 : 0), lineWidth: 2)
            .padding(-3)
            .allowsHitTesting(false)
    }
}

struct KitCapsuleFocusRing: View {
    @Environment(\.isFocused) private var focused

    var body: some View {
        Capsule()
            .stroke(KitTokens.ring.opacity(focused ? 0.9 : 0), lineWidth: 2)
            .padding(-3)
            .allowsHitTesting(false)
    }
}
