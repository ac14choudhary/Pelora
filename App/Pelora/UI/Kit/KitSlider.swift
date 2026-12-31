import SwiftUI

extension EnvironmentValues {
    @Entry var sliderFocusChanged: @MainActor (UUID, Bool) -> Void = { _, _ in }
    @Entry var beforeInspectorEdit: @MainActor () -> Void = {}
}

struct KitSlider: View {
    @Environment(\.isEditorInspector) private var inspector
    @Environment(\.beforeInspectorEdit) private var beforeEdit
    @Binding var value: Double
    var range: ClosedRange<Double>
    var label: String
    var readout: String
    @State private var hovering = false
    @State private var dragging = false
    @State private var focusID = UUID()
    @FocusState private var focused: Bool
    @Environment(\.sliderFocusChanged) private var sliderFocusChanged
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 16)
            let span = max(range.upperBound - range.lowerBound, 0.0001)
            let fraction = min(max((value - range.lowerBound) / span, 0), 1)
            let thumb: CGFloat = inspector ? 14 : 16
            let travel = max(width - thumb, 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(KitTokens.secondary)
                    .frame(height: inspector ? 4 : 6)
                Capsule()
                    .fill(inspector ? PeloraTheme.lagoon : KitTokens.primary)
                    .frame(width: thumb / 2 + travel * fraction, height: inspector ? 4 : 6)
                Circle()
                    .fill(KitTokens.background)
                    .overlay(Circle().stroke(KitTokens.primary.opacity(0.5), lineWidth: KitTokens.hairline))
                    .frame(width: thumb, height: thumb)
                    .shadow(color: Color.black.opacity(dragging ? 0.16 : (hovering ? 0.12 : 0.08)), radius: dragging ? 3 : 2, y: 1)
                    .overlay {
                        KitCircleFocusRing()
                    }
                    .offset(x: travel * fraction)
            }
            .frame(width: width, height: 24)
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.5)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        if !dragging { beforeEdit() }
                        dragging = true
                        let x = min(max(gesture.location.x - thumb / 2, 0), travel)
                        value = range.lowerBound + Double(x / travel) * span
                    }
                    .onEnded { _ in
                        dragging = false
                    }
            )
            .onHover { hovering = $0 }
        }
        .frame(height: 24)
        .focusable()
        .focused($focused)
        .onChange(of: focused) { _, value in sliderFocusChanged(focusID, value) }
        .onDisappear { sliderFocusChanged(focusID, false) }
        .focusEffectDisabled()
        .onMoveCommand { direction in
            guard isEnabled else { return }
            let step = (range.upperBound - range.lowerBound) / 20
            switch direction {
            case .left, .down:
                beforeEdit()
                value = max(range.lowerBound, value - step)
            case .right, .up:
                beforeEdit()
                value = min(range.upperBound, value + step)
            default:
                break
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(readout))
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 20
            switch direction {
            case .increment:
                beforeEdit()
                value = min(range.upperBound, value + step)
            case .decrement:
                beforeEdit()
                value = max(range.lowerBound, value - step)
            @unknown default:
                break
            }
        }
    }
}

struct KitLabeledSlider: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var format: String = "%.2f"

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KitTokens.foreground)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(String(format: format, value))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(KitTokens.mutedForeground)
                    .accessibilityHidden(true)
            }
            KitSlider(value: $value, range: range, label: title, readout: String(format: format, value))
        }
    }
}
