import Foundation

struct VoiceWord: Identifiable, Codable, Equatable {
    var id = UUID()
    let heard: String
    let written: String

    static func phrase(_ input:String) -> String {
        input.trimmingCharacters(in:.whitespacesAndNewlines)
            .trimmingCharacters(in:CharacterSet(charactersIn:"!?,.。"))
            .split(whereSeparator:{ $0.isWhitespace }).joined(separator:" ")
    }

    static func load() -> [VoiceWord] {
        guard let data = UserDefaults.standard.data(forKey:"voiceWords") else { return [] }
        return (try? JSONDecoder().decode([VoiceWord].self,from:data)) ?? []
    }
}

// One longest-first pass. Never treat user text as regex or replacement syntax.
struct Vocabulary {
    private let words: [VoiceWord]
    private let regex: NSRegularExpression?

    init(_ entries:[VoiceWord]) {
        let sorted = entries.filter { !$0.heard.isEmpty && !$0.written.isEmpty }
            .sorted { $0.heard.count > $1.heard.count }
        words = sorted
        let choices = sorted.map { word in
            "(" + word.heard.components(separatedBy:" ").map { NSRegularExpression.escapedPattern(for:$0) }.joined(separator:#"\s+"#) + ")"
        }.joined(separator:"|")
        regex = sorted.isEmpty ? nil : try? NSRegularExpression(
            pattern: #"(?i)(?:https?://\S+|\S+@\S+|\x60[^\x60]*\x60)|(?<![\p{L}\p{M}\p{N}_])(?:"# + choices + #")(?![\p{L}\p{M}\p{N}_])"#)
    }

    func apply(_ text:String, mode:String) -> String {
        guard mode != "verbatim", let regex else { return text }
        let result = NSMutableString(string:text)
        for match in regex.matches(in:text,range:NSRange(location:0,length:result.length)).reversed() {
            if let index = words.indices.first(where:{match.range(at:$0+1).location != NSNotFound}) {
                result.replaceCharacters(in:match.range,with:words[index].written)
            }
        }
        return result as String
    }
}
