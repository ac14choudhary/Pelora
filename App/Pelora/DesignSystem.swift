import SwiftUI

enum PeloraTheme {
    static let paper = Color(red: 0.957, green: 0.945, blue: 0.922)
    static let card = Color(red: 0.992, green: 0.988, blue: 0.980)
    static let ink = Color(red: 0.102, green: 0.094, blue: 0.078)
    static let lagoon = Color(red: 0.122, green: 0.373, blue: 0.376)
    static let clay = Color(red: 0.769, green: 0.416, blue: 0.227)
    static let line = Color(red: 0.894, green: 0.867, blue: 0.824)
    static let mute = Color(red: 0.42, green: 0.39, blue: 0.35)

    static let unit: CGFloat = 8
}

struct PeloraCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(PeloraTheme.unit * 2)
            .background(PeloraTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(PeloraTheme.line, lineWidth: 1)
            )
    }
}
