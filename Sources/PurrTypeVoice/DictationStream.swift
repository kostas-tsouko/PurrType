import Foundation

// The model is owned by Speech. This small boundary also permits deterministic
// tests of the exact production packetizer and early-end recovery on other hosts.
protocol StreamReader: AnyObject {
    var ended: Bool { get }
    var tokenCount: Int { get }
    var transcript: String { get }
    func ingest(_ audio: [Float])
    func finalize()
}

enum StreamFault: Error, LocalizedError {
    case closed, frameMismatch, empty
    var errorDescription: String? {
        switch self {
        case .closed: return "Recording was already finalized."
        case .frameMismatch: return "Audio was interrupted. Check the microphone and retry."
        case .empty: return "Speech detected but Voxtral returned no text. Please retry."
        }
    }
}

struct Transcription: Sendable {
    enum Status: Sendable { case final, replayed, incomplete }
    let text: String
    let status: Status
    let frames: Int
    let tokens: Int
    let tailSeconds: Double
    var requiresReview: Bool { status != .final }
}

final class DictationStream {
    static let maxSeconds = 240
    static let maxTokens = 4096
    private let make: () -> StreamReader
    private var reader: StreamReader?
    private var packets = Packets(milliseconds:240)
    private var activity = Activity()
    private var endedEarly = false
    private var closed = false
    // At 16 kHz, four minutes occupy about 15 MB. Retain only for the life
    // of this take so we can replay audio the decoder would otherwise ignore.
    private var samples = [Float]()
    private var delivered = 0

    init(make:@escaping () -> StreamReader) {
        self.make = make
        reader = make()
    }
    var partial: String { reader?.transcript ?? "" }

    func append(_ audio:[Float], batching:Bool = false) throws {
        guard !closed else { throw StreamFault.closed }
        try Task.checkCancellation()
        activity.add(audio)
        samples.append(contentsOf:audio)
        if batching { packets.finishInBatches() }
        try packets.append(audio) { chunk in try self.feed(chunk) }
    }

    private func feed(_ chunk:[Float]) throws {
        try Task.checkCancellation()
        guard let reader, !chunk.isEmpty, !endedEarly else { return }
        guard !reader.ended else { endedEarly = true; return }
        reader.ingest(chunk)
        delivered += chunk.count
        endedEarly = reader.ended
    }

    // Voxtral produces one time step per 1,280 samples, including non-text
    // tokens. EOS while stepping is different from EOS on the final pad.
    private func suspect(_ model:StreamReader, frames:Int) -> Bool {
        model.tokenCount >= Self.maxTokens ||
        model.tokenCount + 8 < frames / 1280
    }

    private func settleInitial() throws -> (text:String,tokens:Int,needsReplay:Bool) {
        guard let model = reader else { throw StreamFault.closed }
        if !endedEarly { model.finalize() }
        try Task.checkCancellation()
        let text = model.transcript
        return (text,model.tokenCount,endedEarly || delivered != samples.count ||
            suspect(model,frames:samples.count) ||
            (activity.detected && text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
    }

    func finish(flushed:[Float], expectedFrames:Int) throws -> Transcription {
        guard !closed, reader != nil else { throw StreamFault.closed }
        closed = true
        try Task.checkCancellation()
        let start = ProcessInfo.processInfo.systemUptime
        samples.append(contentsOf:flushed)
        activity.add(flushed)
        var tail = packets.drain()
        tail.append(contentsOf:flushed)
        try feed(tail)
        guard abs(expectedFrames - samples.count) <= 160 else { throw StreamFault.frameMismatch }
        let (initial,tokens,needsReplay) = try settleInitial()
        var text = initial
        var status = Transcription.Status.final
        var finalTokens = tokens
        if !activity.detected && initial.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
            text = ""
        } else if needsReplay {
            reader = nil
            let result = try replay()
            finalTokens = result.tokens
            // If the retry is also incomplete, preserve the longer available
            // candidate. Never concatenate overlapping decodes.
            if !result.text.isEmpty && (result.complete || result.text.count >= initial.count) {
                text = result.text
            }
            status = result.complete && !result.text.isEmpty ? .replayed : .incomplete
        }
        try Task.checkCancellation()
        if activity.detected && text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { throw StreamFault.empty }
        // Never auto-deliver possible hallucinations on silence.
        if !activity.detected && !text.isEmpty { status = .incomplete }
        return Transcription(text:text,status:status,frames:samples.count,tokens:finalTokens,
                             tailSeconds:ProcessInfo.processInfo.systemUptime-start)
    }

    // One bounded retry. Cut near a quiet 20 ms window, never delete silence
    // or mix the original prefix with a second decode of the same audio.
    private func replay() throws -> (text:String, complete:Bool, tokens:Int) {
        var offset = 0, tokens = 0
        var complete = true
        var parts = [String]()
        let strideSize = min(16_000 * 12,max(16_000 * 2,samples.count / 2))
        while offset < samples.count {
            try Task.checkCancellation()
            var end = samples.count
            if samples.count - offset > strideSize + 16_000 {
                let center = offset + strideSize
                let candidates = stride(from:center-8000,to:center+8000,by:320)
                var lowest = Float.infinity
                for pos in candidates {
                    let power = samples[pos..<(pos+320)].reduce(Float.zero) { $0 + $1*$1 }
                    if power < lowest { end = pos+160; lowest = power }
                }
            }
            let decoder = make()
            var gate = Activity()
            for index in stride(from:offset,to:end,by:7680) {
                try Task.checkCancellation()
                let chunk = Array(samples[index..<min(end,index+7680)])
                gate.add(chunk)
                if !decoder.ended { decoder.ingest(chunk) }
                if decoder.ended { complete = false }
            }
            if !decoder.ended { decoder.finalize() }
            let body = decoder.transcript.trimmingCharacters(in:.whitespacesAndNewlines)
            tokens += decoder.tokenCount
            if suspect(decoder,frames:end-offset) || (gate.detected && body.isEmpty) { complete = false }
            if !body.isEmpty { parts.append(body) }
            offset = end
        }
        return (parts.joined(separator:" "),complete,tokens)
    }
}
