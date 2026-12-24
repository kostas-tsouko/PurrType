import Foundation

// Post-transcription processing: raw transcript → final text.
// Owns the Clean/Verbatim pipeline (FinalText.prepare) and the opt-in
// cloud AI polish with its full local validation gate. Extracted from
// Voice.complete so the safety-critical validation lives in one testable
// place. No AppKit, no UI — Voice owns presentation and session flow.
enum TranscriptProcessor {
    struct Result {
        let text: String
        let outcome: FormatOutcome
        let usedRaw: Bool
        let polishVerdict: ContentCheck.PolishVerdict?
    }

    // polish and cloudConfigured are injectable for tests; production
    // defaults are CloudPolisher.polish and CloudConfig.isConfigured.
    static func process(raw: String, mode requestedMode: String, vocabulary: Vocabulary,
                        engine: EngineChoice, polishEnabled: Bool,
                        cloudConfigured: Bool = CloudConfig.isConfigured,
                        polish: @escaping (String, Double) async throws -> String = { text, gate in
                            try await CloudPolisher.polish(text, minimumRetention: gate)
                        }) async -> Result {
        let mode = DictationFormat.activeMode(requestedMode)
        let prepared = FinalText.prepare(raw: raw, mode: mode, vocabulary: vocabulary)
        var text = prepared.text
        var verdict: ContentCheck.PolishVerdict?
        if engine == .cloud, mode != "verbatim", polishEnabled, cloudConfigured {
            // Local slop score (plain text scanning, no model, instant):
            // decides whether a cloud polish call is worth its cost.
            // Local engine mode never runs this and never changes output.
            let band = SlopScore.band(raw)
            if band == .normal {
                Diagnostics.event("polish", "skipped band=normal score=\(SlopScore.score(raw))")
            } else {
                let gate = band == .heavy ? CloudPolisher.heavyMinimumRetention
                                          : CloudPolisher.minimumRetention
                do {
                    let polished = try await polish(text, gate)
                    // Validate the rewrite against the text the model actually
                    // received (the validated Clean output). Acceptance requires
                    // a deletion-only edit: ordered subsequence, band-gated
                    // ordered retention, literals and protected facts — any
                    // failure keeps the Clean output.
                    let v = ContentCheck.judgePolish(text, polished, minimumRetention: gate)
                    verdict = v
                    if v.accepted {
                        Diagnostics.event("polish", "accepted band=\(band.rawValue) retention=\(v.retention)")
                        text = polished
                    } else {
                        Diagnostics.event("polish", "rejected band=\(band.rawValue) ordered=\(v.ordered) retention=\(v.retention) literals=\(v.literals) facts=\(v.facts)")
                    }
                } catch {
                    Diagnostics.event("polish", "failed band=\(band.rawValue)")
                }
            }
        }
        return Result(text: text, outcome: prepared.outcome, usedRaw: prepared.usedRaw,
                      polishVerdict: verdict)
    }
}
