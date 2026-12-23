import Foundation

// Optional cloud polish: a Mistral text model rewrites the cleaned
// transcript shorter (fillers, exact repetitions, tangents). Used only in
// cloud engine mode behind the Settings toggle. The rewrite is gated
// locally before it replaces the Clean output: ContentCheck.coverage must
// be >= minimumCoverage and literals (code, URLs, quotes) must survive —
// otherwise the Clean output is kept. Failures are silent by design:
// dictation always delivers the Clean output.
enum CloudPolisher {
    static let minimumCoverage = 0.90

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
                    "You clean up dictated text. Remove hesitation fillers, exact repetitions and tangents that do not change the request. Keep every fact, name, number, negation and requirement exactly as dictated. Never add information. Return only the cleaned text, nothing else."],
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
