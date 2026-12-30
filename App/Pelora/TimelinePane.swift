import SwiftUI
import PeloraCore

struct TimelinePane: View {
    @Bindable var model: AppModel
    var compact = false
    @State private var hoveringClipID: UUID?

    @State private var trimOrigin: (clip: Clip, total: Double)?

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(spacing: 8) {
                Button(model.isPlaying ? "Pause" : "Play") { model.togglePlayback() }
                    .buttonStyle(PeloraButtonStyle(kind: .primary))
                    .fixedSize()
                    .disabled(model.busy || model.document.timeline.clips.isEmpty)
                    .kitTooltip("Play or pause the film. Space")
                    .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
                Button("Split") { model.splitAtPlayhead() }
                    .buttonStyle(PeloraButtonStyle())
                    .fixedSize()
                    .disabled(!model.canSplit)
                    .kitTooltip(model.canSplit ? "Divide the clip at the playhead." : "Move the playhead inside a clip to split it.")
                    .accessibilityLabel("Split at the playhead")
                Button("Delete clip") { model.deleteSelectedClip() }
                    .buttonStyle(PeloraButtonStyle(kind: .destructive))
                    .disabled(model.busy || model.selectedClip == nil)
                    .kitTooltip("Remove the selected clip from the timeline. The source recording stays in the project.")
                    .fixedSize()
                    .accessibilityLabel("Delete clip")
                Button("Add zoom") { model.addManualZoom() }
                    .buttonStyle(PeloraButtonStyle())
                    .fixedSize()
                    .disabled(!model.canAddZoom)
                    .kitTooltip(model.canAddZoom ? "Start a zoom here and preview its midpoint." : "Leave at least 0.1 seconds before the end of the clip.")
                    .accessibilityLabel("Add zoom")
                Spacer(minLength: 0)
                if !compact {
                    Text("Drag clip edges to trim").font(PeloraTheme.caption).foregroundStyle(PeloraTheme.mute).fixedSize()
                }
                Text(String(format: "%.2fs", model.playhead))
                    .fixedSize()
                    .font(PeloraTheme.mono)
                    .foregroundStyle(PeloraTheme.mute)
                    .accessibilityLabel("Playhead")
                    .accessibilityValue(String(format: "%.2f seconds", model.playhead))
            }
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
        .background(PeloraTheme.card)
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
