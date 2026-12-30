import AppKit
import ApplicationServices
import Foundation
import ScreenCaptureKit

enum WindowSizer {
    static func resize(_ window: SCWindow, width: Double, height: Double) -> Bool {
        guard let pid = window.owningApplication?.processID, let title = window.title else { return false }
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return false }
        let matches = windows.filter { element in
            var name: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &name) == .success
                && (name as? String) == title
        }
        guard matches.count == 1, let target = matches.first else { return false }
        var size = CGSize(width: width, height: height)
        guard let axSize = AXValueCreate(.cgSize, &size) else { return false }
        return AXUIElementSetAttributeValue(target, kAXSizeAttribute as CFString, axSize) == .success
    }
}
