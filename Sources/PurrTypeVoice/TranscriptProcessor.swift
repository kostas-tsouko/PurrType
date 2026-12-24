import Foundation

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
                        polish: @escaping (String) async throws -> String = { text in
                            try await CloudPolisher.polish(text)
                        }) async -> Result {
        let mode = DictationFormat.activeMode(requestedMode)
        let prepared = FinalText.prepare(raw: raw, mode: mode, vocabulary: vocabulary)
        var text = prepared.text
        var verdict: ContentCheck.PolishVerdict?
        if engine == .cloud, mode != "verbatim", polishEnabled, cloudConfigured {
            // Use the same filler rules to decide whether to call the model and accept its edits.
            let removable = ContentCheck.deletableFillerCount(text)
            if removable == 0 {
                Diagnostics.event("polish", "skipped no-deletable-fillers")
            } else {
                do {
                    let polished = try await polish(text)
                    let v = ContentCheck.judgePolish(text, polished)
                    verdict = v
                    if v.accepted {
                        Diagnostics.event("polish", "accepted fillers=\(removable) retention=\(v.retention)")
                        text = polished
                    } else {
                        Diagnostics.event("polish", "rejected fillers=\(removable) fillersOnly=\(v.fillersOnly) ordered=\(v.ordered) retention=\(v.retention) literals=\(v.literals) facts=\(v.facts) terminals=\(v.terminals)")
                    }
                } catch {
                    Diagnostics.event("polish", "failed fillers=\(removable)")
                }
            }
        }
        return Result(text: text, outcome: prepared.outcome, usedRaw: prepared.usedRaw,
                      polishVerdict: verdict)
    }
}
