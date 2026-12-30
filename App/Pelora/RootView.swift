import SwiftUI
import PeloraCore

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            if model.isRecording {
                VStack(spacing: 16) {
                    Text(model.isPaused ? "Paused" : "Recording").font(PeloraTheme.title)
                    Text(timeLabel(model.elapsed)).font(.system(size: 40, design: .monospaced))
                    HStack {
                        Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                        Button("Finish") { Task { await model.finishRecording() } }
                    }.disabled(model.isStopping)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.usesLauncher {
                RecordSheet(model: model)
            } else {
                editor.background(PlaybackKeys(model: model))
            }
        }
        .background(PeloraTheme.paper)
        .sheet(isPresented: $model.showExporter) { ExportSheet(model: model) }
        .sheet(isPresented: $model.showCommandMenu) { CommandMenuSheet(model: model) }
        .sheet(isPresented: $model.showShortcutList) { ShortcutListSheet() }
    }

    private var editor: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 1240
            VStack(spacing: 0) {
                header
                Divider().overlay(PeloraTheme.line)
                HStack(spacing: 0) {
                    TakeRail(model: model)
                        .frame(width: compact ? 184 : 204)
                    Divider().overlay(PeloraTheme.line)
                    VStack(spacing: 0) {
                        StagePreview(model: model)
                        Divider().overlay(PeloraTheme.line)
                        TimelinePane(model: model, compact: compact)
                            .frame(height: compact ? 248 : 272)
                    }
                    Divider().overlay(PeloraTheme.line)
                    InspectorPane(model: model)
                        .frame(width: compact ? 288 : 316)
                }
                statusBar
            }
        }
        .background(PeloraTheme.paper)
        .focusEffectDisabled()
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Pelora")
                .font(PeloraTheme.title)
                .foregroundStyle(PeloraTheme.ink)
            KitInput(placeholder: "Film name", text: $model.document.name, label: "Film name")
                .frame(maxWidth: 200)
            Spacer(minLength: 8)
            Group {
                Button { model.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .sm))
                    .disabled(!model.canUndo)
                    .accessibilityLabel("Undo").kitTooltip("Undo the last edit. ⌘Z")
                Button { model.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .sm))
                    .disabled(!model.canRedo)
                    .accessibilityLabel("Redo").kitTooltip("Redo the last undone edit. ⇧⌘Z")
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
                    .kitTooltip("Open a saved Pelora film. ⌘O").accessibilityLabel("Open")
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
                .kitTooltip("Save this film and its edits. ⌘S").accessibilityLabel("Save")
                Button("Export") { model.showExporter = true }
                    .buttonStyle(PeloraButtonStyle(kind: .primary))
                    .disabled(model.busy || model.document.timeline.clips.isEmpty)
                    .kitTooltip("Choose a file format and export the edited film. ⌘E").accessibilityLabel("Export")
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
                    model.seek(to: model.playhead - 1)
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
