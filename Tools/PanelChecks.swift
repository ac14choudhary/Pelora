import AppKit
import PeloraCore
import SwiftUI

/// Exercise the actual macOS mouse targets in an isolated, offscreen editor.
@MainActor
enum PanelChecks {
    static func run() {
        let suite = "app.pelora.panels.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = EditorPanels(defaults: defaults)
        preferences[.clips] = 164
        preferences[.inspector] = 372
        preferences[.timeline] = 260
        preferences.save()
        let read = EditorPanels(defaults: defaults)
        precondition(read[.clips] == 164 && read[.inspector] == 372 && read[.timeline] == 260)
        read[.timeline] = nil
        read.save()
        precondition(EditorPanels(defaults: defaults)[.timeline] == nil)
        print("Passed layout preference round trip and reset")

        let model = AppModel(persistsPreferences: false)
        model.document.appendTake(Take(name: "Demo", duration: 15, pixelWidth: 1920,
                                      pixelHeight: 1080, screenFile: "demo.mov"))
        let film = model.document
        let size = CGSize(width: 1260, height: 760)
        let host = NSHostingView(rootView: RootView(model: model))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -3500, y: -3200), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }

        func settle() {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
            host.layoutSubtreeIfNeeded()
        }
        func handles(in view: NSView) -> [PanelResizeHandle] {
            if let h = view as? PanelResizeHandle { return [h] }
            return view.subviews.flatMap { handles(in: $0) }
        }
        func handle(_ which: EditorPanels.Panel) -> PanelResizeHandle {
            let matches = handles(in: host).filter { $0.panel == which }
            precondition(matches.count == 1, "Missing or duplicate \(which)")
            return matches[0]
        }
        func check(_ clips: CGFloat, _ inspector: CGFloat, _ timeline: CGFloat) {
            settle()
            let l = handle(.clips), r = handle(.inspector), t = handle(.timeline)
            let left = l.convert(l.bounds, to: host), right = r.convert(r.bounds, to: host)
            let bottom = t.convert(t.bounds, to: host)
            precondition(l.size == clips && r.size == inspector && t.size == timeline,
                         "Got \(l.size), \(r.size), \(t.size) instead of \(clips), \(inspector), \(timeline)")
            precondition(abs(left.midX - clips - 0.5) < 1)
            precondition(abs(host.bounds.width - right.midX - inspector - 0.5) < 1)
            precondition(abs(left.maxY - bottom.midY - timeline - 0.5) < 1)
            precondition(right.midX - left.midX >= 525 && bottom.midY - left.minY >= 224)
            precondition(model.document == film && !model.canUndo)
        }
        func mouse(_ which: EditorPanels.Panel, delta: CGFloat = 0, reset: Bool = false) {
            let target = handle(which)
            let b = target.bounds
            let start = target.convert(CGPoint(x: b.midX, y: b.midY), to: nil)
            for offset: CGFloat in [-4, 0, 4] {
                let x = which == .timeline ? b.midX : b.midX + offset
                let y = which == .timeline ? b.midY + offset : b.midY
                let point = target.convert(CGPoint(x: x, y: y), to: host.superview)
                precondition(host.hitTest(point) === target, "Missed \(which) by \(offset) pt")
            }
            func send(_ type: NSEvent.EventType, _ fraction: CGFloat, count: Int = 1) {
                let shift = delta * fraction
                let pt = NSPoint(x: start.x + (which == .timeline ? 0 : shift),
                                 y: start.y + (which == .timeline ? shift : 0))
                let event = NSEvent.mouseEvent(with: type, location: pt, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: count, pressure: 1)!
                window.sendEvent(event)
                settle()
            }
            if reset {
                // AppKit routes a double-click to the recipient of the first click.
                send(.leftMouseDown, 0)
                send(.leftMouseUp, 0)
            }
            send(.leftMouseDown, 0, count: reset ? 2 : 1)
            if !reset {
                send(.leftMouseDragged, 0.5)
                send(.leftMouseDragged, 1)
            }
            send(.leftMouseUp, 1, count: reset ? 2 : 1)
        }

        check(120, 288, 184)
        mouse(.clips, delta: 72)
        check(192, 288, 184)
        mouse(.inspector, delta: -72)
        check(192, 360, 184)
        mouse(.timeline, delta: 78)
        check(192, 360, 262)
        model.showsTimelineTracks = false
        model.showsClips = false
        model.showsInspector = false
        settle()
        precondition(handles(in: host).isEmpty)
        model.showsClips = true
        model.showsInspector = true
        model.showsTimelineTracks = true
        check(192, 360, 262)

        window.setContentSize(CGSize(width: 980, height: 640))
        settle()
        let left = handle(.clips), right = handle(.inspector)
        precondition(left.size + right.size == 454 && left.size >= 96 && right.size >= 256)
        window.setContentSize(size)
        check(192, 360, 262)

        mouse(.clips, delta: -300)
        mouse(.inspector, delta: 300)
        mouse(.timeline, delta: -300)
        check(96, 256, 150)
        mouse(.clips, reset: true)
        check(120, 256, 150)
        mouse(.inspector, reset: true)
        check(120, 288, 150)
        mouse(.timeline, reset: true)
        check(120, 288, 184)
        precondition(handle(.timeline).accessibilityPerformIncrement())
        check(120, 288, 192)
        precondition(handle(.inspector).accessibilityPerformDecrement())
        check(120, 280, 192)
        let divider = handle(.clips)
        precondition(window.makeFirstResponder(divider))
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\u{F703}", charactersIgnoringModifiers: "\u{F703}",
            isARepeat: false, keyCode: 124)!
        precondition(window.firstResponder === divider)
        window.sendEvent(key)
        check(128, 280, 192)
        precondition(model.playhead == 0)
        print("Passed native drag, hit targets, limits, hide/show, window resizing, reset and accessibility")
    }
}
