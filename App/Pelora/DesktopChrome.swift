import AppKit
import Foundation

/// Hides Finder desktop icons for the length of a take, then puts them back.
@MainActor
enum DesktopChrome {
    private static var hidIcons = false

    static func hideIconsIfNeeded(_ hide: Bool) {
        guard hide else { return }
        hidIcons = true
        setDesktopIcons(visible: false)
    }

    static func restoreIcons() {
        guard hidIcons else { return }
        hidIcons = false
        setDesktopIcons(visible: true)
    }

    private static func setDesktopIcons(visible: Bool) {
        let defaults = Process()
        defaults.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        defaults.arguments = ["write", "com.apple.finder", "CreateDesktop", "-bool", visible ? "true" : "false"]
        try? defaults.run()
        defaults.waitUntilExit()
        let finder = Process()
        finder.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        finder.arguments = ["Finder"]
        try? finder.run()
        finder.waitUntilExit()
    }
}
