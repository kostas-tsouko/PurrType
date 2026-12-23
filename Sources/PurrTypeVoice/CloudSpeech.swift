import Foundation

// Mistral Voxtral 3.1 realtime cloud engine (WebSocket).
// Protocol: docs.mistral.ai/studio/audio/speech-to-text/transcribe-in-realtime
//   connect (Authorization: Bearer) -> session.created
//   -> session.update -> session.updated
//   -> input_audio.append {audio: base64 pcm_s16le}   <- TEXT frames only;
//   <- transcription.text.delta {text} (append-only)     the server ignores
//   -> input_audio.end -> transcription.done {text}       binary frames.
// target_streaming_delay_ms mirrors the local Fast/Balanced delay (240/480).
// context_bias carries the user's vocabulary written forms.
//
// Every failure throws CloudFailure carrying the 16 kHz samples consumed so
// far, so Voice can replay them through the on-device engine. AudioFeed is
// single-consumer, so once streaming starts the stream itself is gone.
actor CloudSpeech {
    private var socket: URLSessionWebSocketTask?
    private var buffered = [Float]()   // all 16 kHz samples consumed (replay)
    private var pending = [Float]()     // not yet sent, bucketed to 100 ms

    func dictate(_ stream: AudioFeed, rate: Double, delay: Int,
                 captureEnd: CaptureEnd, batchTail: Bool,
                 contextBias: [String]) async throws -> Transcription {
        buffered = []
        pending = []
        guard let url = CloudConfig.realtimeURL(), let key = CloudConfig.apiKey else {
            throw CloudFailure(reason: "missing API key", replaySamples: nil)
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let socket = URLSession(configuration: .default).webSocketTask(with: request)
        self.socket = socket
        socket.resume()
        defer {
            socket.cancel(with: .goingAway, reason: nil)
            self.socket = nil
        }
        do {
            guard let created = try await Self.receive(socket),
                  created["type"] as? String == "session.created" else {
                throw CloudFailure(reason: "no session.created", replaySamples: nil)
            }
            var session: [String: Any] = [
                "audio_format": ["encoding": "pcm_s16le", "sample_rate": 16000],
                "target_streaming_delay_ms": delay
            ]
            if !contextBias.isEmpty { session["context_bias"] = contextBias }
            try await Self.send(socket, ["type": "session.update", "session": session])
            guard let updated = try await Self.receive(socket),
                  updated["type"] as? String == "session.updated" else {
                throw CloudFailure(reason: "no session.updated", replaySamples: nil)
            }

            // Pump collects server events while this task streams audio.
            let (events, continuation) = AsyncStream<[String: Any]>.makeStream()
            let pump = Task { await Self.pump(socket, into: continuation) }
            let watchdog = Task {
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                continuation.finish()
            }
            defer { pump.cancel(); watchdog.cancel() }

            // Stream audio as it arrives; retain everything for replay.
            let resampler = try Mono16k(rate: rate)
            do {
                for try await data in stream {
                    try Task.checkCancellation()
                    let chunk = try resampler.process(data)
                    buffered.append(contentsOf: chunk)
                    pending.append(contentsOf: chunk)
                    try await flushPending(socket, force: false)
                }
                let tail = try resampler.process(nil)
                buffered.append(contentsOf: tail)
                pending.append(contentsOf: tail)
                try await flushPending(socket, force: true)
                try await Self.send(socket, ["type": "input_audio.end"])
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw CloudFailure(reason: "audio stream: \(error.localizedDescription)",
                                   replaySamples: buffered)
            }
            let endAt = ProcessInfo.processInfo.systemUptime

            var deltas = ""
            var doneText: String?
            var failure: String?
            for await event in events {
                switch event["type"] as? String {
                case "transcription.text.delta":
                    if let text = event["text"] as? String { deltas += text }
                case "transcription.done":
                    doneText = event["text"] as? String
                case "error":
                    failure = (event["error"] as? [String: Any])?["message"] as? String ?? "unknown"
                default:
                    break
                }
                if doneText != nil || failure != nil { break }
            }
            if let failure {
                throw CloudFailure(reason: failure, replaySamples: buffered)
            }
            guard let final = doneText ?? (deltas.isEmpty ? nil : deltas) else {
                throw CloudFailure(reason: "empty transcript", replaySamples: buffered)
            }
            return Transcription(text: final, status: .final, frames: buffered.count, tokens: 0,
                                 tailSeconds: ProcessInfo.processInfo.systemUptime - endAt)
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as CloudFailure {
            throw failure
        } catch {
            throw CloudFailure(reason: error.localizedDescription,
                               replaySamples: buffered.isEmpty ? nil : buffered)
        }
    }

    // Send pending audio in 100 ms (1600-sample) buckets; force sends the rest.
    private func flushPending(_ socket: URLSessionWebSocketTask, force: Bool) async throws {
        let bucket = 1600
        while pending.count >= bucket || (force && !pending.isEmpty) {
            let count = min(bucket, pending.count)
            let chunk = Array(pending.prefix(count))
            pending.removeFirst(count)
            try await Self.send(socket, [
                "type": "input_audio.append",
                "audio": pcmS16LE(chunk).base64EncodedString()
            ])
        }
    }

    private static func send(_ socket: URLSessionWebSocketTask, _ object: [String: Any]) async throws {
        let data = try JSONSerialization.data(withJSONObject: object)
        let text = String(decoding: data, as: UTF8.self)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            socket.send(.string(text)) { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    private static func receive(_ socket: URLSessionWebSocketTask) async throws -> [String: Any]? {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[String: Any]?, Error>) in
            socket.receive { result in
                switch result {
                case .success(let message):
                    switch message {
                    case .data(let data):
                        continuation.resume(returning: try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                    case .string(let string):
                        continuation.resume(returning: try? JSONSerialization.jsonObject(with: Data(string.utf8)) as? [String: Any])
                    @unknown default:
                        continuation.resume(returning: nil)
                    }
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func pump(_ socket: URLSessionWebSocketTask,
                             into continuation: AsyncStream<[String: Any]>.Continuation) async {
        while !Task.isCancelled {
            do {
                guard let event = try await receive(socket) else { break }
                let type = event["type"] as? String ?? ""
                continuation.yield(event)
                if type == "transcription.done" || type == "error" { break }
            } catch {
                continuation.yield(["type": "error",
                                    "error": ["message": error.localizedDescription]])
                break
            }
        }
        continuation.finish()
    }
}
