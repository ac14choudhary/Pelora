import AVFoundation
import Foundation

enum AssetWriterSupport {
    // PCM timing entries describe one frame. Only the cursor advances by
    // the duration of the entire buffer. The callback clock marks its end.
    static func appendPCM(_ sample: CMSampleBuffer, at elapsed: Double, to input: AVAssetWriterInput,
                          cursor: inout CMTime, standalone: Bool) {
        let count = CMSampleBufferGetNumSamples(sample)
        guard count > 0, input.isReadyForMoreMediaData,
              let format = CMSampleBufferGetFormatDescription(sample),
              let info = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              info.mFormatID == kAudioFormatLinearPCM, info.mSampleRate > 0 else { return }
        let rate = CMTimeScale(info.mSampleRate.rounded())
        let duration = CMTime(value: Int64(count), timescale: rate)
        let start = max(cursor, CMTime(seconds: elapsed, preferredTimescale: rate) - duration)
        // A standalone AAC writer can discard a nonzero first timestamp.
        // Preserve device startup latency even when the file is cleaned or extracted.
        if standalone && cursor == .zero && start > .zero {
            guard let silence = leadingSilence(format: format, frames: Int(start.value)),
                  input.append(silence) else { return }
            cursor = start
        }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: rate),
                                        presentationTimeStamp: start, decodeTimeStamp: .invalid)
        var retimed: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(
            allocator: kCFAllocatorDefault, sampleBuffer: sample, sampleTimingEntryCount: 1,
            sampleTimingArray: &timing, sampleBufferOut: &retimed
        ) == noErr, let retimed, input.append(retimed) else { return }
        cursor = start + duration
    }

    private static func leadingSilence(format: CMAudioFormatDescription, frames: Int) -> CMSampleBuffer? {
        guard let info = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee else { return nil }
        let planes = info.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0 ? 1 : Int(info.mChannelsPerFrame)
        let bytes = frames * Int(info.mBytesPerFrame) * planes
        var block: CMBlockBuffer?
        guard bytes > 0, CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes, blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil, offsetToData: 0, dataLength: bytes, flags: 0, blockBufferOut: &block
        ) == noErr, let block, CMBlockBufferFillDataBytes(with: 0, blockBuffer: block, offsetIntoDestination: 0,
                                                          dataLength: bytes) == noErr else { return nil }
        var silence: CMSampleBuffer?
        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format, sampleCount: frames,
            presentationTimeStamp: .zero, packetDescriptions: nil, sampleBufferOut: &silence
        ) == noErr else { return nil }
        return silence
    }


    /// `finishWriting()` async is macOS 15. The completion handler works on macOS 14.
    static func finish(_ writer: AVAssetWriter) async {
        let box = WriterBox(writer)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            box.writer.finishWriting {
                continuation.resume()
            }
        }
    }
}

private final class WriterBox: @unchecked Sendable {
    let writer: AVAssetWriter
    init(_ writer: AVAssetWriter) { self.writer = writer }
}
