import SwiftUI

enum PeloraTheme {
    static let paper = Color(red: 0.957, green: 0.945, blue: 0.922)
    static let card = Color(red: 0.992, green: 0.988, blue: 0.980)
    static let ink = Color(red: 0.102, green: 0.094, blue: 0.078)
    static let lagoon = Color(red: 0.122, green: 0.373, blue: 0.376)
    static let clay = Color(red: 0.769, green: 0.416, blue: 0.227)
    /// Darker clay for small text. The brighter clay stays on marks and handles.
    static let clayInk = Color(red: 0.545, green: 0.275, blue: 0.145)
    static let line = Color(red: 0.894, green: 0.867, blue: 0.824)
    static let mute = Color(red: 0.365, green: 0.337, blue: 0.302)
    static let hover = Color(red: 0.122, green: 0.373, blue: 0.376).opacity(0.08)
    static let press = Color(red: 0.122, green: 0.373, blue: 0.376).opacity(0.16)

    static let unit: CGFloat = 8
    static let radiusSmall: CGFloat = 8
    static let radiusMedium: CGFloat = 12
    static let radiusLarge: CGFloat = 16

    static let title = Font.system(size: 22, weight: .semibold, design: .serif)
    static let section = Font.system(size: 12, weight: .semibold)
    static let body = Font.system(size: 13)
    static let label = Font.system(size: 12)
    static let caption = Font.system(size: 11)
    static let mono = Font.system(size: 12, design: .monospaced)
}

struct PeloraCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        KitCard { content }
    }
}

enum PeloraButtonKind {
    case primary
    case secondary
    case quiet
    case destructive
}

struct PeloraButtonStyle: ButtonStyle {
    var kind: PeloraButtonKind = .secondary
    var size: KitButtonSize = .default

    func makeBody(configuration: Configuration) -> some View {
        KitButtonChrome(configuration: configuration, variant: variant, size: size)
    }

    private var variant: KitButtonVariant {
        switch kind {
        case .primary: return .default
        case .secondary: return .outline
        case .quiet: return .ghost
        case .destructive: return .destructive
        }
    }
}

struct PeloraPrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        KitButtonChrome(configuration: configuration, variant: .default, size: .default)
    }
}

struct PeloraSlider: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var format: String = "%.2f"
    var showsTitle: Bool = true

    var body: some View {
        if showsTitle {
            KitLabeledSlider(title: title, value: $value, range: range, format: format)
        } else {
            KitSlider(value: $value, range: range, label: title, readout: String(format: format, value))
        }
    }
}

struct PeloraSliderTrack: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var label: String
    var readout: String

    var body: some View {
        KitSlider(value: $value, range: range, label: label, readout: readout)
    }
}

struct PeloraSegmented<Value: Hashable>: View {
    var title: String
    @Binding var selection: Value
    var options: [(Value, String)]

    var body: some View {
        KitTabs(title: title, selection: $selection, options: options)
    }
}

extension EnvironmentValues {
    @Entry var isEditorInspector = false
}

/// Shared by all inspector tabs. The disclosure and its controls have one left edge.
struct PeloraSection<Content: View>: View {
    var title: String
    var detail: String? = nil
    @State private var open = true
    @State private var hovering = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { open.toggle() } label: {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PeloraTheme.ink)
                    Spacer(minLength: 0)
                    if let detail {
                        Text(detail).font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PeloraTheme.mute)
                        .frame(width: 16)
                }
                .frame(height: 44)
                .contentShape(Rectangle())
                .background {
                    if hovering {
                        RoundedRectangle(cornerRadius: 6).fill(PeloraTheme.hover)
                            .padding(.horizontal, -6).padding(.vertical, 5)
                    }
                }
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityLabel("\(title) section")
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            .help(open ? "Collapse \(title)" : "Expand \(title)")
            if open {
                VStack(alignment: .leading, spacing: 12) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 16)
            }
            Divider().overlay(PeloraTheme.line)
        }
    }
}

struct PeloraToggle: View {
    var title: String
    @Binding var isOn: Bool

    var body: some View {
        KitSwitch(title: title, isOn: $isOn)
    }
}

struct PeloraMenu<Value: Hashable>: View {
    var title: String
    @Binding var selection: Value
    var options: [(Value, String)]

    var body: some View {
        KitSelect(title: title, selection: $selection, options: options)
    }
}

struct PeloraField: View {
    var placeholder: String
    @Binding var text: String
    var label: String

    var body: some View {
        KitInput(placeholder: placeholder, text: $text, label: label)
    }
}

struct PeloraStepper: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double

    var body: some View {
        HStack {
            Text(title)
                .font(PeloraTheme.label)
                .foregroundStyle(PeloraTheme.ink)
            Spacer()
            Button("−") { value = max(range.lowerBound, value - step) }
                .buttonStyle(PeloraButtonStyle(kind: .secondary))
                .accessibilityLabel("Decrease \(title)")
            Text(String(format: "%.0f", value))
                .font(PeloraTheme.mono)
                .foregroundStyle(PeloraTheme.ink)
                .frame(minWidth: 40)
            Button("+") { value = min(range.upperBound, value + step) }
                .buttonStyle(PeloraButtonStyle(kind: .secondary))
                .accessibilityLabel("Increase \(title)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityValue(String(format: "%.0f", value))
    }
}

struct PeloraStepperInt: View {
    var title: String
    @Binding var value: Int
    var range: ClosedRange<Int>

    var body: some View {
        HStack {
            Text(title)
                .font(PeloraTheme.label)
                .foregroundStyle(PeloraTheme.ink)
            Spacer()
            Button("−") { value = max(range.lowerBound, value - 1) }
                .buttonStyle(PeloraButtonStyle(kind: .secondary))
                .accessibilityLabel("Decrease \(title)")
            Text("\(value)")
                .font(PeloraTheme.mono)
                .frame(minWidth: 28)
            Button("+") { value = min(range.upperBound, value + 1) }
                .buttonStyle(PeloraButtonStyle(kind: .secondary))
                .accessibilityLabel("Increase \(title)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityValue("\(value)")
    }
}
