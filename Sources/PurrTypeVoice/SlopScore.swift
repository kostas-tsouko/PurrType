import Foundation

// Local slop score — plain text scanning, no model, microseconds, no RAM
// impact. Used ONLY in cloud engine mode to decide whether a polish call
// is worth its cost; local engine mode never runs it and its output never
// changes. Bands: normal → no cloud text call (Clean output only);
// little/heavy → polish call made (acceptance is decided separately by
// ContentCheck's filler-deletion-only rule, not by this score). Thresholds
// are heuristics tuned on real dictation passages; Diagnostics logs
// band+score so they can be retuned from real usage.
enum SlopScore {
    enum Band: String { case normal, little, heavy }

    private static let hesitations: Set<String> = [
        "um","uh","ähm","äh","eh","hm","hmm","erm","ah","okay","ok"
    ]
    private static let tangentMarkers = [
        "so like","honestly","to be honest","anyway","anyways","you know",
        "i mean","i guess","i think","but maybe","maybe it's","and then we'll see",
        "and then we will see","what happens","at the end of the day","to be fair",
        "and also"
    ]

    static let littleThreshold = 0.25
    static let heavyThreshold = 0.45

    static func band(_ text: String) -> Band {
        let value = score(text)
        if value >= heavyThreshold { return .heavy }
        if value >= littleThreshold { return .little }
        return .normal
    }

    static func score(_ text: String) -> Double {
        let lowered = text.lowercased()
        let words = lowered.split(whereSeparator: {
            $0.isWhitespace || ".,!?;:\u{22}“”()".contains($0)
        }).map(String.init)
        guard words.count >= 8 else { return 0 }   // short dictations never polish
        let n = Double(words.count)

        // 1. Hesitation/discourse fillers (um, uh, ähm, okay…)
        let fillerCount = words.filter { hesitations.contains($0) }.count
        let fillerComponent = min(1, Double(fillerCount) / n * 8)

        // 2. Tangent and hedging markers per 100 words
        var markerCount = 0
        for marker in tangentMarkers {
            markerCount += lowered.components(separatedBy: marker).count - 1
        }
        let markerComponent = min(1, Double(markerCount) / n * 100 / 10)

        // 3. Repeated 3-word shingles (exact repetition)
        var shingles: [String: Int] = [:]
        if words.count >= 3 {
            for i in 0...(words.count - 3) {
                shingles[words[i...i+2].joined(separator: " "), default: 0] += 1
            }
        }
        let totalShingles = Double(max(1, words.count - 2))
        let repeated = shingles.values.filter { $0 > 1 }.reduce(0, +)
        let repetitionComponent = min(1, Double(repeated) / totalShingles * 3)

        // 4. Run-on: longest stretch between sentence punctuation
        let sentences = lowered.split(whereSeparator: { ".!?".contains($0) })
        let maxSentence = sentences.map { $0.split(separator: " ").count }.max() ?? 0
        let runOnComponent = min(1, Double(max(0, maxSentence - 15)) / 20)

        return min(1, 0.30 * fillerComponent + 0.40 * markerComponent
                     + 0.15 * repetitionComponent + 0.15 * runOnComponent)
    }
}
