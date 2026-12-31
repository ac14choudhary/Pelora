import Foundation

public struct ProjectDocument: Equatable, Sendable, Codable {
    public var version: Int
    public var name: String
    public var takes: [Take]
    public var timeline: Timeline
    public var style: StageStyle
    public var cursorStyle: CursorStyle
    public var zoomSettings: ZoomSettings
    public var zooms: [ZoomSegment]
    public var masks: [MaskRegion]
    public var captions: [CaptionCue]
    public var layouts: [LayoutSegment]
    public var export: ExportSpec
    public var finish: FilmFinish?

    public init(
        version: Int = 1,
        name: String = "Untitled film",
        takes: [Take] = [],
        timeline: Timeline = Timeline(),
        style: StageStyle = StageStyle(),
        cursorStyle: CursorStyle = CursorStyle(),
        zoomSettings: ZoomSettings = ZoomSettings(),
        zooms: [ZoomSegment] = [],
        masks: [MaskRegion] = [],
        captions: [CaptionCue] = [],
        layouts: [LayoutSegment] = [],
        export: ExportSpec = ExportSpec(),
        finish: FilmFinish? = nil
    ) {
        self.version = version
        self.name = name
        self.takes = takes
        self.timeline = timeline
        self.style = style
        self.cursorStyle = cursorStyle
        self.zoomSettings = zoomSettings
        self.zooms = zooms
        self.masks = masks
        self.captions = captions
        self.layouts = layouts
        self.export = export
        self.finish = finish
    }

    public var resolvedFinish: FilmFinish {
        finish ?? .standard
    }

    public func take(id: UUID) -> Take? {
        takes.first { $0.id == id }
    }

    /// Restore the previous appearance at launch without inheriting the other film's dimensions.
    /// Explicitly choosing a saved look in the editor still applies its full settings.
    public mutating func applyLastLook(_ preset: LookPreset, legacy: Bool = false) {
        guard takes.isEmpty else { return }
        let aspect = style.aspect
        let longEdge = export.longEdge
        style = preset.style
        style.aspect = aspect
        style.webcam.visible = true
        // Local images belong to their project. Retire the old low-margin Linen setup too.
        if style.background.kind == .image ||
            (legacy && style.background.kind == .generated && style.background.generatedID == "linen" && style.padding <= 0.08) {
            style.background = BackgroundStyle()
            style.padding = StageStyle().padding
        }
        cursorStyle = preset.cursorStyle
        finish = preset.finish.preservingProjectState(from: resolvedFinish)
        export = preset.export
        export.longEdge = longEdge
    }

    /// Camera capture is an explicit choice for this take. A previous film's
    /// hidden webcam or the floating monitor's visibility must not override it.
    public mutating func appendRecording(_ take: Take) {
        var recorded = take
        if recorded.cameraFile != nil { recorded.cameraVisible = true }
        appendTake(recorded)
    }

    /// Adds a finished take, appends it to the film, and plans zooms from its clicks and typing.
    public mutating func appendTake(_ take: Take) {
        takes.append(take)
        timeline.appendTake(take)
        let planned = ZoomEngine.generate(takeID: take.id, track: take.cursor, settings: zoomSettings, duration: take.duration)
        zooms.append(contentsOf: planned)
    }

    public mutating func regenerateZooms(for takeID: UUID) {
        guard let take = take(id: takeID) else { return }
        zooms.removeAll { $0.takeID == takeID && $0.generated }
        zooms.append(contentsOf: ZoomEngine.generate(takeID: takeID, track: take.cursor, settings: zoomSettings, duration: take.duration))
    }

    /// The most recently placed layout is also the topmost timeline block.
    public func layout(atOutputTime time: Double) -> LayoutSegment? {
        layouts.last { time >= $0.outputStart && time < $0.outputEnd }
    }

    public mutating func setLayoutBoundary(_ id: UUID, _ field: WritableKeyPath<LayoutSegment, Double>, to time: Double) {
        let duration = timeline.outputDuration
        guard duration > 0, let i = layouts.firstIndex(where: { $0.id == id }) else { return }
        var layout = layouts[i]
        let minimum = min(0.05, duration)
        if field == \.outputStart {
            layout.outputEnd = MathSupport.clamp(layout.outputEnd, minimum, duration)
            layout.outputStart = MathSupport.clamp(time, 0, layout.outputEnd - minimum)
        } else {
            layout.outputStart = MathSupport.clamp(layout.outputStart, 0, duration - minimum)
            layout.outputEnd = MathSupport.clamp(time, layout.outputStart + minimum, duration)
        }
        layouts[i] = layout
    }

    public func webcamLayout(atOutputTime time: Double) -> WebcamLayout {
        layout(atOutputTime: time)?.webcam ?? style.webcam
    }

    public func showsCamera(for take: Take, atOutputTime time: Double) -> Bool {
        guard take.cameraFile != nil else { return false }
        if let visible = take.cameraVisible { return visible }
        // Legacy split and full layouts always showed the camera.
        return cameraStage(atOutputTime: time) != .overlay || webcamLayout(atOutputTime: time).visible
    }

    public func cameraStage(atOutputTime time: Double) -> CameraStage {
        layout(atOutputTime: time)?.stage ?? resolvedFinish.cameraStage
    }

    public func splitAxis(atOutputTime time: Double) -> SplitAxis {
        layout(atOutputTime: time)?.splitAxis ?? resolvedFinish.splitAxis
    }

    public static func encode(_ document: ProjectDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document)
    }

    public static func decode(_ data: Data) throws -> ProjectDocument {
        try JSONDecoder().decode(ProjectDocument.self, from: data)
    }
}

public enum ProjectPackage {
    public static let manifestName = "manifest.json"

    public static func write(_ document: ProjectDocument, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try ProjectDocument.encode(document)
        try data.write(to: directory.appendingPathComponent(manifestName), options: .atomic)
    }

    public static func read(from directory: URL) throws -> ProjectDocument {
        let data = try Data(contentsOf: directory.appendingPathComponent(manifestName))
        let film = try ProjectDocument.decode(data)
        try validate(film, in: directory)
        return film
    }
}

extension FilmFinish {
    /// Looks change visual settings. They do not bring along project media,
    /// timeline edits or privacy decisions from the source film.
    public func preservingProjectState(from film: FilmFinish) -> FilmFinish {
        var value = self
        value.annotations = film.annotations
        value.flags = film.flags
        value.playhead = film.playhead
        value.smoothClips = film.smoothClips
        value.faceBlurTakes = film.faceBlurTakes
        value.hideSensitive = film.hideSensitive
        value.musicFile = film.musicFile
        value.microphoneVolume = film.microphoneVolume
        value.videoVolume = film.videoVolume
        value.hiddenShortcuts = film.hiddenShortcuts
        return value
    }
}
