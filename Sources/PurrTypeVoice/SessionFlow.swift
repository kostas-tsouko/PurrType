import Foundation

// Main-actor value owned by Voice. Tokens from an older job cannot advance a new take.
struct SessionFlow {
    enum Phase:String { case idle, recording, draining, transcribed, formatted, delivering }
    private(set) var phase: Phase = .idle
    private(set) var id: UUID?

    mutating func begin(_ token:UUID) -> Bool {
        guard id == nil else { return false }
        id = token
        phase = .recording
        return true
    }
    mutating func advance(_ token:UUID, to next:Phase) -> Bool {
        guard id == token else { return false }
        switch (phase,next) {
        case (.recording,.draining),(.draining,.transcribed),(.transcribed,.formatted),(.formatted,.delivering):
            phase = next
            return true
        default: return false
        }
    }
    mutating func reset() { id = nil; phase = .idle }
}

enum Diagnostics {
    // Opt in with PURRTYPE_DIAGNOSTICS=1 or the matching macOS user default.
    private static let enabled = ProcessInfo.processInfo.environment["PURRTYPE_DIAGNOSTICS"] == "1"
        || UserDefaults.standard.bool(forKey:"developmentDiagnostics")
    // In-memory ring of recent events for the opt-in diagnostics report.
    // Metrics only — never transcript content. Recorded locally always;
    // leaves the Mac only when the user exports a report.
    private static let lock = NSLock()
    private static var ring = [String]()
    static let ringLimit = 100

    static func event(_ phase:String, _ metrics:@autoclosure () -> String = "") {
        let m = metrics()
        let line = m.isEmpty ? phase : phase + " " + m
        lock.lock()
        ring.append(line)
        if ring.count > ringLimit { ring.removeFirst(ring.count - ringLimit) }
        lock.unlock()
        if enabled { NSLog("PurrType %@ %@", phase, m) }
    }

    static func recentEvents() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return ring
    }
}

enum ClipboardGuard {
    static func ready(_ text:String, readBack:String?, staged:Int?, current:Int) -> Bool {
        !text.isEmpty && staged == current && readBack?.utf8.elementsEqual(text.utf8) == true
    }
}
