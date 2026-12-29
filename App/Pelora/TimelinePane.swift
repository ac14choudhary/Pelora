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

            lane(title: "Film", color: PeloraTheme.lagoon) {
                ForEach(Array(model.document.timeline.clips.enumerated()), id: \.element.id) { index, clip in
                    block(
                        start: model.document.timeline.outputStart(ofClipAt: index),
                        duration: clip.outputDuration,
                        label: model.document.take(id: clip.takeID)?.name ?? "Clip",
                        selected: model.selectedClipID == clip.id
                    )
                    .onTapGesture { model.selectedClipID = clip.id }
                }
            }

            lane(title: "Zooms", color: PeloraTheme.clay) {
                ForEach(model.document.zooms) { zoom in
                    if let start = model.document.timeline.outputTime(takeID: zoom.takeID, sourceTime: zoom.sourceStart),
                       let end = model.document.timeline.outputTime(takeID: zoom.takeID, sourceTime: zoom.sourceEnd) {
                        block(
                            start: start,
                            duration: max(end - start, 0.05),
                            label: String(format: "%.1f×", zoom.scale),
                            selected: model.selectedZoomID == zoom.id
                        )
                        .onTapGesture { model.selectedZoomID = zoom.id }
                    }
                }
            }

            lane(title: "Words", color: PeloraTheme.ink) {
                ForEach(model.document.captions) { cue in
                    if let start = model.document.timeline.outputTime(takeID: cue.takeID, sourceTime: cue.sourceStart),
                       let end = model.document.timeline.outputTime(takeID: cue.takeID, sourceTime: cue.sourceEnd) {
                        block(
                            start: start,
                            duration: max(end - start, 0.05),
                            label: cue.text,
                            selected: false
                        )
                    }
                }
            }
        }
        .background(PeloraTheme.card)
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
