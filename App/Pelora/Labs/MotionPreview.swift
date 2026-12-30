import CoreGraphics
import Foundation
import PeloraCore

/// One independent producer per playing film. The screen never queues behind a
/// series of brush frames, even when seeking or changing effects mid-playback.
final class MotionPreview {
    private struct Key: Equatable, Sendable {
        let motion: MotionBackground
        let size: CGSize
        let blur: Double
    }

    /// Only the worker writes the image. The group publishes it to the render
    /// actor once, and the bitmap stays immutable for the rest of its lifetime.
    private final class Job: @unchecked Sendable {
        let key: Key
        let time: Double
        // Allow the GPU up to 10 ms of the 16.7 ms frame interval, including
        // time already spent decoding. Reserve the rest for overlays and display.
        let deadline = DispatchTime.now() + .milliseconds(10)
        let group = DispatchGroup()
        private(set) var image: CGImage?

        init(key: Key, time: Double) {
            self.key = key
            self.time = time
        }

        var ready: Bool { group.wait(timeout: .now()) == .success }

        func draw(using renderer: LabBackgroundRenderer?) {
            let width = Int(key.size.width), height = Int(key.size.height)
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  renderer?.draw(key.motion, at: time, into: context) == true,
                  let result = context.makeImage() else { return }
            if key.blur > 0.02 {
                image = MetalScale.blurred(result, radius: 2 + key.blur * 18) ?? result
            } else {
                image = result
            }
        }
    }

    private let worker = DispatchQueue(label: "app.pelora.preview.motion", qos: .userInitiated)
    private lazy var renderer = LabBackgroundRenderer.shared?.makeWorker()
    private var pending: Job?
    private var latest: Job?
    private var switching: Job?

    func endPlayback() {
        pending = nil
        latest = nil
        switching = nil
    }

    func prepare(_ motion: MotionBackground, time: Double, size: CGSize, blur: Double) {
        switching = nil
        let key = Key(motion: motion, size: size, blur: blur)
        if let pending {
            if pending.ready {
                latest = pending
            } else if pending.key == key, (0...0.1).contains(time - pending.time) {
                return
            } else {
                // Only a discontinuity can invalidate a running job. Retire it
                // before changing resources rather than growing a queue of seeks.
                pending.group.wait()
                latest = nil
            }
            self.pending = nil
        }
        if let latest, latest.image != nil {
            let sameEffect = latest.key == key
            if sameEffect && (motion.speed == 0 || time == latest.time) { return }
            // A preset can take a frame to warm up. Keep the previous background
            // behind the advancing video only during uninterrupted playback.
            let elapsed = time - latest.time
            if latest.key.size != size || elapsed < 0 || elapsed > 0.05 || motion.speed == 0 {
                self.latest = nil
            }
        }
        let job = Job(key: key, time: time)
        if let latest, latest.key.motion.preset != key.motion.preset {
            // Let this tick scale its video before loading a new brush set.
            switching = job
        } else {
            start(job)
        }
    }

    private func start(_ job: Job) {
        pending = job
        let renderer = renderer
        worker.async(group: job.group) {
            autoreleasepool { job.draw(using: renderer) }
        }
    }

    func frame() -> CGImage? {
        if let switching {
            self.switching = nil
            start(switching)
            return latest?.image
        }
        if let pending {
            if let previous = latest?.image {
                if pending.group.wait(timeout: pending.deadline) == .timedOut { return previous }
            } else {
                pending.group.wait()
            }
            latest = pending
            self.pending = nil
        }
        return latest?.image
    }
}
