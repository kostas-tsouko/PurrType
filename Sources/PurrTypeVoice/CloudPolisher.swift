import Foundation

// Optional cloud polish: a Mistral text model rewrites the cleaned
// transcript shorter (hesitation fillers and discourse markers only). Used
// only in cloud engine mode behind the Settings toggle. The rewrite is
// gated locally before it replaces the Clean output — see
// ContentCheck.judgePolish: it must be a deletion-only edit (ordered
// subsequence), retain enough content words (ordered multiset retention,
// gated per slop band), and preserve literals, numbers, negations and
// names. Reordering, rewording, inventions or dropped facts are rejected
// and the deterministic Clean output is kept. Failures are silent by
// design: dictation always delivers the Clean output.
enum CloudPolisher {
    static let minimumRetention = 0.90
    static let heavyMinimumRetention = 0.70   // heavy-slop band only (user-chosen)

    static func polish(_ text: String, minimumRetention: Double = minimumRetention) async throws -> String {
        guard let key = CloudConfig.apiKey else {
            throw CloudFailure(reason: "missing API key", replaySamples: nil)
        }
        guard let url = URL(string: "https://api.mistral.ai/v1/chat/completions") else {
            throw CloudFailure(reason: "bad polish URL", replaySamples: nil)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        let body: [String: Any] = [
            "model": "mistral-small-latest",
            "temperature": 0,
            "messages": [
                ["role": "system", "content":
                    "You clean up dictated text conservatively. Remove only hesitation fillers (um, uh, ähm) and discourse markers (okay, so, honestly). Keep at least \(Int(minimumRetention * 100))% of the original words unchanged, in their original order. Only remove words — never reorder, rephrase, or add words. Do not collapse or delete repeated words or clauses; repetitions may carry meaning. Never change or remove numbers, names or negations. Keep every fact, name, number, negation and requirement word-for-word. Never summarize, never add information. If unsure, return the text unchanged. Return only the cleaned text, nothing else."],
                // Few-shot: two proper rewrites (filler/marker removal
                // only — order and repetitions untouched)…
                ["role": "user", "content":
                    "Um, I need you to fix the login page. The button, uh, doesn't work."],
                ["role": "assistant", "content":
                    "I need you to fix the login page. The button doesn't work."],
                ["role": "user", "content":
                    "Make sure you don't change the backend, okay? And don't add any new dependencies."],
                ["role": "assistant", "content":
                    "Make sure you don't change the backend. And don't add any new dependencies."],
                // …and one leave-unchanged case: repetitions and unique
                // content (even tangents) are never cut.
                ["role": "user", "content":
                    "The app keeps crashing, it keeps crashing every time I open settings. Honestly I haven't slept, so just fix it."],
                ["role": "assistant", "content":
                    "The app keeps crashing, it keeps crashing every time I open settings. Honestly I haven't slept, so just fix it."],
                ["role": "user", "content": text],
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw CloudFailure(reason: "polish HTTP \(code)", replaySamples: nil)
        }
        struct Chunk: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String }
                let message: Message
            }
            let choices: [Choice]
        }
        let decoded = try JSONDecoder().decode(Chunk.self, from: data)
        guard let content = decoded.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CloudFailure(reason: "empty polish", replaySamples: nil)
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
