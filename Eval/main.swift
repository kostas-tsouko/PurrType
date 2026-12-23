import Foundation

struct Sample: Encodable {
    let text: String
    let outcome: String
    let ms: Double
    let dropped: [String]
    let added: [String]
    let substitutions: [String:String]
}

let emptyVocabulary = Vocabulary([])
let encoder = JSONEncoder()
let mode = CommandLine.arguments.dropFirst().first ?? "smart"
while let raw = readLine() {
    let start = DispatchTime.now().uptimeNanoseconds
    let result = FinalText.prepare(raw: raw, mode: mode, vocabulary: emptyVocabulary)
    let elapsed = DispatchTime.now().uptimeNanoseconds - start
    let replay = DictationFormat.renderPlan(raw, mode: mode)
    precondition(result.usedRaw || result.text == replay.text)
    let sample = Sample(text: result.text, outcome: result.outcome.rawValue,
                        ms: Double(elapsed) / 1e6, dropped: replay.plan.drops,
                        added: replay.plan.adds, substitutions: replay.plan.substitutions)
    print(String(decoding: try encoder.encode(sample), as: UTF8.self))
}
