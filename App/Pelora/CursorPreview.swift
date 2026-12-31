import PeloraCore
import SwiftUI

/// Canvas uses a downward Y axis. Flip once and reuse the compositor's glyphs,
/// hotspots, press scale, and click marks at a reference size of 18 pt.
private struct CursorDrawing {
    let finish: FilmFinish

    func draw(in context: inout GraphicsContext, canvas: CGSize, size: CGFloat,
              travel: CGFloat = 0, tilt: Double = 0, pulse: Double = 0, clicks: Bool = false) {
        let glyph = finish.cursorGlyph
        let hotspot = CursorArt.hotspot(for: glyph)
        let width: CGFloat = switch glyph {
        case .arrow, .outlineArrow, .filledArrow, .roundedArrow: 0.74
        default: 1
        }
        let point = CGPoint(
            x: canvas.width / 2 + (hotspot.x - width / 2) * size + travel,
            y: canvas.height / 2 + (0.5 - hotspot.y) * size
        )
        let pressed = finish.cursorPress ? size * (1 - 0.16 * pulse) : size
        context.withCGContext { cg in
            cg.translateBy(x: 0, y: canvas.height)
            cg.scaleBy(x: 1, y: -1)
            if clicks, pulse > 0 {
                FrameComposer.drawClickMark(finish: finish, at: point, size: pressed, pulse: pulse, context: cg)
            }
            FrameComposer.drawGlyph(finish: finish, kind: nil, at: point, size: pressed,
                                    opacity: 1, tilt: tilt, context: cg)
        }
    }
}

struct CursorPreview: View {
    let finish: FilmFinish
    let style: CursorStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let animate = hovering && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animate)) { timeline in
            Canvas { context, canvas in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let duration = max(0.12, style.clickDuration)
                let phase = min(1, t.truncatingRemainder(dividingBy: 1.6) / duration)
                let pulse = animate ? 1 - phase * phase * (3 - 2 * phase) : 0
                let size = 18 * style.size
                let distance = max(0, (canvas.width - size - 32) / 2)
                let travel = animate ? distance * sin(t * 1.4) : 0
                let tilt = animate && finish.cursorTilt && style.smoothing > 0 ? 0.08 * cos(t * 1.4) : 0
                CursorDrawing(finish: finish).draw(in: &context, canvas: canvas, size: size, travel: travel,
                                                  tilt: tilt, pulse: pulse, clicks: style.clickHighlight)
            }
        }
        .frame(height: 96)
        .background(PeloraTheme.paper)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PeloraTheme.line))
        .onHover { hovering = $0 }
        .accessibilityLabel("Pointer preview")
        .accessibilityValue("\(finish.cursorGlyph.label), \(String(format: "%.0f", style.size * 100)) percent")
        .accessibilityAddTraits(.isImage)
        .kitTooltip("Hover to preview movement and clicks")
    }
}

struct CursorShapePicker: View {
    let model: AppModel
    @State private var hovered: CursorGlyph?

    // The legacy filled arrow is the classic arrow with a fixed fill.
    private let shapes: [CursorGlyph] = [
        .arrow, .roundedArrow, .outlineArrow, .dart, .pointer, .pen,
        .dot, .ring, .touch, .crosshair, .precision, .textBeam
    ]

    var body: some View {
        let chosen = model.finish.cursorGlyph
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
            ForEach(shapes) { glyph in
                let selected = chosen == glyph || (chosen == .filledArrow && glyph == .arrow)
                Button {
                    model.checkpoint()
                    var finish = model.finish
                    finish.cursorGlyph = glyph
                    finish.autoCursorKind = false
                    if glyph == .arrow { finish.cursorPaint = .filled }
                    model.finish = finish
                    model.document.cursorStyle.hidden = false
                } label: {
                    Canvas { context, canvas in
                        var sample = FilmFinish.standard
                        sample.cursorGlyph = glyph
                        sample.cursorShadow = false
                        CursorDrawing(finish: sample).draw(in: &context, canvas: canvas, size: 20)
                    }
                    .frame(height: 36)
                    .background(selected ? PeloraTheme.press : hovered == glyph ? PeloraTheme.hover : PeloraTheme.paper,
                                in: RoundedRectangle(cornerRadius: 7))
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: 7).strokeBorder(PeloraTheme.lagoon, lineWidth: 1.5)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? glyph : (hovered == glyph ? nil : hovered) }
                .accessibilityLabel(glyph.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .kitTooltip("\(glyph.label) · Use this shape throughout the film")
            }
        }
    }
}

struct CursorSizePicker: View {
    let model: AppModel

    private var percent: Binding<Double> {
        Binding(
            get: { model.document.cursorStyle.size * 100 },
            set: { model.document.cursorStyle.size = $0.rounded() / 100 }
        )
    }

    var body: some View {
        let range = CursorStyle.sizeRange
        VStack(spacing: 4) {
            PeloraSlider(title: "Size", value: percent, range: (range.lowerBound * 100)...(range.upperBound * 100),
                         format: "%.0f%%")
            HStack(spacing: 4) {
                ForEach([100, 150, 200, 300], id: \.self) { value in
                    let active = percent.wrappedValue.rounded() == Double(value)
                    Button {
                        guard !active else { return }
                        model.checkpoint()
                        percent.wrappedValue = Double(value)
                    } label: {
                        Text("\(value)%")
                            .font(.system(size: 12, weight: .medium))
                            .frame(maxWidth: .infinity).frame(height: 28)
                            .foregroundStyle(active ? Color.white : PeloraTheme.ink)
                            .background(active ? PeloraTheme.lagoon : PeloraTheme.paper,
                                        in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pointer size \(value) percent")
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
                Button {
                    guard model.document.cursorStyle.size != CursorStyle.defaultSize else { return }
                    model.checkpoint()
                    model.document.cursorStyle.size = CursorStyle.defaultSize
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 32, height: 28)
                        .background(PeloraTheme.paper, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset pointer size")
                .kitTooltip("Reset pointer size to 135%")
            }
        }
    }
}

struct CursorColorPicker: View {
    let model: AppModel

    private let pairs: [(name: String, fill: String, outline: String)] = [
        ("Ivory", "#FEFDFB", "#1A1714"),
        ("Ink", "#1A1714", "#FEFDFB"),
        ("Amber", "#FFD451", "#633708"),
        ("Rose", "#FF7799", "#750E37"),
        ("Mint", "#63E7CB", "#06534C"),
        ("Violet", "#BCA2FF", "#4C238A")
    ]

    var body: some View {
        let fill = HexColor.string(model.finish.cursorFill)
        let outline = HexColor.string(model.finish.cursorOutline)
        HStack(spacing: 4) {
            ForEach(pairs, id: \.name) { pair in
                if let face = HexColor.parse(pair.fill), let edge = HexColor.parse(pair.outline) {
                    let active = pair.fill == fill && pair.outline == outline
                    Button {
                        guard !active else { return }
                        model.checkpoint()
                        model.finish.cursorFill = face
                        model.finish.cursorOutline = edge
                    } label: {
                        Circle()
                            .fill(Color(red: face.r, green: face.g, blue: face.b))
                            .overlay(Circle().strokeBorder(Color(red: edge.r, green: edge.g, blue: edge.b), lineWidth: 2))
                            .frame(width: 22, height: 22)
                            .frame(maxWidth: .infinity).frame(height: 34)
                            .background(active ? PeloraTheme.press : PeloraTheme.paper,
                                        in: RoundedRectangle(cornerRadius: 7))
                            .overlay {
                                if active {
                                    RoundedRectangle(cornerRadius: 7).strokeBorder(PeloraTheme.lagoon, lineWidth: 1.5)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(pair.name + " pointer")
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .kitTooltip(pair.name + " · Set fill and outline together")
                }
            }
        }
        .onChange(of: fill, initial: true) { _, value in model.cursorFillHex = value }
        .onChange(of: outline, initial: true) { _, value in model.cursorOutlineHex = value }
    }
}
