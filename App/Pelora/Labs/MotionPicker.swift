import PeloraCore
import SwiftUI

struct MotionPicker: View {
    @Bindable var model: AppModel
    @AppStorage("pelora.motionFavorites") private var favoriteNames = ""
    private var selection: MotionBackground { model.document.style.background.motion ?? MotionBackground() }

    private var favorites: [MotionPreset] {
        favoriteNames.split(separator: ",").compactMap { MotionPreset(rawValue: String($0)) }
    }

    private func toggleFavorite() {
        var saved = favorites
        let current = selection.preset
        if let index = saved.firstIndex(of: current) {
            saved.remove(at: index)
        } else {
            saved.append(current)
        }
        favoriteNames = saved.map(\.rawValue).joined(separator: ",")
    }

    private func choose(_ preset: MotionPreset) {
        guard selection.preset != preset else { return }
        model.checkpoint()
        model.document.style.background.motion = MotionBackground(preset: preset, speed: selection.speed)
    }

    private var collectionMenu: some View {
        let active = selection.preset
        return Menu {
            Section("Collections") {
                ForEach(MotionFamily.allCases, id: \.self) { family in
                    Button {
                        if active.family != family, let first = family.presets.first { choose(first) }
                    } label: {
                        if active.family == family { Label(family.rawValue, systemImage: "checkmark") }
                        else { Text(family.rawValue) }
                    }
                }
            }
            Section("Favorites") {
                if favorites.isEmpty {
                    Text("Star a background to save it here")
                }
                ForEach(favorites, id: \.self) { preset in
                    Button(preset.rawValue.capitalized) { choose(preset) }
                }
            }
        } label: {
            Label(active.family.rawValue, systemImage: "square.grid.2x2")
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 32)
        .background(PeloraTheme.paper, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityLabel("Motion collections and favorites")
        .accessibilityValue(active.family.rawValue)
        .toolbarTip("Motion collections", "Browse animations and your saved favorites.")
    }

    var body: some View {
        let starred = favorites.contains(selection.preset)
        let favoriteAction = starred ? "Remove from favorites" : "Add to favorites"
        HStack(spacing: 6) {
            collectionMenu
                .labelStyle(.titleAndIcon)
            Button(favoriteAction, systemImage: starred ? "star.fill" : "star", action: toggleFavorite)
                .foregroundStyle(starred ? PeloraTheme.clayInk : PeloraTheme.mute)
                .toolbarTip(favoriteAction, starred ? "Remove this animation from your favorites." : "Find this animation later in the collection menu.")
            Button("Shuffle backgrounds", systemImage: "shuffle") {
                let alternatives = MotionPreset.allCases.filter { $0 != selection.preset }
                if let next = alternatives.randomElement() { choose(next) }
            }
            .toolbarTip("Shuffle backgrounds", "Pick another animation and keep the same speed.")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 8) {
            ForEach(selection.preset.family.presets, id: \.self) { preset in
                let selected = preset == selection.preset
                let title = preset.rawValue.capitalized
                Button { choose(preset) } label: {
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
                            .lineLimit(1)
                            .foregroundStyle(selected ? PeloraTheme.lagoon : PeloraTheme.mute)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help("\(title) · Select to apply. Hover while paused to preview.")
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
            .frame(maxWidth: .infinity).frame(height: 44)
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
