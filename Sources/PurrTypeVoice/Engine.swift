import Foundation
#if os(macOS)
import Security
#endif

// MARK: Transcription engine routing
//
// Three modes, persisted in UserDefaults:
//   local — on-device Voxtral only (default: private, offline, free)
//   auto  — on-device unless memory pressure is high; then offers cloud once
//   cloud — always stream to Mistral Voxtral 3.1 (needs MISTRAL_API_KEY)
//
// The cloud engine (CloudSpeech.swift) streams over WebSocket; every failure
// carries the consumed 16 kHz samples so the take can be replayed through the
// on-device engine automatically.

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

enum DictationAvailability: Equatable {
    case start, loading, retry

    var title: String {
        switch self {
        case .start: return "Start dictation"
        case .loading: return "Preparing Voxtral…"
        case .retry: return "Retry loading"
        }
    }
}

struct EngineDecision: Equatable, Sendable {
    let engine: EngineChoice
    func availability(modelReady: Bool, loading: Bool) -> DictationAvailability {
        if engine == .cloud || modelReady { return .start }
        return loading ? .loading : .retry
    }

    let askAboutCloud: Bool
    let note: String?
}

// Pure decision table — unit tested in Tests/EngineTests.swift.
// Voice applies it once per take in begin(); a failed cloud take falls back
// to the on-device engine automatically, replaying buffered samples when the
// stream was already consumed.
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

// MARK: Cloud configuration

enum CloudConfig {
    // Resolution order: environment (development override) → Keychain
    // (the Settings field real users fill in). Finder launches never
    // inherit a shell environment, so distributed builds rely on the
    // Keychain entry.
    static var apiKey: String? {
        let env = ProcessInfo.processInfo.environment
        for name in ["MISTRAL_API_KEY", "PURRTYPE_MISTRAL_API_KEY"] {
            if let value = env[name], !value.isEmpty { return value }
        }
        #if os(macOS)
        return cachedKeychainKey
        #else
        return nil
        #endif
    }

    static var isConfigured: Bool { apiKey != nil }

    #if os(macOS)
    // Generic-password item in the login Keychain, service = bundle ID.
    // Saved under the stable "PurrType Local Signing" identity with an
    // explicit app-trust ACL, so reads do not prompt for a password.
    private static let keychainService = "local.purrtype.mac"
    private static let keychainAccount = "mistral-api-key"

    // SecItemCopyMatching is synchronous and can block on a Keychain
    // prompt (locked keychain, ACL mismatch). It is called from MainActor
    // code during dictation, so an uncached read froze the whole app
    // mid-take until the user killed it. Cache the result: the first read
    // happens at launch/refresh, every later isConfigured/hasStoredKey
    // call is a memory read. Invalidated by saveKey/clearKey.
    private final class KeyCache: @unchecked Sendable {
        private let lock = NSLock()
        private var value: String??
        func get(_ load: () -> String?) -> String? {
            lock.lock()
            defer { lock.unlock() }
            if let value { return value }
            let loaded = load()
            value = loaded
            return loaded
        }
        func invalidate() {
            lock.lock()
            value = nil
            lock.unlock()
        }
    }
    private static let keyCache = KeyCache()

    static var hasStoredKey: Bool { cachedKeychainKey != nil }

    private static var cachedKeychainKey: String? {
        keyCache.get { keychainKey }
    }

    private static var keychainKey: String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        return key
    }

    @discardableResult
    static func saveKey(_ key: String) -> Bool {
        clearKey()
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: Data(trimmed.utf8)
        ]
        let ok = SecItemAdd(query as CFDictionary, nil) == errSecSuccess
        keyCache.invalidate()
        return ok
    }

    static func clearKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
        keyCache.invalidate()
    }
    #endif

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
