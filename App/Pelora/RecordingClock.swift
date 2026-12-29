import Foundation
import QuartzCore

/// Host clock for one take. Paused intervals are removed so cursor samples,
/// clicks, and media share the same timeline.
final class RecordingClock: @unchecked Sendable {
    private let lock = NSLock()
    private var startedAt: CFTimeInterval = 0
    private var pauseBegan: CFTimeInterval?
    private var pausedTotal: CFTimeInterval = 0
    private var running = false

    func start() {
        lock.lock()
        startedAt = CACurrentMediaTime()
        pauseBegan = nil
        pausedTotal = 0
        running = true
        lock.unlock()
    }

    func pause() {
        lock.lock()
        if running, pauseBegan == nil {
            pauseBegan = CACurrentMediaTime()
        }
        lock.unlock()
    }

    func resume() {
        lock.lock()
        if let pauseBegan {
            pausedTotal += CACurrentMediaTime() - pauseBegan
            self.pauseBegan = nil
        }
        lock.unlock()
    }

    var isPaused: Bool {
        lock.lock()
        defer { lock.unlock() }
        return pauseBegan != nil
    }

    func now() -> Double {
        lock.lock()
        defer { lock.unlock() }
        guard running else { return 0 }
        let current = CACurrentMediaTime()
        let pause = pausedTotal + (pauseBegan.map { current - $0 } ?? 0)
        return max(0, current - startedAt - pause)
    }
}
