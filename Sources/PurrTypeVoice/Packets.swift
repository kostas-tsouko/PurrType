import Foundation

// Feed aligned units to Voxtral. Keep any fractional chunk until the next tap or Stop.
struct Packets {
    private var pending: [Float] = []
    private var size: Int
    // Once capture ends there is no benefit in waiting on every live-sized
    // batch separately. Only combine queued samples. Never pad or drop them.
    mutating func finishInBatches() { size = 960 * 16 }
    init(milliseconds: Int) {
        precondition(milliseconds > 0 && milliseconds % 80 == 0)
        size = milliseconds * 16
        pending.reserveCapacity(size)
    }
    mutating func append(_ chunk: [Float], consume: ([Float]) throws -> Void) rethrows {
        pending.append(contentsOf: chunk)
        while pending.count >= size {
            try consume(Array(pending.prefix(size)))
            pending.removeFirst(size)
        }
    }
    mutating func drain() -> [Float] {
        let tail = pending
        pending.removeAll()
        return tail
    }
}

// Reject empty input and isolated clicks. This is a level gate, not a speech classifier.
struct Activity {
    private var count = 0
    private var power: Float = 0
    private var active = 0
    var detected: Bool { active >= 5 }
    mutating func add(_ samples:[Float]) {
        guard !detected else { return }
        for sample in samples {
            power += sample * sample
            count += 1
            if count == 320 {
                if power > 320 * 0.003 * 0.003 { active += 1 }
                count = 0
                power = 0
            }
        }
    }
}

// A single monotonic signal per recording. Audio remains in its existing stream.
final class CaptureEnd: @unchecked Sendable {
    private let lock = NSLock()
    private var ended = false
    private var total: Int?
    func mark() { lock.lock(); ended = true; lock.unlock() }
    func seal(frames:Int) { lock.lock(); total = frames; lock.unlock() }
    var frameCount: Int? {
        lock.lock()
        defer { lock.unlock() }
        return total
    }
    var isSet: Bool {
        lock.lock()
        defer { lock.unlock() }
        return ended
    }
}
