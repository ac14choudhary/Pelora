import SwiftUI
import PeloraCore

enum InspectorTab: String, CaseIterable {
    case frame = "Canvas", clip = "Clip", zoom = "Zoom", pointer = "Pointer"
    case camera = "Camera", audio = "Audio", captions = "Captions", privacy = "Privacy"

    var explanation: String {
        switch self {
        case .frame: "Choose a background, adjust the frame or crop the video."
        case .clip: "Trim the selected clip, change its speed or add annotations."
        case .zoom: "Set when to zoom in and how the view follows the pointer."
        case .pointer: "Change the cursor’s shape, size, movement and click effects."
        case .camera: "Position your camera video and adjust its layout and effects."
        case .audio: "Balance your microphone, video audio and music."
        case .captions: "Edit subtitles and show keyboard shortcuts in the video."
        case .privacy: "Cover sensitive text, blur faces or hide part of the screen."
        }
    }

    var icon: String {
        switch self {
        case .frame: "rectangle.inset.filled"
        case .clip: "film"
        case .zoom: "plus.magnifyingglass"
        case .pointer: "cursorarrow"
        case .camera: "video"
        case .audio: "waveform"
        case .captions: "captions.bubble"
        case .privacy: "eye.slash"
        }
    }
}

struct InspectorPane: View {
    @Bindable var model: AppModel

    @State private var hoveredTab: InspectorTab?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(InspectorTab.allCases, id: \.self) { tab in
                    let active = model.inspector == tab
                    Button { model.inspector = tab } label: {
                        Image(systemName: tab.icon)
                            .font(.system(size: 15, weight: .medium))
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .foregroundStyle(active ? .white : PeloraTheme.mute)
                            .background(active ? PeloraTheme.lagoon : (hoveredTab == tab ? PeloraTheme.hover : .clear),
                                        in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hoveredTab = $0 ? tab : (hoveredTab == tab ? nil : hoveredTab) }
                    .accessibilityLabel(tab.rawValue)
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .toolbarTip(tab.rawValue, tab.explanation)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 52)
            Divider().overlay(PeloraTheme.line)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch model.inspector {
                    case .frame: framePanel
                    case .pointer: pointerPanel
                    case .camera: cameraPanel
                    case .clip: clipPanel
                    case .zoom: zoomPanel
                    case .audio: audioPanel
                    case .captions: captionsPanel
                    case .privacy: privacyPanel
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }.id(model.inspector)
        }
        .foregroundStyle(PeloraTheme.ink)
        .background(PeloraTheme.card)
        .environment(\.isEditorInspector, true)
        .environment(\.beforeInspectorEdit, { model.checkpoint() })
    }

    private var backgroundName: String {
        switch model.document.style.background.kind {
        case .motion: "Motion"
        case .generated: "Gallery"
        case .solid: "Solid"
        case .gradient: "Gradient"
        case .image: "Image"
        }
    }

    @ViewBuilder private var framePanel: some View {
        PeloraSection(title: "Background", detail: backgroundName) {
            backgroundPicker
            slider("Margin", value: Binding(
                get: { model.document.style.padding * 100 },
                set: { model.document.style.padding = $0 / 100 }
            ), range: 0...24, format: "%.0f%%")
            HStack(spacing: 4) {
                ForEach([0, 6, 12, 18], id: \.self) { percent in
                    let selected = abs(model.document.style.padding * 100 - Double(percent)) < 0.5
                    Button {
                        model.checkpoint()
                        model.document.style.padding = Double(percent) / 100
                    } label: {
                        Text("\(percent)%").font(.system(size: 12, weight: .medium))
                            .frame(maxWidth: .infinity).frame(height: 26)
                            .foregroundStyle(selected ? Color.white : PeloraTheme.ink)
                            .background(selected ? PeloraTheme.lagoon : PeloraTheme.paper, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain).accessibilityLabel("Margin \(percent) percent")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if model.document.style.background.kind != .solid {
                slider("Blur", value: finishBinding(\.backgroundBlur), range: 0...1)
            }
        }
        PeloraSection(title: "Frame") {
            HStack(spacing: 8) {
                PeloraMenu(title: "Shape", selection: $model.document.style.aspect, options: AspectPreset.allCases.map { ($0, $0.label) })
                Button("Match the take’s shape", systemImage: "aspectratio") {
                    if let take = model.selectedClip.flatMap({ model.document.take(id: $0.takeID) }) ?? model.document.takes.last {
                        model.checkpoint()
                        model.document.style.aspect = AutoAspect.nearest(width: take.pixelWidth, height: take.pixelHeight)
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
                .toolbarTip("Match take", "Set the canvas shape to the closest match for this take.")
            }
            slider("Corners", value: $model.document.style.cornerRadius, range: 0...0.08)
            slider("Inset", value: $model.document.style.inset, range: 0...0.06)
            PeloraToggle(title: "Device frame", isOn: finishBinding(\.deviceFrame))
            PeloraToggle(title: "Safe-area guides", isOn: finishBinding(\.socialGuide))
            if model.finish.socialGuide {
                PeloraMenu(title: "Preview", selection: Binding(
                    get: { model.document.style.framingGuide ?? .standard },
                    set: { model.document.style.framingGuide = $0 }
                ), options: FramingGuide.allCases.map { ($0, $0.rawValue) })
                Text("Approximate overlay. Guides stay out of exported videos and frame copies.")
                    .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
                    .fixedSize(horizontal: false, vertical: true)
                if (model.document.style.framingGuide ?? .standard) != .standard && model.document.style.aspect != .vertical {
                    Button("Use vertical canvas (9∶16)") {
                        model.checkpoint()
                        model.document.style.aspect = .vertical
                    }.buttonStyle(PeloraButtonStyle(size: .sm))
                }
            }
        }
        PeloraSection(title: "Shadow") {
            slider("Opacity", value: $model.document.style.shadow, range: 0...1)
            slider("Softness", value: finishBinding(\.shadowSoftness), range: 0.1...1)
            slider("Angle", value: finishBinding(\.shadowAngle), range: 0...360, format: "%.0f")
            slider("Distance", value: finishBinding(\.shadowDistance), range: 0...28, format: "%.0f")
        }
        PeloraSection(title: "Crop") {
            slider("Left", value: cropBinding(\.x), range: 0...0.4)
            slider("Top", value: cropBinding(\.y), range: 0...0.4)
            slider("Width", value: cropBinding(\.width), range: 0.4...1)
            slider("Height", value: cropBinding(\.height), range: 0.4...1)
        }
        PeloraSection(title: "Saved looks") {
            HStack(spacing: 8) {
                Button("Import…") { model.importPresetFile() }
                Button("Save this look") { model.savePreset(named: model.document.name) }
            }
            .buttonStyle(PeloraButtonStyle(size: .sm))
            ForEach(model.presets) { preset in
                HStack(spacing: 8) {
                    Button("Use \(preset.name)") { model.applyPreset(preset) }
                        .buttonStyle(PeloraButtonStyle(size: .sm))
                    Button("Save file", systemImage: "square.and.arrow.up") { model.exportPresetFile(preset) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
                        .kitTooltip("Export this look to a file")
                }
            }
        }
    }

    private func backgroundType(_ kind: BackgroundKind, _ title: String, _ icon: String, _ explanation: String) -> some View {
        let active = model.document.style.background.kind == kind
        return Button {
            guard !active else { return }
            if kind == .image && model.document.style.background.imageFile == nil {
                model.chooseBackgroundImage()
            } else {
                model.checkpoint()
                model.document.style.background.kind = kind
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .frame(maxWidth: .infinity).frame(height: 32)
                .foregroundStyle(active ? .white : PeloraTheme.ink)
                .background(active ? PeloraTheme.lagoon : PeloraTheme.paper, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title + " background")
        .toolbarTip(title + " background", explanation)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder private var backgroundPicker: some View {
        let style = model.document.style.background
        HStack(spacing: 4) {
            backgroundType(.motion, "Motion", "waveform.path", "Choose an animation and set its speed.")
            backgroundType(.generated, "Gallery", "square.grid.2x2", "Browse the built-in still backgrounds.")
            backgroundType(.solid, "Solid", "square.fill", "Pick a single color for the canvas.")
            backgroundType(.gradient, "Gradient", "circle.lefthalf.filled", "Blend two colors behind the video.")
            backgroundType(.image, "Image", "photo", "Use an image from your Mac.")
        }
        switch style.kind {
        case .motion:
            MotionPicker(model: model)
        case .generated:
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(WallpaperLibrary.all) { paper in
                    let selected = paper.id == style.generatedID
                    Button {
                        model.checkpoint()
                        model.document.style.background.generatedID = paper.id
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            if let image = FrameComposer.wallpaperThumbnail(id: paper.id) {
                                Color.clear.overlay {
                                    Image(decorative: image, scale: 2).resizable().scaledToFill()
                                }
                            }
                            if selected {
                                Image(systemName: "checkmark.circle.fill")
                                    .symbolRenderingMode(.palette).foregroundStyle(.white, PeloraTheme.lagoon)
                                    .padding(5)
                            }
                        }
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(
                            selected ? PeloraTheme.lagoon : .black.opacity(0.09), lineWidth: selected ? 2 : 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(paper.name).accessibilityLabel(paper.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        case .solid:
            ColorPicker("Fill color", selection: colorBinding(\.solid), supportsOpacity: false)
                .font(PeloraTheme.label)
            HStack(spacing: 8) {
                PeloraField(placeholder: "#F5F0E6", text: $model.solidHex, label: "Hex color")
                Button("Apply color", systemImage: "checkmark") { model.applySolidHex() }
                    .labelStyle(.iconOnly).buttonStyle(PeloraButtonStyle(size: .icon))
                    .kitTooltip("Apply this background color")
            }
            .onChange(of: style.solid, initial: true) { _, color in
                model.solidHex = HexColor.string(color)
            }
        case .gradient:
            LinearGradient(colors: [colorBinding(\.gradientStart).wrappedValue, colorBinding(\.gradientEnd).wrappedValue],
                           startPoint: .bottomLeading, endPoint: .topTrailing)
                .frame(height: 68).clipShape(RoundedRectangle(cornerRadius: 8))
            ColorPicker("Start color", selection: colorBinding(\.gradientStart), supportsOpacity: false).font(PeloraTheme.label)
            ColorPicker("End color", selection: colorBinding(\.gradientEnd), supportsOpacity: false).font(PeloraTheme.label)
        case .image:
            if let url = model.projectURL,
               let image = ExportService.backgroundImage(document: model.document, projectDirectory: url) {
                Color.clear.frame(height: 100).overlay {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                }.clipShape(RoundedRectangle(cornerRadius: 8))
            }
            Button("Choose image…") { model.chooseBackgroundImage() }.buttonStyle(PeloraButtonStyle(size: .sm))
        }
    }

    private func colorBinding(_ path: WritableKeyPath<PeloraCore.BackgroundStyle, RGBAColor>) -> Binding<Color> {
        Binding(get: {
            let c = model.document.style.background[keyPath: path]
            return Color(.sRGB, red: c.r, green: c.g, blue: c.b)
        }, set: { color in
            guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
            let next = RGBAColor(r: c.redComponent, g: c.greenComponent, b: c.blueComponent)
            guard model.document.style.background[keyPath: path] != next else { return }
            model.checkpoint()
            model.document.style.background[keyPath: path] = next
        })
    }

    @ViewBuilder private var pointerPanel: some View {
        if let clip = model.selectedClip, let take = model.document.take(id: clip.takeID),
           !take.cursor.hasPointerTrack {
            PeloraSection(title: "Pointer") {
                if take.systemPointerInVideo == true {
                    Text("The Mac pointer is part of this video. It can’t be edited separately.")
                } else if take.cursor.samples.count == 1 {
                    Text("Only one pointer position was saved. Pelora hides the frozen arrow on this clip.")
                } else {
                    Text("This clip has no editable pointer track.")
                }
                Text("For editable pointer effects, enable Accessibility for Pelora before recording your screen.")
                    .font(PeloraTheme.label)
                    .foregroundStyle(PeloraTheme.mute)
            }
        } else {
            pointerControls
        }
    }

    @ViewBuilder private var pointerControls: some View {
        PeloraSection(title: "Pointer", detail: model.finish.cursorGlyph.label) {
            if let clip = model.selectedClip, clip.hideCursor {
                PeloraToggle(title: "Hide on this clip", isOn: hideCursorBinding(clip))
            }
            CursorPreview(finish: model.finish, style: model.document.cursorStyle)
            CursorShapePicker(model: model)
            CursorSizePicker(model: model)
            PeloraToggle(title: "Use recorded shapes", isOn: finishBinding(\.autoCursorKind))
                .kitTooltip("Follow text and hand cursors during recording. Choosing a shape turns this off.")
            PeloraToggle(title: "Hide pointer", isOn: $model.document.cursorStyle.hidden)
            if ![.ring, .dot, .touch, .outlineArrow, .filledArrow].contains(model.finish.cursorGlyph) {
                PeloraMenu(title: "Fill", selection: finishBinding(\.cursorPaint), options: CursorFill.allCases.map { ($0, $0.label) })
            }
        }
        PeloraSection(title: "Motion") {
            PeloraSegmented(
                title: "Smoothing",
                selection: smoothingPresetBinding,
                options: SmoothingPreset.allCases.map { ($0, $0.label) }
            )
            slider("Glide", value: $model.document.cursorStyle.smoothing, range: 0...1)
            PeloraToggle(title: "Tilt while moving", isOn: finishBinding(\.cursorTilt))
            PeloraToggle(title: "Motion trail", isOn: $model.document.cursorStyle.motionBlur)
            slider("Trail length", value: trailBinding, range: 0...8, format: "%.0f")
        }
        PeloraSection(title: "Color and shadow") {
            CursorColorPicker(model: model)
            HStack(spacing: 8) {
                PeloraField(placeholder: "#FEFDFB", text: $model.cursorFillHex, label: "Pointer color")
                    .onChange(of: model.finish.cursorFill, initial: true) { _, color in model.cursorFillHex = HexColor.string(color) }
                Button("Fill") { model.applyCursorFillHex() }
                    .buttonStyle(PeloraButtonStyle(size: .sm))
                    .frame(width: 88)
            }
            HStack(spacing: 8) {
                PeloraField(placeholder: "#1A1714", text: $model.cursorOutlineHex, label: "Outline color")
                    .onChange(of: model.finish.cursorOutline, initial: true) { _, color in model.cursorOutlineHex = HexColor.string(color) }
                Button("Outline") { model.applyCursorOutlineHex() }
                    .buttonStyle(PeloraButtonStyle(size: .sm))
                    .frame(width: 88)
            }
            PeloraToggle(title: "Pointer shadow", isOn: finishBinding(\.cursorShadow))
            slider("Shadow strength", value: finishBinding(\.cursorShadowStrength), range: 0...1)
        }
        PeloraSection(title: "Clicks") {
            PeloraToggle(title: "Show clicks", isOn: $model.document.cursorStyle.clickHighlight)
            PeloraToggle(title: "Press on click", isOn: finishBinding(\.cursorPress))
            PeloraMenu(title: "Effect", selection: finishBinding(\.clickMark), options: ClickMark.allCases.map { ($0, $0.label) })
            slider("Click size", value: finishBinding(\.clickScale), range: 0.6...2.2)
            slider("Click duration", value: $model.document.cursorStyle.clickDuration, range: 0.16...1.2, format: "%.2fs")
            HStack(spacing: 8) {
                PeloraField(placeholder: "#C46A3A", text: $model.clickHex, label: "Click color")
                    .onChange(of: model.finish.clickTint, initial: true) { _, color in model.clickHex = HexColor.string(color) }
                Button("Click color") { model.applyClickHex() }
                    .buttonStyle(PeloraButtonStyle(size: .sm))
                    .frame(width: 88)
            }
            PeloraToggle(title: "Click sounds", isOn: finishBinding(\.clickSounds))
        }
        PeloraSection(title: "Visibility") {
            PeloraToggle(title: "Fade when still", isOn: $model.document.cursorStyle.hideWhenIdle)
            slider("Idle hide delay", value: $model.document.cursorStyle.idleDelay, range: 0.4...4, format: "%.1fs")
            PeloraToggle(title: "Fade while typing", isOn: finishBinding(\.fadeCursorWhileTyping))
            PeloraToggle(title: "Freeze at the end", isOn: Binding(
                get: { model.finish.freezeCursorAtEnd },
                set: { enabled in
                    model.finish.freezeCursorAtEnd = enabled
                    if enabled { model.finish.loopCursor = false }
                }
            ))
            .kitTooltip("Hold the pointer for the final half second to hide the trip to Stop.")
            PeloraToggle(title: "Return pointer to start", isOn: Binding(
                get: { model.finish.loopCursor },
                set: { enabled in
                    model.finish.loopCursor = enabled
                    if enabled { model.finish.freezeCursorAtEnd = false }
                }
            ))
            PeloraToggle(title: "Hide pointer at the end", isOn: finishBinding(\.hideCursorNearEnd))
            PeloraToggle(title: "Spotlight around pointer", isOn: finishBinding(\.cursorSpotlight))
            slider("Spotlight size", value: finishBinding(\.spotlightRadius), range: 0.06...0.4)
        }

    }

    @ViewBuilder private var cameraPanel: some View {
        if let clip = model.selectedClip, model.document.take(id: clip.takeID)?.cameraFile == nil {
            PeloraSection(title: "Camera") {
                Text("This clip has no camera video. Turn on Camera in the recorder to use the layout and effects on your next take.")
                    .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            cameraControls
        }
    }

    private func webcamBinding(for layout: LayoutSegment?) -> Binding<WebcamLayout> {
        guard let layout else { return $model.document.style.webcam }
        return Binding(
            get: { model.document.layouts.first(where: { $0.id == layout.id })?.webcam ?? layout.webcam },
            set: { value in
                if let index = model.document.layouts.firstIndex(where: { $0.id == layout.id }) {
                    model.document.layouts[index].webcam = value
                }
            }
        )
    }

    @ViewBuilder private var cameraControls: some View {
        let active = model.document.layout(atOutputTime: model.playhead)
        let webcam = webcamBinding(for: active)
        PeloraSection(title: active == nil ? "Camera" : "Layout camera") {
            PeloraToggle(title: "Show camera", isOn: $model.selectedCameraVisible)
                .kitTooltip("Show this take’s camera in the editor and exported video.")
            PeloraMenu(
                title: "Corner",
                selection: webcam.corner,
                options: [
                    (.topLeft, "Top left"),
                    (.topRight, "Top right"),
                    (.bottomLeft, "Bottom left"),
                    (.bottomRight, "Bottom right")
                ]
            )
            PeloraMenu(
                title: "Shape",
                selection: webcam.shape,
                options: [
                    (.circle, "Circle"),
                    (.rounded, "Soft square"),
                    (.square, "Square")
                ]
            )
            slider("Camera size", value: webcam.size, range: 0.12...0.4)
            PeloraToggle(title: "Mirror", isOn: webcam.mirrored)
            PeloraToggle(title: "Shrink while zoomed", isOn: webcam.shrinkWhileZoomed)
        }
        PeloraSection(title: "Layout") {
            PeloraMenu(title: "Camera stage", selection: finishBinding(\.cameraStage), options: CameraStage.allCases.map { ($0, $0.label) })
            if model.finish.cameraStage == .split {
                PeloraMenu(title: "Split", selection: finishBinding(\.splitAxis), options: SplitAxis.allCases.map { ($0, $0.label) })
            }
            Button("Add layout at playhead") {
                model.checkpoint()
                let layout = LayoutSegment(
                    outputStart: model.playhead,
                    outputEnd: min(model.document.timeline.outputDuration, model.playhead + 3),
                    webcam: webcam.wrappedValue,
                    stage: active?.stage ?? model.finish.cameraStage,
                    splitAxis: active?.splitAxis ?? model.finish.splitAxis
                )
                model.document.layouts.append(layout)
                model.selectedLayoutID = layout.id
            }
            .buttonStyle(PeloraButtonStyle(size: .sm))
            .disabled(model.playhead >= model.document.timeline.outputDuration)
            if let layout = model.document.layouts.first(where: { $0.id == model.selectedLayoutID }) {
                let duration = model.document.timeline.outputDuration
                let minimum = min(0.05, duration)
                let lastStart = max(0, min(layout.outputEnd, duration) - minimum)
                let firstEnd = min(duration, max(0, layout.outputStart) + minimum)
                slider("Layout starts", value: layoutBinding(layout.id, \.outputStart), range: 0...lastStart)
                    .disabled(lastStart == 0)
                slider("Layout ends", value: layoutBinding(layout.id, \.outputEnd), range: firstEnd...duration)
                    .disabled(firstEnd == duration)
                PeloraMenu(title: "Layout stage", selection: layoutStageBinding(layout.id), options: CameraStage.allCases.map { ($0, $0.label) })
                if (layout.stage ?? model.finish.cameraStage) == .split {
                    PeloraMenu(title: "Layout split", selection: layoutAxisBinding(layout.id), options: SplitAxis.allCases.map { ($0, $0.label) })
                }
            }
            ForEach(model.document.layouts) { layout in
                HStack {
                    Button(String(format: "Layout %.1f–%.1fs", layout.outputStart, layout.outputEnd)) {
                        model.seek(to: (layout.outputStart + layout.outputEnd) / 2)
                        model.selectedLayoutID = layout.id
                    }
                    .font(PeloraTheme.label)
                    .buttonStyle(.plain)
                    .kitTooltip("Select this layout and edit its timing")
                    Spacer()
                    Button("Remove layout", systemImage: "trash") {
                        model.checkpoint()
                        model.document.layouts.removeAll { $0.id == layout.id }
                        if model.selectedLayoutID == layout.id { model.selectedLayoutID = nil }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
                    .kitTooltip("Remove this camera layout")
                }
            }
        }
        PeloraSection(title: "Camera effects") {
            PeloraMenu(title: "Camera look", selection: finishBinding(\.cameraLook), options: CameraLook.allCases.map { ($0, $0.label) })
            slider("Look strength", value: finishBinding(\.cameraLookStrength), range: 0...1)
            slider("Sharpen", value: finishBinding(\.cameraSharpen), range: 0...1)
            slider("Camera delay", value: finishBinding(\.cameraDelay), range: -0.2...0.4)
            PeloraToggle(title: "Remove background", isOn: finishBinding(\.cameraCutout))
        }

    }

    @ViewBuilder private var clipPanel: some View {
        PeloraSection(title: model.selectedClipIndex.map { "Clip \($0 + 1)" } ?? "Clip",
                      detail: model.selectedClip.flatMap { model.document.take(id: $0.takeID)?.name }) {
            if let clip = model.selectedClip, let take = model.document.take(id: clip.takeID) {
                slider("Speed", value: speedBinding(clip), range: 0.5...4, format: "%.2g×")
                slider("Volume", value: volumeBinding(clip), range: 0...1)
                Menu("Clip settings") { ClipActions(model: model, clip: clip) }
                    .kitTooltip("Copy or paste speed, volume and pointer visibility, or apply speed across the film.")
                slider("Trim start", value: trimStartBinding(clip, take: take), range: 0...max(clip.sourceEnd - 0.05, 0.001), format: "%.2f s")
                slider("Trim end", value: trimEndBinding(clip, take: take), range: (clip.sourceStart + 0.05)...max(take.duration, clip.sourceStart + 0.051), format: "%.2f s")
                if take.cursor.hasPointerTrack {
                    PeloraToggle(title: "Hide pointer", isOn: hideCursorBinding(clip))
                    PeloraToggle(title: "Smooth pointer", isOn: smoothBinding(clip))
                }
                if take.cursor.keys.contains(where: \.isTyping) {
                    Button("Speed up typing") { model.speedUpTyping() }
                        .buttonStyle(PeloraButtonStyle(size: .sm))
                }
            } else {
                Text("Select a take on the left.")
                    .font(PeloraTheme.label)
                    .foregroundStyle(PeloraTheme.mute)
            }
        }
        PeloraSection(title: "Quick edits") {
            if model.document.captions.isEmpty {
                Button("Open captions") { model.inspector = .captions }
                    .buttonStyle(PeloraButtonStyle(size: .sm))
                    .help("Generate captions before cutting pauses or filler lines.")
            } else {
                Button("Shorten long pauses") { model.shortenPauses() }
                    .buttonStyle(PeloraButtonStyle(size: .sm))
                Button("Cut filler lines") { model.removeFillerLines() }
                    .buttonStyle(PeloraButtonStyle(size: .sm))
            }
        }
        PeloraSection(title: "Annotations") {
            HStack(spacing: 8) {
                Button("Add arrow", systemImage: "arrow.up.right") { model.addAnnotation(kind: .arrow) }
                    .kitTooltip("Add an arrow at the playhead")
                Button("Add label", systemImage: "textformat") { model.addAnnotation(kind: .label) }
                    .kitTooltip("Add a text label at the playhead")
                Button("Highlight this frame", systemImage: "highlighter") { model.addHighlight() }
                    .kitTooltip("Highlight this frame")
                Button("Copy this frame", systemImage: "doc.on.doc") { model.copyCurrentFrame() }
                    .kitTooltip("Copy this frame (⇧⌘C)")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(PeloraButtonStyle(size: .icon))
        }
    }

    @ViewBuilder private var zoomPanel: some View {
        if let zoom = model.document.zooms.first(where: { $0.id == model.selectedZoomID }) {
            PeloraSection(title: "Selected zoom") {
                let duration = model.document.take(id: zoom.takeID)?.duration ?? zoom.sourceEnd
                PeloraToggle(title: "Enabled", isOn: zoomEnabledBinding(zoom.id))
                if model.document.take(id: zoom.takeID)?.cursor.hasPointerTrack == true {
                    cameraModes(zoom.focus, automatic: false) { model.setZoomFocus($0, id: zoom.id) }
                } else {
                    Text("No pointer track. Set a fixed focus below.")
                        .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
                }
                slider("Magnification", value: zoomScaleBinding(zoom.id), range: 1.1...3, format: "%.2f×")
                slider("Start", value: zoomStartBinding(zoom.id), range: 0...max(zoom.sourceEnd - 0.1, 0.01), format: "%.2f s")
                slider("End", value: zoomEndBinding(zoom.id), range: (zoom.sourceStart + 0.1)...max(zoom.sourceStart + 0.11, duration), format: "%.2f s")
                if zoom.focus == .pinned || model.document.take(id: zoom.takeID)?.cursor.hasPointerTrack != true {
                    slider("Focus X", value: focusBinding(zoom.id, \.x), range: 0...100, format: "%.0f%%")
                    slider("Focus Y", value: focusBinding(zoom.id, \.y), range: 0...100, format: "%.0f%%")
                }
                HStack {
                    Button("Zoom list", systemImage: "list.bullet") { model.selectedZoomID = nil }
                        .buttonStyle(PeloraButtonStyle(size: .sm))
                        .kitTooltip("Show all zooms in this clip")
                    Spacer()
                    Button("Remove zoom", systemImage: "trash") {
                        model.checkpoint()
                        model.document.zooms.removeAll { $0.id == zoom.id }
                        model.selectedZoomID = nil
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
                    .kitTooltip("Remove this zoom")
                }
            }
        }
        if model.selectedZoomID == nil, let clip = model.selectedClip {
            let zooms = model.document.zooms.filter {
                $0.takeID == clip.takeID && $0.sourceStart < clip.sourceEnd && $0.sourceEnd > clip.sourceStart
            }.sorted { $0.sourceStart < $1.sourceStart }
            if !zooms.isEmpty {
                PeloraSection(title: "Zooms in this clip") {
                    if zooms.count > 3 {
                        Menu("Select a zoom (\(zooms.count))") {
                            ForEach(zooms) { zoom in
                                Button(String(format: "%.2f–%.2f s · %.2f×", zoom.sourceStart, zoom.sourceEnd, zoom.scale)) {
                                    model.previewZoom(zoom.id)
                                }
                            }
                        }
                    } else {
                        ForEach(zooms) { zoom in
                            Button { model.previewZoom(zoom.id) } label: {
                                HStack {
                                    Text(zoom.generated ? "Auto" : "Manual")
                                    Spacer()
                                    Text(String(format: "%.2f–%.2f s", zoom.sourceStart, zoom.sourceEnd))
                                    Image(systemName: "chevron.right")
                                }
                            }
                            .buttonStyle(PeloraButtonStyle(size: .sm))
                            .help("Preview and edit this zoom.")
                        }
                    }
                }
            }
        }
        if model.selectedZoomID != nil || model.copiedZoom != nil {
            PeloraSection(title: "Reuse zoom") {
                if let zoom = model.document.zooms.first(where: { $0.id == model.selectedZoomID }) {
                    Button("Copy zoom") { model.copyZoom(zoom) }
                        .buttonStyle(PeloraButtonStyle(size: .sm))
                    Button("Apply scale to all zooms") { model.applyZoomScaleToAll(zoom) }
                        .buttonStyle(PeloraButtonStyle(size: .sm))
                        .disabled(model.document.zooms.count < 2)
                }
                if model.copiedZoom != nil {
                    Button("Paste zoom at playhead") { model.pasteZoom() }
                        .buttonStyle(PeloraButtonStyle(size: .sm))
                        .disabled(!model.canAddZoom)
                }
            }
        }
        PeloraSection(title: "Motion") {
            PeloraToggle(title: "Instant transitions", isOn: Binding(
                get: { model.document.zoomSettings.instant || model.finish.instantZoom },
                set: { value in
                    model.document.zoomSettings.instant = value
                    finishBinding(\.instantZoom).wrappedValue = value
                }
            ))
            if !model.document.zoomSettings.instant && !model.finish.instantZoom {
                slider("Ease in and out", value: $model.document.zoomSettings.ease, range: 0.18...1, format: "%.2f s")
            }
        }
        PeloraSection(title: "Automatic zoom") {
            PeloraToggle(title: "Zoom on clicks and typing", isOn: Binding(
                get: { model.document.zoomSettings.enabled },
                set: { enabled in
                    model.document.zoomSettings.enabled = enabled
                    if enabled {
                        for id in model.document.takes.map(\.id) where !model.document.zooms.contains(where: { $0.takeID == id && $0.generated }) {
                            model.document.regenerateZooms(for: id)
                        }
                    }
                }
            ))
            if model.document.zoomSettings.enabled {
                cameraModes(model.document.zoomSettings.focus, automatic: true) { model.setAutomaticFocus($0) }
                slider("Magnification", value: Binding(
                    get: { model.document.zoomSettings.scale },
                    set: { value in
                        model.document.zoomSettings.scale = value
                        for i in model.document.zooms.indices where model.document.zooms[i].generated {
                            model.document.zooms[i].scale = value
                        }
                    }
                ), range: 1.1...3, format: "%.2f×")
                if let clip = model.selectedClip, let take = model.document.take(id: clip.takeID) {
                    if take.cursor.clicks.isEmpty && !take.cursor.keys.contains(where: \.isTyping) {
                        Text("No recorded clicks or typing. Use Add zoom to frame the action manually.")
                            .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Button("Rebuild automatic zooms") {
                            model.checkpoint()
                            model.document.regenerateZooms(for: take.id)
                            model.selectedZoomID = nil
                        }.buttonStyle(PeloraButtonStyle(size: .sm))
                            .help("Recalculate this take from clicks and typing. Keeps manual zooms.")
                    }
                }
            }
        }
        PeloraSection(title: "Magnifier") {
            PeloraToggle(title: "Focus glass", isOn: finishBinding(\.focusGlass))
            if model.finish.focusGlass {
                slider("Glass size", value: finishBinding(\.loupeSize), range: 0.14...0.5)
                slider("Glass strength", value: finishBinding(\.loupeStrength), range: 1.3...4)
            }
        }
    }

    private func focusBinding(_ id: UUID, _ axis: WritableKeyPath<Vec2, Double>) -> Binding<Double> {
        Binding(get: {
            (model.document.zooms.first { $0.id == id }?.pinnedPoint[keyPath: axis] ?? 0.5) * 100
        }, set: { value in
            guard let i = model.document.zooms.firstIndex(where: { $0.id == id }) else { return }
            model.document.zooms[i].focus = .pinned
            model.document.zooms[i].pinnedPoint[keyPath: axis] = value / 100
            model.document.zooms[i].generated = false
            model.previewZoom(id)
        })
    }

    @ViewBuilder private var audioPanel: some View {
        PeloraSection(title: "Selected clip") {
            if let clip = model.selectedClip {
                if let take = model.document.take(id: clip.takeID) {
                    let hasMic = take.microphoneFile != nil
                    Label(hasMic ? "Microphone track recorded" : "No separate microphone track. Turn on Microphone before recording your voice.",
                          systemImage: hasMic ? "mic.fill" : "mic.slash")
                        .font(PeloraTheme.label).foregroundStyle(hasMic ? PeloraTheme.lagoon : PeloraTheme.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
                slider("Clip volume", value: volumeBinding(clip), range: 0...1)
            }
        }
        PeloraSection(title: "Film mix") {
            mixLevel("Microphone", \.microphoneVolume)
                .disabled(!model.document.takes.contains { $0.microphoneFile != nil })
            mixLevel("Mac and video audio", \.videoVolume)
            PeloraToggle(title: "Clean the voice", isOn: finishBinding(\.cleanVoice))
                .disabled(!model.document.takes.contains { $0.microphoneFile != nil })
            PeloraToggle(title: "Click sounds", isOn: finishBinding(\.clickSounds))
            Button("Extract raw tracks") { model.extractRawTracks() }
                .buttonStyle(PeloraButtonStyle(size: .sm))
        }
        PeloraSection(title: "Music") {
            HStack(spacing: 8) {
                Button(model.finish.musicFile == nil ? "Add music…" : "Replace music…") { model.chooseMusic() }
                if model.finish.musicFile != nil {
                    Button("Remove music", systemImage: "trash") { model.removeMusic() }
                        .labelStyle(.iconOnly)
                        .frame(width: 40)
                        .kitTooltip("Remove music and keep the original audio")
                }
            }
            .buttonStyle(PeloraButtonStyle(size: .sm))
            if model.finish.musicFile != nil {
                slider("Music", value: finishBinding(\.musicVolume), range: 0...0.6)
            }
        }
    }

    private func mixLevel(_ title: String, _ keyPath: WritableKeyPath<FilmFinish, Double>) -> some View {
        let gain = finishBinding(keyPath)
        return slider(title, value: Binding(
            get: { gain.wrappedValue * 100 },
            set: { gain.wrappedValue = $0.rounded() / 100 }
        ), range: 0...100, format: "%.0f%%")
        .help("Applies across the film. Set to zero to mute this source. Press Play to hear the mix.")
    }

    @ViewBuilder private var captionsPanel: some View {
        PeloraSection(title: "Captions") {
            Picker("Language", selection: $model.captionLocaleID) {
                Text("Mac default").tag("")
                ForEach(SpeechCaptioner.languages, id: \.id) { item in
                    Text(item.name).tag(item.id)
                }
            }
            .font(PeloraTheme.label)
            .disabled(model.isTranscribing)
            .kitTooltip("Transcription runs on this Mac. Local support varies by language.")
            Button(model.isTranscribing ? "Transcribing…" : "Generate captions") {
                Task { await model.generateCaptions() }
            }
            .buttonStyle(PeloraButtonStyle(size: .sm))
            .disabled(model.isTranscribing)
            PeloraToggle(title: "Show captions", isOn: $model.document.style.showCaptions)
            slider("Caption size", value: finishBinding(\.captionScale), range: 0.7...1.6)
            PeloraToggle(title: "Captions at the top", isOn: finishBinding(\.captionAtTop))
            HStack(spacing: 8) {
                PeloraField(placeholder: "#F5F0E6", text: $model.captionHex, label: "Caption color")
                    .onChange(of: model.finish.captionColor, initial: true) { _, color in model.captionHex = HexColor.string(color) }
                Button("Apply caption color", systemImage: "checkmark") { model.applyCaptionHex() }
                    .labelStyle(.iconOnly).buttonStyle(PeloraButtonStyle(size: .icon))
                    .kitTooltip("Apply this caption color")
            }
            Button("Save captions…") { model.exportCaptions() }
                .buttonStyle(PeloraButtonStyle(size: .sm))
                .disabled(model.document.captions.isEmpty)
                .help("Generate captions first, then save them as a subtitle file.")
        }
        if !model.document.captions.isEmpty {
            PeloraSection(title: "Transcript") {
                ForEach(model.document.captions) { cue in
                    HStack(spacing: 8) {
                        PeloraField(placeholder: "Caption", text: captionBinding(cue.id), label: "Caption")
                        Button("Cut caption and video", systemImage: "scissors") { model.deleteCaptionAndCut(cue) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
                            .kitTooltip("Cut this caption and its video from the timeline")
                    }
                }
            }
        }
        PeloraSection(title: "Keyboard shortcuts") {
            PeloraToggle(title: "Show shortcuts", isOn: $model.document.style.showShortcuts)
            slider("Shortcut size", value: finishBinding(\.shortcutScale), range: 0.7...1.8)
            PeloraToggle(title: "Shortcut keys as caps", isOn: finishBinding(\.shortcutKeycaps))
            PeloraToggle(title: "Shortcuts at the top", isOn: finishBinding(\.shortcutAtTop))
            let shortcutLabels = Array(Set(model.document.takes.flatMap { $0.cursor.keys.compactMap(\.label) })).sorted()
            ForEach(shortcutLabels, id: \.self) { label in
                let hidden = model.finish.hiddenShortcuts.contains(label)
                Button((hidden ? "Show " : "Hide ") + label) { model.toggleShortcut(label) }
                    .buttonStyle(PeloraButtonStyle(kind: .quiet))
            }
        }
    }

    @ViewBuilder private var privacyPanel: some View {
        PeloraSection(title: "Sensitive text") {
            PeloraToggle(title: "Hide sensitive text", isOn: finishBinding(\.hideSensitive))
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Custom phrases").font(PeloraTheme.section)
                    Spacer()
                    Button("Clear") { model.privacyPhraseText = "" }
                        .buttonStyle(.link)
                        .font(PeloraTheme.label)
                        .disabled(model.privacyPhraseText.isEmpty || model.isScanningText)
                        .kitTooltip("Clear phrases and keep existing covers")
                }
                TextEditor(text: $model.privacyPhraseText)
                    .font(PeloraTheme.body)
                    .autocorrectionDisabled()
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 56)
                    .background(.white, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PeloraTheme.line))
                    .disabled(model.isScanningText)
                    .accessibilityLabel("Custom phrases, one per line")
                Text("One per line. Phrases stay in this session. Only covers are saved.")
                    .font(PeloraTheme.label)
                    .foregroundStyle(PeloraTheme.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let progress = model.textScanProgress {
                HStack(spacing: 8) {
                    ProgressView(value: progress)
                        .accessibilityLabel("Scanning for sensitive text")
                    Button("Cancel") { model.cancelTextScan() }
                        .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .sm))
                }
            } else {
                HStack(spacing: 8) {
                    Button("Scan clip") { model.hideSensitiveOnTake() }
                        .kitTooltip("Cover sensitive text and custom phrases across this clip")
                    Button("Scan frame") { model.scanCurrentFrameForSecrets() }
                        .kitTooltip("Cover matches near the playhead")
                }
                .buttonStyle(PeloraButtonStyle(size: .sm))
                .disabled(model.busy || model.selectedClip == nil)
            }
            Text("Scans can miss details. Review the full video before sharing.")
                .font(PeloraTheme.label)
                .foregroundStyle(PeloraTheme.clayInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        PeloraSection(title: "Faces") {
            PeloraToggle(title: "Blur faces on this take", isOn: faceBlurBinding)
                .environment(\.beforeInspectorEdit, {})
                .disabled(model.isScanningFaces || model.selectedClip == nil || model.busy)
            if let progress = model.faceScanProgress {
                HStack(spacing: 8) {
                    ProgressView(value: progress).accessibilityLabel("Scanning faces")
                    Button("Cancel") { model.cancelFaceScan() }
                        .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .sm))
                }
            } else {
                Button("Find faces on this take") { model.coverFacesOnTake() }
                    .buttonStyle(PeloraButtonStyle(size: .sm))
                    .disabled(model.selectedClip == nil || model.busy)
            }
        }
        PeloraSection(title: "Manual covers") {
            Button("Add a manual cover") { model.addManualMask() }
                .buttonStyle(PeloraButtonStyle(size: .sm))
                .disabled(model.selectedClip == nil || model.busy)
            if let mask = model.document.masks.last(where: { $0.label == "manual" && $0.takeID == model.selectedClip?.takeID }) {
                slider("Cover left", value: maskBinding(mask.id, \.x), range: 0...0.9)
                slider("Cover top", value: maskBinding(mask.id, \.y), range: 0...0.9)
                slider("Cover width", value: maskBinding(mask.id, \.width), range: 0.04...0.8)
                slider("Cover height", value: maskBinding(mask.id, \.height), range: 0.03...0.6)
                slider("Cover starts", value: maskTimeBinding(mask.id, start: true), range: 0...max((model.selectedClip.flatMap { model.document.take(id: $0.takeID)?.duration } ?? 1) - 0.1, 0.1))
                slider("Cover ends", value: maskTimeBinding(mask.id, start: false), range: 0.1...max(model.selectedClip.flatMap { model.document.take(id: $0.takeID)?.duration } ?? 1, 0.2))
            }
        }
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
                    model.stopPlayback()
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
                    model.document.zooms[index].sourceStart = max(0, min(value, model.document.zooms[index].sourceEnd - 0.1))
                    model.document.zooms[index].generated = false
                    model.previewZoom(id)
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
                    model.previewZoom(id)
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
                    model.previewZoom(id)
                }
            }
        )
    }

    private func cameraModes(_ selection: ZoomFocus, automatic: Bool, choose: @escaping (ZoomFocus) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                ForEach(ZoomFocus.allCases, id: \.self) { mode in
                    let active = selection == mode
                    Button { choose(mode) } label: {
                        VStack(spacing: 4) {
                            Image(systemName: mode.symbol).font(.system(size: 14)).frame(height: 16)
                            Text(mode.title).font(.system(size: 11, weight: .medium)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .foregroundStyle(active ? Color.white : PeloraTheme.ink)
                        .background(active ? PeloraTheme.lagoon : PeloraTheme.paper, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .kitTooltip(mode.hint(automatic: automatic))
                    .accessibilityLabel(mode.title + (automatic ? " for automatic zooms" : " for this zoom"))
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            Text(selection.hint(automatic: automatic))
                .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func finishBinding<Value>(_ keyPath: WritableKeyPath<FilmFinish, Value>) -> Binding<Value> {
        Binding(
            get: { model.finish[keyPath: keyPath] },
            set: { value in
                if model.inspector == .audio { model.stopPlayback() }
                var finish = model.finish
                finish[keyPath: keyPath] = value
                model.finish = finish
            }
        )
    }

    private func cropBinding(_ keyPath: WritableKeyPath<Rect2, Double>) -> Binding<Double> {
        Binding(
            get: { CropMath.clamped(model.finish.crop)[keyPath: keyPath] },
            set: { value in
                var finish = model.finish
                finish.crop = CropMath.adjusting(finish.crop, keyPath, to: value)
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
                model.document.setLayoutBoundary(id, keyPath, to: value)
                guard let layout = model.document.layouts.first(where: { $0.id == id }) else { return }
                if model.playhead < layout.outputStart || model.playhead >= layout.outputEnd {
                    model.seek(to: (layout.outputStart + layout.outputEnd) / 2)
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
                    model.document.zooms[index].generated = false
                    model.previewZoom(id)
                }
            }
        )
    }
}

private extension ZoomFocus {
    var title: String {
        switch self {
        case .endpoints: "Start & end"
        case .followCursor: "Follow"
        case .pinned: "Fixed"
        }
    }

    var symbol: String {
        switch self {
        case .endpoints: "arrow.right.to.line"
        case .followCursor: "cursorarrow.motionlines"
        case .pinned: "scope"
        }
    }

    func hint(automatic: Bool) -> String {
        switch self {
        case .endpoints: "Glide between clicks. With no clicks, use the pointer’s start and end."
        case .followCursor: "Follow the pointer smoothly. Small movements leave the camera still."
        case .pinned: automatic ? "Hold each zoom on its first action." : "Stay on one point. Adjust Focus X and Y to frame the action."
        }
    }
}
