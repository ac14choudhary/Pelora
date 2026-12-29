import SwiftUI
import PeloraCore

struct TakeRail: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Takes")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PeloraTheme.mute)
                .padding(.horizontal, 16)
                .padding(.top, 16)

            if model.document.takes.isEmpty {
                Text("Record a take, then add another. Pelora keeps each take and joins them into one film.")
                    .font(.system(size: 13))
                    .foregroundStyle(PeloraTheme.mute)
                    .padding(.horizontal, 16)
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(model.document.timeline.clips) { clip in
                        takeCard(clip)
                    }
                }
                .padding(.horizontal, 16)
            }

            Spacer()
            HStack {
                Button("Earlier") { model.moveSelectedClip(by: -1) }
                    .disabled(model.selectedClipID == nil)
                Button("Later") { model.moveSelectedClip(by: 1) }
                    .disabled(model.selectedClipID == nil)
            }
            .padding(.horizontal, 16)
            Button("Add another take") { model.showRecorder = true }
                .padding(16)
        }
        .background(PeloraTheme.paper)
    }

    private func takeCard(_ clip: Clip) -> some View {
        let take = model.document.take(id: clip.takeID)
        let selected = model.selectedClipID == clip.id
        return Button {
            model.selectedClipID = clip.id
            if let index = model.document.timeline.clips.firstIndex(where: { $0.id == clip.id }) {
                model.playhead = model.document.timeline.outputStart(ofClipAt: index)
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(take?.name ?? "Take")
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(PeloraTheme.ink)
                Text(String(format: "%.1fs  ·  %.2g×", clip.outputDuration, clip.speed))
                    .font(.system(size: 12))
                    .foregroundStyle(PeloraTheme.mute)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(selected ? PeloraTheme.lagoon.opacity(0.12) : PeloraTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? PeloraTheme.lagoon : PeloraTheme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
