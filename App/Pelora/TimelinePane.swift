import SwiftUI
import PeloraCore

struct TimelinePane: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button(model.isPlaying ? "Pause" : "Play") { model.togglePlayback() }
                Button("Split") { model.splitAtPlayhead() }
                Button("Delete clip") { model.deleteSelectedClip() }
                Button("Add zoom") { model.addManualZoom() }
                Spacer()
                Text("Timeline")
                    .font(.system(size: 12))
                    .foregroundStyle(PeloraTheme.mute)
                Slider(value: $model.timelineZoom, in: 1...4)
                    .frame(width: 90)
                Text(String(format: "%.2fs", model.playhead))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(PeloraTheme.mute)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            Slider(
                value: $model.playhead,
                in: 0...max(model.document.timeline.outputDuration, 0.1)
            )
            .padding(.horizontal, 16)

            waveformLane

            lane(title: "Film", color: PeloraTheme.lagoon) {
                ForEach(Array(model.document.timeline.clips.enumerated()), id: \.element.id) { index, clip in
                    clipBlock(
                        start: model.document.timeline.outputStart(ofClipAt: index),
                        clip: clip,
                        label: model.document.take(id: clip.takeID)?.name ?? "Clip"
                    )
                }
                ForEach(model.document.resolvedFinish.flags, id: \.self) { flag in
                    flagMark(flag)
                }
            }

            lane(title: "Zooms", color: PeloraTheme.clay) {
                ForEach(model.document.zooms) { zoom in
                    ForEach(Array(model.document.timeline.outputSpans(takeID: zoom.takeID, sourceStart: zoom.sourceStart, sourceEnd: zoom.sourceEnd).enumerated()), id: \.offset) { _, span in
                        block(
                            start: span.start,
                            duration: max(span.duration, 0.05),
                            label: String(format: "%.1f×", zoom.scale),
                            selected: model.selectedZoomID == zoom.id
                        )
                        .onTapGesture { model.selectedZoomID = zoom.id }
                    }
                }
            }

            lane(title: "Layout", color: PeloraTheme.ink) {
                ForEach(model.document.layouts) { layout in
                    block(
                        start: layout.outputStart,
                        duration: max(layout.outputEnd - layout.outputStart, 0.05),
                        label: layout.stage?.label ?? "Camera",
                        selected: model.selectedLayoutID == layout.id
                    )
                    .onTapGesture { model.selectedLayoutID = layout.id }
                }
            }

            lane(title: "Words", color: PeloraTheme.ink) {
                ForEach(model.document.captions) { cue in
                    ForEach(Array(model.document.timeline.outputSpans(takeID: cue.takeID, sourceStart: cue.sourceStart, sourceEnd: cue.sourceEnd).enumerated()), id: \.offset) { _, span in
                        block(
                            start: span.start,
                            duration: max(span.duration, 0.05),
                            label: cue.text,
                            selected: false
                        )
                    }
                }
            }
        }
        .background(PeloraTheme.card)
    }

    private var waveformLane: some View {
        HStack(spacing: 8) {
            Text("Sound")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PeloraTheme.mute)
                .frame(width: 48, alignment: .leading)
            GeometryReader { proxy in
                HStack(alignment: .center, spacing: 1) {
                    if model.waveform.isEmpty {
                        Text("No sound track yet")
                            .font(.system(size: 11))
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
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PeloraTheme.mute)
                .frame(width: 48, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(PeloraTheme.paper)
                    content()
                        .frame(width: proxy.size.width, height: 28, alignment: .leading)
                }
            }
            .frame(height: 28)
        }
        .padding(.horizontal, 16)
    }

    private func clipBlock(start: Double, clip: Clip, label: String) -> some View {
        let total = max(model.document.timeline.outputDuration, 0.1)
        return GeometryReader { proxy in
            let x = proxy.size.width * start / total
            let width = max(proxy.size.width * clip.outputDuration / total, 16)
            let selected = model.selectedClipID == clip.id
            ZStack(alignment: .leading) {
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(width: width, height: 22, alignment: .leading)
                    .background(selected ? PeloraTheme.lagoon : PeloraTheme.lagoon.opacity(0.18))
                    .foregroundStyle(selected ? Color.white : PeloraTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                if selected, let take = model.document.take(id: clip.takeID) {
                    Color.clear
                        .frame(width: 8, height: 22)
                        .contentShape(Rectangle())
                        .gesture(trimGesture(clip: clip, take: take, edge: .start, width: proxy.size.width, total: total))
                    Color.clear
                        .frame(width: 8, height: 22)
                        .contentShape(Rectangle())
                        .offset(x: width - 8)
                        .gesture(trimGesture(clip: clip, take: take, edge: .end, width: proxy.size.width, total: total))
                }
            }
            .offset(x: x, y: 3)
            .onTapGesture { model.selectedClipID = clip.id }
        }
    }

    private enum TrimEdge { case start, end }

    private func trimGesture(clip: Clip, take: Take, edge: TrimEdge, width: CGFloat, total: Double) -> some Gesture {
        DragGesture()
            .onChanged { value in
                model.selectedClipID = clip.id
                let delta = Double(value.translation.width / max(width, 1)) * total * max(clip.speed, 0.05)
                switch edge {
                case .start:
                    model.trimSelected(sourceStart: clip.sourceStart + delta)
                case .end:
                    model.trimSelected(sourceEnd: clip.sourceEnd + delta)
                }
                _ = take
            }
    }

    private func flagMark(_ time: Double) -> some View {
        let total = max(model.document.timeline.outputDuration, 0.1)
        return GeometryReader { proxy in
            Rectangle()
                .fill(PeloraTheme.clay)
                .frame(width: 2, height: 22)
                .offset(x: proxy.size.width * time / total, y: 3)
        }
    }

    private func block(start: Double, duration: Double, label: String, selected: Bool) -> some View {
        let total = max(model.document.timeline.outputDuration, 0.1)
        return GeometryReader { proxy in
            let x = proxy.size.width * start / total
            let width = max(proxy.size.width * duration / total, 8)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 6)
                .frame(width: width, height: 22, alignment: .leading)
                .background(selected ? PeloraTheme.lagoon : PeloraTheme.lagoon.opacity(0.18))
                .foregroundStyle(selected ? Color.white : PeloraTheme.ink)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .offset(x: x, y: 3)
        }
    }
}
