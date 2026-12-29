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
                Text("ProRes").tag(ExportFormat.prores)
            }
            .pickerStyle(.segmented)

            Picker("Size", selection: $model.document.export.longEdge) {
                ForEach(sizeChoices, id: \.self) { edge in
                    Text("\(edge)").tag(edge)
                }
            }
            Picker("Frames", selection: $model.document.export.fps) {
                ForEach(frameChoices, id: \.self) { fps in
                    Text("\(fps) fps").tag(fps)
                }
            }
            Picker("Quality", selection: $model.document.export.quality) {
                Text("Draft").tag(ExportQuality.draft)
                Text("Standard").tag(ExportQuality.standard)
                Text("High").tag(ExportQuality.high)
            }
            if model.document.export.format == .prores {
                Picker("ProRes", selection: $model.document.export.proresProfile) {
                    ForEach(ProResProfile.allCases) { profile in
                        Text(profile.label).tag(profile)
                    }
                }
            }
            if model.document.export.format == .prores, model.document.export.proresProfile.keepsAlpha {
                Toggle("Transparent backdrop", isOn: transparentBinding)
            }
            Toggle("Copy the file to the clipboard", isOn: $model.document.export.copyToClipboard)
            Text(estimateLabel)
                .font(.system(size: 12))
                .foregroundStyle(PeloraTheme.mute)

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

    private var transparentBinding: Binding<Bool> {
        Binding(
            get: { model.finish.transparentBackdrop },
            set: { value in
                var finish = model.finish
                finish.transparentBackdrop = value
                model.finish = finish
            }
        )
    }

    private var sizeChoices: [Int] {
        var choices = [640, 1280, 1920, 3840]
        let current = model.document.export.longEdge
        if !choices.contains(current) {
            choices.append(current)
            choices.sort()
        }
        return choices
    }

    private var frameChoices: [Int] {
        var choices = [24, 30, 60]
        let current = model.document.export.fps
        if !choices.contains(current) {
            choices.append(current)
            choices.sort()
        }
        return choices
    }

    private var estimateLabel: String {
        let bytes = model.document.export.estimatedBytes(
            aspect: model.document.style.aspect,
            duration: model.document.timeline.outputDuration
        )
        let megabytes = Double(bytes) / 1_000_000
        return String(format: "About %.1f MB for this film.", megabytes)
    }
}
