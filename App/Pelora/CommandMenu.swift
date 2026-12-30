import SwiftUI

struct CommandMenuSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private var actions: [(String, () -> Void)] {
        [
            ("Record Screen", { model.presentRecorder() }),
            ("Play or pause", { model.togglePlayback() }),
            ("Split at the playhead", { model.splitAtPlayhead() }),
            ("Add a zoom", { model.addManualZoom() }),
            ("Write captions", { Task { await model.generateCaptions() } }),
            ("Shorten long pauses", { model.shortenPauses() }),
            ("Cut filler lines", { model.removeFillerLines() }),
            ("Copy this frame", { model.copyCurrentFrame() }),
            ("Export", { model.showExporter = true }),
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
            ForEach(shown, id: \.0) { action in
                Button(action.0) {
                    action.1()
                    dismiss()
                }
                .buttonStyle(PeloraButtonStyle(kind: .quiet))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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
