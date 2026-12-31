import AppKit
import SwiftUI

@MainActor
final class SpeakerNotesPanel {
    static let shared = SpeakerNotesPanel()
    private var panel: NSPanel?

    func show(model: AppModel) {
        hide()
        // A one-time display grant cannot exclude Pelora's windows.
        guard !model.isStopping, !(model.isStarting && !model.isRecording),
              !model.isRecording || model.capture.canShowOverlays else { return }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "Notes"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: SpeakerNotesView(model: model))
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.maxX - 348, y: frame.maxY - 280))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    var isEditing: Bool { panel?.isKeyWindow == true }

    func contains(eventPoint: CGPoint) -> Bool {
        guard let panel, panel.isVisible, let primary = NSScreen.screens.first else { return false }
        return panel.frame.contains(CGPoint(x: eventPoint.x, y: primary.frame.maxY - eventPoint.y))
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
                .font(PeloraTheme.label)
                .foregroundStyle(PeloraTheme.mute)
            NotesEditor(text: $model.speakerNotes, size: model.notesFontSize, scroll: model.notesScroll)
                .opacity(model.notesOpacity)
            PeloraSlider(title: "Size", value: $model.notesFontSize, range: 12...28, format: "%.0f")
            PeloraSlider(title: "Fade", value: $model.notesOpacity, range: 0.35...1)
            PeloraSlider(title: "Scroll", value: $model.notesScroll, range: 0...1)
        }
        .padding(12)
        .background(PeloraTheme.paper)
    }
}

/// Apply the Scroll control only when moved. Wheel and keyboard navigation
/// should keep their own position while the recording timer updates.
private struct NotesEditor: NSViewRepresentable {
    @Binding var text: String
    let size: Double
    let scroll: Double

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        var appliedScroll: Double?
        init(_ text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            text.wrappedValue = editor.string
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = NSTextView.scrollableTextView()
        view.drawsBackground = false
        if let editor = view.documentView as? NSTextView {
            editor.isRichText = false
            editor.allowsUndo = true
            editor.drawsBackground = false
            editor.textColor = NSColor(PeloraTheme.ink)
            editor.insertionPointColor = NSColor(PeloraTheme.ink)
            editor.delegate = context.coordinator
        }
        return view
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        guard let editor = view.documentView as? NSTextView else { return }
        context.coordinator.text = $text
        if editor.string != text { editor.string = text }
        if editor.font?.pointSize != CGFloat(size) { editor.font = .systemFont(ofSize: size) }
        guard context.coordinator.appliedScroll != scroll else { return }
        context.coordinator.appliedScroll = scroll
        if let container = editor.textContainer { editor.layoutManager?.ensureLayout(for: container) }
        let range = max(0, editor.frame.height - view.contentSize.height)
        view.contentView.scroll(to: NSPoint(x: 0, y: range * scroll))
        view.reflectScrolledClipView(view.contentView)
    }
}
