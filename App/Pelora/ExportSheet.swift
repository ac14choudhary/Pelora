import SwiftUI
import PeloraCore

struct ExportSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export film")
                .font(.system(size: 24, weight: .semibold, design: .serif))
            Picker("Format", selection: $model.document.export.format) {
                Text("MP4").tag(ExportFormat.mp4)
                Text("MOV").tag(ExportFormat.mov)
                Text("GIF").tag(ExportFormat.gif)
            }
            .pickerStyle(.segmented)

            Picker("Size", selection: $model.document.export.longEdge) {
                Text("1280").tag(1280)
                Text("1920").tag(1920)
                Text("3840").tag(3840)
            }
            Picker("Frames", selection: $model.document.export.fps) {
                Text("24 fps").tag(24)
                Text("30 fps").tag(30)
                Text("60 fps").tag(60)
            }
            Picker("Quality", selection: $model.document.export.quality) {
                Text("Draft").tag(ExportQuality.draft)
                Text("Standard").tag(ExportQuality.standard)
                Text("High").tag(ExportQuality.high)
            }
            Toggle("Copy the file to the clipboard", isOn: $model.document.export.copyToClipboard)

            if model.isExporting {
                ProgressView(value: model.exportProgress)
                Text("Rendering the film.")
                    .font(.system(size: 12))
                    .foregroundStyle(PeloraTheme.mute)
            }

            HStack {
                Button("Close") { dismiss() }
                Spacer()
                Button("Export") {
                    Task { await model.exportFilm() }
                }
                .buttonStyle(PeloraPrimaryButton())
                .disabled(model.isExporting || model.document.takes.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 420)
        .background(PeloraTheme.paper)
    }
}
