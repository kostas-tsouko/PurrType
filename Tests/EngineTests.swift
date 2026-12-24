// Engine router decision table (Engine.swift) — pure logic, no AppKit.
// Runs in both the macOS and portable branches of test.sh.

func testEngineRouter() {
    // Local mode never routes to cloud, whatever the pressure or consent.
    for pressure in [MemoryLevel.normal, .warning, .critical] {
        for consent in [CloudConsent.undecided, .accepted, .declined, .neverAsk] {
            let d = EngineRouter.decide(mode: .local, consent: consent, pressure: pressure, cloudReady: true)
            precondition(d.engine == .local && !d.askAboutCloud && d.note == nil, "local mode must stay local")
        }
    }
    // Cloud mode routes to cloud only when an API key is configured.
    let cloudReady = EngineRouter.decide(mode: .cloud, consent: .undecided, pressure: .normal, cloudReady: true)
    precondition(cloudReady.engine == .cloud && !cloudReady.askAboutCloud, "cloud mode with key routes cloud")
    let cloudNoKey = EngineRouter.decide(mode: .cloud, consent: .undecided, pressure: .normal, cloudReady: false)
    precondition(cloudNoKey.engine == .local && cloudNoKey.note != nil, "cloud mode without key falls back with a note")
    // Explicit Cloud unloads the local model. A local load may still be finishing.
    for loading in [false, true] {
        let menu = cloudReady.availability(modelReady: false, loading: loading)
        precondition(menu == .start && menu.title == "Start dictation")
    }
    precondition(cloudNoKey.availability(modelReady: false, loading: true) == .loading)
    precondition(cloudNoKey.availability(modelReady: false, loading: false) == .retry)
    precondition(cloudNoKey.availability(modelReady: true, loading: false) == .start)
    // Auto at normal pressure always stays local and never asks.
    for consent in [CloudConsent.undecided, .accepted, .declined, .neverAsk] {
        let d = EngineRouter.decide(mode: .auto, consent: consent, pressure: .normal, cloudReady: true)
        precondition(d.engine == .local && !d.askAboutCloud, "auto at normal pressure stays local")
    }
    // Auto + low memory + undecided: this take stays local, ask afterwards.
    let ask = EngineRouter.decide(mode: .auto, consent: .undecided, pressure: .warning, cloudReady: true)
    precondition(ask.engine == .local && ask.askAboutCloud, "auto low memory undecided asks after the take")
    let askCritical = EngineRouter.decide(mode: .auto, consent: .undecided, pressure: .critical, cloudReady: true)
    precondition(askCritical.engine == .local && askCritical.askAboutCloud, "critical pressure also asks")
    // Auto + low memory + accepted: cloud take.
    let accepted = EngineRouter.decide(mode: .auto, consent: .accepted, pressure: .warning, cloudReady: true)
    precondition(accepted.engine == .cloud && !accepted.askAboutCloud, "auto accepted routes cloud")
    let acceptedCritical = EngineRouter.decide(mode: .auto, consent: .accepted, pressure: .critical, cloudReady: true)
    precondition(acceptedCritical.engine == .cloud, "auto accepted at critical routes cloud")
    // Auto + low memory + declined/neverAsk: local, and never asks again.
    for consent in [CloudConsent.declined, CloudConsent.neverAsk] {
        let d = EngineRouter.decide(mode: .auto, consent: consent, pressure: .critical, cloudReady: true)
        precondition(d.engine == .local && !d.askAboutCloud, "auto declined never asks again")
    }
    // Auto + low memory but no API key: local, and never offers an unconfigured cloud.
    let unconfigured = EngineRouter.decide(mode: .auto, consent: .undecided, pressure: .warning, cloudReady: false)
    precondition(unconfigured.engine == .local && !unconfigured.askAboutCloud && unconfigured.note != nil,
                 "auto without key never offers cloud")
    // MemoryLevel ordering drives the pressure >= .warning checks.
    precondition(MemoryLevel.normal < .warning && MemoryLevel.warning < .critical, "pressure ordering")
    // pcmS16LE: scale, little-endian byte order, clamping.
    let silence = pcmS16LE([0, 0, 0])
    precondition(silence.count == 6 && silence.allSatisfy { $0 == 0 }, "silence encodes as zero bytes")
    let full = pcmS16LE([1.0])
    precondition(full.count == 2 && full[0] == 0xFF && full[1] == 0x7F, "1.0 -> 32767 little-endian")
    let neg = pcmS16LE([-1.0])
    precondition(neg.count == 2 && neg[0] == 0x01 && neg[1] == 0x80, "-1.0 -> -32767 little-endian")
    precondition(pcmS16LE([2.0, -2.0]) == full + neg, "out-of-range samples clamp")
    // Realtime URL carries the model in the query string.
    precondition(CloudConfig.realtimeURL()?.absoluteString.contains("model=" + CloudConfig.realtimeModel) == true,
                 "realtime URL carries the model")
    print("Engine router checks passed.")
}

testEngineRouter()
