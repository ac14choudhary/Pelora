import AppKit
import SwiftUI

@MainActor
final class RecordingHUD {
    static let shared = RecordingHUD()
    private var panel: NSPanel?
    private var lastOrigin: NSPoint?

    func show(model: AppModel) {
        hide()
        let view = RecordingHUDView(model: model)
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: view.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isMovable = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: view)
        if let lastOrigin, NSScreen.screens.contains(where: {
            $0.visibleFrame.contains(CGRect(origin: lastOrigin, size: panel.frame.size))
        }) {
            panel.setFrameOrigin(lastOrigin)
        } else if let frame = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 24))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func hide() {
        guard let panel else { return }
        lastOrigin = panel.frame.origin
        panel.orderOut(nil)
        self.panel = nil
    }

    func contains(eventPoint: CGPoint) -> Bool {
        guard let panel, panel.isVisible, let primary = NSScreen.screens.first else { return false }
        return panel.frame.contains(CGPoint(x: eventPoint.x, y: primary.frame.maxY - eventPoint.y))
    }
}

private struct MoveGrip: NSViewRepresentable {
    final class Handle: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.white.withAlphaComponent(0.65).setFill()
            for x in [-3.0, 3.0] {
                for y in [-6.0, 0, 6.0] {
                    NSBezierPath(ovalIn: CGRect(x: bounds.midX + x - 1.5, y: bounds.midY + y - 1.5, width: 3, height: 3)).fill()
                }
            }
        }
    }
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ nsView: Handle, context: Context) {}
}

struct RecordingHUDView: View {
    var size: CGSize {
        CGSize(width: 404 + (model.canShowCameraPreview ? 36 : 0) + (model.isRecordingMicrophone ? 36 : 0), height: 52)
    }
    @Bindable var model: AppModel
    @State private var hovered: String?
    @State private var confirm: String?

    var body: some View {
        HStack(spacing: 4) {
            MoveGrip().frame(width: 26, height: 40).help("Drag to move the recording controls")
            Circle().fill(model.isPaused ? Color.orange : Color(red: 1, green: 0.36, blue: 0.33))
                .frame(width: 8, height: 8)
            Text(String(format: "%02d:%02d", Int(model.elapsed) / 60, Int(model.elapsed) % 60))
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .frame(minWidth: 55)
            if model.isRecordingMicrophone {
                microphoneMeter
            }
            Rectangle().fill(.white.opacity(0.2)).frame(width: 1, height: 20).padding(.horizontal, 4)
            control(model.isPaused ? "play.fill" : "pause.fill", model.isPaused ? "Resume" : "Pause") { model.togglePause() }
            control("flag", "Flag this moment") { model.flagMoment() }
            control("arrow.counterclockwise", "Restart recording") { confirm = "Restart" }
            control("trash", "Discard take") { confirm = "Discard" }
            if model.canShowCameraPreview {
                control(model.cameraPreviewVisible ? "pip.exit" : "pip.enter",
                        model.cameraPreviewVisible ? "Hide camera preview · Camera keeps recording" : "Show camera preview") {
                    model.setCameraPreviewVisible(!model.cameraPreviewVisible)
                }
            }
            control("eye.slash", "Hide controls · Restore from the Pelora menu bar icon") { model.setRecordingBarVisible(false) }
            Spacer(minLength: 0)
            Button { Task { await model.finishRecording() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "stop.fill").font(.system(size: 10))
                    Text("Finish").font(.system(size: 13, weight: .semibold))
                }
                .frame(width: 82, height: 34)
                .background(Color(red: 0.84, green: 0.20, blue: 0.18), in: RoundedRectangle(cornerRadius: 10))
            }.help("Finish and open this take")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .disabled(model.isStopping)
        .padding(.horizontal, 9)
        .frame(width: size.width, height: size.height)
        .background(Color(white: 0.115), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.14)))
        .alert("\(confirm ?? "") this take?", isPresented: Binding(
            get: { confirm != nil }, set: { if !$0 { confirm = nil } }
        ), presenting: confirm) { action in
            Button(action, role: .destructive) {
                Task {
                    if action == "Restart" { await model.restartRecording() }
                    else { await model.discardRecording() }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("This deletes the current take.") }
    }

    private var microphoneMeter: some View {
        let level = model.isPaused ? 0 : model.micLevel
        return HStack(spacing: 3) {
            Image(systemName: "mic.fill").font(.system(size: 12))
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4) { index in
                    let active = level > [Float(0.006), 0.04, 0.16, 0.5][index]
                    Capsule().fill(active ? Color.mint : Color.white.opacity(0.32))
                        .frame(width: 2, height: CGFloat(5 + index * 4))
                }
            }
        }
        .frame(width: 32, height: 34)
        .help("Microphone input · Speak and check that the bars light up")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Microphone level")
        .accessibilityValue(Text(level > 0.006 ? "Signal detected" : "Quiet"))
    }

    private func control(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 32, height: 34)
                .background(.white.opacity(hovered == symbol ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .help(title).accessibilityLabel(title)
        .onHover { hovered = $0 ? symbol : nil }
    }
}
