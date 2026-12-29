import PeloraCore
import SwiftUI

struct CursorPreview: View {
    var glyph: CursorGlyph
    var paint: CursorFill
    var fill: RGBAColor
    var outline: RGBAColor
    var size: Double
    var shadow: Bool
    var shadowStrength: Double
    var clickMark: ClickMark
    var clickTint: RGBAColor
    var clickScale: Double
    var press: Bool
    var tilt: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
            Canvas { context, canvas in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let travel = (sin(t * 1.4) + 1) / 2
                let clickPhase = t.truncatingRemainder(dividingBy: 1.6)
                let pulse = clickPhase < 0.38 ? 1 - clickPhase / 0.38 : 0
                let pressScale = press && pulse > 0 ? 1 - 0.16 * pulse : 1
                let point = CGPoint(
                    x: 28 + travel * max(canvas.width - 56, 8),
                    y: canvas.height * 0.52 + sin(t * 2.1) * 6
                )
                let tiltAngle = tilt ? sin(t * 1.4) * 0.18 : 0
                var wash = Path()
                wash.addRect(CGRect(origin: .zero, size: canvas))
                context.fill(wash, with: .color(Color(red: 0.90, green: 0.86, blue: 0.78)))
                draw(
                    context: &context,
                    at: point,
                    size: max(22, 18 * size) * pressScale,
                    tilt: tiltAngle,
                    pulse: pulse
                )
            }
        }
        .frame(height: 88)
        .background(PeloraTheme.paper)
        .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusSmall, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PeloraTheme.radiusSmall, style: .continuous)
                .stroke(PeloraTheme.line, lineWidth: 1)
        )
        .accessibilityLabel("Pointer preview")
        .accessibilityAddTraits(.isImage)
    }

    private func draw(
        context: inout GraphicsContext,
        at point: CGPoint,
        size: Double,
        tilt: Double,
        pulse: Double
    ) {
        context.translateBy(x: point.x, y: point.y)
        context.rotate(by: .radians(tilt))
        if shadow {
            var shade = context
            shade.translateBy(x: 0.8, y: 1.4)
            shade.opacity = 0.22 * shadowStrength
            drawShape(context: &shade, size: size, fill: .black, outline: .black)
        }
        if pulse > 0 {
            drawClick(context: &context, size: size, pulse: pulse)
        }
        let fillColor = Color(red: fill.r, green: fill.g, blue: fill.b, opacity: fill.a)
        let outlineColor = Color(red: outline.r, green: outline.g, blue: outline.b, opacity: outline.a)
        drawShape(context: &context, size: size, fill: fillColor, outline: outlineColor)
    }

    private func drawShape(context: inout GraphicsContext, size: Double, fill: Color, outline: Color) {
        if glyph == .dot {
            let radius = size * 0.22
            let rect = CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(fill))
            context.stroke(Path(ellipseIn: rect), with: .color(outline), lineWidth: 1.4)
        } else if glyph == .ring {
            let radius = size * 0.42
            let rect = CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)
            context.stroke(Path(ellipseIn: rect), with: .color(outline), lineWidth: 2)
            context.fill(Path(ellipseIn: CGRect(x: -2.5, y: -2.5, width: 5, height: 5)), with: .color(fill))
        } else {
            let path = previewPath(CursorArt.path(for: glyph), hotspot: CursorArt.hotspot(for: glyph), size: size)
            let style: CursorFill = glyph == .outlineArrow ? .outlined : (glyph == .filledArrow ? .filled : paint)
            if style == .filled {
                context.fill(path, with: .color(fill))
            }
            context.stroke(path, with: .color(outline), style: StrokeStyle(lineWidth: max(1.1, size * 0.045), lineJoin: .round))
        }
    }

    private func drawClick(context: inout GraphicsContext, size: Double, pulse: Double) {
        let tint = Color(red: clickTint.r, green: clickTint.g, blue: clickTint.b)
        if clickMark == .spotlight {
            let radius = size * max(clickScale, 0.4) * (1.1 + (1 - pulse) * 0.8)
            context.fill(Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)), with: .color(tint.opacity(0.28 * pulse)))
            return
        }
        let rings = clickMark == .ring ? 1 : (clickMark == .ripple ? 2 : 3)
        for ring in 0..<rings {
            let spread = clickMark == .ring ? 1.4 : 1.6 + Double(ring) * 0.75
            let radius = size * max(clickScale, 0.4) * (0.8 + (1 - pulse) * spread)
            context.stroke(
                Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)),
                with: .color(tint.opacity(pulse * (ring == 0 ? 1 : 0.5))),
                lineWidth: clickMark == .shockwave ? 3 : 2
            )
        }
    }

    private func previewPath(_ ops: [CursorPathOp], hotspot: Vec2, size: Double) -> Path {
        var path = Path()
        func mapped(_ value: Vec2) -> CGPoint {
            CGPoint(x: (value.x - hotspot.x) * size, y: (value.y - hotspot.y) * size)
        }
        for op in ops {
            switch op {
            case .move(let value):
                path.move(to: mapped(value))
            case .line(let value):
                path.addLine(to: mapped(value))
            case .quad(let control, let end):
                path.addQuadCurve(to: mapped(end), control: mapped(control))
            case .close:
                path.closeSubpath()
            }
        }
        return path
    }
}
