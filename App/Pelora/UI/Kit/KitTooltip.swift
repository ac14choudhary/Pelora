import SwiftUI

struct KitTooltipModifier: ViewModifier {
    var text: String
    func body(content: Content) -> some View {
        // Native help never takes key focus or intercepts the next button click.
        content.help(text).accessibilityHint(text)
    }
}

extension View {
    func kitTooltip(_ text: String) -> some View {
        modifier(KitTooltipModifier(text: text))
    }
}

// Toolbar buttons need help even while disabled. Keep a single visible tip
// above the window content so the inspector and scroll views can't clip it.
struct ToolbarTip: Equatable {
    let title: String
    let explanation: String
    let shortcut: String?
}

private struct ToolbarTipAnchor: PreferenceKey {
    struct Entry {
        let tip: ToolbarTip
        let bounds: Anchor<CGRect>
    }

    static var defaultValue: Entry? { nil }
    static func reduce(value: inout Entry?, nextValue: () -> Entry?) {
        value = nextValue() ?? value
    }
}

extension View {
    func toolbarTip(_ title: String, _ explanation: String, shortcut: String? = nil) -> some View {
        modifier(ToolbarTipModifier(tip: ToolbarTip(title: title, explanation: explanation, shortcut: shortcut)))
    }

    func toolbarTips() -> some View {
        overlayPreferenceValue(ToolbarTipAnchor.self) { entry in
            if let entry {
                GeometryReader { proxy in
                    let rect = proxy[entry.bounds]
                    let width = min(224, max(0, proxy.size.width - 24))
                    let x = max(12, min(rect.midX - width / 2, proxy.size.width - width - 12))
                    let below = rect.maxY + 96 <= proxy.size.height
                    ToolbarTipLabel(tip: entry.tip)
                        .frame(width: width)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(height: 0, alignment: below ? .top : .bottom)
                        .offset(x: x, y: below ? rect.maxY + 6 : rect.minY - 6)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct ToolbarTipModifier: ViewModifier {
    let tip: ToolbarTip
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .accessibilityHint(Text([tip.explanation, tip.shortcut].compactMap { $0 }.joined(separator: " ")))
            .background(ToolbarTipTracking(tip: tip, visible: $visible))
            .anchorPreference(key: ToolbarTipAnchor.self, value: .bounds) {
                visible ? ToolbarTipAnchor.Entry(tip: tip, bounds: $0) : nil
            }
    }
}

private struct ToolbarTipLabel: View {
    let tip: ToolbarTip

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(tip.title).font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 0)
                if let shortcut = tip.shortcut {
                    Text(shortcut).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                }
            }
            Text(tip.explanation)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(PeloraTheme.ink, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
    }
}

private struct ToolbarTipTracking: NSViewRepresentable {
    let tip: ToolbarTip
    @Binding var visible: Bool

    func makeNSView(context: Context) -> ToolbarTipTarget { ToolbarTipTarget() }

    func updateNSView(_ view: ToolbarTipTarget, context: Context) {
        view.tip = tip
        view.show = { visible = $0 }
    }

    static func dismantleNSView(_ view: ToolbarTipTarget, coordinator: ()) {
        view.show = nil
        view.dismiss()
    }
}

/// Track the full button rectangle without taking clicks or keyboard focus.
/// Only the hovered control observes dismissal events, including menu clicks.
final class ToolbarTipTarget: NSView {
    var tip: ToolbarTip?
    var show: ((Bool) -> Void)?
    private var pending: Task<Void, Never>?
    private var monitor: Any?

    override init(frame: NSRect) {
        super.init(frame: frame)
        // Newer AppKit versions let visibleRect extend beyond a view's bounds.
        // Keep each tracking area inside its own button, including in a scroller.
        clipsToBounds = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func mouseEntered(with event: NSEvent) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown,
                                                              .keyDown, .scrollWheel]) { [weak self] event in
            self?.dismiss()
            return event
        }
        NotificationCenter.default.addObserver(self, selector: #selector(windowResigned(_:)),
                                               name: NSWindow.didResignKeyNotification, object: window)
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(240))
            guard !Task.isCancelled, let self, window != nil else { return }
            show?(true)
        }
    }

    override func mouseExited(with event: NSEvent) { dismiss() }

    @objc private func windowResigned(_ note: Notification) { dismiss() }

    func dismiss() {
        pending?.cancel()
        pending = nil
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        show?(false)
    }
}
