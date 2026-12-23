import Foundation
import MLXAudioCore
import MLXAudioSTT

extension VoxtralRealtimeStreamSession: StreamReader {
    var ended: Bool { isFinished }
    var tokenCount: Int { tokens.count }
    var transcript: String { text }
    func ingest(_ audio:[Float]) { _ = step(audio) }
    func finalize() { _ = finish() }
}

struct RecognitionFailure: Error {
    let partial: String
    let reason: String
}

// Only this actor touches the model. The microphone and AppKit stay responsive during decode.
actor Speech {
    private var model: VoxtralRealtimeModel?

    func load() async throws {
        if model == nil {
            model = try await VoxtralRealtimeModel.fromPretrained(
                "mlx-community/Voxtral-Mini-4B-Realtime-2602-4bit"
            )
        }
    }

    var isLoaded: Bool { model != nil }

    // Explicit cloud mode frees the on-device model (~3 GB). A later local
    // take reloads on demand through load(). Weights are released by ARC.
    func unload() {
        model = nil
    }

    func prime() {
        guard let model else { return }
        // Pay the first Metal dispatch overhead before the user presses Record.
        let warm = model.makeStreamSession(transcriptionDelayMs: 240)
        let silence = [Float](repeating: 0, count: 3840)
        for _ in 0..<4 { warm.step(silence) }
        warm.finish()
    }

    // Replay already-resampled 16 kHz samples (cloud fallback) through the
    // same DictationStream pipeline as a live take.
    func dictateBuffered(_ samples: [Float], delay: Int) async throws -> Transcription {
        guard let model else { throw CaptureFailure.model }
        try Task.checkCancellation()
        let decoder = DictationStream {
            model.makeStreamSession(maxTokens: DictationStream.maxTokens, transcriptionDelayMs: delay)
        }
        var index = 0
        while index < samples.count {
            try Task.checkCancellation()
            let end = min(index + 3840, samples.count)
            try decoder.append(Array(samples[index..<end]))
            index = end
        }
        return try decoder.finish(flushed: [], expectedFrames: samples.count)
    }

    func dictate(_ stream: AudioFeed, rate: Double, delay: Int, captureEnd:CaptureEnd, batchTail:Bool) async throws -> Transcription {
        guard let model else { throw CaptureFailure.model }
        try Task.checkCancellation()
        let resampler = try Mono16k(rate: rate)
        let decoder = DictationStream {
            model.makeStreamSession(maxTokens:DictationStream.maxTokens,transcriptionDelayMs:delay)
        }
        var frames = 0
        do {
            for try await data in stream {
                try Task.checkCancellation()
                frames += data.count
                try decoder.append(resampler.process(data), batching:batchTail && captureEnd.isSet)
            }
            try Task.checkCancellation()
            guard captureEnd.frameCount == frames else { throw StreamFault.frameMismatch }
            let expected = Int((Double(frames) * 16000 / rate).rounded())
            return try decoder.finish(flushed:resampler.process(nil),expectedFrames:expected)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw RecognitionFailure(partial:decoder.partial,reason:error.localizedDescription)
        }
    }
}
