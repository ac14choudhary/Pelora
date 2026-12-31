import AppKit
import PeloraCore
import SwiftUI

/// Run with Tools/verify-pipeline.sh --tooltips. No capture or device access.
@main @MainActor
struct TooltipChecks {
    static func main() {
        _ = NSApplication.shared
        PanelChecks.run()
        let model = AppModel(persistsPreferences: false)
        model.document.appendTake(Take(name: "Demo", duration: 2, pixelWidth: 1920,
                                       pixelHeight: 1080, screenFile: "demo.mov"))
        model.inspector = .frame
        for size in [CGSize(width: 980, height: 640), CGSize(width: 1260, height: 760)] {
            check(model, at: size)
        }
    }

    static func check(_ model: AppModel, at size: CGSize) {
        let host = NSHostingView(rootView: RootView(model: model)
            .frame(width: size.width, height: size.height).environment(\.colorScheme, .light))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -3500, y: -3200), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }

        func settle(_ duration: Double) {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
            host.layoutSubtreeIfNeeded()
        }
        func collect(_ view: NSView) -> [ToolbarTipTarget] {
            if let target = view as? ToolbarTipTarget { return [target] }
            return view.subviews.flatMap { collect($0) }
        }
        settle(0.3)
        let targets = collect(host)
        let titles = ["Undo", "Redo", "Find a command", "Open film", "Save film", "Export film", "Hide inspector"]
            + InspectorTab.allCases.map(\.rawValue)
        for title in titles {
            let matching = targets.filter { $0.tip?.title == title }
            precondition(matching.count == 1, "Missing or duplicate target for \(title)")
            let target = matching[0]
            precondition(!target.visibleRect.isEmpty && target.visibleRect == target.bounds, "Unbounded hover for \(title)")
            precondition(target.hitTest(.zero) == nil && target.tip?.explanation.isEmpty == false)
            precondition(target.trackingAreas.contains { $0.options.contains(.mouseEnteredAndExited) })
        }

        // Inspect the rendered background below the target. A native help string
        // alone does not produce these pixels. Check disabled and right-edge buttons.
        for title in ["Undo", "Export film", "Privacy"] {
            let target = targets.first { $0.tip?.title == title }!
            let box = target.convert(target.bounds, to: host)
            let point = CGPoint(x: min(box.midX, size.width - 40), y: box.maxY + 11)
            func dark() -> Bool {
                let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
                host.cacheDisplay(in: host.bounds, to: rep)
                let color = rep.colorAt(x: Int(point.x * CGFloat(rep.pixelsWide) / size.width),
                                        y: Int(point.y * CGFloat(rep.pixelsHigh) / size.height))!
                return color.usingColorSpace(.deviceRGB)!.brightnessComponent < 0.25
            }
            func hover(_ entering: Bool) {
                let event = NSEvent.enterExitEvent(with: entering ? .mouseEntered : .mouseExited,
                    location: target.convert(CGPoint.zero, to: nil), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
                if entering { target.mouseEntered(with: event) } else { target.mouseExited(with: event) }
            }
            hover(true)
            hover(false)
            settle(0.3)
            precondition(!dark(), "A cancelled tooltip appeared for \(title)")
            hover(true)
            settle(0.4)
            precondition(dark(), "No tooltip rendered for \(title)")
            hover(false)
            settle(0.08)
            precondition(!dark(), "A tooltip remained visible for \(title)")
        }
        print("Passed header and inspector hover checks at \(Int(size.width)) × \(Int(size.height))")
    }
}
