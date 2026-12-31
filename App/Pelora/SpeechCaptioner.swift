import Foundation
import PeloraCore
import Speech

enum SpeechCaptioner {
    static let languages: [(id: String, name: String)] = SFSpeechRecognizer.supportedLocales().map {
        ($0.identifier, Locale.current.localizedString(forIdentifier: $0.identifier) ?? $0.identifier)
    }.sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }

    static func transcribe(audioURL: URL, takeID: UUID, localeID: String = "") async throws -> [CaptionCue] {
        let authorized = await requestAccess()
        guard authorized else { throw CaptionError.denied }
        let selected = localeID.isEmpty ? SFSpeechRecognizer() : SFSpeechRecognizer(locale: Locale(identifier: localeID))
        guard let recognizer = selected, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw CaptionError.unavailable
        }

        let request = SFSpeechURLRecognitionRequest(url: audioURL)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false

        let gate = ResumeGate()
        return try await withCheckedThrowingContinuation { continuation in
            recognizer.recognitionTask(with: request) { result, error in
                if let error {
                    gate.resume { continuation.resume(throwing: error) }
                    return
                }
                guard let result, result.isFinal else { return }
                let cues = result.bestTranscription.segments.map { segment in
                    CaptionCue(
                        takeID: takeID,
                        sourceStart: segment.timestamp,
                        sourceEnd: segment.timestamp + segment.duration,
                        text: segment.substring
                    )
                }
                gate.resume { continuation.resume(returning: cues) }
            }
        }
    }

    private static func requestAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}

private final class ResumeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false

    func resume(_ body: () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !resumed else { return }
        resumed = true
        body()
    }
}

enum CaptionError: LocalizedError {
    case denied
    case unavailable

    var errorDescription: String? {
        switch self {
        case .denied: return "Speech recognition permission was not granted."
        case .unavailable: return "On-device speech recognition is unavailable for this language. Check the Mac’s dictation languages or try another language."
        }
    }
}
