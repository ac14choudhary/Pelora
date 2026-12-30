import SwiftUI

struct KitTooltipModifier: ViewModifier {
    var text: String
    func body(content: Content) -> some View {
        // Native help never takes key focus or intercepts the next button click.
        content.help(text).accessibilityHint(text)
    }
}

extension View {
    func kitTooltip(_ text: String) -> some View {
        modifier(KitTooltipModifier(text: text))
    }
}
