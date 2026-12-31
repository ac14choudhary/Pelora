import SwiftUI

struct ShortcutListSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let rows: [(String, String)] = [
        ("Show dashboard", "⇧⌘D"),
        ("Record Screen", "⌘N"),
        ("Open film", "⌘O"),
        ("Save film", "⌘S"),
        ("Import video", "⇧⌘I"),
        ("Undo", "⌘Z"),
        ("Redo", "⇧⌘Z"),
        ("Copy this frame", "⇧⌘C"),
        ("Find a command", "⌘K"),
        ("Play or pause", "Space, K"),
        ("Play", "L"),
        ("Back one second", "J"),
        ("Previous or next frame", "← →"),
        ("Zoom timeline in or out", "⌘=  ⌘−"),
        ("Fit timeline", "⌘0"),
        ("Quick export", "⇧⌘E"),
        ("Split at the playhead", "⌘B"),
        ("Export", "⌘E"),
        ("Shortcut list", "⌘/"),
        ("Start or finish a take", "⌃⌥⌘R"),
        ("Pause or resume a take", "⌃⌥⌘P"),
        ("Flag a moment while recording", "⌃⌥⌘F")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pelora shortcuts")
                .font(PeloraTheme.title)
                .foregroundStyle(PeloraTheme.ink)
            Text("Recording shortcuts also work while another app is in front.")
                .font(PeloraTheme.label)
                .foregroundStyle(PeloraTheme.mute)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(rows, id: \.0) { row in
                        HStack {
                            Text(row.0)
                                .font(PeloraTheme.body)
                                .foregroundStyle(PeloraTheme.ink)
                            Spacer()
                            Text(row.1)
                                .font(PeloraTheme.mono)
                                .foregroundStyle(PeloraTheme.mute)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .frame(height: 310)
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(PeloraButtonStyle(kind: .primary))
            }
        }
        .padding(24)
        .frame(width: 440)
        .background(PeloraTheme.paper)
        .focusEffectDisabled()
    }
}
