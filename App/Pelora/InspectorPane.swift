import SwiftUI
import PeloraCore

struct InspectorPane: View {
    @Bindable var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PeloraSection(title: "Frame") {
                    PeloraMenu(title: "Shape", selection: $model.document.style.aspect, options: AspectPreset.allCases.map { ($0, $0.label) })
                    slider("Margin", value: $model.document.style.padding, range: 0...0.18)
                    slider("Corners", value: $model.document.style.cornerRadius, range: 0...0.08)
                    slider("Shadow", value: $model.document.style.shadow, range: 0...1)
                    slider("Shadow softness", value: finishBinding(\.shadowSoftness), range: 0.1...1)
                    slider("Shadow angle", value: finishBinding(\.shadowAngle), range: 0...360, format: "%.0f")
                    slider("Shadow distance", value: finishBinding(\.shadowDistance), range: 0...28, format: "%.0f")
                    slider("Inset", value: $model.document.style.inset, range: 0...0.06)
                    slider("Backdrop blur", value: finishBinding(\.backgroundBlur), range: 0...1)
                    slider("Crop left", value: cropBinding(\.x), range: 0...0.4)
                    slider("Crop top", value: cropBinding(\.y), range: 0...0.4)
                    slider("Crop width", value: cropBinding(\.width), range: 0.4...1)
                    slider("Crop height", value: cropBinding(\.height), range: 0.4...1)
                    PeloraToggle(title: "Device frame", isOn: finishBinding(\.deviceFrame))
                    PeloraMenu(
                        title: "Backdrop",
                        selection: $model.document.style.background.kind,
                        options: [
                            (.solid, "Solid"),
                            (.gradient, "Wash"),
                            (.generated, "Paper"),
                            (.image, "Image")
                        ]
                    )
                    PeloraMenu(
                        title: "Paper",
                        selection: $model.document.style.background.generatedID,
                        options: WallpaperLibrary.all.map { ($0.id, $0.name) }
                    )
                    HStack(spacing: 8) {
                        PeloraField(placeholder: "#F5F0E6", text: $model.solidHex, label: "Backdrop color")
                        Button("Use color") { model.applySolidHex() }
                            .buttonStyle(PeloraButtonStyle())
                    }
                    Button("Use an image…") { model.chooseBackgroundImage() }
                        .buttonStyle(PeloraButtonStyle())
                    Button("Match the take’s shape") {
                        if let take = model.document.takes.last {
                            model.document.style.aspect = AutoAspect.nearest(width: take.pixelWidth, height: take.pixelHeight)
                        }
                    }
                    .buttonStyle(PeloraButtonStyle())
                    PeloraToggle(title: "Safe-area guides", isOn: finishBinding(\.socialGuide))
                }

                PeloraSection(title: "Pointer") {
                    CursorPreview(
                        glyph: model.finish.cursorGlyph,
                        paint: model.finish.cursorPaint,
                        fill: model.finish.cursorFill,
                        outline: model.finish.cursorOutline,
                        size: model.document.cursorStyle.size,
                        shadow: model.finish.cursorShadow,
                        shadowStrength: model.finish.cursorShadowStrength,
                        clickMark: model.finish.clickMark,
                        clickTint: model.finish.clickTint,
                        clickScale: model.finish.clickScale,
                        press: model.finish.cursorPress,
                        tilt: model.finish.cursorTilt
                    )
                    PeloraToggle(title: "Hide pointer", isOn: $model.document.cursorStyle.hidden)
                    PeloraSegmented(
                        title: "Smoothing",
                        selection: smoothingPresetBinding,
                        options: SmoothingPreset.allCases.map { ($0, $0.label) }
                    )
                    slider("Glide", value: $model.document.cursorStyle.smoothing, range: 0...1)
                    slider("Size", value: $model.document.cursorStyle.size, range: 0.7...2.4)
                    PeloraToggle(title: "Fade when still", isOn: $model.document.cursorStyle.hideWhenIdle)
                    slider("Idle hide delay", value: $model.document.cursorStyle.idleDelay, range: 0.4...4, format: "%.1fs")
                    PeloraToggle(title: "Click mark", isOn: $model.document.cursorStyle.clickHighlight)
                    PeloraToggle(title: "Motion trail", isOn: $model.document.cursorStyle.motionBlur)
                    slider("Trail length", value: trailBinding, range: 0...8, format: "%.0f")
                    PeloraMenu(title: "Pointer shape", selection: finishBinding(\.cursorGlyph), options: CursorGlyph.allCases.map { ($0, $0.label) })
                    PeloraMenu(title: "Fill", selection: finishBinding(\.cursorPaint), options: CursorFill.allCases.map { ($0, $0.label) })
                    HStack(spacing: 8) {
                        PeloraField(placeholder: "#FEFDFB", text: $model.cursorFillHex, label: "Pointer color")
                        Button("Fill") { model.applyCursorFillHex() }
                            .buttonStyle(PeloraButtonStyle())
                    }
                    HStack(spacing: 8) {
                        PeloraField(placeholder: "#1A1714", text: $model.cursorOutlineHex, label: "Outline color")
                        Button("Outline") { model.applyCursorOutlineHex() }
                            .buttonStyle(PeloraButtonStyle())
                    }
                    PeloraToggle(title: "Pointer shadow", isOn: finishBinding(\.cursorShadow))
                    slider("Shadow strength", value: finishBinding(\.cursorShadowStrength), range: 0...1)
                    PeloraToggle(title: "Press on click", isOn: finishBinding(\.cursorPress))
                    PeloraMenu(title: "Click mark", selection: finishBinding(\.clickMark), options: ClickMark.allCases.map { ($0, $0.label) })
                    slider("Click size", value: finishBinding(\.clickScale), range: 0.6...2.2)
                    slider("Click duration", value: $model.document.cursorStyle.clickDuration, range: 0.16...1.2, format: "%.2fs")
                    HStack(spacing: 8) {
                        PeloraField(placeholder: "#C46A3A", text: $model.clickHex, label: "Click color")
                        Button("Click color") { model.applyClickHex() }
                            .buttonStyle(PeloraButtonStyle())
                    }
                    PeloraToggle(title: "Return pointer to start", isOn: finishBinding(\.loopCursor))
                    PeloraToggle(title: "Hide pointer at the end", isOn: finishBinding(\.hideCursorNearEnd))
                    PeloraToggle(title: "Click sounds", isOn: finishBinding(\.clickSounds))
                    PeloraToggle(title: "Fade while typing", isOn: finishBinding(\.fadeCursorWhileTyping))
                    PeloraToggle(title: "Tilt while moving", isOn: finishBinding(\.cursorTilt))
                    PeloraToggle(title: "Spotlight around pointer", isOn: finishBinding(\.cursorSpotlight))
                    slider("Spotlight size", value: finishBinding(\.spotlightRadius), range: 0.06...0.4)
                    PeloraToggle(title: "Follow recorded pointer type", isOn: finishBinding(\.autoCursorKind))
                }

                PeloraSection(title: "Camera") {
                    PeloraToggle(title: "Show camera", isOn: $model.document.style.webcam.visible)
                    PeloraMenu(
                        title: "Corner",
                        selection: $model.document.style.webcam.corner,
                        options: [
                            (.topLeft, "Top left"),
                            (.topRight, "Top right"),
                            (.bottomLeft, "Bottom left"),
                            (.bottomRight, "Bottom right")
                        ]
                    )
                    PeloraMenu(
                        title: "Shape",
                        selection: $model.document.style.webcam.shape,
                        options: [
                            (.circle, "Circle"),
                            (.rounded, "Soft square"),
                            (.square, "Square")
                        ]
                    )
                    slider("Camera size", value: $model.document.style.webcam.size, range: 0.12...0.4)
                    PeloraToggle(title: "Mirror", isOn: $model.document.style.webcam.mirrored)
                    PeloraMenu(title: "Camera stage", selection: finishBinding(\.cameraStage), options: CameraStage.allCases.map { ($0, $0.label) })
                    PeloraMenu(title: "Split", selection: finishBinding(\.splitAxis), options: SplitAxis.allCases.map { ($0, $0.label) })
                    PeloraMenu(title: "Camera look", selection: finishBinding(\.cameraLook), options: CameraLook.allCases.map { ($0, $0.label) })
                    slider("Look strength", value: finishBinding(\.cameraLookStrength), range: 0...1)
                    slider("Sharpen", value: finishBinding(\.cameraSharpen), range: 0...1)
                    slider("Camera delay", value: finishBinding(\.cameraDelay), range: -0.2...0.4)
                    PeloraToggle(title: "Cut out the camera background", isOn: finishBinding(\.cameraCutout))
                    PeloraToggle(title: "Shrink camera while zoomed", isOn: $model.document.style.webcam.shrinkWhileZoomed)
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
                    .buttonStyle(PeloraButtonStyle())
                    if let layout = model.document.layouts.first(where: { $0.id == model.selectedLayoutID }) {
                        slider("Layout starts", value: layoutBinding(layout.id, \.outputStart), range: 0...max(model.document.timeline.outputDuration, 0.1))
                        slider("Layout ends", value: layoutBinding(layout.id, \.outputEnd), range: 0.1...max(model.document.timeline.outputDuration, 0.2))
                        PeloraMenu(title: "Layout stage", selection: layoutStageBinding(layout.id), options: CameraStage.allCases.map { ($0, $0.label) })
                        PeloraMenu(title: "Layout split", selection: layoutAxisBinding(layout.id), options: SplitAxis.allCases.map { ($0, $0.label) })
                    }
                }

                PeloraSection(title: "Clip") {
                    if let clip = model.selectedClip, let take = model.document.take(id: clip.takeID) {
                        slider("Speed", value: speedBinding(clip), range: 0.5...4, format: "%.2g×")
                        slider("Volume", value: volumeBinding(clip), range: 0...1)
                        slider("Trim start", value: trimStartBinding(clip, take: take), range: 0...max(take.duration - 0.05, 0.05))
                        slider("Trim end", value: trimEndBinding(clip, take: take), range: 0.05...max(take.duration, 0.1))
                        PeloraToggle(title: "Hide pointer on this clip", isOn: hideCursorBinding(clip))
                        PeloraToggle(title: "Smooth pointer on this clip", isOn: smoothBinding(clip))
                        Button("Speed up typing") { model.speedUpTyping() }
                            .buttonStyle(PeloraButtonStyle())
                    } else {
                        Text("Select a take on the left.")
                            .font(PeloraTheme.label)
                            .foregroundStyle(PeloraTheme.mute)
                    }
                }

                PeloraSection(title: "Zoom") {
                    PeloraToggle(title: "Plan zooms from clicks", isOn: $model.document.zoomSettings.enabled)
                    PeloraToggle(title: "Jump zooms", isOn: $model.document.zoomSettings.instant)
                    PeloraToggle(title: "Focus glass", isOn: finishBinding(\.focusGlass))
                    slider("Glass size", value: finishBinding(\.loupeSize), range: 0.14...0.5)
                    slider("Glass strength", value: finishBinding(\.loupeStrength), range: 1.3...4)
                    if let zoom = model.document.zooms.first(where: { $0.id == model.selectedZoomID }) {
                        slider("Zoom", value: zoomScaleBinding(zoom.id), range: 1.1...3)
                        slider("Starts", value: zoomStartBinding(zoom.id), range: 0...max(zoom.sourceEnd - 0.1, 0.1))
                        slider("Ends", value: zoomEndBinding(zoom.id), range: (zoom.sourceStart + 0.1)...max(zoom.sourceStart + 8, zoom.sourceEnd))
                        PeloraToggle(title: "Follow pointer", isOn: zoomFollowBinding(zoom.id))
                        PeloraToggle(title: "Enabled", isOn: zoomEnabledBinding(zoom.id))
                        Button("Remove zoom") {
                            model.document.zooms.removeAll { $0.id == zoom.id }
                            model.selectedZoomID = nil
                        }
                        .buttonStyle(PeloraButtonStyle())
                    }
                }

                PeloraSection(title: "Words and privacy") {
                    PeloraToggle(title: "Show shortcuts", isOn: $model.document.style.showShortcuts)
                    PeloraToggle(title: "Show captions", isOn: $model.document.style.showCaptions)
                    slider("Caption size", value: finishBinding(\.captionScale), range: 0.7...1.6)
                    PeloraToggle(title: "Captions at the top", isOn: finishBinding(\.captionAtTop))
                    HStack(spacing: 8) {
                        PeloraField(placeholder: "#F5F0E6", text: $model.captionHex, label: "Caption color")
                        Button("Caption color") { model.applyCaptionHex() }
                            .buttonStyle(PeloraButtonStyle())
                    }
                    slider("Shortcut size", value: finishBinding(\.shortcutScale), range: 0.7...1.8)
                    PeloraToggle(title: "Shortcut keys as caps", isOn: finishBinding(\.shortcutKeycaps))
                    PeloraToggle(title: "Shortcuts at the top", isOn: finishBinding(\.shortcutAtTop))
                    Button("Shorten long pauses") { model.shortenPauses() }
                        .buttonStyle(PeloraButtonStyle())
                    Button("Cut filler lines") { model.removeFillerLines() }
                        .buttonStyle(PeloraButtonStyle())
                    PeloraToggle(title: "Hide sensitive text", isOn: finishBinding(\.hideSensitive))
                    Button("Find and cover sensitive text") { model.hideSensitiveOnTake() }
                        .buttonStyle(PeloraButtonStyle())
                    PeloraToggle(title: "Blur faces on this take", isOn: faceBlurBinding)
                    Button("Find faces on this take") { model.coverFacesOnTake() }
                        .buttonStyle(PeloraButtonStyle())
                    Button("Add a manual cover") { model.addManualMask() }
                        .buttonStyle(PeloraButtonStyle())
                    if let mask = model.document.masks.last(where: { $0.label == "manual" }) {
                        slider("Cover left", value: maskBinding(mask.id, \.x), range: 0...0.9)
                        slider("Cover top", value: maskBinding(mask.id, \.y), range: 0...0.9)
                        slider("Cover width", value: maskBinding(mask.id, \.width), range: 0.04...0.8)
                        slider("Cover height", value: maskBinding(mask.id, \.height), range: 0.03...0.6)
                        slider("Cover starts", value: maskTimeBinding(mask.id, start: true), range: 0...max((model.selectedClip.flatMap { model.document.take(id: $0.takeID)?.duration } ?? 1) - 0.1, 0.1))
                        slider("Cover ends", value: maskTimeBinding(mask.id, start: false), range: 0.1...max(model.selectedClip.flatMap { model.document.take(id: $0.takeID)?.duration } ?? 1, 0.2))
                    }
                    Button("Add arrow") { model.addAnnotation(kind: .arrow) }
                        .buttonStyle(PeloraButtonStyle())
                    Button("Add label") { model.addAnnotation(kind: .label) }
                        .buttonStyle(PeloraButtonStyle())
                    Button("Extract raw tracks") { model.extractRawTracks() }
                        .buttonStyle(PeloraButtonStyle())
                    Button("Import a look…") { model.importPresetFile() }
                        .buttonStyle(PeloraButtonStyle())
                    PeloraToggle(title: "Clean the voice", isOn: finishBinding(\.cleanVoice))
                    Button("Add music…") { model.chooseMusic() }
                        .buttonStyle(PeloraButtonStyle())
                    if model.finish.musicFile != nil {
                        slider("Music", value: finishBinding(\.musicVolume), range: 0...0.6)
                    }
                    Button("Save captions…") { model.exportCaptions() }
                        .buttonStyle(PeloraButtonStyle())
                    Button("Copy this frame") { model.copyCurrentFrame() }
                        .buttonStyle(PeloraButtonStyle())
                    Button("Save this look") { model.savePreset(named: model.document.name) }
                        .buttonStyle(PeloraButtonStyle())
                    ForEach(model.presets) { preset in
                        HStack(spacing: 8) {
                            Button("Use \(preset.name)") { model.applyPreset(preset) }
                                .buttonStyle(PeloraButtonStyle())
                            Button("Save file") { model.exportPresetFile(preset) }
                                .buttonStyle(PeloraButtonStyle(kind: .quiet))
                        }
                    }
                    ForEach(model.document.layouts) { layout in
                        HStack {
                            Text(String(format: "Layout %.1f–%.1fs", layout.outputStart, layout.outputEnd))
                                .font(PeloraTheme.label)
                            Spacer()
                            Button("Remove") {
                                model.document.layouts.removeAll { $0.id == layout.id }
                            }
                            .buttonStyle(PeloraButtonStyle(kind: .quiet))
                        }
                    }
                    let shortcutLabels = Array(Set(model.document.takes.flatMap { $0.cursor.keys.compactMap(\.label) })).sorted()
                    ForEach(shortcutLabels, id: \.self) { label in
                        Button("Hide \(label)") { model.hideShortcut(label) }
                            .buttonStyle(PeloraButtonStyle(kind: .quiet))
                    }
                    Button("Write captions on this Mac") {
                        Task { await model.generateCaptions() }
                    }
                    .buttonStyle(PeloraButtonStyle())
                    Button("Cover sensitive text on this frame") {
                        model.scanCurrentFrameForSecrets()
                    }
                    .buttonStyle(PeloraButtonStyle())
                    ForEach(model.document.captions) { cue in
                        HStack(spacing: 8) {
                            PeloraField(placeholder: "Caption", text: captionBinding(cue.id), label: "Caption")
                            Button("Cut") { model.deleteCaptionAndCut(cue) }
                                .buttonStyle(PeloraButtonStyle(kind: .quiet))
                        }
                    }
                    Button("Highlight this frame") { model.addHighlight() }
                        .buttonStyle(PeloraButtonStyle())
                }
            }
            .padding(12)
        }
        .background(PeloraTheme.paper)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: String = "%.2f") -> some View {
        PeloraSlider(title: title, value: value, range: range, format: format)
    }

    private var smoothingPresetBinding: Binding<SmoothingPreset> {
        Binding(
            get: {
                let amount = model.document.cursorStyle.smoothing
                return SmoothingPreset.allCases.min(by: { abs($0.amount - amount) < abs($1.amount - amount) }) ?? .glide
            },
            set: { model.document.cursorStyle.smoothing = $0.amount }
        )
    }

    private var trailBinding: Binding<Double> {
        Binding(
            get: { Double(model.finish.trailLength) },
            set: { value in
                var finish = model.finish
                finish.trailLength = Int(value.rounded())
                model.finish = finish
            }
        )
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
