import AppKit
import Foundation

/// Hides Finder desktop icons for the length of a take, then puts them back.
@MainActor
enum DesktopChrome {
    private enum Previous { case unset, visible }
    private static var previous: Previous?

    static func hideIconsIfNeeded(_ hide: Bool) {
        guard hide, previous == nil else { return }
        let value = UserDefaults.standard.persistentDomain(forName: "com.apple.finder")?["CreateDesktop"]
        if let value, (value as? NSNumber)?.boolValue != true { return }
        guard setDesktopIcons(visible: false) else { return }
        previous = value == nil ? .unset : .visible
    }

    static func restoreIcons() {
        guard let previous else { return }
        if setDesktopIcons(visible: previous == .visible ? true : nil) { self.previous = nil }
    }

    private static func setDesktopIcons(visible: Bool?) -> Bool {
        let defaults = Process()
        defaults.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        if let visible {
            defaults.arguments = ["write", "com.apple.finder", "CreateDesktop", "-bool", visible ? "true" : "false"]
        } else {
            defaults.arguments = ["delete", "com.apple.finder", "CreateDesktop"]
        }
        do { try defaults.run() } catch { return false }
        defaults.waitUntilExit()
        guard defaults.terminationStatus == 0 else { return false }
        let finder = Process()
        finder.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        finder.arguments = ["Finder"]
        if (try? finder.run()) != nil { finder.waitUntilExit() }
        return true
    }
}
