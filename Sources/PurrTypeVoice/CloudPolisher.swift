import Foundation

// Optional cloud polish: a Mistral text model rewrites the cleaned
// transcript shorter (hesitation fillers and punctuation-parenthetical
// discourse markers only). Used only in cloud engine mode behind the
// Settings toggle. The rewrite is gated locally before it replaces the
// Clean output — see ContentCheck.judgePolish: the output must equal the
// input with only recognized filler occurrences removed (filler-deletion-
// only walk), sentence terminals must match, and literals, numbers,
// negations, names and restrictive modifiers must all survive. Anything
// else — substantive deletions, reordering, rewording, inventions,
// punctuation changes — is rejected and the deterministic Clean output is
// kept. Failures are silent by design: dictation always delivers the
// Clean output.
enum CloudPolisher {
    static func polish(_ text: String) async throws -> String {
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
                    "You clean up dictated text conservatively. Remove only hesitation fillers (um, uh, ähm, erm, ah, hm) and discourse markers that are set off by commas or sentence punctuation (okay, so, well, honestly, basically, actually, like, you know, i mean). Keep every other word exactly as dictated, in the original order — never reorder, rephrase, add or delete any other word. Never remove or change restrictive or conditional words (only, unless, until, except, before, after, if, when, must, should, may, never), numbers, names, negations or repetitions. Do not change punctuation or capitalization. If unsure, return the text unchanged. Return only the cleaned text, nothing else."],
                // Few-shot: two proper rewrites (hesitation removal and a
                // comma-parenthetical marker removal)…
                ["role": "user", "content":
                    "Um, I need you to fix the login page. The button, uh, doesn't work."],
                ["role": "assistant", "content":
                    "I need you to fix the login page. The button doesn't work."],
                ["role": "user", "content":
                    "The app crashes, honestly, every time I open settings."],
                ["role": "assistant", "content":
                    "The app crashes every time I open settings."],
                // …and one leave-unchanged case: repetitions, sentence-initial
                // markers without commas and mid-clause "so" are substantive
                // and must be kept.
                ["role": "user", "content":
                    "The app keeps crashing, it keeps crashing every time I open settings. Honestly I haven't slept, so just fix it."],
                ["role": "assistant", "content":
                    "The app keeps crashing, it keeps crashing every time I open settings. Honestly I haven't slept, so just fix it."],
                // …and one stutter case: disfluencies and transcription
                // errors are not the polish model's to fix — only the
                // parenthetical marker is removed, the stutter stays.
                ["role": "user", "content":
                    "and I'm I haven't slept the in three days, well, please run the tests"],
                ["role": "assistant", "content":
                    "and I'm I haven't slept the in three days, please run the tests"],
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
