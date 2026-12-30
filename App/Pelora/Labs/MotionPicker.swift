import PeloraCore
import SwiftUI

struct MotionPicker: View {
    @Bindable var model: AppModel
    private var selection: MotionBackground { model.document.style.background.motion ?? MotionBackground() }

    private func choose(_ preset: MotionPreset) {
        guard selection.preset != preset else { return }
        model.checkpoint()
        model.document.style.background.motion = MotionBackground(preset: preset, speed: selection.speed)
    }

    var body: some View {
        KitTabs(title: "", selection: Binding(
            get: { selection.preset.family },
            set: { family in
                if family != selection.preset.family, let preset = family.presets.first { choose(preset) }
            }
        ), options: MotionFamily.allCases.map { ($0, $0.rawValue) })
        .accessibilityLabel("Animation")
        HStack(spacing: 6) {
            ForEach(selection.preset.family.presets, id: \.self) { preset in
                let selected = preset == selection.preset
                let title = preset.rawValue.capitalized
                Button {
                    choose(preset)
                } label: {
                    VStack(spacing: 4) {
                        MotionSwatch(preset: preset, playing: model.isPlaying)
                            .overlay(alignment: .bottomTrailing) {
                                if selected {
                                    Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, PeloraTheme.lagoon).padding(5)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(
                                selected ? PeloraTheme.lagoon : .black.opacity(0.09), lineWidth: selected ? 2 : 1))
                        Text(title).font(.system(size: 11, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? PeloraTheme.lagoon : PeloraTheme.mute)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help("Hover to preview \(title) at normal speed")
            }
        }
        if model.document.style.padding == 0 && model.document.style.inset == 0 {
            Text("Increase Margin to show more of the background.").font(PeloraTheme.caption)
                .foregroundStyle(PeloraTheme.mute)
        }
        PeloraSlider(title: "Motion speed", value: Binding(
            get: { selection.speed },
            set: { speed in
                model.document.style.background.motion = MotionBackground(
                    preset: selection.preset, speed: (speed * 20).rounded() / 20
                )
            }
        ), range: 0...2, format: "%.2f×")
        .help("Play the film to see the animation. Set speed to zero for a still background.")
    }
}

private struct MotionSwatch: View {
    let preset: MotionPreset
    let playing: Bool
    @State private var hovering = false
    @State private var image: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var animating: Bool { hovering && !playing && !reduceMotion }

    var body: some View {
        PeloraTheme.paper
            .frame(maxWidth: .infinity).frame(height: 50)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 2).resizable().scaledToFill()
                }
            }
            .onHover { hovering = $0 }
            .task(id: animating) {
                let clock = ContinuousClock()
                let start = clock.now
                repeat {
                    let elapsed = start.duration(to: clock.now).components
                    let time = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
                    let frame = await Swatches.shared.frame(preset, at: animating ? time : 0)
                    guard !Task.isCancelled else { return }
                    image = frame
                    if !animating { return }
                    try? await Task.sleep(for: .milliseconds(42))
                } while !Task.isCancelled
            }
    }

    private actor Swatches {
        static let shared = Swatches()
        private lazy var renderer = LabBackgroundRenderer.shared?.makeWorker()
        private var stills: [MotionPreset: CGImage] = [:]

        func frame(_ preset: MotionPreset, at time: Double) -> CGImage? {
            if time == 0, let image = stills[preset] { return image }
            let frame = renderer?.thumbnail(preset, time: time)
            if time == 0 { stills[preset] = frame }
            return frame
        }
    }
}
