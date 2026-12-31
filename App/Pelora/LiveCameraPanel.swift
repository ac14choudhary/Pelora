import AppKit
import AVFoundation
import SwiftUI

/// A local monitor for the existing camera track. No second capture session or
/// per-frame bitmap conversion is needed, and dragging never edits the film.
@MainActor
final class LiveCameraPanel {
    static let shared = LiveCameraPanel()
    static let diameter: CGFloat = 176
    private var panel: NSPanel?
    private var preview: AVCaptureVideoPreviewLayer?
    private var lastOrigin: CGPoint?

    static func frame(in bounds: CGRect, previous: CGPoint?) -> CGRect {
        let side = min(diameter, bounds.width, bounds.height)
        let origin = previous ?? CGPoint(x: bounds.maxX - side - 24, y: bounds.minY + 24)
        return CGRect(x: min(max(bounds.minX, origin.x), bounds.maxX - side),
                      y: min(max(bounds.minY, origin.y), bounds.maxY - side), width: side, height: side)
    }

    func show(model: AppModel) -> Bool {
        guard model.canShowCameraPreview else { return false }
        if let panel {
            panel.orderFrontRegardless()
            return true
        }
        guard let screen = model.capture.previewScreen ?? NSScreen.main,
              let preview = model.capture.makeCameraPreview(mirrored: model.document.style.webcam.mirrored) else { return false }
        self.preview = preview
        let frame = Self.frame(in: screen.visibleFrame, previous: lastOrigin)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = true
        panel.isMovableByWindowBackground = true
        panel.contentView = NSHostingView(rootView: LiveCameraView(model: model) {
            CameraSurface(preview: preview)
        })
        panel.setFrame(frame, display: false)
        panel.orderFrontRegardless()
        self.panel = panel
        return true
    }

    // Hiding the monitor should never reconfigure the camera during a take.
    func hide() {
        panel?.orderOut(nil)
    }

    func finish() {
        if let panel { lastOrigin = panel.frame.origin }
        hide()
        preview?.session = nil
        preview = nil
        panel = nil
    }

    func contains(eventPoint: CGPoint) -> Bool {
        guard let panel, panel.isVisible, let primary = NSScreen.screens.first else { return false }
        return panel.frame.contains(CGPoint(x: eventPoint.x, y: primary.frame.maxY - eventPoint.y))
    }
}

private struct CameraSurface: NSViewRepresentable {
    let preview: AVCaptureVideoPreviewLayer

    final class Surface: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            window.performDrag(with: event)
            if let screen = window.screen ?? NSScreen.main {
                let frame = LiveCameraPanel.frame(in: screen.visibleFrame, previous: window.frame.origin)
                window.setFrameOrigin(frame.origin)
            }
        }

        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

        override func layout() {
            super.layout()
            layer?.cornerRadius = min(bounds.width, bounds.height) / 2
        }
    }

    func makeNSView(context: Context) -> Surface {
        let view = Surface()
        view.layer = preview
        view.wantsLayer = true
        preview.masksToBounds = true
        view.toolTip = "Drag to move your camera preview"
        return view
    }

    func updateNSView(_ view: Surface, context: Context) {}
}

struct LiveCameraView<Feed: View>: View {
    @Bindable var model: AppModel
    @ViewBuilder var feed: Feed
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Circle().fill(Color(white: 0.1))
            feed.accessibilityLabel("Live camera preview")
            Circle().strokeBorder(.white.opacity(0.9), lineWidth: 2).allowsHitTesting(false)
            Group {
                if hovering {
                    Button { model.setCameraPreviewVisible(false) } label: {
                        Label("Hide", systemImage: "eye.slash")
                            .padding(.horizontal, 12).frame(height: 30).contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide camera preview")
                    .help("Hide the preview and keep recording the camera")
                } else if model.isPaused {
                    Label("Paused", systemImage: "pause.fill")
                        .padding(.horizontal, 12).frame(height: 30).allowsHitTesting(false)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .background(.black.opacity(0.75), in: Capsule())
            .padding(.bottom, 16)
        }
        .frame(width: LiveCameraPanel.diameter, height: LiveCameraPanel.diameter)
        .onHover { hovering = $0 }
    }
}
