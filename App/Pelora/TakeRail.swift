import SwiftUI
import PeloraCore

struct TakeRail: View {
    @Bindable var model: AppModel
    @State private var hoveringID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Clips")
                .font(PeloraTheme.section)
                .foregroundStyle(PeloraTheme.mute)
                .padding(.horizontal, 16)
                .padding(.top, 16)

            if model.document.takes.isEmpty {
                KitCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No takes yet")
                            .font(PeloraTheme.body.weight(.semibold))
                            .foregroundStyle(PeloraTheme.ink)
                        Text("Record a take, then add another. Pelora keeps each take and joins them into one film.")
                            .font(PeloraTheme.label)
                            .foregroundStyle(PeloraTheme.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 12)
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(model.document.timeline.clips) { clip in
                        takeCard(clip)
                    }
                }
                .padding(.horizontal, 12)
            }

            Spacer()
            HStack(spacing: 8) {
                Button("Earlier") { model.moveSelectedClip(by: -1) }
                    .buttonStyle(PeloraButtonStyle())
                    .disabled(model.selectedClipID == nil)
                    .accessibilityLabel("Move take earlier")
                Button("Later") { model.moveSelectedClip(by: 1) }
                    .buttonStyle(PeloraButtonStyle())
                    .disabled(model.selectedClipID == nil)
                    .accessibilityLabel("Move take later")
            }
            .padding(.horizontal, 12)
            Button("Record Screen") { model.presentRecorder() }
                .buttonStyle(PeloraButtonStyle(kind: .primary))
                .padding(12)
                .accessibilityLabel("Record Screen")
        }
        .background(PeloraTheme.paper)
    }

    private func takeCard(_ clip: Clip) -> some View {
        let take = model.document.take(id: clip.takeID)
        let selected = model.selectedClipID == clip.id
        let hovering = hoveringID == clip.id
        return Button {
            model.inspector = .clip
            model.selectedClipID = clip.id
            if let index = model.document.timeline.clips.firstIndex(where: { $0.id == clip.id }) {
                model.playhead = model.document.timeline.outputStart(ofClipAt: index)
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(take?.name ?? "Take")
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(PeloraTheme.ink)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    KitBadge(text: String(format: "%.1fs", clip.outputDuration), variant: .secondary)
                    KitBadge(text: String(format: "%.2g×", clip.speed), variant: .outline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(selected ? PeloraTheme.lagoon.opacity(0.12) : (hovering ? PeloraTheme.hover : PeloraTheme.card))
            .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusMedium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PeloraTheme.radiusMedium, style: .continuous)
                    .stroke(selected ? PeloraTheme.lagoon : PeloraTheme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hoveringID = $0 ? clip.id : (hoveringID == clip.id ? nil : hoveringID) }
        .accessibilityLabel(take?.name ?? "Take")
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
