import SwiftUI

struct ShortcutListSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let rows: [(String, String)] = [
        ("New take", "⌘N"),
        ("Open film", "⌘O"),
        ("Save film", "⌘S"),
        ("Import video", "⇧⌘I"),
        ("Undo", "⌘Z"),
        ("Redo", "⇧⌘Z"),
        ("Copy this frame", "⇧⌘C"),
        ("Find a command", "⌘K"),
        ("Play or pause", "Space, or L"),
        ("Step back", "J"),
        ("Stop playback", "K"),
        ("Split at the playhead", "⌘B"),
        ("Export", "⌘E"),
        ("Shortcut list", "⌘/"),
        ("Start or finish a take", "⌃⌥⌘R"),
        ("Pause or resume a take", "⌃⌥⌘P"),
        ("Flag a moment while recording", "⌃⌥⌘F")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pelora shortcuts")
                .font(.system(size: 24, weight: .semibold, design: .serif))
            Text("These chords work in the editor. Recording chords also work while another app is in front.")
                .font(.system(size: 12))
                .foregroundStyle(PeloraTheme.mute)
            ForEach(rows, id: \.0) { row in
                HStack {
                    Text(row.0)
                    Spacer()
                    Text(row.1)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(PeloraTheme.mute)
                }
            }
            HStack {
                Spacer()
                Button("Close") { dismiss() }
            }
        }
        .padding(24)
        .frame(width: 420)
        .background(PeloraTheme.paper)
    }
}
