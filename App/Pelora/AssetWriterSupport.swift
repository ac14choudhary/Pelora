import AVFoundation
import Foundation

enum AssetWriterSupport {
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
