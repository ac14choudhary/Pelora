import AVFoundation
import Foundation

struct TakeWaveform {
    var microphone: [Float] = []
    var video: [Float] = []
    var isEmpty: Bool { microphone.isEmpty && video.isEmpty }
}

enum WaveformSampler {
    #if compiler(>=6.2)
    @concurrent
    #endif
    static func peaks(url: URL, buckets: Int = 180) async -> [Float] {
        guard let file = try? AVAudioFile(forReading: url) else { return [] }
        let format = file.processingFormat
        let total = Int(file.length)
        guard total > 0 else { return [] }
        let chunk = AVAudioFrameCount(min(total, 4096))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return [] }
        // Stream directly into the display buckets, even for hour-long movies.
        let stride = max(1, Int(ceil(Double(total) / Double(max(1, buckets)))))
        var peaks: [Float] = []
        while file.framePosition < file.length {
            guard !Task.isCancelled else { return [] }
            let start = Int(file.framePosition)
            do {
                try file.read(into: buffer)
            } catch {
                break
            }
            guard let channel = buffer.floatChannelData?[0] else { break }
            let count = Int(buffer.frameLength)
            if count == 0 { break }
            for index in 0..<count {
                let bucket = (start + index) / stride
                if bucket >= peaks.count { peaks.append(0) }
                peaks[peaks.count - 1] = max(peaks[peaks.count - 1], abs(channel[index]))
            }
        }
        return peaks
    }
}
