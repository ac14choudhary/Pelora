import Foundation

public struct GeneratedWallpaper: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var base: RGBAColor
    public var accent: RGBAColor
    public var warmth: Double
    public var highlight: RGBAColor?

    public init(id: String, name: String, base: RGBAColor, accent: RGBAColor, warmth: Double, highlight: RGBAColor? = nil) {
        self.id = id
        self.name = name
        self.base = base
        self.accent = accent
        self.warmth = warmth
        self.highlight = highlight
    }
}

public enum WallpaperLibrary {
    public static let all: [GeneratedWallpaper] = [
        GeneratedWallpaper(id: "coast", name: "Coast", base: RGBAColor(r: 0.07, g: 0.21, b: 0.39),
            accent: RGBAColor(r: 0.15, g: 0.65, b: 0.70), warmth: 0.30, highlight: RGBAColor(r: 0.95, g: 0.87, b: 0.68)),
        GeneratedWallpaper(id: "dusk", name: "Dusk", base: RGBAColor(r: 0.18, g: 0.11, b: 0.38),
            accent: RGBAColor(r: 0.53, g: 0.43, b: 0.89), warmth: 0.82, highlight: RGBAColor(r: 1, g: 0.65, b: 0.62)),
        GeneratedWallpaper(id: "apricot", name: "Apricot", base: RGBAColor(r: 0.52, g: 0.11, b: 0.18),
            accent: RGBAColor(r: 0.99, g: 0.43, b: 0.25), warmth: 0.54, highlight: RGBAColor(r: 1, g: 0.89, b: 0.66)),
        GeneratedWallpaper(
            id: "linen",
            name: "Linen",
            base: RGBAColor(r: 0.94, g: 0.91, b: 0.85),
            accent: RGBAColor(r: 0.78, g: 0.84, b: 0.80),
            warmth: 0.4
        ),
        GeneratedWallpaper(
            id: "tide",
            name: "Tide",
            base: RGBAColor(r: 0.86, g: 0.91, b: 0.90),
            accent: RGBAColor(r: 0.45, g: 0.62, b: 0.64),
            warmth: 0.15
        ),
        GeneratedWallpaper(
            id: "clay",
            name: "Clay Wash",
            base: RGBAColor(r: 0.95, g: 0.90, b: 0.84),
            accent: RGBAColor(r: 0.82, g: 0.58, b: 0.42),
            warmth: 0.7
        ),
        GeneratedWallpaper(
            id: "inkwell",
            name: "Inkwell",
            base: RGBAColor(r: 0.16, g: 0.18, b: 0.20),
            accent: RGBAColor(r: 0.28, g: 0.42, b: 0.44),
            warmth: 0.2
        ),
        GeneratedWallpaper(
            id: "fog",
            name: "Fog",
            base: RGBAColor(r: 0.90, g: 0.91, b: 0.89),
            accent: RGBAColor(r: 0.62, g: 0.68, b: 0.70),
            warmth: 0.1
        ),
        GeneratedWallpaper(
            id: "ember",
            name: "Ember",
            base: RGBAColor(r: 0.28, g: 0.16, b: 0.14),
            accent: RGBAColor(r: 0.72, g: 0.40, b: 0.28),
            warmth: 0.85
        )
    ]

    public static func wallpaper(id: String) -> GeneratedWallpaper {
        all.first { $0.id == id } ?? all[0]
    }

    /// Original procedural wash. Returns tightly packed RGBA8 pixels.
    public static func render(id: String, width: Int, height: Int) -> [UInt8] {
        let paper = wallpaper(id: id)
        let w = max(width, 1)
        let h = max(height, 1)
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let u = Double(x) / Double(max(w - 1, 1))
                let v = Double(y) / Double(max(h - 1, 1))
                let wave = 0.5 + 0.5 * MathSupport.sin((u * 2.4 + v * 1.3) * .pi)
                let grain = hash(x, y) * 0.035
                let mix = MathSupport.clamp(wave * 0.55 + v * 0.25 + paper.warmth * 0.1, 0, 1)
                let color: RGBAColor
                if let highlight = paper.highlight {
                    let ridge = v + 0.28 * MathSupport.sin((u + paper.warmth) * 3.9) - 0.32 * u
                    let fold = MathSupport.clamp(0.14 + 1.4 * abs(ridge - 0.54) + 0.18 * wave, 0, 1)
                    let tint = MathSupport.clamp((1 - v) * (0.76 + 0.32 * u) - 0.25 * wave, 0, 1)
                    color = blend(blend(paper.base, paper.accent, fold), highlight, tint * tint)
                } else {
                    color = blend(paper.base, paper.accent, mix)
                }
                let i = (y * w + x) * 4
                pixels[i] = byte(color.r + grain)
                pixels[i + 1] = byte(color.g + grain * 0.6)
                pixels[i + 2] = byte(color.b)
                pixels[i + 3] = 255
            }
        }
        return pixels
    }

    private static func blend(_ a: RGBAColor, _ b: RGBAColor, _ t: Double) -> RGBAColor {
        RGBAColor(
            r: MathSupport.lerp(a.r, b.r, t),
            g: MathSupport.lerp(a.g, b.g, t),
            b: MathSupport.lerp(a.b, b.b, t)
        )
    }

    private static func byte(_ value: Double) -> UInt8 {
        UInt8(MathSupport.clamp(value, 0, 1) * 255)
    }

    private static func hash(_ x: Int, _ y: Int) -> Double {
        var n = UInt64(x) &* 374_761_393 &+ UInt64(y) &* 668_265_263
        n = (n ^ (n >> 13)) &* 1_274_126_177
        return Double(n % 1000) / 1000
    }
}
