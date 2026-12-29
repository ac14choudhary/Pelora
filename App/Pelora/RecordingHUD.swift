import AppKit
import SwiftUI

@MainActor
final class RecordingHUD {
    static let shared = RecordingHUD()
    private var panel: NSPanel?

    func show(model: AppModel) {
        hide()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 64),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: RecordingHUDView(model: model))
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - 230, y: frame.minY + 24))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct RecordingHUDView: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(model.isPaused ? PeloraTheme.mute : PeloraTheme.clay)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(PeloraTheme.ink)
            Spacer()
            Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                .buttonStyle(PeloraButtonStyle())
            Button("Finish") { Task { await model.finishRecording() } }
                .buttonStyle(PeloraButtonStyle(kind: .primary))
            Button("Restart") { Task { await model.restartRecording() } }
                .buttonStyle(PeloraButtonStyle())
            Button("Discard") { Task { await model.discardRecording() } }
                .buttonStyle(PeloraButtonStyle(kind: .quiet))
        }
        .padding(.horizontal, 14)
        .frame(width: 460, height: 52)
        .background(PeloraTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusMedium, style: .continuous))
    }

    private var label: String {
        let total = Int(model.elapsed)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
