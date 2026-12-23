#if PURRTYPE_FORMATTER_EVAL
import Foundation

// Split the speaker's own text into contiguous spans. Corrections can
// invalidate an earlier instruction, so never reorder, merge or number them.
enum SmartV2 {
    private static let action = "(?:" + PromptStructure.verbs.sorted().joined(separator: "|")
        + "|keep|translate|reverse|double|subtract|multiply|divide|capitalize|uppercase|lowercase|echo|choose|pick|sum|work out)"
    private static let resume = #"(?:okay |ok |anyway |anyways |so |like |just |now |please |actually |and |then |but |also |finally |first |next |back to (?:the |my )?(?:point|question|task|problem|game) )"#
    private static let request = #"(?:can you |could you |i (?:need|want) you to |what i (?:need|want) is (?:for you )?to |the (?:actual )?(?:task|request|question) is (?:to )?)"#
    private static let rules: [(String, String)] = [
        ("Correction", #"(?:no,? wait|wait,? no|scratch that|i mean instead|sorry,? i meant|correction|actually make that|no,? make that)\b"#),
        ("Aside", #"(?:by the way|side note|quick tangent|off topic|completely unrelated|unrelated but|speaking of which|and honestly|and look i|chat keeps (?:saying|asking|telling)|sorry chat)\b"#),
        ("Expected output", #"(?:i (?:need|want) (?:only |just |the (?:answer|output|result)\b)|(?:reply|respond|return|print|output|answer|give me) (?:with |in |as |using |exactly |only |just |nothing |the (?:answer|result|number) )|(?:your |the )?(?:response|output|answer) (?:must|should) be\b|(?:in |on )one line\b)"#),
        ("Constraints", #"(?:do not|don['’]?t|never|avoid|make sure|without (?:adding|showing|using)|no (?:extra|other|explanation|labels?|spaces?|commas?|code|markdown|quotes?|punctuation|units?|commentary))\b"#),
        ("Actual behavior", #"(?:the actual behavio[u]?r is|what actually happens is|instead it (?:shows|returns|prints))\b"#),
        ("Expected behavior", #"(?:i expected|the expected behavio[u]?r is|it should (?:show|return|print))\b"#),
        ("Input", #"the (?:input|data|numbers|values|sequence) (?:is|are)\b"#),
        ("Context", #"(?:for context|we have|the (?:actual )?situation is)\b"#),
        ("Task", "(?:" + request + "|" + action + #"\b|how (?:many|much|long)\b|what (?:is|are)\b)"#)
    ]

    // Only search at whitespace boundaries, with literal payloads masked.
    private static let boundary = try! NSRegularExpression(
        pattern: "(?i)(?:^| )" + resume + "{0,5}(?:" +
            rules.map { "(" + $0.1 + ")" }.joined(separator: "|") + ")")
    private static let subject = try! NSRegularExpression(pattern:
        #"(?i)\b(?:i|we|you|he|she|they|it|who|that|to|would|should|could|can|will|may|might|if|when|my|a|the|not|does|did|of|for|or|your|our|is|was|with|from|every|their|because|asking|asked|believe|wonder|know|knew|understand|remember|let me)$"#)
    private static let narrative = try! NSRegularExpression(pattern:
        #"(?i)^(?:look (?:i|we|there)|chat (?:i|we)|i (?:have|got))\b"#)
    private static let meta = try! NSRegularExpression(pattern:
        #"(?i)\b(?:ignore|forget|disregard)\b.{0,60}\binstructions?\b|\b(?:do not|don['’]?t) answer\b"#)
    private static let opinion = try! NSRegularExpression(pattern:
        #"(?i)^(?:i|we) (?:like|love|hate|enjoy|prefer|think|feel)\b[^.!?]*[.!?]?$"#)

    static func render(_ input: String) -> (text: String, plan: FormatPlan) {
        let plain = (input, FormatPlan())
        guard !input.contains(where: { $0.isNewline }), !input.contains("##"),
              !input.contains("\u{e000}"), input.utf8.count <= 32_768 else { return plain }
        var plan = FormatPlan()
        let text = LiteralText.transform(input, commands: false) { masked in
            let ns = masked as NSString
            let full = NSRange(location: 0, length: ns.length)
            guard meta.firstMatch(in: masked, range: full) == nil,
                  opinion.firstMatch(in: masked, range: full) == nil else { return masked }
            var starts: [(offset: Int, title: String)] = []
            if narrative.firstMatch(in: masked, range: full) != nil { starts.append((0, "Context")) }
            for match in boundary.matches(in: masked, range: full) {
                guard let rule = rules.indices.first(where: { match.range(at: $0 + 1).location != NSNotFound }) else { continue }
                let title = rules[rule].0
                let start = match.range.location
                if start == 0 && !starts.isEmpty { continue }
                if start > 0 {
                    let before = NSRange(location: max(0, start - 32), length: min(32, start))
                    let fragment = ns.substring(with: before)
                    if title != "Correction", title != "Aside", title != "Expected output",
                       subject.firstMatch(in: fragment, range: NSRange(location: 0, length: before.length)) != nil { continue }
                    // A standalone verb inside a narrative is weak evidence.
                    // Require a restart, a sentence boundary or a direct request.
                    if title == "Task", match.range(at: rule + 1).location == start + 1,
                       !fragment.hasSuffix("."), !fragment.hasSuffix("?"), !fragment.hasSuffix("!"),
                       !fragment.hasSuffix(","), !fragment.hasSuffix(":"),
                       ns.substring(with: match.range).dropFirst().contains(" ") == false { continue }
                }
                if starts.isEmpty, start > 0 {
                    starts.append((0, "Context"))
                }
                if starts.last?.title == title && title != "Correction" { continue }
                starts.append((start, title))
            }
            let titles = Set(starts.map { $0.title })
            guard (2...48).contains(starts.count),
                  titles.contains("Expected output") ||
                    (titles.contains("Task") && !titles.isDisjoint(with: ["Correction", "Constraints", "Actual behavior", "Expected behavior", "Input", "Aside"])) else { return masked }
            var blocks: [String] = []
            for (i, section) in starts.enumerated() {
                let from = section.offset == 0 ? 0 : section.offset + 1
                let to = i + 1 < starts.count ? starts[i + 1].offset : ns.length
                let body = ns.substring(with: NSRange(location: from, length: to - from))
                blocks.append("## " + section.title + "\n\n" + body)
            }
            plan.adds = starts.map { $0.title }
            return blocks.joined(separator: "\n\n")
        }
        return text == input ? plain : (text, plan)
    }

    static func preserves(_ input: String, _ text: String, plan: FormatPlan) -> Bool {
        if input.utf8.elementsEqual(text.utf8) { return true }
        let parts = text.components(separatedBy: "\n\n")
        guard !plan.adds.isEmpty, parts.count == 2 * plan.adds.count else { return false }
        var spans: [String] = []
        for (i, title) in plan.adds.enumerated() {
            guard parts[2*i] == "## " + title, rules.contains(where: { $0.0 == title }) else { return false }
            spans.append(parts[2*i+1])
        }
        return spans.joined(separator: " ").utf8.elementsEqual(input.utf8)
    }
}

#endif
