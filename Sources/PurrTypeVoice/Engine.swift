import Foundation

// MARK: Transcription engine routing (skeleton)
//
// Three modes, persisted in UserDefaults:
//   local — on-device Voxtral only (default: private, offline, free)
//   auto  — on-device unless memory pressure is high; then offers cloud once
//   cloud — always stream to Mistral Voxtral 3.1 (needs MISTRAL_API_KEY)
//
// The cloud engine (CloudSpeech.swift) is a stub that validates configuration
// and fails fast; Voice falls back to the on-device engine automatically.

enum EngineMode: String, Sendable {
    case local, auto, cloud

    static let defaultsKey = "engineMode"

    static func stored() -> EngineMode {
        EngineMode(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "local") ?? .local
    }
}

enum CloudConsent: String, Sendable {
    case undecided, accepted, declined, neverAsk

    static let defaultsKey = "cloudConsent"

    static func stored() -> CloudConsent {
        CloudConsent(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "undecided") ?? .undecided
    }

    func store() {
        UserDefaults.standard.set(rawValue, forKey: Self.defaultsKey)
    }
}

enum MemoryLevel: Int, Comparable, Sendable {
    case normal = 0, warning = 1, critical = 2

    static func < (lhs: MemoryLevel, rhs: MemoryLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    var label: String {
        switch self {
        case .normal: return "normal"
        case .warning: return "low"
        case .critical: return "critical"
        }
    }
}

enum EngineChoice: Equatable, Sendable {
    case local, cloud
}

struct EngineDecision: Equatable, Sendable {
    let engine: EngineChoice
    let askAboutCloud: Bool
    let note: String?
}

// Pure decision table — unit tested in Tests/EngineTests.swift.
// Voice applies it once per take in begin(); the cloud stub then either
// runs (future) or fails fast and the take continues on-device.
enum EngineRouter {
    static func decide(mode: EngineMode, consent: CloudConsent,
                       pressure: MemoryLevel, cloudReady: Bool) -> EngineDecision {
        switch mode {
        case .local:
            return EngineDecision(engine: .local, askAboutCloud: false, note: nil)
        case .cloud:
            guard cloudReady else {
                return EngineDecision(engine: .local, askAboutCloud: false,
                                      note: "Cloud needs MISTRAL_API_KEY · used on-device")
            }
            return EngineDecision(engine: .cloud, askAboutCloud: false, note: nil)
        case .auto:
            guard cloudReady else {
                let note = pressure >= .warning ? "Memory low · cloud needs MISTRAL_API_KEY" : nil
                return EngineDecision(engine: .local, askAboutCloud: false, note: note)
            }
            guard pressure >= .warning else {
                return EngineDecision(engine: .local, askAboutCloud: false, note: nil)
            }
            switch consent {
            case .accepted:
                return EngineDecision(engine: .cloud, askAboutCloud: false, note: "Memory low · cloud take")
            case .undecided:
                // This take stays on-device; Voice offers cloud once it ends.
                return EngineDecision(engine: .local, askAboutCloud: true,
                                      note: "Memory low · on-device for this take")
            case .declined, .neverAsk:
                return EngineDecision(engine: .local, askAboutCloud: false,
                                      note: "Memory low · cloud declined")
            }
        }
    }
}

// MARK: Cloud configuration (skeleton)

enum CloudConfig {
    // Supplied through the app's environment. Apps launched from Finder or
    // Spotlight do not inherit a shell's environment — launch from a
    // Terminal with the variable set (bash run.sh inherits it), or set it
    // via launchctl for Finder launches.
    static var apiKey: String? {
        let env = ProcessInfo.processInfo.environment
        for name in ["MISTRAL_API_KEY", "PURRTYPE_MISTRAL_API_KEY"] {
            if let value = env[name], !value.isEmpty { return value }
        }
        return nil
    }

    static var isConfigured: Bool { apiKey != nil }

    // Voxtral 3.1 realtime streaming over WebSocket (verified against the
    // live API, December 2026). Model goes in the query string.
    static let realtimeModel = "voxtral-mini-transcribe-realtime-3-1"
    static let realtimeEndpoint = "wss://api.mistral.ai/v1/audio/transcriptions/realtime"

    static func realtimeURL() -> URL? {
        URL(string: realtimeEndpoint + "?model=" + realtimeModel)
    }
}

// Every cloud failure carries the 16 kHz mono samples consumed before the
// failure, so Voice can replay them through the on-device engine. nil means
// the microphone stream was never touched and can still be read directly.
struct CloudFailure: Error {
    let reason: String
    let replaySamples: [Float]?
}

/// Float samples (-1...1) to little-endian signed 16-bit PCM (pcm_s16le).
/// Out-of-range samples clamp. Pure and unit tested.
func pcmS16LE(_ samples: [Float]) -> Data {
    var data = Data(capacity: samples.count * 2)
    for sample in samples {
        let clamped = max(-1.0, min(1.0, sample))
        let value = UInt16(bitPattern: Int16((clamped * 32767.0).rounded()))
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }
    return data
}
