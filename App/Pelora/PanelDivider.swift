import AppKit
import SwiftUI

struct PanelDivider: NSViewRepresentable {
    let panel: EditorPanels.Panel
    let size: CGFloat
    let range: ClosedRange<CGFloat>
    let resize: (CGFloat?, Bool) -> Void
    @Environment(\.isEnabled) private var isEnabled

    func makeNSView(context: Context) -> PanelResizeHandle { PanelResizeHandle(panel: panel) }

    func updateNSView(_ view: PanelResizeHandle, context: Context) {
        view.size = size
        view.range = range
        view.resize = resize
        view.enabled = isEnabled
        view.setAccessibilityValue(Int(size))
        view.setAccessibilityMinValue(Int(range.lowerBound))
        view.setAccessibilityMaxValue(Int(range.upperBound))
    }
}

/// The hit area spans both sides of the hairline. Mouse locations are in window
/// coordinates so the moving handle never adds its own motion to the drag.
final class PanelResizeHandle: NSView {
    let panel: EditorPanels.Panel
    var size: CGFloat = 0
    var range: ClosedRange<CGFloat> = 0...0
    var resize: ((CGFloat?, Bool) -> Void)?
    var enabled = true {
        didSet {
            if enabled != oldValue {
                if !enabled { drag = nil }
                window?.invalidateCursorRects(for: self)
                needsDisplay = true
            }
        }
    }
    private var drag: (start: CGPoint, size: CGFloat, last: CGFloat)?
    private var hovered = false
    private var tracking: NSTrackingArea?
    private var horizontal: Bool { panel == .timeline }
    private var resizeCursor: NSCursor { horizontal ? .resizeUpDown : .resizeLeftRight }

    init(panel: EditorPanels.Panel) {
        self.panel = panel
        super.init(frame: .zero)
        let dimension = horizontal ? "height" : "width"
        toolTip = "Drag to resize \(panel.rawValue). Double-click to reset."
        setAccessibilityElement(true)
        setAccessibilityRole(.splitter)
        setAccessibilityLabel("\(panel.rawValue) \(dimension)")
        setAccessibilityOrientation(horizontal ? .horizontal : .vertical)
        setAccessibilityHelp("Use the arrow keys to resize. Press Return to reset.")
    }

    required init?(coder: NSCoder) { nil }

    override func resetCursorRects() {
        if enabled { addCursorRect(bounds, cursor: resizeCursor) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let active = enabled && (hovered || drag != nil || window?.firstResponder === self)
        if active {
            NSColor(PeloraTheme.lagoon).withAlphaComponent(drag == nil ? 0.44 : 0.85).setFill()
            let line = horizontal ? bounds.insetBy(dx: 0, dy: 4.5) : bounds.insetBy(dx: 4.5, dy: 0)
            line.fill()
        }
        let length: CGFloat = active ? 44 : 32
        let thickness: CGFloat = active ? 5 : 3
        let width = horizontal ? length : thickness
        let height = horizontal ? thickness : length
        let grip = CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
        (active ? NSColor(PeloraTheme.lagoon) : NSColor(PeloraTheme.mute).withAlphaComponent(0.42)).setFill()
        NSBezierPath(roundedRect: grip, xRadius: 3, yRadius: 3).fill()
    }

    override func mouseDown(with event: NSEvent) {
        guard enabled else { return }
        if event.clickCount == 2 {
            drag = nil
            resize?(nil, true)
        } else {
            drag = (event.locationInWindow, size, size)
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag, enabled else { return }
        let point = event.locationInWindow
        let dx = point.x - drag.start.x
        let delta = horizontal ? point.y - drag.start.y : (panel == .clips ? dx : -dx)
        let widthOrHeight = min(range.upperBound, max(range.lowerBound, (drag.size + delta).rounded()))
        if widthOrHeight != drag.last {
            self.drag?.last = widthOrHeight
            resize?(widthOrHeight, false)
        }
        resizeCursor.set()
    }

    override func mouseUp(with event: NSEvent) {
        guard let drag else { return }
        self.drag = nil
        if drag.last != drag.size { resize?(drag.last, true) }
        hovered = bounds.contains(convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override var acceptsFirstResponder: Bool { enabled }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    override func keyDown(with event: NSEvent) {
        guard enabled else { return }
        switch event.keyCode {
        case 123 where !horizontal, 124 where !horizontal:
            step((event.keyCode == 124) == (panel == .clips) ? 8 : -8)
        case 125 where horizontal, 126 where horizontal:
            step(event.keyCode == 126 ? 8 : -8)
        case 36, 76:
            resize?(nil, true)
        default:
            super.keyDown(with: event)
        }
    }

    private func step(_ delta: CGFloat) {
        guard enabled else { return }
        let next = min(range.upperBound, max(range.lowerBound, size + delta))
        if next != size { resize?(next, true) }
    }

    override func accessibilityPerformIncrement() -> Bool { step(8); return enabled }
    override func accessibilityPerformDecrement() -> Bool { step(-8); return enabled }
}
