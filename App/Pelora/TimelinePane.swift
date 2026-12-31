import SwiftUI
import PeloraCore

struct TimelinePane: View {
    @Bindable var model: AppModel
    var compact = false
    @State private var hoveringClipID: UUID?

    @State private var pinchStart: Double?
    @State private var trimOrigin: (clip: Clip, total: Double)?

    private static let rowGap: CGFloat = 6
    private static let laneHeight: CGFloat = 28
    private static let soundHeight: CGFloat = 24

    static func trackCount(for model: AppModel) -> Int {
        3 + (model.document.layouts.isEmpty ? 0 : 1) + (model.document.captions.isEmpty ? 0 : 1)
    }

    private static func tracksHeight(_ count: Int) -> CGFloat {
        soundHeight + CGFloat(count - 1) * (laneHeight + rowGap)
    }

    static func defaultHeight(compact: Bool, trackCount: Int) -> CGFloat {
        let toolbar = 8 + KitButtonSize.icon.height
        let seek: CGFloat = 24
        return toolbar + seek + 2 * rowGap + tracksHeight(trackCount) + (compact ? 8 : 12)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.rowGap) {
            HStack(spacing: 8) {
                Button(model.isPlaying ? "Pause" : "Play", systemImage: model.isPlaying ? "pause.fill" : "play.fill") {
                    model.togglePlayback()
                }
                .buttonStyle(PeloraButtonStyle(kind: .primary, size: .icon))
                .disabled(model.busy || model.document.timeline.clips.isEmpty)
                .kitTooltip(model.isPlaying ? "Pause (Space)" : "Play (Space)")

                Button("Stop", systemImage: "stop.fill") { model.seek(to: 0) }
                    .disabled(model.busy || (!model.isPlaying && model.playhead == 0))
                    .kitTooltip("Stop playback and return to the beginning")

                Rectangle().fill(PeloraTheme.line).frame(width: 1, height: 20)
                    .accessibilityHidden(true)

                Button("Split at playhead", systemImage: "scissors") { model.splitAtPlayhead() }
                    .disabled(!model.canSplit)
                    .kitTooltip(model.canSplit ? "Split at playhead (⌘B)" : "Move the playhead inside a clip to split it.")
                Button { model.deleteSelectedClip() } label: {
                    Label("Delete clip", systemImage: "trash").foregroundStyle(KitTokens.destructive)
                }
                .disabled(model.busy || model.selectedClip == nil)
                .kitTooltip("Delete clip. The source recording stays in the project.")
                Button("Add zoom", systemImage: "plus.magnifyingglass") { model.addManualZoom() }
                    .disabled(!model.canAddZoom)
                    .kitTooltip(model.canAddZoom ? "Add zoom at playhead" : "Leave at least 0.1 seconds at the end of the clip to add a zoom.")
                Button("Loop preview", systemImage: "repeat") { model.repeatPreview.toggle() }
                    .foregroundStyle(model.repeatPreview ? PeloraTheme.lagoon : PeloraTheme.ink)
                    .background(model.repeatPreview ? PeloraTheme.press : .clear, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityValue(model.repeatPreview ? "On" : "Off")
                    .kitTooltip(model.repeatPreview ? "Stop looping after this play" : "Loop the preview")
                Spacer(minLength: 0)
                timelineScale
                timeReadout
                Button(model.showsTimelineTracks ? "Hide tracks" : "Show tracks",
                       systemImage: model.showsTimelineTracks ? "chevron.down" : "chevron.up") {
                    model.showsTimelineTracks.toggle()
                }
                .kitTooltip(model.showsTimelineTracks ? "Hide timeline tracks" : "Show timeline tracks")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
            .padding(.horizontal, 16)
            .padding(.top, 8)

            HStack(spacing: 8) {
                Text("Seek").font(PeloraTheme.caption.weight(.semibold))
                    .foregroundStyle(PeloraTheme.mute).frame(width: 48, alignment: .leading)
                PeloraSliderTrack(
                    value: Binding(get: { model.playhead }, set: { model.seek(to: $0) }),
                    range: 0...max(model.document.timeline.outputDuration, 0.001),
                    label: "Playhead",
                    readout: String(format: "%.2f seconds", model.playhead)
                )
                .padding(.horizontal, -8) // align the thumb centre to the lane edges
                .disabled(model.document.timeline.clips.isEmpty)
                .kitTooltip("Drag or click to preview a moment in the film.")
            }
            .padding(.horizontal, 16)

            if model.showsTimelineTracks {
                trackList
            }
        }
        .padding(.bottom, compact ? 8 : 12)
        .background(PeloraTheme.card)
        .simultaneousGesture(MagnificationGesture()
            .onChanged { value in
                if pinchStart == nil { pinchStart = model.viewport.scale }
                model.zoomTimeline(to: (pinchStart ?? 1) * value)
            }
            .onEnded { _ in pinchStart = nil })
        .onChange(of: model.playhead) { _, time in
            if trimOrigin == nil { model.viewport.reveal(time / max(0.001, model.document.timeline.outputDuration)) }
        }
        .onChange(of: model.document.timeline.outputDuration) { _, total in
            if trimOrigin == nil { model.viewport.reveal(model.playhead / max(0.001, total)) }
        }
    }

    private var timeReadout: some View {
        let duration = model.document.timeline.outputDuration
        return ViewThatFits(in: .horizontal) {
            Text(String(format: "%.2f / %.2f s", model.playhead, duration)).fixedSize()
            VStack(alignment: .trailing, spacing: 0) {
                Text(String(format: "%.2f s", model.playhead))
                Text(String(format: "/ %.2f s", duration))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .font(PeloraTheme.mono)
        .foregroundStyle(PeloraTheme.mute)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playhead")
        .accessibilityValue(String(format: "%.2f of %.2f seconds", model.playhead, duration))
    }

    private var timelineScale: some View {
        Menu {
            ForEach([1, 2, 4, 8, 16], id: \.self) { scale in
                Button(scale == 1 ? "Fit timeline" : "\(scale)×") { model.zoomTimeline(to: Double(scale)) }
            }
        } label: {
            Text(String(format: "%.2g×", model.viewport.scale))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
        }
        .labelStyle(.titleAndIcon)
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(PeloraTheme.paper, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityLabel("Timeline zoom")
        .kitTooltip("Zoom the timeline around the playhead. Seek still spans the whole film.")
    }

    // Only the lanes scroll. Below their original height the play controls
    // and seek bar stay put, and every clip keeps a usable trim target.
    private var trackList: some View {
        let count = Self.trackCount(for: model)
        return GeometryReader { proxy in
            let extra = max(0, proxy.size.height - Self.tracksHeight(count)) / CGFloat(count)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: Self.rowGap) {
                    tracks(extra: extra)
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            .scrollIndicatorsFlash(trigger: proxy.size.height < Self.tracksHeight(count))
        }
    }

    @ViewBuilder private func tracks(extra: CGFloat) -> some View {
        waveformLane(height: Self.soundHeight + extra)
            .contentShape(Rectangle())
            .onTapGesture { model.inspector = .audio }

        lane(title: "Film", height: Self.laneHeight + extra) {
            ForEach(Array(model.document.timeline.clips.enumerated()), id: \.element.id) { index, clip in
                clipBlock(
                    start: model.document.timeline.outputStart(ofClipAt: index),
                    clip: clip,
                    label: "\(index + 1) · \(model.document.take(id: clip.takeID)?.name ?? "Clip")"
                )
            }
            ForEach(Array(model.document.resolvedFinish.flags.enumerated()), id: \.offset) { _, flag in
                flagMark(flag)
            }
            playheadMark
        }

        lane(title: "Zooms", height: Self.laneHeight + extra) {
            ForEach(model.document.zooms) { zoom in
                ForEach(Array(model.document.timeline.outputSpans(takeID: zoom.takeID, sourceStart: zoom.sourceStart, sourceEnd: zoom.sourceEnd).enumerated()), id: \.offset) { _, span in
                    block(
                        start: span.start,
                        duration: span.duration,
                        label: String(format: "%.1f×", zoom.scale),
                        selected: model.selectedZoomID == zoom.id,
                        help: "Preview this zoom and edit its camera movement."
                    ) { model.selectZoom(zoom.id, in: span) }
                    .opacity(zoom.enabled && (!zoom.generated || model.document.zoomSettings.enabled) ? 1 : 0.42)
                    .zIndex(zoom.generated ? 0 : 1)
                }
            }
            playheadMark
        }

        if !model.document.layouts.isEmpty {
            lane(title: "Layout", height: Self.laneHeight + extra) {
                ForEach(model.document.layouts) { layout in
                    block(
                        start: layout.outputStart,
                        duration: max(layout.outputEnd - layout.outputStart, 0),
                        label: layout.stage?.label ?? "Camera",
                        selected: model.selectedLayoutID == layout.id,
                        help: "Preview and edit this camera layout."
                    ) {
                        model.seek(to: (layout.outputStart + layout.outputEnd) / 2)
                        model.selectedLayoutID = layout.id
                        model.inspector = .camera
                    }
                }
                playheadMark
            }
        }
        if !model.document.captions.isEmpty {
            lane(title: "Words", height: Self.laneHeight + extra) {
                ForEach(model.document.captions) { cue in
                    ForEach(Array(model.document.timeline.outputSpans(takeID: cue.takeID, sourceStart: cue.sourceStart, sourceEnd: cue.sourceEnd).enumerated()), id: \.offset) { _, span in
                        block(
                            start: span.start,
                            duration: span.duration,
                            label: cue.text,
                            selected: false,
                            help: "Preview this caption and open the caption editor."
                        ) {
                            model.seek(to: span.start + span.duration / 2)
                            model.inspector = .captions
                        }
                    }
                }
                playheadMark
            }
        }
    }

    private func waveformLane(height: CGFloat) -> some View {
        HStack(spacing: 8) {
            Text("Sound")
                .font(PeloraTheme.caption.weight(.semibold))
                .foregroundStyle(PeloraTheme.mute)
                .frame(width: 48, alignment: .leading)
            if model.waveforms.values.contains(where: { !$0.isEmpty }) {
                FilmWaveform(timeline: model.document.timeline, takes: model.document.takes,
                             peaks: model.waveforms, viewport: model.viewport,
                             microphoneVolume: model.finish.microphoneVolume, videoVolume: model.finish.videoVolume)
                    .frame(height: height)
                    .clipped()
            } else {
                Text("No waveform").font(PeloraTheme.caption)
                    .foregroundStyle(PeloraTheme.mute)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: height)
            }
        }
        .padding(.horizontal, 16)
    }

    private func lane<Content: View>(title: String, height: CGFloat, @ViewBuilder content: @escaping () -> Content) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(PeloraTheme.caption.weight(.semibold))
                .foregroundStyle(PeloraTheme.mute)
                .frame(width: 48, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: PeloraTheme.radiusSmall, style: .continuous)
                        .fill(PeloraTheme.paper)
                    let fullWidth = proxy.size.width * model.viewport.scale
                    ZStack(alignment: .leading) { content() }
                        .frame(width: fullWidth, height: height, alignment: .leading)
                        .offset(x: -model.viewport.start * fullWidth)
                        .frame(width: proxy.size.width, height: height, alignment: .leading)
                        .clipped()
                        .contentShape(Rectangle())
                }
            }
            .frame(height: height)
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title) lane")
    }

    private var playheadMark: some View {
        let total = max(model.document.timeline.outputDuration, 0.001)
        return GeometryReader { proxy in
            Rectangle()
                .fill(PeloraTheme.clayInk)
                .frame(width: 2, height: proxy.size.height)
                .offset(x: proxy.size.width * model.playhead / total)
        }
        .zIndex(2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func clipBlock(start: Double, clip: Clip, label: String) -> some View {
        let total = max(model.document.timeline.outputDuration, 0.001)
        return GeometryReader { proxy in
            let x = proxy.size.width * start / total
            let width = max(proxy.size.width * clip.outputDuration / total, 1)
            let selected = model.selectedClipID == clip.id
            let hovering = hoveringClipID == clip.id
            ZStack(alignment: .leading) {
                Text(label)
                    .font(PeloraTheme.caption.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, min(selected ? 21 : 10, width / 3))
                    .frame(width: width, height: proxy.size.height - 2, alignment: .leading)
                    .background(selected ? PeloraTheme.lagoon : (hovering ? PeloraTheme.lagoon.opacity(0.28) : PeloraTheme.lagoon.opacity(0.18)))
                    .foregroundStyle(selected ? Color.white : PeloraTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusSmall, style: .continuous))
                if selected {
                    let grip = min(18, width / 2)
                    ForEach([TrimEdge.start, .end], id: \.self) { edge in
                        let left = edge == .start
                        Image(systemName: left ? "chevron.compact.left" : "chevron.compact.right")
                            .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .frame(width: grip, height: proxy.size.height - 2)
                            .background(Color.black.opacity(0.23), in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                            .gesture(trimGesture(clip: clip, edge: edge, width: proxy.size.width, total: total))
                            .help(left ? "Drag to trim the beginning" : "Drag to trim the end")
                            .accessibilityLabel(left ? "Trim start" : "Trim end")
                            .offset(x: left ? 0 : width - grip)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.selectClip(clip.id) }
            .contextMenu { ClipActions(model: model, clip: clip) }
            .accessibilityAction { model.selectClip(clip.id) }
            .help("Select this clip and jump to its start. Drag the edge handles to trim it.")
            .offset(x: x, y: 1)
            .onHover { hoveringClipID = $0 ? clip.id : (hoveringClipID == clip.id ? nil : hoveringClipID) }
            .accessibilityLabel(label)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private enum TrimEdge { case start, end }

    private func trimGesture(clip: Clip, edge: TrimEdge, width: CGFloat, total: Double) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if trimOrigin == nil {
                    model.checkpoint()
                    trimOrigin = (clip, total)
                    model.selectClip(clip.id)
                }
                guard let origin = trimOrigin else { return }
                let delta = value.translation.width / max(width, 1) * origin.total * max(origin.clip.speed, 0.05)
                switch edge {
                case .start: model.trimSelected(sourceStart: origin.clip.sourceStart + delta)
                case .end: model.trimSelected(sourceEnd: origin.clip.sourceEnd + delta)
                }
            }
            .onEnded { _ in
                trimOrigin = nil
                model.viewport.reveal(model.playhead / max(0.001, model.document.timeline.outputDuration))
            }
    }

    private func flagMark(_ time: Double) -> some View {
        let total = max(model.document.timeline.outputDuration, 0.001)
        return GeometryReader { proxy in
            Rectangle()
                .fill(PeloraTheme.clay)
                .frame(width: 2, height: proxy.size.height - 6)
                .offset(x: proxy.size.width * time / total, y: 3)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func block(start: Double, duration: Double, label: String, selected: Bool,
                       help: String, action: @escaping () -> Void) -> some View {
        let total = max(model.document.timeline.outputDuration, 0.001)
        return GeometryReader { proxy in
            let x = proxy.size.width * start / total
            let width = max(proxy.size.width * duration / total, 1)
            // Only the visible span owns the button. A full-lane gesture would
            // allow the last item to intercept clicks on its neighbours.
            Button(action: action) {
                Text(label)
                    .font(PeloraTheme.caption.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, min(8, width / 4))
                    .frame(width: width, height: proxy.size.height - 6, alignment: .leading)
                    .background(selected ? PeloraTheme.lagoon : PeloraTheme.lagoon.opacity(0.18))
                    .background(PeloraTheme.paper)
                    .foregroundStyle(selected ? Color.white : PeloraTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusSmall, style: .continuous))
                    .frame(height: proxy.size.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .kitTooltip(help)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .offset(x: x)
        }
    }
}

struct ClipActions: View {
    let model: AppModel
    let clip: Clip

    var body: some View {
        Button("Copy clip settings", systemImage: "doc.on.doc") { model.copyClipSettings(clip) }
        Button("Paste clip settings", systemImage: "doc.on.clipboard") { model.pasteClipSettings(to: clip.id) }
            .disabled(model.copiedClip == nil)
        Divider()
        Button("Apply speed to all clips", systemImage: "speedometer") { model.applySpeedToAll(clip) }
            .disabled(!model.document.timeline.clips.contains(where: { $0.speed != clip.speed }))
    }
}

private struct FilmWaveform: View {
    let timeline: Timeline
    let takes: [Take]
    let peaks: [UUID: TakeWaveform]
    let viewport: TimelineViewport
    let microphoneVolume: Double
    let videoVolume: Double

    var body: some View {
        Canvas { context, size in
            let total = max(timeline.outputDuration, 0.001)
            let width = size.width * viewport.scale
            var x = -viewport.start * width
            var bars = Path()
            for clip in timeline.clips {
                let length = width * clip.outputDuration / total
                defer { x += length }
                guard x + length > 0, x < size.width, length > 0,
                      let data = peaks[clip.takeID], !data.isEmpty,
                      let take = takes.first(where: { $0.id == clip.takeID }), take.duration > 0 else { continue }
                for point in stride(from: max(0, x), to: min(size.width, x + length), by: 3) {
                    func level(_ samples: [Float], volume: Double) -> Double {
                        guard volume > 0, !samples.isEmpty else { return 0 }
                        func index(at position: Double) -> Int {
                            let time = clip.sourceStart + clip.sourceDuration * min(1, (position - x) / length)
                            return min(samples.count - 1, max(0, Int(time / take.duration * Double(samples.count))))
                        }
                        let first = index(at: point), last = index(at: point + 3)
                        return Double(samples[first...max(first, last)].max() ?? 0) * volume
                    }
                    let peak = max(level(data.microphone, volume: microphoneVolume),
                                   level(data.video, volume: videoVolume)) * clip.volume
                    let h = max(2, min(1, peak) * (size.height - 2))
                    bars.addRect(CGRect(x: point, y: (size.height - h) / 2,
                                        width: min(x + length - point, 2), height: h))
                }
            }
            context.fill(bars, with: .color(PeloraTheme.lagoon.opacity(0.72)))
        }
    }
}
