import SwiftUI
import PeloraCore

struct TakeRail: View {
    @Bindable var model: AppModel
    @State private var hoveringID: UUID?

    var body: some View {
        let clips = model.document.timeline.clips
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("Clips").font(.system(size: 15, weight: .semibold))
                Text("\(clips.count)").font(PeloraTheme.label.monospacedDigit())
                    .foregroundStyle(PeloraTheme.mute)
                Spacer()
                Text(duration(model.document.timeline.outputDuration))
                    .font(PeloraTheme.mono).foregroundStyle(PeloraTheme.mute)
                    .help("Total playing time of the film")
            }
            .frame(height: 48)
            .padding(.horizontal, 14)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        if clips.isEmpty {
                            Text("No clips in the film").font(PeloraTheme.section)
                            Text("Use Undo to restore a clip, or add a recording or video.")
                                .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(Array(clips.enumerated()), id: \.element.id) { index, clip in
                            clipButton(clip, number: index + 1).id(clip.id)
                        }
                    }
                    .padding(.horizontal, 12).padding(.bottom, 8)
                }
                .onChange(of: model.selectedClipIndex) { _, _ in
                    if let id = model.selectedClipID { proxy.scrollTo(id) }
                }
            }

            if clips.count > 1, let index = model.selectedClipIndex {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Move clip \(index + 1)").font(PeloraTheme.section).foregroundStyle(PeloraTheme.mute)
                    HStack(spacing: 6) {
                        moveButton(-1, "Up", "arrow.up")
                        moveButton(1, "Down", "arrow.down")
                    }
                }
                .padding(12)
            }
            Divider().overlay(PeloraTheme.line)
            VStack(spacing: 8) {
                Button { model.presentRecorder() } label: {
                    Label("Record screen", systemImage: "record.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(PeloraButtonStyle(kind: .primary))
                .kitTooltip("Open the recorder to add a new take to this film. ⌃⌥⌘R")
                Button { model.importVideo() } label: {
                    Label("Import video", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                }
                .buttonStyle(PeloraButtonStyle())
                .kitTooltip("Choose a video file to append to this film. ⇧⌘I")
            }
            .disabled(model.busy)
            .padding(12)
        }
        .foregroundStyle(PeloraTheme.ink)
        .background(PeloraTheme.paper)
    }

    private func duration(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    private func moveButton(_ offset: Int, _ label: String, _ icon: String) -> some View {
        let allowed = model.canMoveClip(by: offset)
        let earlier = offset < 0
        let hint = earlier ? "Move this clip before the previous clip." : "Move this clip after the next clip."
        let edge = earlier ? "This is already the first clip." : "This is already the last clip."
        return Button { model.moveSelectedClip(by: offset) } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(label)
            }.frame(maxWidth: .infinity)
        }
        .buttonStyle(PeloraButtonStyle(size: .sm))
        .disabled(!allowed)
        .accessibilityLabel(earlier ? "Move clip earlier" : "Move clip later")
        .kitTooltip(allowed ? hint : edge)
    }

    private func clipButton(_ clip: Clip, number: Int) -> some View {
        let title = model.document.take(id: clip.takeID)?.name ?? "Clip"
        let selected = model.selectedClipID == clip.id
        let hovering = hoveringID == clip.id
        let detail = String(format: "%.2fs  ·  %.2g×", clip.outputDuration, clip.speed)
        return Button { model.selectClip(clip.id) } label: {
            HStack(spacing: 8) {
                Text("\(number)")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(selected ? .white : PeloraTheme.mute)
                    .frame(minWidth: 26, minHeight: 26)
                    .background(selected ? PeloraTheme.lagoon : PeloraTheme.paper, in: RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text(detail).font(PeloraTheme.caption.monospacedDigit())
                        .foregroundStyle(PeloraTheme.mute).lineLimit(1).minimumScaleFactor(0.90)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10).frame(height: 56)
            .background(selected ? PeloraTheme.lagoon.opacity(0.10) : (hovering ? PeloraTheme.hover : PeloraTheme.card))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? PeloraTheme.lagoon : PeloraTheme.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveringID = $0 ? clip.id : (hoveringID == clip.id ? nil : hoveringID) }
        .accessibilityLabel("Clip \(number), \(title)")
        .accessibilityValue(detail)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .kitTooltip("Go to clip \(number) of this film and edit its speed, volume or trim. \(title)")
    }
}
