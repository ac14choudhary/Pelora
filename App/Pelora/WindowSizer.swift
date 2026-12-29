import AppKit
import ApplicationServices
import Foundation

enum WindowSizer {
    static func resizeFrontWindow(width: Double, height: Double) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let window = value else { return }
        var size = CGSize(width: width, height: height)
        guard let axSize = AXValueCreate(.cgSize, &size) else { return }
        let windowElement = unsafeDowncast(window, to: AXUIElement.self)
        AXUIElementSetAttributeValue(windowElement, kAXSizeAttribute as CFString, axSize)
    }
}
