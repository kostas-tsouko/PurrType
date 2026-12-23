#if PURRTYPE_FORMATTER_EVAL
import Foundation

// Keep v2's conservative activation and literal boundaries. Plain labels
// avoid demonstrating Markdown to a model asked for an exact string.
enum SmartV3 {
    private static let titles = ["Context", "Input", "Task", "Constraints", "Correction",
                                 "Aside", "Actual behavior", "Expected behavior", "Output format"]
    private static let number = #"(?:\d+|zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)\b"#
    private static let quantity = try! NSRegularExpression(pattern: #"(?i)\b"# + number)
    private static let facts = try! NSRegularExpression(pattern:
        #"(?i) (?=(?:and|but|so) (?:every (?!time\b)|each |it starts |it shows |it says |it adds |it takes |the display |the actual |i see |i am seeing |i was |now i |somebody |we started |we ended |the numbers |"# + number + "))")
    private static let replaceCue = try! NSRegularExpression(pattern:
        #"(?i) (?=and (?:also )?(?:include|add|use|remove|exclude|keep|send|change|set|replace|count|subtract|multiply|divide)\b)"#)
    private static let only = try! NSRegularExpression(pattern:
        #"(?i)\b(?:(?:return|print|reply|respond|answer|give me|output|i want|i need) (?:with )?(?:only|just)\b|(?:digits|characters|number|value|code|word|text|json) only\b|nothing else\b|no (?:explanation|extra (?:words|text)|commentary)\b)"#)

    // Newlines inside a span always stand for a single source space.
    // Avoid splitting inside commands, URLs, identifiers and quoted data.
    private static func layout(_ body: String, title: String, corrected: Bool) -> String {
        LiteralText.transform(body, commands: false) { masked in
            let range = NSRange(masked.startIndex..., in: masked)
            if title == "Correction" {
                return masked.replacingOccurrences(of: #"(?i)(\binstead) (?=the |and |because |that |i )"#,
                    with: "$1\n", options: .regularExpression)
            }
            if corrected, let last = replaceCue.matches(in: masked, range: range).last,
               let cut = Range(last.range, in: masked) {
                return masked.replacingCharacters(in: cut, with: "\n")
            }
            guard ["Input", "Context", "Actual behavior", "Expected behavior"].contains(title),
                  quantity.numberOfMatches(in: masked, range: range) >= 2 else { return masked }
            return facts.stringByReplacingMatches(in: masked, range: range, withTemplate: "\n")
        }
    }

    static func render(_ input: String) -> (text: String, plan: FormatPlan) {
        let source = SmartV2.render(input)
        guard !source.plan.adds.isEmpty,
              SmartV2.preserves(input, source.text, plan: source.plan) else { return (input, FormatPlan()) }
        let parts = source.text.components(separatedBy: "\n\n")
        var plan = FormatPlan()
        var blocks = [String]()
        var exact = false
        for (i, section) in source.plan.adds.enumerated() {
            let title = section == "Expected output" ? "Output format" : section
            let corrected = i + 1 < source.plan.adds.count && source.plan.adds[i+1] == "Correction"
            let raw = parts[2*i+1]
            let text = layout(raw, title: title, corrected: corrected)
            if title == "Output format" {
                exact = only.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)) != nil
            } else if title == "Correction" || title == "Task" {
                exact = false
            }
            // Keep trailing format restrictions with the output request.
            if title == "Constraints", plan.adds.last == "Output format" {
                blocks[blocks.count-1] += "\n" + text
            } else {
                blocks.append(title + ": " + text)
                plan.adds.append(title)
            }
        }
        if exact, plan.adds.last == "Output format" {
            blocks.append("Answer only:")
            plan.adds.append("Answer only")
        }
        return (blocks.joined(separator: "\n\n"), plan)
    }

    static func preserves(_ input: String, _ text: String, plan: FormatPlan) -> Bool {
        if input.utf8.elementsEqual(text.utf8) { return true }
        let blocks = text.components(separatedBy: "\n\n")
        guard !plan.adds.isEmpty, blocks.count == plan.adds.count,
              plan.drops.isEmpty, plan.substitutions.isEmpty else { return false }
        var spans = [String]()
        for (i, title) in plan.adds.enumerated() {
            if title == "Answer only", i == blocks.count-1, i > 0,
               plan.adds[i-1] == "Output format", blocks[i] == "Answer only:" { continue }
            let prefix = title + ": "
            guard titles.contains(title), blocks[i].hasPrefix(prefix) else { return false }
            spans.append(blocks[i].dropFirst(prefix.count).replacingOccurrences(of: "\n", with: " "))
        }
        return spans.joined(separator: " ").utf8.elementsEqual(input.utf8)
    }
}

#endif
