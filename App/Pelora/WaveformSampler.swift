import AVFoundation
import Foundation

enum WaveformSampler {
    static func peaks(url: URL, buckets: Int = 180) -> [Float] {
        guard let file = try? AVAudioFile(forReading: url) else { return [] }
        let format = file.processingFormat
        let total = Int(file.length)
        guard total > 0 else { return [] }
        let chunk = AVAudioFrameCount(min(total, 4096))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return [] }
        var samples: [Float] = []
        samples.reserveCapacity(total)
        while file.framePosition < file.length {
            do {
                try file.read(into: buffer)
            } catch {
                break
            }
            guard let channel = buffer.floatChannelData?[0] else { break }
            let count = Int(buffer.frameLength)
            if count == 0 { break }
            for index in 0..<count {
                samples.append(abs(channel[index]))
            }
        }
        guard !samples.isEmpty else { return [] }
        let size = max(samples.count / max(buckets, 1), 1)
        var peaks: [Float] = []
        var index = 0
        while index < samples.count {
            let end = min(index + size, samples.count)
            peaks.append(samples[index..<end].max() ?? 0)
            index = end
        }
        return peaks
    }
}
