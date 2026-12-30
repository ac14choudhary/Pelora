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

    public func webcamLayout(atOutputTime time: Double) -> WebcamLayout {
        if let layout = layouts.first(where: { time >= $0.outputStart && time <= $0.outputEnd }) {
            return layout.webcam
        }
        return style.webcam
    }

    public func cameraStage(atOutputTime time: Double) -> CameraStage {
        if let layout = layouts.first(where: { time >= $0.outputStart && time <= $0.outputEnd }),
           let stage = layout.stage {
            return stage
        }
        return resolvedFinish.cameraStage
    }

    public func splitAxis(atOutputTime time: Double) -> SplitAxis {
        if let layout = layouts.first(where: { time >= $0.outputStart && time <= $0.outputEnd }),
           let axis = layout.splitAxis {
            return axis
        }
        return resolvedFinish.splitAxis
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
        return try ProjectDocument.decode(data)
    }
}
