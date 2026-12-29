import AVFoundation
import Foundation

enum VoiceCleaner {
    /// High-pass and a quiet-gate, written beside the original narration.
    static func cleanedCopy(of url: URL) throws -> URL {
        let input = try AVAudioFile(forReading: url)
        let format = input.processingFormat
        let frames = AVAudioFrameCount(input.length)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            return url
        }
        try input.read(into: buffer)
        guard let channels = buffer.floatChannelData else { return url }
        let count = Int(buffer.frameLength)
        let channelCount = Int(format.channelCount)
        let rate = Float(format.sampleRate)
        let rc = 1 / (2 * Float.pi * 120)
        let dt = 1 / max(rate, 1)
        let alpha = rc / (rc + dt)
        for channel in 0..<channelCount {
            var previousIn: Float = 0
            var previousOut: Float = 0
            let samples = channels[channel]
            for index in 0..<count {
                let sample = samples[index]
                let filtered = alpha * (previousOut + sample - previousIn)
                previousIn = sample
                previousOut = filtered
                let gated = abs(filtered) < 0.012 ? filtered * 0.25 : filtered
                samples[index] = max(-1, min(1, gated))
            }
        }
        let output = url.deletingLastPathComponent().appendingPathComponent("microphone-clean.caf")
        try? FileManager.default.removeItem(at: output)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let file = try AVAudioFile(forWriting: output, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: buffer)
        return output
    }
}
