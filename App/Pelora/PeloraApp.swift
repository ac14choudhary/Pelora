import AppKit
import SwiftUI

@main
struct PeloraApp: App {
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup("Pelora") {
            RootView(model: model)
                .preferredColorScheme(.light)
                .frame(minWidth: 980, minHeight: 640)
                .onAppear {
                    model.bootstrap()
                    DispatchQueue.main.async {
                        fitWindowToVisibleScreen()
                    }
                }
                .onOpenURL { url in
                    model.handleOpenURL(url)
                }
        }
        .defaultSize(width: 1260, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Take…") { model.showRecorder = true }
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
                Button("Undo") { model.undo() }
                    .keyboardShortcut("z")
                Button("Redo") { model.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy This Frame") { model.copyCurrentFrame() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            CommandGroup(after: .sidebar) {
                Button(model.isPlaying ? "Pause" : "Play") { model.togglePlayback() }
                    .keyboardShortcut(.space, modifiers: [])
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
                Button("New Take…") { model.showRecorder = true }
                Button(model.isPaused ? "Resume Take" : "Pause Take") { model.togglePause() }
                    .disabled(!model.isRecording)
                Button("Finish Take") {
                    Task { await model.finishRecording() }
                }
                .disabled(!model.isRecording)
                Button("Flag This Moment") { model.flagMoment() }
                    .disabled(!model.isRecording)
                Divider()
                Button("Split at Playhead") { model.splitAtPlayhead() }
                    .keyboardShortcut("b")
                Button("Add a Zoom") { model.addManualZoom() }
                Button("Add a Cover") { model.addManualMask() }
            }
            CommandMenu("Export") {
                Button("Export Film…") { model.showExporter = true }
                    .keyboardShortcut("e")
                    .disabled(model.document.takes.isEmpty)
                Button("Copy This Frame") { model.copyCurrentFrame() }
                    .disabled(model.document.takes.isEmpty)
                Button("Save Captions…") { model.exportCaptions() }
                    .disabled(model.document.captions.isEmpty)
            }
            CommandGroup(replacing: .help) {
                Button("Pelora Shortcuts") { model.showShortcutList = true }
                    .keyboardShortcut("?", modifiers: [.command])
            }
        }

        MenuBarExtra("Pelora", systemImage: model.isRecording ? "record.circle.fill" : "record.circle") {
            Button(model.isRecording ? "Finish Take" : "New Take…") {
                if model.isRecording {
                    Task { await model.finishRecording() }
                } else {
                    model.showRecorder = true
                }
            }
            Button(model.isPaused ? "Resume" : "Pause") {
                model.togglePause()
            }
            .disabled(!model.isRecording)
            Divider()
            Button("Open Film…") { model.openProject() }
            Button("Export…") { model.showExporter = true }
                .disabled(model.document.takes.isEmpty)
        }
    }
}

@MainActor
private func fitWindowToVisibleScreen() {
    guard let window = NSApp.windows.first(where: { $0.isVisible && $0.title == "Pelora" }) ?? NSApp.windows.first,
          let screen = window.screen ?? NSScreen.main else { return }
    let visible = screen.visibleFrame.insetBy(dx: 12, dy: 12)
    var frame = window.frame
    frame.size.width = min(max(visible.width, 980), visible.width)
    frame.size.height = min(max(visible.height, 640), visible.height)
    frame.origin.x = visible.midX - frame.width / 2
    frame.origin.y = visible.midY - frame.height / 2
    window.setFrame(frame, display: true)
}
