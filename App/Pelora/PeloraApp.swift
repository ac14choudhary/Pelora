import AppKit
import SwiftUI

@main
struct PeloraApp: App {
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup("Pelora") {
            RootView(model: model)
                .preferredColorScheme(.light)
                .frame(minWidth: model.usesLauncher ? 556 : 980, minHeight: model.usesLauncher ? 510 : 640)
                .background(WindowSizerView(model: model, compact: model.usesLauncher))
                .onAppear { model.bootstrap() }
                .onOpenURL { url in
                    model.handleOpenURL(url)
                }
        }
        .defaultSize(width: 556, height: 600)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Record Screen…") { model.presentRecorder() }
                    .keyboardShortcut("n")
                Button("Open Film…") { model.openProject() }
                    .keyboardShortcut("o")
                Menu("Open Recent") {
                    if model.recentProjects.isEmpty {
                        Button("No recent films") {}
                            .disabled(true)
                    }
                    ForEach(model.recentProjects, id: \.self) { url in
                        Button(url.deletingPathExtension().lastPathComponent) {
                            model.openRecent(url)
                        }
                    }
                }
                Button("Import Video…") { model.importVideo() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Divider()
                Button("Save Film") { model.saveFromMenu() }
                    .keyboardShortcut("s")
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.undo() }.disabled(!model.canUndo)
                    .keyboardShortcut("z")
                Button("Redo") { model.redo() }.disabled(!model.canRedo)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy This Frame") { model.copyCurrentFrame() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            CommandGroup(after: .sidebar) {
                Button(model.isPlaying ? "Pause" : "Play") { model.togglePlayback() }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(model.usesLauncher || model.document.timeline.clips.isEmpty)
                Button("Find a Command…") { model.showCommandMenu = true }
                    .keyboardShortcut("k")
                Button("Speaker Notes") {
                    model.showNotes = true
                    SpeakerNotesPanel.shared.show(model: model)
                }
                Button("Shortcuts") { model.showShortcutList = true }
                    .keyboardShortcut("/", modifiers: [.command])
            }
            CommandMenu("Take") {
                Button("Record Screen…") { model.presentRecorder() }
                Button(model.isPaused ? "Resume Take" : "Pause Take") { model.togglePause() }
                    .disabled(!model.isRecording)
                Button("Finish Take") {
                    Task { await model.finishRecording() }
                }
                .disabled(!model.isRecording)
                Button("Flag This Moment") { model.flagMoment() }
                    .disabled(!model.isRecording)
                Divider()
                Button("Split at Playhead") { model.splitAtPlayhead() }.disabled(!model.canSplit)
                    .keyboardShortcut("b")
                Button("Add a Zoom") { model.addManualZoom() }.disabled(!model.canAddZoom)
                Button("Add a Cover") { model.addManualMask() }
            }
            CommandMenu("Export") {
                Button("Export Film…") { model.showExporter = true }
                    .keyboardShortcut("e")
                    .disabled(model.usesLauncher || model.busy || model.document.timeline.clips.isEmpty)
                Button("Copy This Frame") { model.copyCurrentFrame() }
                    .disabled(model.usesLauncher || model.busy || model.document.timeline.clips.isEmpty)
                Button("Save Captions…") { model.exportCaptions() }
                    .disabled(model.document.captions.isEmpty)
            }
            CommandGroup(replacing: .help) {
                Button("Pelora Shortcuts") { model.showShortcutList = true }
                    .keyboardShortcut("?", modifiers: [.command])
            }
        }

        MenuBarExtra("Pelora", systemImage: model.isRecording ? "record.circle.fill" : "record.circle") {
            Button(model.isRecording ? "Finish Take" : "Record Screen…") {
                if model.isRecording {
                    Task { await model.finishRecording() }
                } else {
                    model.presentRecorder()
                }
            }
            Button(model.isPaused ? "Resume" : "Pause") {
                model.togglePause()
            }
            .disabled(!model.isRecording)
            if model.isRecording {
                Button(model.recordingBarVisible ? "Hide recording controls" : "Show recording controls") {
                    model.setRecordingBarVisible(!model.recordingBarVisible)
                }
                .disabled(!model.canShowRecordingBar)
                if model.canShowCameraPreview {
                    Button(model.cameraPreviewVisible ? "Hide camera preview" : "Show camera preview") {
                        model.setCameraPreviewVisible(!model.cameraPreviewVisible)
                    }
                }
            }
            Divider()
            Button("Open Film…") { model.openProject() }
            Button("Export…") { model.showExporter = true }
                .disabled(model.usesLauncher || model.busy || model.document.timeline.clips.isEmpty)
        }
    }
}

private struct WindowSizerView: NSViewRepresentable {
    let model: AppModel
    let compact: Bool

    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) {
        view.model = model
        view.compact = compact
        DispatchQueue.main.async { view.resizeIfNeeded() }
    }

    final class Host: NSView {
        weak var model: AppModel?
        var compact = true
        var previous: Bool?
        var editorFrame: NSRect?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            resizeIfNeeded()
        }
        func resizeIfNeeded() {
            guard let window, previous != compact, let screen = window.screen ?? NSScreen.main else { return }
            model?.mainWindow = window
            if previous == false { editorFrame = window.frame }
            previous = compact
            guard !window.styleMask.contains(.fullScreen) else { return }
            let visible = screen.visibleFrame.insetBy(dx: 8, dy: 8)
            let size = compact ? CGSize(width: 556, height: 600) : CGSize(width: 1260, height: 760)
            var frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: size))
            frame.origin = CGPoint(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2)
            if !compact, let editorFrame { frame = editorFrame }
            frame.size.width = min(frame.width, visible.width)
            frame.size.height = min(frame.height, visible.height)
            frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
            frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
            window.setFrame(frame.integral, display: true)
        }
    }
}
