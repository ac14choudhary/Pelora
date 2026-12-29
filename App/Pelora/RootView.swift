import SwiftUI
import PeloraCore

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 1240
            VStack(spacing: 0) {
                header
                Divider().overlay(PeloraTheme.line)
                HStack(spacing: 0) {
                    TakeRail(model: model)
                        .frame(width: compact ? 200 : 224)
                    Divider().overlay(PeloraTheme.line)
                    VStack(spacing: 0) {
                        StagePreview(model: model)
                        Divider().overlay(PeloraTheme.line)
                        TimelinePane(model: model)
                            .frame(height: compact ? 248 : 272)
                    }
                    Divider().overlay(PeloraTheme.line)
                    InspectorPane(model: model)
                        .frame(width: compact ? 268 : 292)
                }
                statusBar
            }
        }
        .background(PeloraTheme.paper)
        .focusEffectDisabled()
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
        HStack(spacing: 8) {
            Text("Pelora")
                .font(PeloraTheme.title)
                .foregroundStyle(PeloraTheme.ink)
            KitInput(placeholder: "Film name", text: $model.document.name, label: "Film name")
                .frame(maxWidth: 200)
            Spacer(minLength: 8)
            if model.isRecording {
                Text(timeLabel(model.elapsed))
                    .font(PeloraTheme.mono)
                    .foregroundStyle(PeloraTheme.clayInk)
                Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                    .buttonStyle(PeloraButtonStyle())
                Button("Finish Take") {
                    Task { await model.finishRecording() }
                }
                .buttonStyle(PeloraButtonStyle(kind: .primary))
            } else {
                Button("Import") { model.importVideo() }
                    .buttonStyle(PeloraButtonStyle(kind: .quiet))
                    .kitTooltip("Import a video")
                    .accessibilityLabel("Import")
                Button("Notes") {
                    model.showNotes = true
                    SpeakerNotesPanel.shared.show(model: model)
                }
                .buttonStyle(PeloraButtonStyle(kind: .quiet))
                .kitTooltip("Speaker notes")
                .accessibilityLabel("Notes")
                Button("Commands") { model.showCommandMenu = true }
                    .buttonStyle(PeloraButtonStyle(kind: .quiet))
                    .kitTooltip("Find a command")
                    .accessibilityLabel("Commands")
                if model.recoveredTakeMessage != nil {
                    Button("Recover take") { model.adoptRecoveredTake() }
                        .buttonStyle(PeloraButtonStyle())
                }
                Button("Open") { model.openProject() }
                    .buttonStyle(PeloraButtonStyle())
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
                .buttonStyle(PeloraButtonStyle())
                .disabled(model.document.takes.isEmpty)
                .accessibilityLabel("Save")
                Button("New Take") { model.showRecorder = true }
                    .buttonStyle(PeloraButtonStyle(kind: .primary))
                    .accessibilityLabel("New Take")
                Button("Export") { model.showExporter = true }
                    .buttonStyle(PeloraButtonStyle())
                    .disabled(model.document.takes.isEmpty)
                    .accessibilityLabel("Export")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(PeloraTheme.card)
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            Text(model.lastError ?? model.statusMessage)
                .font(PeloraTheme.caption)
                .foregroundStyle(model.lastError == nil ? PeloraTheme.mute : PeloraTheme.clayInk)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text("⌃⌥⌘R record   ⌃⌥⌘P pause   ⌘K")
                .font(PeloraTheme.caption)
                .foregroundStyle(PeloraTheme.mute)
                .lineLimit(1)
                .accessibilityLabel("Recording shortcuts")
        }
        .padding(.horizontal, 16)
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
