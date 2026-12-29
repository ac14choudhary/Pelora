import SwiftUI
import PeloraCore

struct InspectorPane: View {
    @Bindable var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                section("Frame") {
                    Picker("Shape", selection: $model.document.style.aspect) {
                        ForEach(AspectPreset.allCases) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                    slider("Margin", value: $model.document.style.padding, range: 0...0.18)
                    slider("Corners", value: $model.document.style.cornerRadius, range: 0...0.08)
                    slider("Shadow", value: $model.document.style.shadow, range: 0...1)
                    slider("Inset", value: $model.document.style.inset, range: 0...0.06)
                    Picker("Backdrop", selection: $model.document.style.background.kind) {
                        Text("Solid").tag(BackgroundKind.solid)
                        Text("Wash").tag(BackgroundKind.gradient)
                        Text("Paper").tag(BackgroundKind.generated)
                        Text("Image").tag(BackgroundKind.image)
                    }
                    Picker("Paper", selection: $model.document.style.background.generatedID) {
                        ForEach(WallpaperLibrary.all) { paper in
                            Text(paper.name).tag(paper.id)
                        }
                    }
                    Button("Use an image…") { model.chooseBackgroundImage() }
                }

                section("Pointer") {
                    Toggle("Hide pointer", isOn: $model.document.cursorStyle.hidden)
                    slider("Glide", value: $model.document.cursorStyle.smoothing, range: 0...1)
                    slider("Size", value: $model.document.cursorStyle.size, range: 0.7...2.4)
                    Toggle("Fade when still", isOn: $model.document.cursorStyle.hideWhenIdle)
                    Toggle("Click ring", isOn: $model.document.cursorStyle.clickHighlight)
                    Toggle("Motion smear", isOn: $model.document.cursorStyle.motionBlur)
                }

                section("Camera") {
                    Toggle("Show camera", isOn: $model.document.style.webcam.visible)
                    Picker("Corner", selection: $model.document.style.webcam.corner) {
                        Text("Top left").tag(WebcamCorner.topLeft)
                        Text("Top right").tag(WebcamCorner.topRight)
                        Text("Bottom left").tag(WebcamCorner.bottomLeft)
                        Text("Bottom right").tag(WebcamCorner.bottomRight)
                    }
                    Picker("Shape", selection: $model.document.style.webcam.shape) {
                        Text("Circle").tag(WebcamShape.circle)
                        Text("Soft square").tag(WebcamShape.rounded)
                        Text("Square").tag(WebcamShape.square)
                    }
                    slider("Camera size", value: $model.document.style.webcam.size, range: 0.12...0.4)
                    Toggle("Mirror", isOn: $model.document.style.webcam.mirrored)
                    Button("Use this camera layout from the playhead") {
                        let layout = model.document.style.webcam
                        model.document.layouts.append(
                            LayoutSegment(
                                outputStart: model.playhead,
                                outputEnd: min(model.document.timeline.outputDuration, model.playhead + 3),
                                webcam: layout
                            )
                        )
                    }
                }

                section("Clip") {
                    if let clip = model.selectedClip, let take = model.document.take(id: clip.takeID) {
                        Text(String(format: "Speed %.2g×", clip.speed))
                            .font(.system(size: 12))
                        Slider(value: speedBinding(clip), in: 0.5...4)
                        Text("Volume")
                            .font(.system(size: 12))
                        Slider(value: volumeBinding(clip), in: 0...1)
                        slider("Trim start", value: trimStartBinding(clip, take: take), range: 0...max(take.duration - 0.05, 0.05))
                        slider("Trim end", value: trimEndBinding(clip, take: take), range: 0.05...max(take.duration, 0.1))
                        Toggle("Hide pointer on this clip", isOn: hideCursorBinding(clip))
                    } else {
                        Text("Select a take on the left.")
                            .font(.system(size: 12))
                            .foregroundStyle(PeloraTheme.mute)
                    }
                }

                section("Zoom") {
                    Toggle("Plan zooms from clicks", isOn: $model.document.zoomSettings.enabled)
                    if let zoom = model.document.zooms.first(where: { $0.id == model.selectedZoomID }) {
                        slider("Zoom", value: zoomScaleBinding(zoom.id), range: 1.1...3)
                        slider("Starts", value: zoomStartBinding(zoom.id), range: 0...max(zoom.sourceEnd - 0.1, 0.1))
                        slider("Ends", value: zoomEndBinding(zoom.id), range: (zoom.sourceStart + 0.1)...max(zoom.sourceStart + 8, zoom.sourceEnd))
                        Toggle("Follow pointer", isOn: zoomFollowBinding(zoom.id))
                        Toggle("Enabled", isOn: zoomEnabledBinding(zoom.id))
                        Button("Remove zoom") {
                            model.document.zooms.removeAll { $0.id == zoom.id }
                            model.selectedZoomID = nil
                        }
                    }
                }

                section("Words and privacy") {
                    Toggle("Show shortcuts", isOn: $model.document.style.showShortcuts)
                    Toggle("Show captions", isOn: $model.document.style.showCaptions)
                    Button("Write captions on this Mac") {
                        Task { await model.generateCaptions() }
                    }
                    Button("Cover sensitive text on this frame") {
                        model.scanCurrentFrameForSecrets()
                    }
                    ForEach(model.document.captions) { cue in
                        HStack {
                            Text(cue.text)
                                .font(.system(size: 12))
                                .lineLimit(2)
                            Spacer()
                            Button("Cut") { model.deleteCaptionAndCut(cue) }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(PeloraTheme.paper)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(PeloraTheme.mute)
            content()
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12))
            Slider(value: value, in: range)
        }
    }

    private func speedBinding(_ clip: Clip) -> Binding<Double> {
        Binding(
            get: { model.document.timeline.clips.first { $0.id == clip.id }?.speed ?? 1 },
            set: { model.document.timeline.setSpeed(clipID: clip.id, speed: $0) }
        )
    }

    private func volumeBinding(_ clip: Clip) -> Binding<Double> {
        Binding(
            get: { model.document.timeline.clips.first { $0.id == clip.id }?.volume ?? 1 },
            set: { value in
                if let index = model.document.timeline.clips.firstIndex(where: { $0.id == clip.id }) {
                    model.document.timeline.clips[index].volume = value
                }
            }
        )
    }

    private func trimStartBinding(_ clip: Clip, take: Take) -> Binding<Double> {
        Binding(
            get: { model.document.timeline.clips.first { $0.id == clip.id }?.sourceStart ?? clip.sourceStart },
            set: { model.trimSelected(sourceStart: min($0, take.duration - 0.05)) }
        )
    }

    private func trimEndBinding(_ clip: Clip, take: Take) -> Binding<Double> {
        Binding(
            get: { model.document.timeline.clips.first { $0.id == clip.id }?.sourceEnd ?? clip.sourceEnd },
            set: { model.trimSelected(sourceEnd: max($0, 0.05)) }
        )
    }

    private func zoomStartBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: { model.document.zooms.first { $0.id == id }?.sourceStart ?? 0 },
            set: { value in
                if let index = model.document.zooms.firstIndex(where: { $0.id == id }) {
                    model.document.zooms[index].sourceStart = min(value, model.document.zooms[index].sourceEnd - 0.1)
                    model.document.zooms[index].generated = false
                }
            }
        )
    }

    private func zoomEndBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: { model.document.zooms.first { $0.id == id }?.sourceEnd ?? 1 },
            set: { value in
                if let index = model.document.zooms.firstIndex(where: { $0.id == id }) {
                    model.document.zooms[index].sourceEnd = max(value, model.document.zooms[index].sourceStart + 0.1)
                    model.document.zooms[index].generated = false
                }
            }
        )
    }

    private func hideCursorBinding(_ clip: Clip) -> Binding<Bool> {
        Binding(
            get: { model.document.timeline.clips.first { $0.id == clip.id }?.hideCursor ?? false },
            set: { value in
                if let index = model.document.timeline.clips.firstIndex(where: { $0.id == clip.id }) {
                    model.document.timeline.clips[index].hideCursor = value
                }
            }
        )
    }

    private func zoomScaleBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: { model.document.zooms.first { $0.id == id }?.scale ?? 1.8 },
            set: { value in
                if let index = model.document.zooms.firstIndex(where: { $0.id == id }) {
                    model.document.zooms[index].scale = value
                    model.document.zooms[index].generated = false
                }
            }
        )
    }

    private func zoomFollowBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { model.document.zooms.first { $0.id == id }?.focus == .followCursor },
            set: { value in
                if let index = model.document.zooms.firstIndex(where: { $0.id == id }) {
                    model.document.zooms[index].focus = value ? .followCursor : .pinned
                }
            }
        )
    }

    private func zoomEnabledBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { model.document.zooms.first { $0.id == id }?.enabled ?? true },
            set: { value in
                if let index = model.document.zooms.firstIndex(where: { $0.id == id }) {
                    model.document.zooms[index].enabled = value
                }
            }
        )
    }
}
