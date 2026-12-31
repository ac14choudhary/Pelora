import AVFoundation
import SwiftUI
import PeloraCore

struct TakeRail: View {
    @Bindable var model: AppModel
    @State private var hoveringID: UUID?

    var body: some View {
        let clips = model.document.timeline.clips
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("Clips").font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 0)
                Text("\(clips.count)").font(PeloraTheme.label.monospacedDigit())
                    .foregroundStyle(PeloraTheme.mute)
            }
            .frame(height: 52)
            .padding(.horizontal, 14)
            Divider().overlay(PeloraTheme.line)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if clips.isEmpty {
                            Text("No clips").font(PeloraTheme.section)
                            Text("Record or import a video below.")
                                .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(Array(clips.enumerated()), id: \.element.id) { index, clip in
                            clipButton(clip, number: index + 1).id(clip.id)
                        }
                    }
                    .padding(12)
                }
                .onChange(of: model.selectedClipIndex, initial: true) { _, _ in
                    if let id = model.selectedClipID { proxy.scrollTo(id) }
                }
            }
            if clips.count > 1 {
                HStack(spacing: 4) {
                    moveButton(-1, "arrow.up")
                    moveButton(1, "arrow.down")
                }
                .padding(.vertical, 8)
            }
            Divider().overlay(PeloraTheme.line)
            HStack(spacing: 8) {
                Button("Record screen", systemImage: "record.circle") { model.presentRecorder() }
                    .buttonStyle(PeloraButtonStyle(kind: .primary, size: .icon))
                    .kitTooltip("Record screen · Add a take to this film (⌃⌥⌘R)")
                Button("Import video", systemImage: "film.stack") { model.importVideo() }
                    .buttonStyle(PeloraButtonStyle(size: .icon))
                    .kitTooltip("Import video · Append a file to this film (⇧⌘I)")
            }
            .labelStyle(.iconOnly)
            .disabled(model.busy)
            .padding(.vertical, 12)
        }
        .foregroundStyle(PeloraTheme.ink)
        .background(PeloraTheme.card)
    }

    private func moveButton(_ offset: Int, _ icon: String) -> some View {
        let allowed = model.canMoveClip(by: offset)
        let earlier = offset < 0
        let title = earlier ? "Move clip earlier" : "Move clip later"
        let edge = earlier ? "This is already the first clip." : "This is already the last clip."
        return Button(title, systemImage: icon) { model.moveSelectedClip(by: offset) }
            .labelStyle(.iconOnly)
            .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
            .disabled(!allowed)
            .kitTooltip(allowed ? title : edge)
    }

    private func clipButton(_ clip: Clip, number: Int) -> some View {
        let take = model.document.take(id: clip.takeID)
        let title = take?.name ?? "Clip"
        let selected = model.selectedClipID == clip.id
        let hovering = hoveringID == clip.id
        let duration = String(format: "%.2f s", clip.outputDuration)
        let detail = duration + String(format: " · %.2g×", clip.speed)
        return Button { model.selectClip(clip.id) } label: {
            VStack(spacing: 5) {
                ZStack {
                    PeloraTheme.paper
                    Image(systemName: "film").foregroundStyle(PeloraTheme.mute)
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    // Never expose an unredacted source in the clips column.
                    if let take, let directory = model.projectURL,
                       !model.document.masks.contains(where: { $0.takeID == take.id }),
                       !model.finish.hideSensitive, !model.finish.faceBlurTakes.contains(take.id) {
                        ClipPoster(url: directory.appendingPathComponent(take.screenFile),
                                   start: clip.sourceStart, end: clip.sourceEnd)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(selected ? PeloraTheme.lagoon : .black.opacity(0.1), lineWidth: selected ? 2 : 1))
                HStack(spacing: 2) {
                    Text("\(number)").fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Text(duration).lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(PeloraTheme.caption.monospacedDigit())
                .foregroundStyle(selected ? PeloraTheme.lagoon : PeloraTheme.mute)
                .padding(.horizontal, 2)
            }
            .background {
                RoundedRectangle(cornerRadius: 9)
                    .fill(selected ? PeloraTheme.lagoon.opacity(0.11) : (hovering ? PeloraTheme.hover : .clear))
                    .padding(-5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveringID = $0 ? clip.id : (hoveringID == clip.id ? nil : hoveringID) }
        .contextMenu { ClipActions(model: model, clip: clip) }
        .accessibilityLabel("Clip \(number), \(title)")
        .accessibilityValue(detail)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .kitTooltip("Clip \(number) · \(title)\n\(detail)\nSelect to edit speed, volume or trim.")
    }
}

private struct ClipPoster: View {
    let url: URL
    let start: Double
    let end: Double
    @State private var image: CGImage?

    private struct Request: Hashable {
        let url: URL
        let time: Double
    }

    var body: some View {
        let request = Request(url: url, time: start + min(0.1, (end - start) / 2))
        Color.clear.overlay {
            if let image {
                Image(decorative: image, scale: 2).resizable().scaledToFill()
            }
        }
        .clipped()
        .task(id: request) {
            image = nil
            // Coalesce trim gestures. Decode just one small still per visible clip.
            do {
                try await Task.sleep(for: .milliseconds(100))
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: request.url))
                generator.appliesPreferredTrackTransform = true
                // Decode once for the largest 2× sidebar to keep wide posters
                // sharp without decoding again on every drag event.
                let pixels = (EditorLayout.maxClips - 24) * 2
                generator.maximumSize = CGSize(width: pixels, height: pixels)
                generator.requestedTimeToleranceBefore = .zero
                generator.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)
                let result = try await generator.image(at: CMTime(seconds: request.time, preferredTimescale: 600))
                try Task.checkCancellation()
                image = result.image
            } catch {
                // The clip stays selectable through a cancelled or unavailable preview.
            }
        }
    }
}
