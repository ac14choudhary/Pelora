import Foundation

public enum CursorKind: String, Codable, Sendable, CaseIterable {
    case arrow
    case ibeam
    case pointingHand
    case crosshair
    case openHand
    case closedHand
}

public enum CursorFill: String, Codable, Sendable, CaseIterable, Identifiable {
    case filled
    case outlined

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .filled: return "Filled"
        case .outlined: return "Outlined"
        }
    }
}

public enum SmoothingPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case raw
    case calm
    case glide
    case silk

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .raw: return "Raw"
        case .calm: return "Calm"
        case .glide: return "Glide"
        case .silk: return "Silk"
        }
    }

    public var amount: Double {
        switch self {
        case .raw: return 0
        case .calm: return 0.35
        case .glide: return 0.62
        case .silk: return 0.88
        }
    }
}

/// Vector commands in a unit square. Y grows downward, matching the recorded pointer.
public enum CursorPathOp: Equatable, Sendable {
    case move(Vec2)
    case line(Vec2)
    case quad(Vec2, Vec2)
    case close
}

/// Original pointer drawings in a unit square. The hotspot is the point that sits on the recorded coordinate.
public enum CursorArt {
    public static func path(for glyph: CursorGlyph) -> [CursorPathOp] {
        switch glyph {
        case .arrow, .outlineArrow, .filledArrow:
            return classicArrow
        case .roundedArrow:
            return roundedArrow
        case .pointer:
            return pointingHand
        case .dart:
            return dart
        case .pen:
            return pen
        case .textBeam:
            return path(for: CursorKind.ibeam)
        case .crosshair:
            return path(for: CursorKind.crosshair)
        case .precision:
            return precision
        case .ring, .dot, .touch:
            return []
        }
    }

    public static func path(for kind: CursorKind) -> [CursorPathOp] {
        switch kind {
        case .arrow:
            return classicArrow
        case .ibeam:
            return polygon([
                Vec2(x: 0.28, y: 0.00), Vec2(x: 0.72, y: 0.00), Vec2(x: 0.72, y: 0.10),
                Vec2(x: 0.56, y: 0.10), Vec2(x: 0.56, y: 0.90), Vec2(x: 0.72, y: 0.90),
                Vec2(x: 0.72, y: 1.00), Vec2(x: 0.28, y: 1.00), Vec2(x: 0.28, y: 0.90),
                Vec2(x: 0.44, y: 0.90), Vec2(x: 0.44, y: 0.10), Vec2(x: 0.28, y: 0.10)
            ])
        case .pointingHand:
            return pointingHand
        case .crosshair:
            return polygon([
                Vec2(x: 0.46, y: 0.00), Vec2(x: 0.54, y: 0.00), Vec2(x: 0.54, y: 0.42),
                Vec2(x: 1.00, y: 0.42), Vec2(x: 1.00, y: 0.58), Vec2(x: 0.54, y: 0.58),
                Vec2(x: 0.54, y: 1.00), Vec2(x: 0.46, y: 1.00), Vec2(x: 0.46, y: 0.58),
                Vec2(x: 0.00, y: 0.58), Vec2(x: 0.00, y: 0.42), Vec2(x: 0.46, y: 0.42)
            ])
        case .openHand:
            return openHand
        case .closedHand:
            return closedHand
        }
    }

    public static func outline(for glyph: CursorGlyph) -> [Vec2] {
        sampled(path(for: glyph))
    }

    public static func outline(for kind: CursorKind) -> [Vec2] {
        sampled(path(for: kind))
    }

    public static func hotspot(for glyph: CursorGlyph) -> Vec2 {
        switch glyph {
        case .arrow, .roundedArrow, .outlineArrow, .filledArrow, .dart:
            return Vec2(x: 0, y: 0)
        case .pen:
            return Vec2(x: 0, y: 1)
        case .pointer:
            return Vec2(x: 0.42, y: 0.02)
        case .ring, .dot, .touch, .crosshair, .precision, .textBeam:
            return Vec2(x: 0.5, y: 0.5)
        }
    }

    public static func hotspot(for kind: CursorKind) -> Vec2 {
        switch kind {
        case .arrow:
            return Vec2(x: 0, y: 0)
        case .pointingHand:
            return Vec2(x: 0.42, y: 0.02)
        case .ibeam, .crosshair, .openHand, .closedHand:
            return Vec2(x: 0.5, y: 0.5)
        }
    }

    public static func usesCurves(_ glyph: CursorGlyph) -> Bool {
        path(for: glyph).contains { op in
            if case .quad = op { return true }
            return false
        }
    }

    private static let dart = polygon([
        Vec2(x: 0, y: 0), Vec2(x: 0.36, y: 1),
        Vec2(x: 0.52, y: 0.52), Vec2(x: 1, y: 0.36)
    ])

    private static let pen: [CursorPathOp] = [
        .move(Vec2(x: 0, y: 1)), .line(Vec2(x: 0.10, y: 0.64)),
        .line(Vec2(x: 0.70, y: 0.04)), .quad(Vec2(x: 0.76, y: 0), Vec2(x: 0.82, y: 0.06)),
        .line(Vec2(x: 0.94, y: 0.18)), .quad(Vec2(x: 1, y: 0.24), Vec2(x: 0.96, y: 0.30)),
        .line(Vec2(x: 0.36, y: 0.90)), .close,
        .move(Vec2(x: 0.10, y: 0.64)), .line(Vec2(x: 0.36, y: 0.90)),
        .move(Vec2(x: 0.58, y: 0.16)), .line(Vec2(x: 0.84, y: 0.42))
    ]

    // Leave gaps between the four sights and the central target so small
    // controls stay legible even with the largest pointer size.
    private static let precision: [CursorPathOp] = {
        func bar(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [CursorPathOp] {
            polygon([Vec2(x: x, y: y), Vec2(x: x + w, y: y),
                     Vec2(x: x + w, y: y + h), Vec2(x: x, y: y + h)])
        }
        return bar(0.44, 0, 0.12, 0.29) + bar(0.44, 0.71, 0.12, 0.29)
            + bar(0, 0.44, 0.29, 0.12) + bar(0.71, 0.44, 0.29, 0.12)
            + bar(0.42, 0.42, 0.16, 0.16)
    }()

    private static let classicArrow: [CursorPathOp] = polygon([
        Vec2(x: 0.00, y: 0.00),
        Vec2(x: 0.00, y: 0.92),
        Vec2(x: 0.27, y: 0.70),
        Vec2(x: 0.46, y: 1.00),
        Vec2(x: 0.62, y: 0.92),
        Vec2(x: 0.42, y: 0.62),
        Vec2(x: 0.74, y: 0.62)
    ])

    private static let roundedArrow: [CursorPathOp] = [
        .move(Vec2(x: 0.02, y: 0.02)),
        .line(Vec2(x: 0.02, y: 0.78)),
        .quad(Vec2(x: 0.02, y: 0.90), Vec2(x: 0.12, y: 0.84)),
        .line(Vec2(x: 0.26, y: 0.70)),
        .line(Vec2(x: 0.40, y: 0.92)),
        .quad(Vec2(x: 0.46, y: 1.00), Vec2(x: 0.54, y: 0.94)),
        .line(Vec2(x: 0.60, y: 0.86)),
        .quad(Vec2(x: 0.64, y: 0.80), Vec2(x: 0.56, y: 0.74)),
        .line(Vec2(x: 0.42, y: 0.58)),
        .line(Vec2(x: 0.66, y: 0.56)),
        .quad(Vec2(x: 0.76, y: 0.54), Vec2(x: 0.70, y: 0.46)),
        .line(Vec2(x: 0.10, y: 0.08)),
        .quad(Vec2(x: 0.04, y: 0.02), Vec2(x: 0.02, y: 0.02)),
        .close
    ]

    private static let pointingHand: [CursorPathOp] = [
        .move(Vec2(x: 0.42, y: 0.02)),
        .quad(Vec2(x: 0.34, y: 0.02), Vec2(x: 0.34, y: 0.14)),
        .line(Vec2(x: 0.34, y: 0.46)),
        .line(Vec2(x: 0.48, y: 0.46)),
        .line(Vec2(x: 0.48, y: 0.30)),
        .quad(Vec2(x: 0.48, y: 0.22), Vec2(x: 0.56, y: 0.24)),
        .line(Vec2(x: 0.56, y: 0.48)),
        .line(Vec2(x: 0.66, y: 0.48)),
        .line(Vec2(x: 0.66, y: 0.34)),
        .quad(Vec2(x: 0.66, y: 0.26), Vec2(x: 0.74, y: 0.30)),
        .line(Vec2(x: 0.74, y: 0.52)),
        .line(Vec2(x: 0.84, y: 0.54)),
        .line(Vec2(x: 0.84, y: 0.42)),
        .quad(Vec2(x: 0.90, y: 0.38), Vec2(x: 0.92, y: 0.48)),
        .line(Vec2(x: 0.88, y: 0.78)),
        .quad(Vec2(x: 0.84, y: 0.96), Vec2(x: 0.60, y: 0.98)),
        .line(Vec2(x: 0.40, y: 0.98)),
        .quad(Vec2(x: 0.22, y: 0.96), Vec2(x: 0.20, y: 0.76)),
        .line(Vec2(x: 0.20, y: 0.58)),
        .quad(Vec2(x: 0.12, y: 0.50), Vec2(x: 0.22, y: 0.46)),
        .line(Vec2(x: 0.34, y: 0.54)),
        .line(Vec2(x: 0.34, y: 0.14)),
        .quad(Vec2(x: 0.34, y: 0.02), Vec2(x: 0.42, y: 0.02)),
        .close
    ]

    private static let openHand: [CursorPathOp] = [
        .move(Vec2(x: 0.22, y: 0.18)),
        .quad(Vec2(x: 0.22, y: 0.08), Vec2(x: 0.30, y: 0.10)),
        .line(Vec2(x: 0.32, y: 0.40)),
        .line(Vec2(x: 0.38, y: 0.40)),
        .line(Vec2(x: 0.38, y: 0.08)),
        .quad(Vec2(x: 0.38, y: 0.00), Vec2(x: 0.46, y: 0.02)),
        .line(Vec2(x: 0.48, y: 0.40)),
        .line(Vec2(x: 0.54, y: 0.40)),
        .line(Vec2(x: 0.56, y: 0.10)),
        .quad(Vec2(x: 0.58, y: 0.02), Vec2(x: 0.66, y: 0.08)),
        .line(Vec2(x: 0.64, y: 0.42)),
        .line(Vec2(x: 0.70, y: 0.44)),
        .line(Vec2(x: 0.76, y: 0.22)),
        .quad(Vec2(x: 0.82, y: 0.16), Vec2(x: 0.86, y: 0.26)),
        .line(Vec2(x: 0.78, y: 0.62)),
        .quad(Vec2(x: 0.86, y: 0.78), Vec2(x: 0.74, y: 0.92)),
        .line(Vec2(x: 0.40, y: 0.96)),
        .quad(Vec2(x: 0.18, y: 0.92), Vec2(x: 0.16, y: 0.70)),
        .line(Vec2(x: 0.18, y: 0.42)),
        .quad(Vec2(x: 0.12, y: 0.28), Vec2(x: 0.22, y: 0.18)),
        .close
    ]

    private static let closedHand: [CursorPathOp] = [
        .move(Vec2(x: 0.24, y: 0.36)),
        .quad(Vec2(x: 0.18, y: 0.28), Vec2(x: 0.28, y: 0.26)),
        .line(Vec2(x: 0.36, y: 0.40)),
        .line(Vec2(x: 0.36, y: 0.22)),
        .quad(Vec2(x: 0.36, y: 0.12), Vec2(x: 0.46, y: 0.14)),
        .line(Vec2(x: 0.48, y: 0.40)),
        .line(Vec2(x: 0.54, y: 0.40)),
        .line(Vec2(x: 0.56, y: 0.18)),
        .quad(Vec2(x: 0.58, y: 0.10), Vec2(x: 0.66, y: 0.16)),
        .line(Vec2(x: 0.64, y: 0.42)),
        .line(Vec2(x: 0.72, y: 0.44)),
        .line(Vec2(x: 0.78, y: 0.30)),
        .quad(Vec2(x: 0.86, y: 0.26), Vec2(x: 0.86, y: 0.38)),
        .line(Vec2(x: 0.80, y: 0.70)),
        .quad(Vec2(x: 0.78, y: 0.94), Vec2(x: 0.52, y: 0.96)),
        .line(Vec2(x: 0.34, y: 0.94)),
        .quad(Vec2(x: 0.16, y: 0.90), Vec2(x: 0.18, y: 0.68)),
        .line(Vec2(x: 0.22, y: 0.48)),
        .close
    ]

    private static func polygon(_ points: [Vec2]) -> [CursorPathOp] {
        guard let first = points.first else { return [] }
        var ops: [CursorPathOp] = [.move(first)]
        for point in points.dropFirst() {
            ops.append(.line(point))
        }
        ops.append(.close)
        return ops
    }

    private static func sampled(_ ops: [CursorPathOp]) -> [Vec2] {
        var points: [Vec2] = []
        var current = Vec2(x: 0, y: 0)
        var start = current
        for op in ops {
            switch op {
            case .move(let point):
                current = point
                start = point
                points.append(point)
            case .line(let point):
                current = point
                points.append(point)
            case .quad(let control, let end):
                for step in 1...6 {
                    let t = Double(step) / 6
                    let u = 1 - t
                    points.append(Vec2(
                        x: u * u * current.x + 2 * u * t * control.x + t * t * end.x,
                        y: u * u * current.y + 2 * u * t * control.y + t * t * end.y
                    ))
                }
                current = end
            case .close:
                current = start
            }
        }
        return points
    }
}
