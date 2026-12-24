import Foundation

// Pure delivery-route decision, extracted from Voice.complete so the
// routing logic can be unit tested without AppKit or accessibility
// hardware. Voice executes the returned plan; every safety gate inside the
// actual delivery (Destination.deliver / Destination.blindPaste) is
// unchanged. Priority order matches the original inline chain exactly:
// review-worthy outcomes bubble first, then verified delivery, then the
// opt-in blind fallback, then the hint bubble.
enum DeliveryRouter {
    enum Plan: Equatable {
        case bubble(String)
        case verified
        case blind(pid_t)
    }

    struct State {
        let interrupted: Bool
        let limited: Bool
        let status: Transcription.Status
        let usedRaw: Bool
        let focusLost: Bool
        let hasDestination: Bool
        let reviewMode: Bool
        let pasteEverywhere: Bool
        let originPID: pid_t?
        let hint: String
    }

    static func plan(for state: State) -> Plan {
        if state.interrupted { return .bubble("Mic interrupted") }
        if state.limited { return .bubble("4 min limit") }
        if state.status == .incomplete { return .bubble("Incomplete · retry") }
        if state.status == .replayed { return .bubble("Recovered · review") }
        if state.usedRaw { return .bubble("Original · review") }
        if !state.focusLost, state.hasDestination, !state.reviewMode { return .verified }
        // Opt-in paste-everywhere: no verifiable field, but the user asked
        // for automatic paste anywhere. Same app as when recording started,
        // no focus loss, and every safety gate inside blindPaste.
        if !state.focusLost, !state.hasDestination, !state.reviewMode,
           state.pasteEverywhere, let origin = state.originPID { return .blind(origin) }
        return .bubble(state.hint)
    }
}
