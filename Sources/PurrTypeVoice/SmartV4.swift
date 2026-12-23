#if PURRTYPE_FORMATTER_EVAL
import Foundation

// Reuse literal-aware boundaries, but require a clear restart before
// promoting a verb in the middle of a story to a separate instruction.
enum SmartV4 {
    private static let tags = ["context", "input", "request", "correction",
                               "actual_behavior", "expected_behavior", "output_format"]
    private static let restart = try! NSRegularExpression(pattern:
        #"(?i)^(?:(?:and|but|okay|ok|just|please|now) )*(?:so|anyways?|back to|can you|could you|i (?:want|need) you to|the (?:actual )?(?:task|request|question) is|how (?:many|much|long)|what (?:is|are))\b"#)

    static func render(_ input: String) -> (text: String, plan: FormatPlan) {
        let plain = (input, FormatPlan())
        let source = SmartV2.render(input)
        let labels = source.plan.adds
        guard !labels.isEmpty, SmartV2.preserves(input, source.text, plan: source.plan) else { return plain }
        let parts = source.text.components(separatedBy: "\n\n")
        var spans: [(tag: String, body: String)] = []
        for (i, label) in labels.enumerated() {
            let body = parts[2*i+1]
            let previous = spans.last?.tag
            let tag: String
            switch label {
            case "Task":
                let clear = restart.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)) != nil
                tag = clear ? "request" : previous ?? "request"
            case "Constraints":
                // A trailing prohibition often qualifies the requested response.
                tag = previous == "output_format" ? "output_format" : "request"
            case "Expected output": tag = "output_format"
            case "Correction": tag = "correction"
            case "Input": tag = "input"
            case "Actual behavior": tag = "actual_behavior"
            case "Expected behavior": tag = "expected_behavior"
            default: tag = "context"
            }
            if previous == tag && tag != "correction" {
                spans[spans.count-1].body += " " + body
            } else {
                spans.append((tag, body))
            }
        }
        guard spans.count > 1 else { return plain }
        let mixed = spans.contains { ["input","correction","actual_behavior","expected_behavior"].contains($0.tag) }
            || (labels.contains("Aside") && spans.contains { $0.tag == "request" })
            || labels.filter { $0 == "Constraints" }.count > 1
        // Never escape or rewrite dictated markup. For simple requests, only
        // separate paragraphs, leaving the speaker's own output cue last.
        guard mixed, input.rangeOfCharacter(from: CharacterSet(charactersIn: "<>&")) == nil else {
            return (spans.map { $0.body }.joined(separator: "\n\n"), FormatPlan())
        }
        var plan = FormatPlan()
        let blocks = spans.map { span -> String in
            let open = "<" + span.tag + ">"
            let close = "</" + span.tag + ">"
            plan.adds += [open, close]
            return [open, span.body, close].joined(separator: "\n")
        }
        return (blocks.joined(separator: "\n\n"), plan)
    }

    static func preserves(_ input: String, _ text: String, plan: FormatPlan) -> Bool {
        guard plan.drops.isEmpty, plan.substitutions.isEmpty else { return false }
        if input.utf8.elementsEqual(text.utf8) { return plan.adds.isEmpty }
        let blocks = text.components(separatedBy: "\n\n")
        guard blocks.count > 1, !input.contains(where: { $0.isNewline }) else { return false }
        if plan.adds.isEmpty {
            return blocks.joined(separator: " ").utf8.elementsEqual(input.utf8)
        }
        guard plan.adds.count == 2 * blocks.count else { return false }
        var bodies = [String]()
        for (i, block) in blocks.enumerated() {
            let lines = block.components(separatedBy: "\n")
            guard lines.count == 3, plan.adds[2*i] == lines[0], plan.adds[2*i+1] == lines[2],
                  tags.contains(where: { lines[0] == "<" + $0 + ">" && lines[2] == "</" + $0 + ">" })
            else { return false }
            bodies.append(lines[1])
        }
        return bodies.joined(separator: " ").utf8.elementsEqual(input.utf8)
    }
}

#endif
