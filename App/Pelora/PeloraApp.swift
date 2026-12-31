import AppKit
import SwiftUI

@main
struct PeloraApp: App {
    @NSApplicationDelegateAdaptor(PeloraDelegate.self) private var delegate
    @State private var model = AppModel.shared

    var body: some Scene {
        Window("Pelora", id: "pelora-main") {
            RootView(model: model)
                .preferredColorScheme(.light)
                .frame(minWidth: model.workspace.minimum.width, minHeight: model.workspace.minimum.height)
                .background(WindowSizerView(model: model, workspace: model.workspace))
                .onAppear { model.bootstrap() }
                .onOpenURL { url in
                    model.handleOpenURL(url)
                }
        }
        .defaultSize(width: 760, height: 580)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(model.dashboardAction) { model.presentDashboard() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(model.busy)
                Button("Record Screen…") { model.presentRecorder() }
                    .keyboardShortcut("n").disabled(model.busy)
                Button("Open Film…") { model.openProject() }
                    .keyboardShortcut("o").disabled(model.busy)
                Menu("Open Recent") {
                    if model.recentProjects.isEmpty {
                        Button("No recent films") {}
                            .disabled(true)
                    }
                    ForEach(model.recentProjects, id: \.self) { url in
                        Button(model.filmTitle(for: url)) {
                            model.openRecent(url)
                        }
                    }
                }
                .disabled(model.busy)
                Button(model.importAction) { model.importVideo() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(model.busy)
                Divider()
                Button("Save Film") { model.saveFromMenu() }
                    .keyboardShortcut("s").disabled(model.usesLauncher || model.busy)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.undo() }.disabled(model.usesLauncher || !model.canUndo)
                    .keyboardShortcut("z")
                Button("Redo") { model.redo() }.disabled(model.usesLauncher || !model.canRedo)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy This Frame") { model.copyCurrentFrame() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(!model.canExport)
            }
            CommandGroup(after: .sidebar) {
                Button(model.isPlaying ? "Pause" : "Play") { model.togglePlayback() }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(model.usesLauncher || model.busy || model.document.timeline.clips.isEmpty)
                Button("Find a Command…") { model.showCommandMenu = true }
                    .keyboardShortcut("k").disabled(model.busy)
                Button("Speaker Notes") {
                    model.showNotes = true
                    SpeakerNotesPanel.shared.show(model: model)
                }
                Button("Shortcuts") { model.showShortcutList = true }
                    .keyboardShortcut("/", modifiers: [.command])
            }
            CommandMenu("Timeline") {
                Button("Zoom In") { model.zoomTimeline(to: model.viewport.scale * 2) }
                    .keyboardShortcut("=", modifiers: .command)
                    .disabled(model.usesLauncher || model.busy || model.viewport.scale >= 16)
                Button("Zoom Out") { model.zoomTimeline(to: model.viewport.scale / 2) }
                    .keyboardShortcut("-", modifiers: .command)
                    .disabled(model.usesLauncher || model.busy || model.viewport.scale <= 1)
                Button("Fit Timeline") { model.zoomTimeline(to: 1) }
                    .keyboardShortcut("0", modifiers: .command)
                    .disabled(model.usesLauncher || model.busy)
                Divider()
                Button("Previous Frame") { model.stepFrame(-1) }
                    .disabled(model.usesLauncher || model.busy || model.playhead == 0)
                Button("Next Frame") { model.stepFrame(1) }
                    .disabled(model.usesLauncher || model.busy || model.playhead >= model.document.timeline.outputDuration)
                Toggle("Loop Preview", isOn: $model.repeatPreview)
                    .disabled(model.usesLauncher || model.busy)
                Divider()
                Button("Paste Zoom at Playhead") { model.pasteZoom() }
                    .disabled(model.usesLauncher || !model.canAddZoom || model.copiedZoom == nil)
            }
            CommandMenu("Take") {
                Button("Record Screen…") { model.presentRecorder() }.disabled(model.busy)
                Button(model.isPaused ? "Resume Take" : "Pause Take") { model.togglePause() }
                    .disabled(!model.isRecording || model.isStopping)
                Button("Finish Take") {
                    Task { await model.finishRecording() }
                }
                .disabled(!model.isRecording || model.isStopping)
                Button("Flag This Moment") { model.flagMoment() }
                    .disabled(!model.isRecording || model.isStopping)
                Divider()
                Button("Split at Playhead") { model.splitAtPlayhead() }.disabled(model.usesLauncher || !model.canSplit)
                    .keyboardShortcut("b")
                Button("Add a Zoom") { model.addManualZoom() }.disabled(model.usesLauncher || !model.canAddZoom)
                Button("Add a Cover") { model.addManualMask() }.disabled(model.usesLauncher || model.busy)
            }
            CommandMenu("Export") {
                Button("Quick Export…") { Task { await model.exportFilm() } }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(!model.canExport)
                Button("Export Film…") { model.showExporter = true }
                    .keyboardShortcut("e")
                    .disabled(!model.canExport)
                Button("Copy This Frame") { model.copyCurrentFrame() }
                    .disabled(!model.canExport)
                Button("Save Captions…") { model.exportCaptions() }
                    .disabled(model.document.captions.isEmpty)
            }
            CommandGroup(replacing: .help) {
                Button("Pelora Shortcuts") { model.showShortcutList = true }
                    .keyboardShortcut("?", modifiers: [.command])
            }
        }

        MenuBarExtra("Pelora", systemImage: model.isRecording ? "record.circle.fill" : "record.circle") {
            if !model.isRecording {
                Button(model.dashboardAction) { model.presentDashboard() }.disabled(model.busy)
                Button(model.importAction) {
                    model.importVideo()
                }.disabled(model.busy)
                Divider()
            }
            Button(model.isRecording ? "Finish Take" : "Record Screen…") {
                if model.isRecording {
                    Task { await model.finishRecording() }
                } else {
                    model.presentRecorder()
                }
            }
            .disabled(model.busy && !model.isRecording || model.isStopping)
            Button(model.isPaused ? "Resume" : "Pause") {
                model.togglePause()
            }
            .disabled(!model.isRecording || model.isStopping)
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
            Button("Open Film…") { model.openProject() }.disabled(model.busy)
            Button("Export…") { model.showExporter = true }
                .disabled(!model.canExport)
        }
    }
}

/// Closing the window leaves the menu-bar editor alive. Quitting the process
/// must also save any pending edits, including a take that just finished.
@MainActor
private final class PeloraDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let model = AppModel.shared
        if model.isRecording && !model.isStopping {
            Task { @MainActor in
                await model.finishRecording()
                sender.reply(toApplicationShouldTerminate: model.lastError == nil && self.save(model))
            }
            return .terminateLater
        }
        if model.busy {
            let alert = NSAlert()
            alert.messageText = "Pelora is still working"
            alert.informativeText = "Wait for the current operation to finish before quitting."
            alert.runModal()
            return .terminateCancel
        }
        return save(model) ? .terminateNow : .terminateCancel
    }

    private func save(_ model: AppModel) -> Bool {
        do {
            try model.savePendingChanges()
            return true
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn’t save the film before quitting"
            alert.addButton(withTitle: "Keep editing")
            alert.addButton(withTitle: "Quit without saving")
            return alert.runModal() == .alertSecondButtonReturn
        }
    }
}

private extension AppModel.Workspace {
    var minimum: CGSize {
        switch self {
        case .dashboard: CGSize(width: 580, height: 480)
        case .recorder: CGSize(width: 556, height: 510)
        case .editor: CGSize(width: 980, height: 640)
        }
    }

    var preferred: CGSize {
        switch self {
        case .dashboard: CGSize(width: 760, height: 580)
        case .recorder: CGSize(width: 556, height: 600)
        case .editor: CGSize(width: 1260, height: 760)
        }
    }
}

private struct WindowSizerView: NSViewRepresentable {
    let model: AppModel
    let workspace: AppModel.Workspace

    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) {
        view.model = model
        view.workspace = workspace
        DispatchQueue.main.async { view.resizeIfNeeded() }
    }

    final class Host: NSView {
        weak var model: AppModel?
        var workspace: AppModel.Workspace = .dashboard
        var previous: AppModel.Workspace?
        var editorFrame: NSRect?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            resizeIfNeeded()
        }
        func resizeIfNeeded() {
            guard let window, previous != workspace, let screen = window.screen ?? NSScreen.main else { return }
            model?.mainWindow = window
            if previous == .editor { editorFrame = window.frame }
            previous = workspace
            guard !window.styleMask.contains(.fullScreen) else { return }
            let visible = screen.visibleFrame.insetBy(dx: 8, dy: 8)
            let size = workspace.preferred
            var frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: size))
            frame.origin = CGPoint(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2)
            if workspace == .editor, let editorFrame { frame = editorFrame }
            frame.size.width = min(frame.width, visible.width)
            frame.size.height = min(frame.height, visible.height)
            frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
            frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
            window.setFrame(frame.integral, display: true)
        }
    }
}
