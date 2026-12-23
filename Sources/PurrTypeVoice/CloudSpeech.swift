import Foundation

// Skeleton for the Mistral Voxtral 3.1 realtime cloud engine (CloudConfig).
// It streams nothing yet: it validates configuration and fails fast so Voice
// can fall back to the on-device engine with the microphone stream untouched.
//
// INVARIANT: this actor must throw BEFORE consuming the audio stream.
// AudioFeed is a single-consumer AsyncThrowingStream — a mid-stream failure
// cannot be retried locally. When the real WebSocket implementation lands,
// tee the stream into a replay buffer first (DictationStream already retains
// each take for its own bounded replay).
actor CloudSpeech {
    func dictate(_ stream: AudioFeed, rate: Double, delay: Int,
                 captureEnd: CaptureEnd, batchTail: Bool) async throws -> Transcription {
        guard CloudConfig.isConfigured else { throw CloudError.missingAPIKey }
        // TODO: connect to CloudConfig.realtimeEndpoint with
        // Authorization: Bearer <apiKey>, model = CloudConfig.realtimeModel.
        // Resample with Mono16k exactly like Speech.dictate, stream 16 kHz PCM
        // chunks as they arrive, collect partial transcripts, flush when
        // captureEnd fires, and return a Transcription.
        throw CloudError.notImplemented
    }
}
