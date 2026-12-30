import Foundation

public enum PointerButton: String, Codable, Sendable, CaseIterable {
    case left
    case right
    case middle
}

public struct CursorSample: Equatable, Sendable, Codable {
    /// Seconds from the start of the take.
    public var time: Double
    /// Position in capture space, normalized to 0...1.
    public var position: Vec2
    public var leftDown: Bool
    public var rightDown: Bool
    /// System cursor shown while recording, when Pelora could read it.
    public var kind: CursorKind?
    /// Missing in older projects. Outside points must not stick to the nearest edge.
    public var outsideCapture: Bool?

    public init(time: Double, position: Vec2, leftDown: Bool = false, rightDown: Bool = false, kind: CursorKind? = nil, outsideCapture: Bool? = nil) {
        self.time = time
        self.position = position
        self.leftDown = leftDown
        self.rightDown = rightDown
        self.kind = kind
        self.outsideCapture = outsideCapture
    }

    public var isDragging: Bool { leftDown || rightDown }
}

public struct ClickEvent: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var time: Double
    public var position: Vec2
    public var button: PointerButton
    public var isDown: Bool

    public init(
        id: UUID = UUID(),
        time: Double,
        position: Vec2,
        button: PointerButton,
        isDown: Bool
    ) {
        self.id = id
        self.time = time
        self.position = position
        self.button = button
        self.isDown = isDown
    }
}

public struct KeyEvent: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var time: Double
    /// Shortcut label such as "⌘⇧S". Ordinary typing is stored without characters.
    public var label: String?
    public var isShortcut: Bool
    public var isTyping: Bool

    public init(
        id: UUID = UUID(),
        time: Double,
        label: String? = nil,
        isShortcut: Bool,
        isTyping: Bool
    ) {
        self.id = id
        self.time = time
        self.label = label
        self.isShortcut = isShortcut
        self.isTyping = isTyping
    }
}

public struct CursorTrack: Equatable, Sendable, Codable {
    public var samples: [CursorSample]
    public var clicks: [ClickEvent]
    public var keys: [KeyEvent]

    public init(samples: [CursorSample] = [], clicks: [ClickEvent] = [], keys: [KeyEvent] = []) {
        self.samples = samples.sorted { $0.time < $1.time }
        self.clicks = clicks.sorted { $0.time < $1.time }
        self.keys = keys.sorted { $0.time < $1.time }
    }

    /// Old recordings with a failed event tap only contain the startup sample.
    public var hasPointerTrack: Bool {
        samples.count > 1 || (!samples.isEmpty && !clicks.isEmpty)
    }

    public var duration: Double {
        max(samples.last?.time ?? 0, clicks.last?.time ?? 0, keys.last?.time ?? 0)
    }

    public func sample(at time: Double) -> CursorSample {
        guard let first = samples.first else {
            return CursorSample(time: time, position: Vec2(x: 0.5, y: 0.5))
        }
        if time <= first.time { return first }
        guard let last = samples.last else { return first }
        if time >= last.time { return last }

        var low = 0
        var high = samples.count - 1
        while low + 1 < high {
            let mid = (low + high) / 2
            if samples[mid].time <= time {
                low = mid
            } else {
                high = mid
            }
        }
        let a = samples[low]
        let b = samples[high]
        let span = max(b.time - a.time, 0.000_001)
        let t = MathSupport.clamp((time - a.time) / span, 0, 1)
        return CursorSample(
            time: time,
            position: Vec2.lerp(a.position, b.position, t),
            leftDown: t < 0.5 ? a.leftDown : b.leftDown,
            rightDown: t < 0.5 ? a.rightDown : b.rightDown,
            kind: t < 0.5 ? a.kind : b.kind,
            outsideCapture: t < 0.5 ? a.outsideCapture : b.outsideCapture
        )
    }

    public func clicks(in range: ClosedRange<Double>) -> [ClickEvent] {
        clicks.filter { range.contains($0.time) && $0.isDown }
    }
}
