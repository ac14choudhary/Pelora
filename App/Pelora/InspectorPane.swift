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
                    slider("Shadow softness", value: finishBinding(\.shadowSoftness), range: 0.1...1)
                    slider("Shadow angle", value: finishBinding(\.shadowAngle), range: 0...360)
                    slider("Shadow distance", value: finishBinding(\.shadowDistance), range: 0...28)
                    slider("Inset", value: $model.document.style.inset, range: 0...0.06)
                    slider("Backdrop blur", value: finishBinding(\.backgroundBlur), range: 0...1)
                    slider("Crop left", value: cropBinding(\.x), range: 0...0.4)
                    slider("Crop top", value: cropBinding(\.y), range: 0...0.4)
                    slider("Crop width", value: cropBinding(\.width), range: 0.4...1)
                    slider("Crop height", value: cropBinding(\.height), range: 0.4...1)
                    Toggle("Device frame", isOn: finishBinding(\.deviceFrame))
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
                    HStack {
                        TextField("#F5F0E6", text: $model.solidHex)
                        Button("Use color") { model.applySolidHex() }
                    }
                    Button("Use an image…") { model.chooseBackgroundImage() }
                    Button("Match the take’s shape") {
                        if let take = model.document.takes.last {
                            model.document.style.aspect = AutoAspect.nearest(width: take.pixelWidth, height: take.pixelHeight)
                        }
                    }
                    Toggle("Safe-area guides", isOn: finishBinding(\.socialGuide))
                }

                section("Pointer") {
                    Toggle("Hide pointer", isOn: $model.document.cursorStyle.hidden)
                    slider("Glide", value: $model.document.cursorStyle.smoothing, range: 0...1)
                    slider("Size", value: $model.document.cursorStyle.size, range: 0.7...2.4)
                    Toggle("Fade when still", isOn: $model.document.cursorStyle.hideWhenIdle)
                    Toggle("Click ring", isOn: $model.document.cursorStyle.clickHighlight)
                    Toggle("Motion smear", isOn: $model.document.cursorStyle.motionBlur)
                    Picker("Pointer shape", selection: finishBinding(\.cursorGlyph)) {
                        ForEach(CursorGlyph.allCases) { glyph in
                            Text(glyph.label).tag(glyph)
                        }
                    }
                    Picker("Click mark", selection: finishBinding(\.clickMark)) {
                        ForEach(ClickMark.allCases) { mark in
                            Text(mark.label).tag(mark)
                        }
                    }
                    slider("Click size", value: finishBinding(\.clickScale), range: 0.6...2.2)
                    HStack {
                        TextField("#C46A3A", text: $model.clickHex)
                        Button("Click color") { model.applyClickHex() }
                    }
                    Toggle("Return pointer to start", isOn: finishBinding(\.loopCursor))
                    Toggle("Hide pointer at the end", isOn: finishBinding(\.hideCursorNearEnd))
                    Toggle("Click sounds", isOn: finishBinding(\.clickSounds))
                    Toggle("Fade while typing", isOn: finishBinding(\.fadeCursorWhileTyping))
                    Toggle("Tilt while moving", isOn: finishBinding(\.cursorTilt))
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
                    Picker("Camera stage", selection: finishBinding(\.cameraStage)) {
                        ForEach(CameraStage.allCases) { stage in
                            Text(stage.label).tag(stage)
                        }
                    }
                    Picker("Split", selection: finishBinding(\.splitAxis)) {
                        ForEach(SplitAxis.allCases) { axis in
                            Text(axis.label).tag(axis)
                        }
                    }
                    Picker("Camera look", selection: finishBinding(\.cameraLook)) {
                        ForEach(CameraLook.allCases) { look in
                            Text(look.label).tag(look)
                        }
                    }
                    slider("Look strength", value: finishBinding(\.cameraLookStrength), range: 0...1)
                    slider("Sharpen", value: finishBinding(\.cameraSharpen), range: 0...1)
                    slider("Camera delay", value: finishBinding(\.cameraDelay), range: -0.2...0.4)
                    Toggle("Cut out the camera background", isOn: finishBinding(\.cameraCutout))
                    Toggle("Shrink camera while zoomed", isOn: $model.document.style.webcam.shrinkWhileZoomed)
                    Button("Use this camera layout from the playhead") {
                        model.checkpoint()
                        model.document.layouts.append(
                            LayoutSegment(
                                outputStart: model.playhead,
                                outputEnd: min(model.document.timeline.outputDuration, model.playhead + 3),
                                webcam: model.document.style.webcam,
                                stage: model.finish.cameraStage,
                                splitAxis: model.finish.splitAxis
                            )
                        )
                    }
                    if let layout = model.document.layouts.first(where: { $0.id == model.selectedLayoutID }) {
                        slider("Layout starts", value: layoutBinding(layout.id, \.outputStart), range: 0...max(model.document.timeline.outputDuration, 0.1))
                        slider("Layout ends", value: layoutBinding(layout.id, \.outputEnd), range: 0.1...max(model.document.timeline.outputDuration, 0.2))
                        Picker("Layout stage", selection: layoutStageBinding(layout.id)) {
                            ForEach(CameraStage.allCases) { stage in
                                Text(stage.label).tag(stage)
                            }
                        }
                        Picker("Layout split", selection: layoutAxisBinding(layout.id)) {
                            ForEach(SplitAxis.allCases) { axis in
                                Text(axis.label).tag(axis)
                            }
                        }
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
                        Toggle("Smooth pointer on this clip", isOn: smoothBinding(clip))
                        Button("Speed up typing") { model.speedUpTyping() }
                    } else {
                        Text("Select a take on the left.")
                            .font(.system(size: 12))
                            .foregroundStyle(PeloraTheme.mute)
                    }
                }

                section("Zoom") {
                    Toggle("Plan zooms from clicks", isOn: $model.document.zoomSettings.enabled)
                    Toggle("Jump zooms", isOn: $model.document.zoomSettings.instant)
                    Toggle("Focus glass", isOn: finishBinding(\.focusGlass))
                    slider("Glass size", value: finishBinding(\.loupeSize), range: 0.14...0.5)
                    slider("Glass strength", value: finishBinding(\.loupeStrength), range: 1.3...4)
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
                    slider("Caption size", value: finishBinding(\.captionScale), range: 0.7...1.6)
                    Toggle("Captions at the top", isOn: finishBinding(\.captionAtTop))
                    HStack {
                        TextField("#F5F0E6", text: $model.captionHex)
                        Button("Caption color") { model.applyCaptionHex() }
                    }
                    slider("Shortcut size", value: finishBinding(\.shortcutScale), range: 0.7...1.8)
                    Toggle("Shortcut keys as caps", isOn: finishBinding(\.shortcutKeycaps))
                    Toggle("Shortcuts at the top", isOn: finishBinding(\.shortcutAtTop))
                    Button("Shorten long pauses") { model.shortenPauses() }
                    Button("Cut filler lines") { model.removeFillerLines() }
                    Toggle("Hide sensitive text", isOn: finishBinding(\.hideSensitive))
                    Button("Find and cover sensitive text") { model.hideSensitiveOnTake() }
                    Toggle("Blur faces on this take", isOn: faceBlurBinding)
                    Button("Find faces on this take") { model.coverFacesOnTake() }
                    Button("Add a manual cover") { model.addManualMask() }
                    if let mask = model.document.masks.last(where: { $0.label == "manual" }) {
                        slider("Cover left", value: maskBinding(mask.id, \.x), range: 0...0.9)
                        slider("Cover top", value: maskBinding(mask.id, \.y), range: 0...0.9)
                        slider("Cover width", value: maskBinding(mask.id, \.width), range: 0.04...0.8)
                        slider("Cover height", value: maskBinding(mask.id, \.height), range: 0.03...0.6)
                        slider("Cover starts", value: maskTimeBinding(mask.id, start: true), range: 0...max((model.selectedClip.flatMap { model.document.take(id: $0.takeID)?.duration } ?? 1) - 0.1, 0.1))
                        slider("Cover ends", value: maskTimeBinding(mask.id, start: false), range: 0.1...max(model.selectedClip.flatMap { model.document.take(id: $0.takeID)?.duration } ?? 1, 0.2))
                    }
                    Button("Add arrow") { model.addAnnotation(kind: .arrow) }
                    Button("Add label") { model.addAnnotation(kind: .label) }
                    Button("Extract raw tracks") { model.extractRawTracks() }
                    Button("Import a look…") { model.importPresetFile() }
                    Toggle("Clean the voice", isOn: finishBinding(\.cleanVoice))
                    Button("Add music…") { model.chooseMusic() }
                    if model.finish.musicFile != nil {
                        slider("Music", value: finishBinding(\.musicVolume), range: 0...0.6)
                    }
                    Button("Save captions…") { model.exportCaptions() }
                    Button("Copy this frame") { model.copyCurrentFrame() }
                    Button("Save this look") { model.savePreset(named: model.document.name) }
                    ForEach(model.presets) { preset in
                        HStack {
                            Button("Use \(preset.name)") { model.applyPreset(preset) }
                            Button("Save file") { model.exportPresetFile(preset) }
                        }
                    }
                    ForEach(model.document.layouts) { layout in
                        HStack {
                            Text(String(format: "Layout %.1f–%.1fs", layout.outputStart, layout.outputEnd))
                                .font(.system(size: 12))
                            Button("Remove") {
                                model.document.layouts.removeAll { $0.id == layout.id }
                            }
                        }
                    }
                    let shortcutLabels = Array(Set(model.document.takes.flatMap { $0.cursor.keys.compactMap(\.label) })).sorted()
                    ForEach(shortcutLabels, id: \.self) { label in
                        Button("Hide \(label)") { model.hideShortcut(label) }
                    }
                    Button("Write captions on this Mac") {
                        Task { await model.generateCaptions() }
                    }
                    Button("Cover sensitive text on this frame") {
                        model.scanCurrentFrameForSecrets()
                    }
                    ForEach(model.document.captions) { cue in
                        HStack {
                            TextField("Caption", text: captionBinding(cue.id))
                                .font(.system(size: 12))
                            Button("Cut") { model.deleteCaptionAndCut(cue) }
                        }
                    }
                    Button("Highlight this frame") { model.addHighlight() }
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
            set: { model.setSelectedSpeed($0) }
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

    private func finishBinding<Value>(_ keyPath: WritableKeyPath<FilmFinish, Value>) -> Binding<Value> {
        Binding(
            get: { model.finish[keyPath: keyPath] },
            set: { value in
                var finish = model.finish
                finish[keyPath: keyPath] = value
                model.finish = finish
            }
        )
    }

    private func cropBinding(_ keyPath: WritableKeyPath<Rect2, Double>) -> Binding<Double> {
        Binding(
            get: { model.finish.crop[keyPath: keyPath] },
            set: { value in
                var finish = model.finish
                finish.crop[keyPath: keyPath] = value
                model.finish = finish
            }
        )
    }

    private func captionBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { model.document.captions.first { $0.id == id }?.text ?? "" },
            set: { model.updateCaption(id, text: $0) }
        )
    }

    private func smoothBinding(_ clip: Clip) -> Binding<Bool> {
        Binding(
            get: { model.finish.smoothingEnabled(for: clip.id) },
            set: { value in
                var finish = model.finish
                finish.smoothClips[clip.id] = value
                model.finish = finish
            }
        )
    }

    private var faceBlurBinding: Binding<Bool> {
        Binding(
            get: {
                guard let takeID = model.selectedClip?.takeID else { return false }
                return model.finish.faceBlurTakes.contains(takeID)
            },
            set: { model.setFaceBlur($0) }
        )
    }

    private func layoutBinding(_ id: UUID, _ keyPath: WritableKeyPath<LayoutSegment, Double>) -> Binding<Double> {
        Binding(
            get: { model.document.layouts.first { $0.id == id }?[keyPath: keyPath] ?? 0 },
            set: { value in
                if let index = model.document.layouts.firstIndex(where: { $0.id == id }) {
                    model.document.layouts[index][keyPath: keyPath] = value
                }
            }
        )
    }

    private func layoutStageBinding(_ id: UUID) -> Binding<CameraStage> {
        Binding(
            get: { model.document.layouts.first { $0.id == id }?.stage ?? model.finish.cameraStage },
            set: { value in
                if let index = model.document.layouts.firstIndex(where: { $0.id == id }) {
                    model.document.layouts[index].stage = value
                }
            }
        )
    }

    private func layoutAxisBinding(_ id: UUID) -> Binding<SplitAxis> {
        Binding(
            get: { model.document.layouts.first { $0.id == id }?.splitAxis ?? model.finish.splitAxis },
            set: { value in
                if let index = model.document.layouts.firstIndex(where: { $0.id == id }) {
                    model.document.layouts[index].splitAxis = value
                }
            }
        )
    }

    private func maskTimeBinding(_ id: UUID, start: Bool) -> Binding<Double> {
        Binding(
            get: {
                guard let mask = model.document.masks.first(where: { $0.id == id }) else { return 0 }
                return start ? mask.sourceStart : mask.sourceEnd
            },
            set: { value in
                if let index = model.document.masks.firstIndex(where: { $0.id == id }) {
                    if start {
                        model.document.masks[index].sourceStart = min(value, model.document.masks[index].sourceEnd - 0.05)
                    } else {
                        model.document.masks[index].sourceEnd = max(value, model.document.masks[index].sourceStart + 0.05)
                    }
                }
            }
        )
    }

    private func maskBinding(_ id: UUID, _ keyPath: WritableKeyPath<Rect2, Double>) -> Binding<Double> {
        Binding(
            get: { model.document.masks.first { $0.id == id }?.rect[keyPath: keyPath] ?? 0 },
            set: { value in
                if let index = model.document.masks.firstIndex(where: { $0.id == id }) {
                    model.document.masks[index].rect[keyPath: keyPath] = value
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
