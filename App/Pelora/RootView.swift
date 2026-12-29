import SwiftUI
import PeloraCore

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(PeloraTheme.line)
            HStack(spacing: 0) {
                TakeRail(model: model)
                    .frame(width: 248)
                Divider().overlay(PeloraTheme.line)
                VStack(spacing: 0) {
                    StagePreview(model: model)
                    Divider().overlay(PeloraTheme.line)
                    TimelinePane(model: model)
                        .frame(height: 292)
                }
                Divider().overlay(PeloraTheme.line)
                InspectorPane(model: model)
                    .frame(width: 280)
            }
            statusBar
        }
        .background(PeloraTheme.paper)
        .sheet(isPresented: $model.showRecorder) {
            RecordSheet(model: model)
        }
        .sheet(isPresented: $model.showExporter) {
            ExportSheet(model: model)
        }
        .sheet(isPresented: $model.showCommandMenu) {
            CommandMenuSheet(model: model)
        }
        .sheet(isPresented: $model.showShortcutList) {
            ShortcutListSheet()
        }
        .background(PlaybackKeys(model: model))
    }

    private var header: some View {
        HStack(spacing: 16) {
            Text("Pelora")
                .font(.system(size: 22, weight: .semibold, design: .serif))
                .foregroundStyle(PeloraTheme.ink)
            TextField("Film name", text: $model.document.name)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .frame(maxWidth: 280)
            Spacer()
            if model.isRecording {
                Text(timeLabel(model.elapsed))
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(PeloraTheme.clay)
                Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                Button("Finish Take") {
                    Task { await model.finishRecording() }
                }
                .buttonStyle(PeloraPrimaryButton())
            } else {
                Button("Import") { model.importVideo() }
                Button("Notes") {
                    model.showNotes = true
                    SpeakerNotesPanel.shared.show(model: model)
                }
                Button("Commands") { model.showCommandMenu = true }
                if model.recoveredTakeMessage != nil {
                    Button("Recover take") { model.adoptRecoveredTake() }
                }
                Button("Open") { model.openProject() }
                    .accessibilityLabel("Open")
                Button("Save") {
                    do {
                        try model.save()
                        model.statusMessage = "Film saved."
                        model.lastError = nil
                    } catch {
                        model.lastError = error.localizedDescription
                    }
                }
                    .disabled(model.document.takes.isEmpty)
                    .accessibilityLabel("Save")
                Button("New Take") { model.showRecorder = true }
                    .buttonStyle(PeloraPrimaryButton())
                    .accessibilityLabel("New Take")
                Button("Export") { model.showExporter = true }
                    .disabled(model.document.takes.isEmpty)
                    .accessibilityLabel("Export")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(PeloraTheme.card)
    }

    private var statusBar: some View {
        HStack {
            Text(model.lastError ?? model.statusMessage)
                .font(.system(size: 12))
                .foregroundStyle(model.lastError == nil ? PeloraTheme.mute : PeloraTheme.clay)
            Spacer()
            Text("⌃⌥⌘R record   ⌃⌥⌘P pause   ⌃⌥⌘F flag   ⌘K commands")
                .font(.system(size: 11))
                .foregroundStyle(PeloraTheme.mute)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(PeloraTheme.card)
    }

    private func timeLabel(_ time: Double) -> String {
        let total = Int(time)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private struct PlaybackKeys: NSViewRepresentable {
    var model: AppModel

    func makeNSView(context: Context) -> KeyCatcher {
        let view = KeyCatcher()
        view.model = model
        return view
    }

    func updateNSView(_ nsView: KeyCatcher, context: Context) {
        nsView.model = model
    }
}

private final class KeyCatcher: NSView {
    var model: AppModel?
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let model = self.model else { return event }
                if NSApp.keyWindow?.firstResponder is NSTextView { return event }
                guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty else { return event }
                switch event.charactersIgnoringModifiers {
                case "k":
                    model.stopPlayback()
                    return nil
                case "l":
                    if !model.isPlaying { model.togglePlayback() }
                    return nil
                case "j":
                    model.playhead = max(0, model.playhead - 1)
                    return nil
                default:
                    return event
                }
            }
        }
    }

    override func removeFromSuperview() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        super.removeFromSuperview()
    }
}

struct PeloraPrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(PeloraTheme.lagoon.opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.38))
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.8))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
