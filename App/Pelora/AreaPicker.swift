import AppKit
import PeloraCore

@MainActor
enum AreaPicker {
    private static var active: AreaPickerController?

    static func pick() async -> (displayID: CGDirectDisplayID, rect: CGRect)? {
        guard active == nil else { return nil }
        return await withCheckedContinuation { continuation in
            let controller = AreaPickerController { result in
                active = nil
                continuation.resume(returning: result)
            }
            active = controller
            controller.begin()
        }
    }
}

@MainActor
private final class AreaPickerController {
    private var window: NSWindow?
    private let completion: ((displayID: CGDirectDisplayID, rect: CGRect)?) -> Void
    private var finished = false

    init(completion: @escaping ((displayID: CGDirectDisplayID, rect: CGRect)?) -> Void) {
        self.completion = completion
    }

    func begin() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else {
            completion(nil)
            return
        }
        let view = AreaPickerView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.onCancel = { [weak self] in self?.finish(nil) }
        view.onComplete = { [weak self] rect in
            guard let self else { return }
            let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? CGMainDisplayID()
            let mapped = CaptureMapping.captureRectFromAppKit(
                Rect2(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height),
                displayHeight: screen.frame.height
            )
            let flipped = CGRect(x: mapped.x, y: mapped.y, width: mapped.width, height: mapped.height)
            self.finish((displayID, flipped))
        }
        let window = AreaPickerWindow(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = NSColor.black.withAlphaComponent(0.28)
        window.level = .screenSaver
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
    }

    private func finish(_ result: (displayID: CGDirectDisplayID, rect: CGRect)?) {
        guard !finished else { return }
        finished = true
        window?.orderOut(nil)
        window = nil
        completion(result)
    }
}

// Borderless windows normally refuse key status, leaving Escape unreachable.
private final class AreaPickerWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class AreaPickerView: NSView {
    var onComplete: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?
    private var start: CGPoint?
    private var current: CGRect = .zero

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        current = .zero
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let point = convert(event.locationInWindow, from: nil)
        current = CGRect(
            x: min(start.x, point.x),
            y: min(start.y, point.y),
            width: abs(point.x - start.x),
            height: abs(point.y - start.y)
        ).intersection(bounds)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if current.width > 16, current.height > 16 {
            onComplete?(current)
        } else {
            onCancel?()
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.18).setFill()
        bounds.fill()
        guard current.width > 0 else { return }
        NSColor.clear.setFill()
        current.fill(using: .copy)
        NSColor(calibratedRed: 0.12, green: 0.37, blue: 0.38, alpha: 1).setStroke()
        let path = NSBezierPath(rect: current)
        path.lineWidth = 2
        path.stroke()
    }
}
