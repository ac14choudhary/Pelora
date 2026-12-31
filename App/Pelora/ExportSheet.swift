import SwiftUI
import PeloraCore

struct ExportSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Export film")
                .font(PeloraTheme.title)
                .foregroundStyle(PeloraTheme.ink)
            PeloraSegmented(
                title: "Format",
                selection: $model.document.export.format,
                options: [
                    (.mp4, "MP4"),
                    (.mov, "MOV"),
                    (.gif, "GIF"),
                    (.prores, "ProRes")
                ]
            )
            PeloraMenu(
                title: "Canvas size",
                selection: $model.document.export.longEdge,
                options: model.document.export.sizeChoices.map {
                    ($0, model.document.export.sizeLabel($0, aspect: model.document.style.aspect))
                }
            )
            PeloraMenu(
                title: "Frames",
                selection: frameRate,
                options: frameChoices.map { ($0, "\($0) fps") }
            )
            if model.document.export.format != .prores {
                PeloraMenu(
                    title: "Quality",
                    selection: $model.document.export.quality,
                    options: [
                        (.draft, "Draft"),
                        (.standard, "Standard"),
                        (.high, "High")
                    ]
                )
            }
            if model.document.export.format == .gif {
                PeloraMenu(title: "GIF repeats", selection: $model.document.export.gifRepeats,
                           options: [(0, "Forever"), (1, "Repeat once"), (2, "Repeat twice"), (4, "Repeat four times")])
                let spec = model.document.export
                let canvas = spec.canvas(aspect: model.document.style.aspect)
                let size = spec.gifSize(for: CGSize(width: canvas.width, height: canvas.height))
                Text("GIF output at this quality is \(Int(size.width)) × \(Int(size.height)).")
                    .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
            }
            if model.document.export.format == .prores {
                PeloraMenu(
                    title: "ProRes",
                    selection: $model.document.export.proresProfile,
                    options: ProResProfile.allCases.map { ($0, $0.label) }
                )
            }
            if model.document.export.format == .prores, model.document.export.proresProfile.keepsAlpha {
                PeloraToggle(title: "Transparent backdrop", isOn: transparentBinding)
            }
            KitCheckbox(title: "Copy the file to the clipboard", isOn: $model.document.export.copyToClipboard)
            if model.document.export.format != .gif {
                Text(estimateLabel)
                    .font(PeloraTheme.caption)
                    .foregroundStyle(PeloraTheme.mute)
            }

            if model.isExporting {
                ProgressView(value: model.exportProgress)
                    .tint(PeloraTheme.lagoon)
                Text(model.exportStatus)
                    .font(PeloraTheme.caption)
                    .foregroundStyle(PeloraTheme.mute)
            }

            HStack {
                Button("Close") { dismiss() }
                    .buttonStyle(PeloraButtonStyle())
                Spacer()
                Button("Export") {
                    Task { await model.exportFilm() }
                }
                .buttonStyle(PeloraButtonStyle(kind: .primary, size: .lg))
                .disabled(!model.canExport)
                .accessibilityLabel("Export")
            }
        }
        .disabled(model.isExporting)
        .interactiveDismissDisabled(model.isExporting)
        .padding(24)
        .frame(width: 440)
        .background(PeloraTheme.paper)
        .focusEffectDisabled()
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

    private var frameRate: Binding<Int> {
        if model.document.export.format == .gif {
            return Binding(get: { model.document.export.gifFrameRate },
                           set: { model.document.export.gifFPS = $0 })
        }
        return $model.document.export.fps
    }

    private var frameChoices: [Int] {
        let spec = model.document.export
        var choices = spec.format == .gif ? (spec.quality == .draft ? [8, 10] : [8, 10, 12, 15]) : [24, 30, 60]
        let current = frameRate.wrappedValue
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

extension ExportSpec {
    var sizeChoices: [Int] {
        var choices = [640, 1280, 1920, 3840]
        let current = longEdge
        if !choices.contains(current) {
            choices.append(current)
            choices.sort()
        }
        return choices
    }

    func sizeLabel(_ edge: Int, aspect: AspectPreset) -> String {
        let size = CanvasMath.size(aspect: aspect, longEdge: edge)
        return "\(size.width) × \(size.height)"
    }
}
