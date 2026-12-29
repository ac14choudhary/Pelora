import SwiftUI

@main
struct PeloraApp: App {
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup("Pelora") {
            RootView(model: model)
                .frame(minWidth: 1180, minHeight: 760)
                .onAppear { model.bootstrap() }
        }
        .defaultSize(width: 1320, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Film…") { model.openProject() }
                    .keyboardShortcut("o")
                Button("Save Film") { try? model.save() }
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
