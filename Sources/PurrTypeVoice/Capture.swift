import AVFoundation
import Foundation

enum CaptureFailure: LocalizedError {
    case unavailable, interrupted, tooSlow, format, model
    var errorDescription: String? {
        switch self {
        case .unavailable: return "Check the selected microphone, then try again."
        case .interrupted: return "Audio input stopped or changed. Please try again."
        case .tooSlow: return "Audio was arriving faster than the buffer could hold. Try a shorter sentence."
        case .format: return "Audio conversion failed. Try the built-in microphone."
        case .model: return "Load the speech model before recording."
        }
    }
}

typealias AudioFeed = AsyncThrowingStream<[Float], Error>

// The tap runs on an audio thread. It never waits for the model or the UI.
private final class TapSink: @unchecked Sendable {
    let output: AudioFeed.Continuation
    let rate: Double
    private let lock = NSLock()
    private var level = 0.0
    private var frames = 0
    private var closed = false

    init(_ output: AudioFeed.Continuation, rate: Double) {
        self.output = output
        self.rate = rate
    }

    var reading: (level: Double, count: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (level, frames)
    }

    // Finish cannot overtake the final tap between counting and yielding it.
    func seal(_ end:CaptureEnd) {
        lock.lock()
        defer { lock.unlock() }
        closed = true
        end.seal(frames:frames)
        output.finish()
    }

    func receive(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { return }
        guard buffer.format.sampleRate == rate, let channel = buffer.floatChannelData?[0] else {
            output.finish(throwing: CaptureFailure.interrupted)
            return
        }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        let samples = Array(UnsafeBufferPointer(start: channel, count: count))
        var power: Float = 0
        for sample in samples { power += sample * sample }
        let db = 10.0 * log10(max(1e-12, Double(power) / Double(count)))
        level = min(1.0, max(0.0, (db + 55.0) / 48.0))
        frames += count
        if case .dropped = output.yield(samples) {
            output.finish(throwing: CaptureFailure.tooSlow)
        }
    }
}

// One engine per recording. Only the main thread starts and stops the engine.
final class Microphone {
    private let engine = AVAudioEngine()
    private let sink: TapSink
    private var installed = false
    // 16,384 nominal 1,024-frame packets cover four minutes at common
    // microphone rates. Overflow still reports an error, never a partial success.
    static let bufferLimit = 16_384
    let captureEnd = CaptureEnd()
    let stream: AudioFeed
    let rate: Double
    var reading: (level: Double, count: Int) { sink.reading }
    var running: Bool { engine.isRunning }

    init() throws {
        let pair = AudioFeed.makeStream(bufferingPolicy: .bufferingOldest(Self.bufferLimit))
        stream = pair.stream
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0,
              format.commonFormat == .pcmFormatFloat32, !format.isInterleaved else {
            throw CaptureFailure.unavailable
        }
        rate = format.sampleRate
        let target = TapSink(pair.continuation, rate: format.sampleRate)
        sink = target
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            target.receive(buffer)
        }
        installed = true
        do {
            engine.prepare()
            try engine.start()
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        guard installed else { return }
        installed = false
        captureEnd.mark()
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        sink.seal(captureEnd)
    }

    deinit { stop() }
}

// Reuse the same resampler for the utterance so filter history crosses tap boundaries.
final class Mono16k {
    private let native: AVAudioFormat
    private let target: AVAudioFormat
    private let converter: AVAudioConverter?

    init(rate: Double) throws {
        guard let input = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let output = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1) else {
            throw CaptureFailure.format
        }
        native = input
        target = output
        converter = rate == 16_000 ? nil : AVAudioConverter(from: input, to: output)
        if rate != 16_000 && converter == nil { throw CaptureFailure.format }
    }

    // A nil packet marks the end of microphone input. Drain the filter before finalizing.
    func process(_ packet: [Float]?) throws -> [Float] {
        guard let converter else { return packet ?? [] }
        var input: AVAudioPCMBuffer?
        if let packet {
            guard !packet.isEmpty else { return [] }
            let n = AVAudioFrameCount(packet.count)
            guard let block = AVAudioPCMBuffer(pcmFormat: native, frameCapacity: n),
                  let dest = block.floatChannelData?[0] else { throw CaptureFailure.format }
            block.frameLength = n
            packet.withUnsafeBufferPointer { source in
                if let p = source.baseAddress { dest.update(from: p, count: source.count) }
            }
            input = block
        }
        let estimate = ceil(Double(packet?.count ?? 0) * 16_000 / native.sampleRate)
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(estimate + 512)) else {
            throw CaptureFailure.format
        }
        var result: [Float] = []
        var sent = false
        for _ in 0..<8 {
            output.frameLength = 0
            var error: NSError?
            let state = converter.convert(to: output, error: &error) { _, flag in
                if let input, !sent {
                    sent = true
                    flag.pointee = .haveData
                    return input
                }
                flag.pointee = packet == nil ? .endOfStream : .noDataNow
                return nil
            }
            if let error { throw error }
            guard state != .error, let samples = output.floatChannelData?[0] else { throw CaptureFailure.format }
            result.append(contentsOf: UnsafeBufferPointer(start: samples, count: Int(output.frameLength)))
            if state == .endOfStream {
                guard packet == nil else { throw CaptureFailure.format }
                return result
            }
            if packet != nil && sent && (state == .inputRanDry || output.frameLength == 0) { return result }
        }
        throw CaptureFailure.format
    }
}
