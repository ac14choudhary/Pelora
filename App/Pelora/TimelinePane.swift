import SwiftUI
import PeloraCore

struct TimelinePane: View {
    @Bindable var model: AppModel
    var compact = false
    @State private var hoveringClipID: UUID?

    @State private var trimOrigin: (clip: Clip, total: Double)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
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
                Spacer(minLength: 0)
                Text(String(format: "%.2f / %.2f s", model.playhead, model.document.timeline.outputDuration))
                    .fixedSize()
                    .font(PeloraTheme.mono)
                    .foregroundStyle(PeloraTheme.mute)
                    .accessibilityLabel("Playhead")
                    .accessibilityValue(String(format: "%.2f seconds", model.playhead))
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

            if model.showsTimelineTracks { tracks }
        }
        .padding(.bottom, compact ? 8 : 12)
        .background(PeloraTheme.card)
    }

    @ViewBuilder private var tracks: some View {
        waveformLane
            .contentShape(Rectangle())
            .onTapGesture { model.inspector = .audio }

        lane(title: "Film", color: PeloraTheme.lagoon) {
            ForEach(Array(model.document.timeline.clips.enumerated()), id: \.element.id) { index, clip in
                clipBlock(
                    start: model.document.timeline.outputStart(ofClipAt: index),
                    clip: clip,
                    label: "\(index + 1) · \(model.document.take(id: clip.takeID)?.name ?? "Clip")"
                )
            }
            ForEach(model.document.resolvedFinish.flags, id: \.self) { flag in
                flagMark(flag)
            }
            playheadMark
        }

        lane(title: "Zooms", color: PeloraTheme.clay) {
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
                }
            }
            playheadMark
        }

        if !model.document.layouts.isEmpty {
            lane(title: "Layout", color: PeloraTheme.ink) {
                ForEach(model.document.layouts) { layout in
                    block(
                        start: layout.outputStart,
                        duration: max(layout.outputEnd - layout.outputStart, 0.05),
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
            lane(title: "Words", color: PeloraTheme.ink) {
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

    private var waveformLane: some View {
        HStack(spacing: 8) {
            Text("Sound")
                .font(PeloraTheme.caption.weight(.semibold))
                .foregroundStyle(PeloraTheme.mute)
                .frame(width: 48, alignment: .leading)
            GeometryReader { proxy in
                HStack(alignment: .center, spacing: 1) {
                    if model.waveform.isEmpty {
                        Text("No sound track yet")
                            .font(PeloraTheme.caption)
                            .foregroundStyle(PeloraTheme.mute)
                    } else {
                        ForEach(Array(model.waveform.enumerated()), id: \.offset) { _, peak in
                            Capsule()
                                .fill(PeloraTheme.lagoon.opacity(0.7))
                                .frame(width: max(proxy.size.width / CGFloat(max(model.waveform.count, 1)) - 1, 1), height: max(CGFloat(peak) * 22, 2))
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .frame(height: 24)
        }
        .padding(.horizontal, 16)
    }

    private func lane<Content: View>(title: String, color: Color, @ViewBuilder content: @escaping () -> Content) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(PeloraTheme.caption.weight(.semibold))
                .foregroundStyle(PeloraTheme.mute)
                .frame(width: 48, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: PeloraTheme.radiusSmall, style: .continuous)
                        .fill(PeloraTheme.paper)
                    ZStack(alignment: .leading) { content() }
                        .frame(width: proxy.size.width, height: 28, alignment: .leading)
                }
            }
            .frame(height: 28)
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
                .frame(width: 2, height: 28)
                .offset(x: proxy.size.width * model.playhead / total)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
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
                    .frame(width: width, height: 26, alignment: .leading)
                    .background(selected ? PeloraTheme.lagoon : (hovering ? PeloraTheme.lagoon.opacity(0.28) : PeloraTheme.lagoon.opacity(0.18)))
                    .foregroundStyle(selected ? Color.white : PeloraTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusSmall, style: .continuous))
                if selected {
                    let grip = min(18, width / 2)
                    ForEach([TrimEdge.start, .end], id: \.self) { edge in
                        let left = edge == .start
                        Image(systemName: left ? "chevron.compact.left" : "chevron.compact.right")
                            .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .frame(width: grip, height: 26)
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
            .onEnded { _ in trimOrigin = nil }
    }

    private func flagMark(_ time: Double) -> some View {
        let total = max(model.document.timeline.outputDuration, 0.001)
        return GeometryReader { proxy in
            Rectangle()
                .fill(PeloraTheme.clay)
                .frame(width: 2, height: 22)
                .offset(x: proxy.size.width * time / total, y: 3)
                .allowsHitTesting(false)
        }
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
                    .frame(width: width, height: 22, alignment: .leading)
                    .background(selected ? PeloraTheme.lagoon : PeloraTheme.lagoon.opacity(0.18))
                    .background(PeloraTheme.paper)
                    .foregroundStyle(selected ? Color.white : PeloraTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusSmall, style: .continuous))
                    .frame(height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .kitTooltip(help)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .offset(x: x)
        }
    }
}
