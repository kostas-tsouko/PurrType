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

    // Voxtral 3.1 realtime streaming (public preview, December 2026).
    static let realtimeModel = "voxtral-mini-transcribe-realtime-3-1"
    static let realtimeEndpoint = "wss://api.mistral.ai/v1/audio/transcriptions/realtime"
}

enum CloudError: LocalizedError, Sendable {
    case missingAPIKey, notImplemented, unreachable, rejected(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "Set MISTRAL_API_KEY in the app's environment."
        case .notImplemented: return "Cloud engine is not implemented yet (skeleton)."
        case .unreachable: return "Could not reach the Mistral API. Check the network."
        case .rejected(let reason): return "Mistral API rejected the request: \(reason)"
        }
    }
}
