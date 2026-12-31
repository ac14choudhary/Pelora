import SwiftUI

struct CommandMenuSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private var actions: [(String, () -> Void)] {
        var actions: [(String, () -> Void)] = [
            ("Import video", { model.importVideo() }),
            ("Open film", { model.openProject() }),
            ("Record screen", { model.presentRecorder() })
        ]
        if model.workspace != .dashboard {
            actions.append((model.dashboardAction, { model.presentDashboard() }))
        }
        guard model.workspace == .editor else { return actions }
        if model.canExport {
            actions.append(("Export", { model.showExporter = true }))
            actions.append(("Quick export", { Task { await model.exportFilm() } }))
            actions.append(("Copy this frame", { model.copyCurrentFrame() }))
        }
        return actions + [
            ("Play or pause", { model.togglePlayback() }),
            ("Split at the playhead", { model.splitAtPlayhead() }),
            ("Add a zoom", { model.addManualZoom() }),
            ("Write captions", { Task { await model.generateCaptions() } }),
            ("Shorten long pauses", { model.shortenPauses() }),
            ("Cut filler lines", { model.removeFillerLines() }),
            ("Fit timeline", { model.zoomTimeline(to: 1) }),
            ("Zoom timeline in", { model.zoomTimeline(to: model.viewport.scale * 2) }),
            ("Zoom timeline out", { model.zoomTimeline(to: model.viewport.scale / 2) }),
            ("Show notes", {
                model.showNotes = true
                SpeakerNotesPanel.shared.show(model: model)
            }),
            ("Recover interrupted take", { model.adoptRecoveredTake() }),
            ("Extract raw tracks", { model.extractRawTracks() })
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Find a command")
                .font(PeloraTheme.title)
                .foregroundStyle(PeloraTheme.ink)
            PeloraField(placeholder: "Search", text: $model.commandQuery, label: "Search commands")
            let query = model.commandQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let shown = actions.filter { query.isEmpty || $0.0.lowercased().contains(query) }
            if shown.isEmpty {
                Text("No command matches that search.")
                    .font(PeloraTheme.label)
                    .foregroundStyle(PeloraTheme.mute)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(shown, id: \.0) { action in
                        Button(action.0) {
                            dismiss()
                            Task { @MainActor in action.1() }
                        }
                        .buttonStyle(PeloraButtonStyle(kind: .quiet))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(height: model.usesLauncher ? 172 : 320)
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(PeloraButtonStyle())
            }
        }
        .padding(24)
        .frame(width: 440)
        .background(PeloraTheme.paper)
        .focusEffectDisabled()
    }
}
