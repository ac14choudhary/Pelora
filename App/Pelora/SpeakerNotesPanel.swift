import AppKit
import SwiftUI

@MainActor
final class SpeakerNotesPanel {
    static let shared = SpeakerNotesPanel()
    private var panel: NSPanel?

    func show(model: AppModel) {
        hide()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "Notes"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: SpeakerNotesView(model: model))
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.maxX - 348, y: frame.maxY - 280))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct SpeakerNotesView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Talking points stay on this Mac and out of the take.")
                .font(.system(size: 12))
                .foregroundStyle(PeloraTheme.mute)
            TextEditor(text: $model.speakerNotes)
                .font(.system(size: CGFloat(model.notesFontSize)))
                .opacity(model.notesOpacity)
                .scrollContentBackground(.hidden)
            HStack {
                Text("Size")
                Slider(value: $model.notesFontSize, in: 12...28)
            }
            HStack {
                Text("Fade")
                Slider(value: $model.notesOpacity, in: 0.35...1)
            }
            HStack {
                Text("Scroll")
                Slider(value: $model.notesScroll, in: 0...1)
            }
        }
        .padding(12)
        .background(PeloraTheme.paper)
    }
}
