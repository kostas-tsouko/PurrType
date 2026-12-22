import Foundation
import MLXAudioCore
import MLXAudioSTT

struct Transcription: Sendable {
    let text: String
    let tailSeconds: Double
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

    func prime() {
        guard let model else { return }
        // Pay the first Metal dispatch overhead before the user presses Record.
        let warm = model.makeStreamSession(transcriptionDelayMs: 240)
        let silence = [Float](repeating: 0, count: 3840)
        for _ in 0..<4 { warm.step(silence) }
        warm.finish()
    }

    func dictate(_ stream: AudioFeed, rate: Double, delay: Int, captureEnd:CaptureEnd, batchTail:Bool) async throws -> Transcription {
        guard let model else { throw CaptureFailure.model }
        try Task.checkCancellation()
        let resampler = try Mono16k(rate: rate)
        let session = model.makeStreamSession(transcriptionDelayMs: delay)
        var packets = Packets(milliseconds: 240)
        var batching = false
        var frames = 0
        var activity = Activity()
        for try await data in stream {
            try Task.checkCancellation()
            if batchTail && !batching && captureEnd.isSet {
                batching = true
                packets.finishInBatches()
            }
            let audio = try resampler.process(data)
            frames += audio.count
            activity.add(audio)
            try packets.append(audio) { chunk in
                try Task.checkCancellation()
                session.step(chunk)
            }
        }
        try Task.checkCancellation()
        guard frames >= 4000, activity.detected else {
            return Transcription(text: "", tailSeconds: 0)
        }
        let tailStart = ProcessInfo.processInfo.systemUptime
        let flushed = try resampler.process(nil)
        var tail = packets.drain()
        tail.append(contentsOf:flushed)
        if !tail.isEmpty { session.step(tail) }
        try Task.checkCancellation()
        session.finish()
        return Transcription(text: session.text.trimmingCharacters(in: .whitespacesAndNewlines),
                             tailSeconds: ProcessInfo.processInfo.systemUptime - tailStart)
    }
}
