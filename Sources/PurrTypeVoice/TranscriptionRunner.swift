import Foundation

// A consumed audio stream cannot be read twice. Cloud failures carry samples for local replay.
enum TranscriptionRunner {
    struct Request {
        let stream: AudioFeed
        let rate: Double
        let delay: Int
        let captureEnd: CaptureEnd
        let batchTail: Bool
        let contextBias: [String]
        let engine: EngineChoice
    }

    struct Outcome {
        let transcription: Transcription
        let usedCloudFallback: Bool
        let reloadedModel: Bool
    }

    static func run(_ request: Request, speech: Speech, cloud: CloudSpeech) async throws -> Outcome {
        guard request.engine == .cloud else {
            let transcription = try await speech.dictate(request.stream, rate: request.rate,
                                                         delay: request.delay,
                                                         captureEnd: request.captureEnd,
                                                         batchTail: request.batchTail)
            return Outcome(transcription: transcription, usedCloudFallback: false, reloadedModel: false)
        }
        do {
            let transcription = try await cloud.dictate(request.stream, rate: request.rate,
                                                        delay: request.delay,
                                                        captureEnd: request.captureEnd,
                                                        batchTail: request.batchTail,
                                                        contextBias: request.contextBias)
            return Outcome(transcription: transcription, usedCloudFallback: false, reloadedModel: false)
        } catch let failure as CloudFailure {
            // Automatic fallback. When the cloud engine consumed audio,
            // replay its buffered 16 kHz samples through the on-device
            // engine; otherwise the stream is untouched.
            Diagnostics.event("engine", "cloudFailed=true replaySamples=\(failure.replaySamples?.count ?? 0)")
            var reloaded = false
            if !(await speech.isLoaded) {
                try await speech.load()
                await speech.prime()
                reloaded = true
            }
            let transcription: Transcription
            if let samples = failure.replaySamples, !samples.isEmpty {
                transcription = try await speech.dictateBuffered(samples, delay: request.delay)
            } else {
                transcription = try await speech.dictate(request.stream, rate: request.rate,
                                                         delay: request.delay,
                                                         captureEnd: request.captureEnd,
                                                         batchTail: request.batchTail)
            }
            return Outcome(transcription: transcription, usedCloudFallback: true,
                           reloadedModel: reloaded)
        }
    }
}
