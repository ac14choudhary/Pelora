import SwiftUI
import PeloraCore

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ZStack {
            if model.isRecording {
                VStack(spacing: 16) {
                    Text(model.isPaused ? "Paused" : "Recording").font(PeloraTheme.title)
                    Text(timeLabel(model.elapsed)).font(.system(size: 40, design: .monospaced))
                    HStack {
                        Button(model.isPaused ? "Resume" : "Pause", systemImage: model.isPaused ? "play.fill" : "pause.fill") {
                            model.togglePause()
                        }
                        .kitTooltip(model.isPaused ? "Resume recording" : "Pause recording")
                        Button("Finish recording", systemImage: "stop.fill") { Task { await model.finishRecording() } }
                            .buttonStyle(PeloraButtonStyle(kind: .destructive, size: .icon))
                            .kitTooltip("Finish recording and open this take")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(PeloraButtonStyle(size: .icon))
                    .disabled(model.isStopping)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.workspace == .dashboard {
                DashboardView(model: model)
            } else if model.workspace == .recorder {
                RecordSheet(model: model)
            } else {
                editor.background(PlaybackKeys(model: model))
                    .dropDestination(for: URL.self) { urls, _ in
                        guard !model.busy, urls.count == 1, let url = urls.first, url.isFileURL,
                              url.pathExtension.lowercased() == "peloralook" else { return false }
                        model.importLook(at: url)
                        return true
                    }
            }
        }
        .disabled(model.isImporting || model.isExporting)
        .overlay {
            if model.isImporting {
                ZStack {
                    PeloraTheme.paper.opacity(0.86)
                    ProgressView("Importing video…").controlSize(.regular)
                }
            }
        }
        .background(PeloraTheme.paper)
        .environment(\.sliderFocusChanged, { id, active in
            if active { model.focusedSlider = id }
            else if model.focusedSlider == id { model.focusedSlider = nil }
        })
        .toolbarTips()
        .onAppear { model.reopenWindow = { [openWindow] in openWindow(id: "pelora-main") } }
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
                    if model.showsClips {
                        TakeRail(model: model)
                            .frame(width: compact ? 108 : 120)
                        Divider().overlay(PeloraTheme.line)
                    }
                    VStack(spacing: 0) {
                        StagePreview(model: model)
                        Divider().overlay(PeloraTheme.line)
                        TimelinePane(model: model, compact: compact)
                    }
                    if model.showsInspector {
                        Divider().overlay(PeloraTheme.line)
                        InspectorPane(model: model)
                            .frame(width: compact ? 272 : 288)
                    }
                }
                statusBar
            }
        }
        .background(PeloraTheme.paper)
        .focusEffectDisabled()
    }

    private var exportExplanation: String {
        if model.isExporting { return "An export is already in progress." }
        if model.isScanningText || model.isScanningFaces { return "Wait for the privacy scan to finish." }
        if model.isTranscribing { return "Wait for transcription to finish." }
        if model.busy { return "Wait for the current task to finish." }
        if model.document.timeline.clips.isEmpty { return "Add a clip before exporting." }
        return "Choose the format, resolution, frame rate and quality."
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button(model.dashboardAction, systemImage: "house") { model.presentDashboard() }
                .disabled(model.busy)
                .toolbarTip("Dashboard", "Save this film and return to your recent films.", shortcut: "⇧⌘D")
            Button("Clips", systemImage: "sidebar.left") { model.showsClips.toggle() }
                .toolbarTip(model.showsClips ? "Hide clips" : "Show clips", "Toggle the list of clips on the left.")
                .accessibilityValue(model.showsClips ? "Visible" : "Hidden")
            Text("Pelora").font(PeloraTheme.title).foregroundStyle(PeloraTheme.ink)
                .padding(.trailing, 8)
            KitInput(placeholder: "Film name", text: Binding(get: { model.document.name }, set: model.renameFilm), label: "Film name")
                .frame(maxWidth: 200)
            Spacer(minLength: 8)
            canvasMenu
            Spacer(minLength: 8)
            if model.recoveredTakeMessage != nil {
                Button("Recover take", systemImage: "arrow.counterclockwise.circle") { model.adoptRecoveredTake() }
                    .toolbarTip("Recover take", "Open the film with the interrupted recording and recover the take.")
            }
            Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }
                .disabled(!model.canUndo)
                .toolbarTip("Undo", model.busy ? "Wait for the current task to finish." :
                    model.canUndo ? "Reverse the last edit." : "There are no edits to undo.", shortcut: "⌘Z")
            Button("Redo", systemImage: "arrow.uturn.forward") { model.redo() }
                .disabled(!model.canRedo)
                .toolbarTip("Redo", model.busy ? "Wait for the current task to finish." :
                    model.canRedo ? "Restore the edit you just undid." : "There are no edits to redo.", shortcut: "⇧⌘Z")
            Rectangle().fill(PeloraTheme.line).frame(width: 1, height: 20).padding(.horizontal, 4)
            Button("Commands", systemImage: "command") { model.showCommandMenu = true }
                .disabled(model.busy)
                .toolbarTip("Find a command", "Search for an action and run it by name.", shortcut: "⌘K")
            Button("Open film", systemImage: "folder") { model.openProject() }
                .disabled(model.busy)
                .toolbarTip("Open film", "Choose a saved Pelora film to edit.", shortcut: "⌘O")
            Button("Save film", systemImage: "square.and.arrow.down") { model.saveFromMenu() }
                .disabled(model.busy || model.document.takes.isEmpty)
                .toolbarTip("Save film", "Save your edits and current playhead position.", shortcut: "⌘S")
            Button("Export") { model.showExporter = true }
                .buttonStyle(PeloraButtonStyle(kind: .primary))
                .disabled(!model.canExport)
                .toolbarTip("Export film", exportExplanation, shortcut: "⌘E")
                .padding(.horizontal, 4)
            Button("Inspector", systemImage: "sidebar.right") { model.showsInspector.toggle() }
                .toolbarTip(model.showsInspector ? "Hide inspector" : "Show inspector",
                            model.showsInspector ? "Close the right panel to enlarge the preview." : "Bring back the editing tools on the right.")
                .accessibilityValue(model.showsInspector ? "Visible" : "Hidden")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
        .padding(.horizontal, 12)
        .frame(height: 52)
        .background(PeloraTheme.card)
    }

    private var canvasMenu: some View {
        let aspect = model.document.style.aspect
        let spec = model.document.export
        return Menu {
            Section("Aspect ratio") {
                ForEach(AspectPreset.allCases) { choice in
                    Button {
                        guard choice != aspect else { return }
                        model.checkpoint()
                        model.document.style.aspect = choice
                    } label: {
                        if choice == aspect { Label(choice.label, systemImage: "checkmark") }
                        else { Text(choice.label) }
                    }
                }
            }
            Section("Canvas size") {
                ForEach(spec.sizeChoices, id: \.self) { edge in
                    let title = spec.sizeLabel(edge, aspect: aspect)
                    Button {
                        guard edge != spec.longEdge else { return }
                        model.checkpoint()
                        model.document.export.longEdge = edge
                    } label: {
                        if edge == spec.longEdge { Label(title, systemImage: "checkmark") }
                        else { Text(title) }
                    }
                }
            }
        } label: {
            Text(spec.sizeLabel(spec.longEdge, aspect: aspect))
                .font(.system(size: 13, weight: .medium).monospacedDigit())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(PeloraTheme.paper, in: RoundedRectangle(cornerRadius: 7))
        .labelStyle(.titleAndIcon)
        .toolbarTip("Canvas size", "Set the aspect ratio and resolution for your film.")
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            if model.isExporting {
                Text(model.exportStatus).font(PeloraTheme.caption)
            } else if model.isTranscribing {
                ProgressView().controlSize(.mini)
                Text("Transcribing").font(PeloraTheme.caption)
            } else if let progress = model.faceScanProgress {
                ProgressView(value: progress).frame(width: 68)
                Text("Checking faces").font(PeloraTheme.caption)
            } else if let progress = model.textScanProgress {
                ProgressView(value: progress).frame(width: 68)
                Text("Checking text").font(PeloraTheme.caption)
            }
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
        .padding(.vertical, 5)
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
                guard let self, let model = self.model, !model.busy, model.workspace == .editor else { return event }
                guard self.window == event.window, event.window?.attachedSheet == nil,
                      !(event.window?.firstResponder is NSTextView) else { return event }
                let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
                guard modifiers.isEmpty else { return event }
                if event.keyCode == 123 || event.keyCode == 124 {
                    guard model.focusedSlider == nil else { return event }
                    model.stepFrame(event.keyCode == 123 ? -1 : 1)
                    return nil
                }
                switch event.charactersIgnoringModifiers {
                case "k":
                    if !event.isARepeat { model.togglePlayback() }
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
