import AppKit
import SwiftUI

@main
struct PeloraApp: App {
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup("Pelora") {
            RootView(model: model)
                .frame(minWidth: 980, minHeight: 640)
                .onAppear {
                    model.bootstrap()
                    DispatchQueue.main.async {
                        fitWindowToVisibleScreen()
                    }
                }
        }
        .defaultSize(width: 1180, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Film…") { model.openProject() }
                    .keyboardShortcut("o")
                Button("Save Film") {
                    do {
                        try model.save()
                        model.statusMessage = "Film saved."
                        model.lastError = nil
                    } catch {
                        model.lastError = error.localizedDescription
                    }
                }
                    .keyboardShortcut("s")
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
    frame.size.width = min(max(frame.size.width, 980), visible.width)
    frame.size.height = min(max(frame.size.height, 640), visible.height)
    frame.origin.x = visible.midX - frame.width / 2
    frame.origin.y = visible.midY - frame.height / 2
    window.setFrame(frame, display: true)
}
