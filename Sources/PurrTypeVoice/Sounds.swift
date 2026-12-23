import AppKit

// Audible start/stop chimes so dictation state is clear without looking at
// the screen. System sounds only — no bundled assets. "Purr" (0.76 s) when
// recording starts, "Tink" (0.56 s) when it stops. Toggleable in Settings,
// default on.
enum SoundFeedback {
    enum Kind { case start, stop }

    private static let registerDefaults: Void = {
        UserDefaults.standard.register(defaults: ["soundFeedback": true])
    }()

    static func play(_ kind: Kind) {
        _ = registerDefaults
        guard UserDefaults.standard.bool(forKey: "soundFeedback") else { return }
        let name = kind == .start ? "Purr" : "Tink"
        NSSound(named: name)?.play()
    }
}
