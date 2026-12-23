import Foundation

// Hold literals outside the spoken-command grammar. Delimiters come only
// from paired commands, never from executing the dictated payload.
enum LiteralText {
    private static let protected = try! NSRegularExpression(pattern:
        #"(?i)\x60{3}[\s\S]*?\x60{3}|\x60[^\x60]*\x60|"[^"\n]*"|“[^”]*”|https?://\S*[^.,;!?\s]|\S+@\S*[^.,;!?\s]|(?<!\S)(?-i:git|npm|npx|swift|xcodebuild|bash|curl|sudo|python3?)\s+[^\n]+?(?=\s+end code block\b|\s+close quote\b|\s+end bold\b|$|\n)|\b[A-Za-z][\w]*[_\.][\w.]*\w(?:\(\))?|(?-i:\b[A-Za-z]+[a-z][A-Z][A-Za-z0-9]*\b)"#)
    private static let pairs = try! NSRegularExpression(pattern:
        #"(?i)(?:(?<=^)|(?<=[.!?,]\s))(?:(?:open |start )?code block[,:. ]+([\s\S]+?)\s+end code block|open quote[,: ]+(.+?)\s+close quote|(?:start )?bold[,: ]+(.+?)\s+end bold)\b(?=\s*[.!?,;:]|\s*$)"#)
    static func preservesLiterals(_ input:String,_ result:String) -> Bool {
        let ns = input as NSString
        var position = result.startIndex
        for match in protected.matches(in:input,range:NSRange(location:0,length:ns.length)) {
            let literal = ns.substring(with:match.range)
            guard let found = result.range(of:literal,options:.literal,range:position..<result.endIndex) else { return false }
            position = found.upperBound
        }
        return true
    }

    static func transform(_ input:String, commands:Bool, preserveSpokenLiterals:Bool = false, _ render:(String)->String) -> String {
        guard !input.contains("\u{e000}") else { return input }
        var values = [String]()
        var source = input
        func mask(_ regex:NSRegularExpression, paired:Bool) {
            let ns = source as NSString
            let modified = NSMutableString(string:source)
            for match in regex.matches(in:source,range:NSRange(location:0,length:ns.length)).reversed() {
                let value:String
                if paired {
                    guard let n = (1...3).first(where:{ match.range(at:$0).location != NSNotFound }) else { continue }
                    let body = ns.substring(with:match.range(at:n))
                    if n == 1 {
                        let fence = String(repeating:"\u{60}",count:3)
                        value = fence + "\n" + body + "\n" + fence
                    } else { value = n == 2 ? "“"+body+"”" : "**"+body+"**" }
                } else { value = ns.substring(with:match.range) }
                modified.replaceCharacters(in:match.range,with:"\u{e000}\(values.count)\u{e001}")
                values.append(value)
            }
            source = modified as String
        }
        mask(protected,paired:false)
        if commands { mask(pairs,paired:true) }
        else if preserveSpokenLiterals { mask(pairs,paired:false) }
        var result = render(source)
        for i in values.indices.reversed() {
            let token = "\u{e000}\(i)\u{e001}"
            guard result.components(separatedBy:token).count == 2 else { return input }
            result = result.replacingOccurrences(of:token,with:values[i])
        }
        return result
    }
}

// Why the finalized text is what it is. Logged through Diagnostics without
// any transcription content, and surfaced by the evaluation runner.
enum FormatOutcome: String, Equatable {
    case formatted             // structure was applied and validated
    case noFormatApplicable    // no rule applied; text passed through (cleaned)
    case rejectedByValidation  // formatting changed content; raw transcript kept
    case rawFallback           // formatter failed or returned empty; raw kept
}

struct FinalText {
    let raw: String
    let text: String
    let usedRaw: Bool
    let outcome: FormatOutcome

    static func prepare(raw:String, mode requestedMode:String, vocabulary:Vocabulary,
                        formatter:((String,String) throws -> String)? = nil) -> FinalText {
        #if PURRTYPE_FORMATTER_EVAL
        let mode = requestedMode
        #else
        let mode = DictationFormat.activeMode(requestedMode)
        #endif
        if mode == "verbatim" {
            return FinalText(raw:raw,text:raw,usedRaw:false,outcome:.noFormatApplicable)
        }
        let replaced = LiteralText.transform(raw,commands:false,preserveSpokenLiterals:mode == "cleanup") { vocabulary.apply($0,mode:mode) }
        let output: String
        let plan: FormatPlan
        do {
            if let formatter {
                output = try formatter(replaced,mode)
                plan = FormatPlan()
            } else {
                let rendered = DictationFormat.renderPlan(replaced,mode:mode)
                output = rendered.text
                plan = rendered.plan
            }
        } catch {
            return FinalText(raw:raw,text:raw,usedRaw:true,outcome:.rawFallback)
        }
        guard !output.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
            return FinalText(raw:raw,text:raw,usedRaw:true,outcome:.rawFallback)
        }
        #if PURRTYPE_FORMATTER_EVAL
        let legacyPreserved = (mode != "smart-v4" || SmartV4.preserves(replaced, output, plan: plan)) &&
            (mode != "smart-v3" || SmartV3.preserves(replaced, output, plan: plan)) &&
            (mode != "smart-v2" || SmartV2.preserves(replaced, output, plan: plan))
        #else
        let legacyPreserved = true
        #endif
        guard legacyPreserved, LiteralText.preservesLiterals(replaced,output),
              ContentCheck.preserves(replaced,output,plan:plan,cleanup:mode == "cleanup") else {
            return FinalText(raw:raw,text:raw,usedRaw:true,outcome:.rejectedByValidation)
        }
        return FinalText(raw:raw,text:output,usedRaw:false,
                         outcome: output == replaced ? .noFormatApplicable : .formatted)
    }
}

// Compare ordered lexical content including duplicates and numbers. Only
// presentation cues and engine-recorded plan phrases may be consumed or
// added; any other mismatch sends the untouched original to review.
enum ContentCheck {
    private static let lexical = try! NSRegularExpression(pattern:#"[\p{L}\p{M}\p{N}_]+(?:['’][\p{L}\p{M}]+)*|[=<>+%$@/\\]+"#)
    private static func tokens(_ text:String) -> [String] {
        let ns = text as NSString
        return lexical.matches(in:text,range:NSRange(location:0,length:ns.length)).map {
            ns.substring(with:$0.range).lowercased()
        }
    }

    // Presentation cues that never carry meaning in this app's grammar:
    // hesitation fillers and spoken formatting commands.
    private static let globalDrops: [String] = [
        "um","uh","ah","erm","hmm","you know","i mean",
        "sub bullet point","sub bullet","sub-bullet","bullet point","check box","checkbox",
        "new paragraph","new line","new section","numbered list","end list","heading","colon",
        "start code block","open code block","code block","end code block","open quote","close quote",
        "start bold","bold","end bold","first","firstly","and then","then","second","secondly","third",
        "thirdly","fourth","fifth","sixth","next","after that","lastly","finally"
    ]
    // Connectives that are only droppable when the output is actually
    // restructured (lists, headings), never in plain prose.
    private static let structuredDrops: [String] = ["and","it's","it’s","it is"]
    private static let startDrops: Set<String> = ["okay","ok","so","well","basically","um","uh","ah","erm"]

    // Fraction of input content tokens retained in the output (multiset
    // intersection). Presentation cues (fillers, spoken commands,
    // connectives, copula) are excluded from the input side — removing
    // them is always allowed. Gates the cloud polish rewrite: it must keep
    // at least CloudPolisher.minimumCoverage of dictated content words,
    // otherwise the normal Clean output is used instead.
    static func coverage(_ input: String, _ output: String) -> Double {
        let skip = Set((globalDrops + structuredDrops + Array(startDrops)).flatMap { tokens($0) })
        let source = tokens(input).filter { !skip.contains($0) }
        guard !source.isEmpty else { return 1.0 }
        var remaining = Dictionary(tokens(output).map { ($0, 1) }, uniquingKeysWith: +)
        var kept = 0
        for token in source {
            if let count = remaining[token], count > 0 {
                kept += 1
                remaining[token] = count - 1
            }
        }
        return Double(kept) / Double(source.count)
    }

    static func preserves(_ input:String, _ output:String, plan:FormatPlan = FormatPlan(), cleanup:Bool = false) -> Bool {
        if input == output { return true }
        var source = input
        let result = output
        // The grocery lead-in rewrite is a fixed presentation rule of the
        // list path; mirror it on the source side before comparing.
        if !cleanup && result.hasPrefix("Shopping list\n") {
            source = source.replacingOccurrences(
                of:#"(?i)^.*?(?:following is the list|supermarket list|shopping list|grocery list|list of supermarket)[.:,]\s+"#,
                with:"Shopping list ",options:.regularExpression)
        }
        // List markers are presentation; strip them before comparing tokens.
        if !cleanup {
            source = source.replacingOccurrences(of:#"(?m)^\d+\. "#,with:"",options:.regularExpression)
        }
        let stripped = cleanup ? result : result.replacingOccurrences(of:#"(?m)^\d+\. "#,with:"",options:.regularExpression)
        let expected = tokens(source)
        let actual = tokens(stripped)
        guard expected.count * actual.count <= 4_000_000 else { return false }
        let structured = result.contains("\n") || result.contains("**") || result.contains("“") ||
            result.contains("\u{60}\u{60}\u{60}")
        var drops = ((cleanup ? [] : globalDrops) + plan.drops).map(tokens).filter { !$0.isEmpty }
        if !cleanup && structured { drops += structuredDrops.map(tokens).filter { !$0.isEmpty } }
        let adds = plan.adds.map(tokens).filter { !$0.isEmpty }

        // Graph reachability over (input index, output index): advance on equal
        // tokens, skip an allowed drop on the input side, or skip an allowed
        // add (recorded heading) on the output side.
        var visited = Set<UInt64>()
        var stack = [(0,0)]
        while let (i,j) = stack.popLast() {
            if i == expected.count && j == actual.count { return true }
            let key = UInt64(i) << 32 | UInt64(j)
            if visited.contains(key) { continue }
            visited.insert(key)
            if i < expected.count && j < actual.count && expected[i] == actual[j] {
                stack.append((i+1,j+1))
            }
            // Recorded single-token substitutions (grammar polish contractions).
            if i < expected.count && j < actual.count,
               let replacement = plan.substitutions[expected[i]], replacement == actual[j] {
                stack.append((i+1,j+1))
            }
            // One of two identical adjacent function words may be consumed
            // (de-stutter), where the survivor may also carry a recorded
            // substitution ("dont dont" → "don't"). Content-word repeats
            // still fail validation.
            if !cleanup && i+1 < expected.count && j < actual.count && expected[i] == expected[i+1]
                && (expected[i] == actual[j] || plan.substitutions[expected[i]] == actual[j])
                && GrammarPolish.isStutterWord(expected[i]) {
                stack.append((i+2,j+1))
            }
            // Further identical tokens in the same stutter run ("the the the")
            // may also be consumed; a lone token can never be dropped.
            if !cleanup && i > 0 && i < expected.count && expected[i] == expected[i-1]
                && GrammarPolish.isStutterWord(expected[i]) {
                stack.append((i+1,j))
            }
            if i < expected.count {
                if !cleanup && i == 0 && startDrops.contains(expected[i]) { stack.append((i+1,j)) }
                if !cleanup && i == 0 && expected.count >= 2 && expected[0] == "you" && expected[1] == "know" {
                    stack.append((i+2,j))
                }
                for drop in drops where expected[i...].starts(with: drop) {
                    stack.append((i + drop.count, j))
                }
            }
            if j < actual.count {
                for add in adds where actual[j...].starts(with: add) {
                    stack.append((i, j + add.count))
                }
            }
        }
        return false
    }
}
