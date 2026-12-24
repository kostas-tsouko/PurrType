// Post-transcription processor and delivery router tests. The polish
// closure is injected, so no network is involved. Covers: Clean/Verbatim
// piping, local-engine and no-deletable-fillers polish skipping, the
// ASR-mangled-slop gate regression, polish rejection with Clean fallback,
// compliant-rewrite acceptance, silent polish failure, and the full
// delivery-route decision matrix (including focus loss before paste and
// the opt-in blind fallback gates).

func processorChecks() async {
    let vocab = Vocabulary([])
    // Clean pipeline runs; Verbatim bypasses cleanup.
    let clean = await TranscriptProcessor.process(raw: "um the button is broken", mode: "cleanup",
                                                  vocabulary: vocab, engine: .local, polishEnabled: false)
    precondition(!clean.text.contains("um"), "Clean mode must remove fillers")
    let verbatim = await TranscriptProcessor.process(raw: "um the button", mode: "verbatim",
                                                     vocabulary: vocab, engine: .local, polishEnabled: false)
    precondition(verbatim.text == "um the button", "Verbatim must not clean")

    // Local engine never polishes, even when the toggle is on.
    var called = false
    _ = await TranscriptProcessor.process(raw: "um the app, honestly, keeps crashing every time i open the settings page",
                                          mode: "cleanup", vocabulary: vocab, engine: .local,
                                          polishEnabled: true, cloudConfigured: true,
                                          polish: { _ in called = true; return "x" })
    precondition(!called, "local engine must never call polish")

    // Clean text with no deletable fillers skips the polish call entirely
    // (no cloud text cost).
    called = false
    _ = await TranscriptProcessor.process(raw: "I need to fix the login page. The button does not work. Make sure you don't change the backend.",
                                          mode: "cleanup", vocabulary: vocab, engine: .cloud,
                                          polishEnabled: true, cloudConfigured: true,
                                          polish: { _ in called = true; return "x" })
    precondition(!called, "text without deletable fillers must skip the polish call")

    // Regression: ASR-mangled slop — fillers mis-transcribed ("Um, the app"
    // → "Am Víab") so no exact-match hesitation survives, but parenthetical
    // markers do. The old heuristic slop score on raw text scored this
    // 0.17 (band normal) and skipped the call; the deterministic gate must
    // open because the validator could accept removing those markers.
    called = false
    _ = await TranscriptProcessor.process(raw: "Am Víab keeps crashing, honestly, every time I open the settings page. It started after the last update and I'm I haven't slept the in three days, well, please just run the test first.",
                                          mode: "cleanup", vocabulary: vocab, engine: .cloud,
                                          polishEnabled: true, cloudConfigured: true,
                                          polish: { _ in called = true; return "x" })
    precondition(called, "ASR-mangled slop with parenthetical markers must still trigger polish")

    let sloppy = "um the app, honestly, keeps crashing every time i open the settings page"

    // Deletable fillers remain: a meaning-changing rewrite is rejected and
    // the Clean output is kept (fallback).
    let rejected = await TranscriptProcessor.process(raw: sloppy, mode: "cleanup", vocabulary: vocab,
                                                     engine: .cloud, polishEnabled: true, cloudConfigured: true,
                                                     polish: { _ in "the settings page keeps crashing and the app" })
    precondition(rejected.polishVerdict != nil, "polish must run when deletable fillers remain")
    precondition(!(rejected.polishVerdict?.accepted ?? true), "reordered rewrite must be rejected")
    precondition(!rejected.text.contains("the settings page keeps"),
                 "rejected rewrite must not replace the Clean output")

    // A compliant rewrite (parenthetical marker removal only) is accepted
    // and replaces the Clean output.
    let accepted = await TranscriptProcessor.process(raw: sloppy, mode: "cleanup", vocabulary: vocab,
                                                     engine: .cloud, polishEnabled: true, cloudConfigured: true,
                                                     polish: { text in text.replacingOccurrences(of: ", honestly,", with: "") })
    precondition(accepted.polishVerdict?.accepted == true, "compliant rewrite must be accepted")
    precondition(!accepted.text.contains("honestly"), "accepted rewrite must replace the Clean output")

    // Polish errors fall back silently to the Clean output.
    enum PolishError: Error { case boom }
    let failed = await TranscriptProcessor.process(raw: sloppy, mode: "cleanup", vocabulary: vocab,
                                                   engine: .cloud, polishEnabled: true, cloudConfigured: true,
                                                   polish: { _ in throw PolishError.boom })
    precondition(failed.polishVerdict == nil, "failed polish leaves no verdict")
    precondition(!failed.text.isEmpty, "polish failure must still deliver the Clean output")

    // Verbatim mode never polishes, even in cloud engine mode.
    called = false
    _ = await TranscriptProcessor.process(raw: sloppy, mode: "verbatim", vocabulary: vocab,
                                          engine: .cloud, polishEnabled: true, cloudConfigured: true,
                                          polish: { _ in called = true; return "x" })
    precondition(!called, "verbatim mode must never polish")

    // Character-exact validation through the full processor with injected
    // polish responses: the four adversarial rewrites (dropped sign,
    // dropped operator, verb "like" deleted via the parenthetical budget,
    // dropped vocative comma) must never be delivered — either the gate
    // skips the call or the validator rejects and Clean output is kept.
    for (raw, unsafe) in [
        ("Um, set the offset to -1.", "Set the offset to 1."),
        ("Um, use x * 2.", "Use x 2."),
        ("I like coffee, like, tea.", "I coffee, like, tea."),
        ("Um, let's eat, Grandma.", "Let's eat Grandma.")
    ] {
        let result = await TranscriptProcessor.process(raw: raw, mode: "cleanup", vocabulary: vocab,
                                                       engine: .cloud, polishEnabled: true, cloudConfigured: true,
                                                       polish: { _ in unsafe })
        precondition(result.polishVerdict?.accepted != true, "unsafe rewrite must not be accepted: \(raw)")
        precondition(result.text != unsafe, "unsafe rewrite must never be delivered: \(raw)")
    }
    print("Transcript processor checks passed.")
}

func deliveryRouterChecks() {
    func makeState(interrupted: Bool = false, limited: Bool = false,
                   status: Transcription.Status = .final, usedRaw: Bool = false,
                   focusLost: Bool = false, hasDestination: Bool = true,
                   reviewMode: Bool = false, pasteEverywhere: Bool = false,
                   originPID: pid_t? = 100, hint: String = "No verified cursor") -> DeliveryRouter.State {
        DeliveryRouter.State(interrupted: interrupted, limited: limited, status: status,
                             usedRaw: usedRaw, focusLost: focusLost, hasDestination: hasDestination,
                             reviewMode: reviewMode, pasteEverywhere: pasteEverywhere,
                             originPID: originPID, hint: hint)
    }
    precondition(DeliveryRouter.plan(for: makeState()) == .verified)
    precondition(DeliveryRouter.plan(for: makeState(interrupted: true)) == .bubble("Mic interrupted"))
    precondition(DeliveryRouter.plan(for: makeState(limited: true)) == .bubble("4 min limit"))
    precondition(DeliveryRouter.plan(for: makeState(status: .incomplete)) == .bubble("Incomplete · retry"))
    precondition(DeliveryRouter.plan(for: makeState(status: .replayed)) == .bubble("Recovered · review"))
    precondition(DeliveryRouter.plan(for: makeState(usedRaw: true)) == .bubble("Original · review"))
    // Focus lost before paste: never delivers, even with a destination.
    precondition(DeliveryRouter.plan(for: makeState(focusLost: true)) == .bubble("No verified cursor"))
    // Review (copy-only) mode bubbles instead of delivering.
    precondition(DeliveryRouter.plan(for: makeState(reviewMode: true)) == .bubble("No verified cursor"))
    // No destination + opt-in + origin → blind fallback.
    precondition(DeliveryRouter.plan(for: makeState(hasDestination: false, pasteEverywhere: true)) == .blind(100))
    // No destination without the opt-in → hint bubble.
    precondition(DeliveryRouter.plan(for: makeState(hasDestination: false)) == .bubble("No verified cursor"))
    // Blind fallback refused without an origin PID.
    precondition(DeliveryRouter.plan(for: makeState(hasDestination: false, pasteEverywhere: true, originPID: nil))
                 == .bubble("No verified cursor"))
    // Focus loss also blocks the blind fallback.
    precondition(DeliveryRouter.plan(for: makeState(focusLost: true, hasDestination: false, pasteEverywhere: true))
                 == .bubble("No verified cursor"))
    // Review mode blocks the blind fallback too.
    precondition(DeliveryRouter.plan(for: makeState(hasDestination: false, reviewMode: true, pasteEverywhere: true))
                 == .bubble("No verified cursor"))
    // Bubble reasons take priority over every delivery path.
    precondition(DeliveryRouter.plan(for: makeState(interrupted: true, hasDestination: false, pasteEverywhere: true))
                 == .bubble("Mic interrupted"))
    print("Delivery router checks passed.")
}

await processorChecks()
deliveryRouterChecks()
