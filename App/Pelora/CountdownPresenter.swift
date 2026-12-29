import AppKit
import SwiftUI

@MainActor
enum CountdownPresenter {
    static func run(seconds: Int) async {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 220),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        if let screen = NSScreen.main {
            let frame = screen.frame
            panel.setFrameOrigin(NSPoint(x: frame.midX - 110, y: frame.midY - 110))
        }

        for value in stride(from: seconds, through: 1, by: -1) {
            panel.contentView = NSHostingView(rootView: CountdownBadge(value: value))
            panel.orderFrontRegardless()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        panel.orderOut(nil)
    }
}

private struct CountdownBadge: View {
    let value: Int

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.10, green: 0.09, blue: 0.08).opacity(0.88))
            Text("\(value)")
                .font(.system(size: 72, weight: .medium, design: .serif))
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
        }
        .frame(width: 180, height: 180)
    }
}
