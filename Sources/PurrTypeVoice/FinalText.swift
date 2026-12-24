import Foundation

// Provenance for content-preservation validation. The engine records every
// cue phrase it consumes from the dictation and every heading it adds, so the
// validator can allow exactly those changes and reject anything else.
struct FormatPlan {
    var drops: [String] = []   // phrases consumed from the input
    var adds: [String] = []    // phrases introduced in the output (headings)
    var substitutions: [String:String] = [:]  // lowercased token → lowercased token (grammar polish)
}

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

    // UTF-16 ranges of protected literal spans (code, URLs, quotes,
    // identifiers, command lines). Polish validation uses these to keep
    // filler detection out of literal text — a filler word inside quotes
    // or a command argument is never deletable.
    static func protectedRanges(_ text: String) -> [NSRange] {
        let ns = text as NSString
        return protected.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { $0.range }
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
        let mode = DictationFormat.activeMode(requestedMode)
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
        guard LiteralText.preservesLiterals(replaced,output),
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

    // Presentation cues (fillers, spoken commands, connectives) never count as
    // content loss — removing them is always allowed.
    private static let presentationCues: Set<String> =
        Set((globalDrops + structuredDrops + Array(startDrops)).flatMap { tokens($0) })

    // MARK: Cloud polish rewrite validation (conservative, character-exact)
    //
    // Token walks and retention percentages cannot see meaning: dropping
    // "only" keeps 91% of words, a word multiset cannot tell the verb
    // "like" from the parenthetical ", like,", and tokenizers skip
    // operators ("x * 2" → "x 2") and signs ("-1" → "1"). Polish rewrites
    // are therefore accepted only when the output equals the input with
    // zero or more explicitly recognized filler occurrences deleted at
    // their ORIGINAL positions — compared character by character, so
    // punctuation, casing, operators, signs, numbers and whitespace must
    // all survive exactly:
    //   1. Position-tracked deletion spans — each recognized filler
    //      occurrence contributes candidate deletion spans at its exact
    //      character range (the word plus any adjacent separator
    //      characters the model may remove with it: spaces, tabs, commas,
    //      semicolons, colons — never newlines or sentence terminals).
    //      Hesitations (um, uh, ähm, erm, ah, hm…) are deletable anywhere
    //      standalone; discourse markers (okay, so, well, honestly, like,
    //      you know, i mean…) only when punctuation-parenthetical.
    //      Occurrences inside protected literals (code, URLs, quotes,
    //      identifiers, command lines) are never deletable, and a word
    //      earns a deletion budget only at the positions where it was
    //      recognized — the verb "like" is never deletable because ", like,"
    //      appears elsewhere.
    //   2. Character-exact walk — every input character either matches the
    //      next output character or falls inside a skipped candidate span;
    //      any other difference (dropped sign, operator, comma, casing
    //      change, reordering, invention) fails.
    //   3. Sentence-terminal punctuation (. ! ? …) must match exactly.
    //   4. Literals (code, URLs, identifiers, quotes) exact-match.
    //   5. Protected facts — numbers, negations, names and restrictive
    //      modifiers, all-or-nothing, multiset.
    // When preservation cannot be established, the rewrite is rejected
    // and the deterministic Clean output is kept.

    // Ordered subsequence: every output token appears in the input in the
    // same relative order (all tokens, duplicates kept). Reported in the
    // verdict for diagnostics; fillerDeletionOnly is the stricter gate.
    static func isOrderedSubsequence(_ input: String, _ output: String) -> Bool {
        let source = tokens(input)
        let produced = tokens(output)
        guard !produced.isEmpty else { return false }
        var index = 0
        for token in produced {
            while index < source.count && source[index] != token { index += 1 }
            guard index < source.count else { return false }
            index += 1
        }
        return true
    }

    // LCS-based fraction of input content tokens (presentation cues
    // excluded, duplicates counted) that survive in order. Reported in the
    // verdict for diagnostics; not an acceptance gate — percentages cannot
    // see meaning (dropping "only" keeps 91%).
    static func orderedRetention(_ input: String, _ output: String) -> Double {
        let source = tokens(input).filter { !presentationCues.contains($0) }
        let produced = tokens(output).filter { !presentationCues.contains($0) }
        guard !source.isEmpty else { return 1.0 }
        guard source.count * produced.count <= 4_000_000 else { return 0.0 }
        // LCS length over content tokens; two rows are enough.
        var previous = [Int](repeating: 0, count: produced.count + 1)
        for a in source {
            var current = [Int](repeating: 0, count: produced.count + 1)
            for (j, b) in produced.enumerated() {
                current[j + 1] = a == b ? previous[j] + 1 : max(previous[j + 1], current[j])
            }
            previous = current
        }
        return Double(previous[produced.count]) / Double(source.count)
    }

    private static let hesitationPattern = try! NSRegularExpression(pattern:
        #"(?i)(?<!\S)(?:u+m+|uh+|ähm+|äh+|eh+|erm+|ah+|h+m+|mm+)(?=[,;.…\s]|$)"#)
    private static let discoursePattern = try! NSRegularExpression(pattern:
        #"(?i)(?:(?<=^)|(?<=[,;.!?]\s))\s*(okay|ok|so|well|honestly|basically|actually|like|you know|i mean)(?=\s*[,;.!?]|\s*$)"#)
    private static let terminalsPattern = try! NSRegularExpression(pattern: #"[.!?…]+"#)

    // A recognized filler occurrence at its ORIGINAL character position.
    // wordStart/wordEnd are UTF-16 offsets of the filler word itself;
    // leadLen/trailLen count the separator characters immediately around
    // it that a rewrite may remove together with the word.
    private struct FillerOccurrence {
        let wordStart: Int
        let wordEnd: Int
        let leadLen: Int
        let trailLen: Int
    }

    // Separators a deletion span may extend over: space, tab, comma,
    // semicolon, colon. Never newlines (paragraphs are meaningful) and
    // never sentence terminals (. ! ? … are verified separately).
    private static func isSpanSeparator(_ u: unichar) -> Bool {
        u == 32 || u == 9 || u == 44 || u == 59 || u == 58
    }

    // Maximum separator units a span may extend on one side — keeps the
    // candidate grid small and rejects pathological separator runs.
    private static let maxSpanExtension = 4

    // All recognized filler occurrences with their exact positions.
    // Hesitations are deletable anywhere they appear as standalone words;
    // discourse markers only when wrapped by sentence punctuation on both
    // sides. Occurrences overlapping protected literals are excluded — a
    // filler word inside quotes, code or a command argument is content.
    private static func fillerOccurrences(_ input: String) -> [FillerOccurrence] {
        let ns = input as NSString
        let full = NSRange(location: 0, length: ns.length)
        let literalRanges = LiteralText.protectedRanges(input)
        func makeOccurrence(wordRange: NSRange) -> FillerOccurrence? {
            guard wordRange.location != NSNotFound else { return nil }
            for literal in literalRanges where NSIntersectionRange(wordRange, literal).length > 0 {
                return nil
            }
            var lead = 0
            while lead < maxSpanExtension,
                  wordRange.location - lead - 1 >= 0,
                  isSpanSeparator(ns.character(at: wordRange.location - lead - 1)) { lead += 1 }
            var trail = 0
            while trail < maxSpanExtension,
                  wordRange.location + wordRange.length + trail < ns.length,
                  isSpanSeparator(ns.character(at: wordRange.location + wordRange.length + trail)) { trail += 1 }
            return FillerOccurrence(wordStart: wordRange.location,
                                    wordEnd: wordRange.location + wordRange.length,
                                    leadLen: lead, trailLen: trail)
        }
        var found: [FillerOccurrence] = []
        for match in hesitationPattern.matches(in: input, range: full) {
            if let occurrence = makeOccurrence(wordRange: match.range) { found.append(occurrence) }
        }
        for match in discoursePattern.matches(in: input, range: full) {
            if let occurrence = makeOccurrence(wordRange: match.range(at: 1)) { found.append(occurrence) }
        }
        return found
    }

    // Number of recognized filler occurrences in the text that polish may
    // legitimately delete — counted at their original positions, excluding
    // literals. Used as the deterministic polish-call gate: when this is
    // zero there is nothing safe for the text model to remove, so the
    // cloud call is skipped (no cost, and clean dictations never touch
    // the text model).
    static func deletableFillerCount(_ input: String) -> Int {
        fillerOccurrences(input).count
    }

    // True when output is exactly input with zero or more recognized
    // filler occurrences deleted at their original positions — compared
    // CHARACTER by character. Every input character either matches the
    // next output character or falls inside a candidate deletion span
    // (the occurrence's word plus any adjacent separators, in any
    // combination). Any other difference — dropped sign, operator, comma
    // or casing change, reordering, invention, substantive deletion —
    // fails. A meaningful occurrence of a word is never deletable just
    // because the same word appears elsewhere as a filler: spans exist
    // only at the positions where the occurrence was recognized.
    static func fillerDeletionOnly(_ input: String, _ output: String) -> Bool {
        guard !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let ns = input as NSString
        let out = output as NSString
        let inputLength = ns.length
        let outputLength = out.length
        // Candidate deletion spans, grouped by their start offset: each
        // occurrence contributes (leadLen+1)×(trailLen+1) spans covering
        // every combination of adjacent separators taken or left in place.
        var spanEndsAt: [Int: [Int]] = [:]
        for occurrence in fillerOccurrences(input) {
            for takeLead in 0...occurrence.leadLen {
                for takeTrail in 0...occurrence.trailLen {
                    let start = occurrence.wordStart - takeLead
                    let end = occurrence.wordEnd + takeTrail
                    guard start >= 0, start < end, end <= inputLength else { continue }
                    spanEndsAt[start, default: []].append(end)
                }
            }
        }
        // Iterative DFS over (input offset, output offset): advance on
        // equal characters, or skip a candidate span on the input side.
        // Iterative, not recursive — long dictations must not blow the
        // stack. Reaching the end of both strings means the output is
        // exactly the input minus permitted spans.
        var visited = Set<UInt64>()
        var stack = [(0, 0)]
        while let (i, j) = stack.popLast() {
            if i == inputLength && j == outputLength { return true }
            let key = UInt64(i) << 32 | UInt64(j)
            if visited.contains(key) { continue }
            visited.insert(key)
            if visited.count > 2_000_000 { return false }   // pathological input: reject
            if i < inputLength && j < outputLength,
               ns.character(at: i) == out.character(at: j) {
                stack.append((i + 1, j + 1))
            }
            if let ends = spanEndsAt[i] {
                for end in ends { stack.append((end, j)) }
            }
        }
        return false
    }

    // Sentence-terminal punctuation must appear in the same sequence — a
    // rewritten statement must not become a question, and terminals may
    // not be added or dropped.
    static func sentenceTerminalsMatch(_ input: String, _ output: String) -> Bool {
        func marks(_ text: String) -> [String] {
            let ns = text as NSString
            return terminalsPattern.matches(in: text, range: NSRange(location: 0, length: ns.length))
                .map { ns.substring(with: $0.range) }
        }
        return marks(input) == marks(output)
    }

    struct PolishVerdict {
        let accepted: Bool
        let fillersOnly: Bool
        let ordered: Bool
        let retention: Double
        let literals: Bool
        let facts: Bool
        let terminals: Bool
    }

    // The single acceptance path for cloud polish rewrites. Every check
    // must pass; any failure keeps the deterministic Clean output. The
    // input is the text the polish model actually received (the validated
    // Clean output), so each pipeline hop — raw → Clean → polish — is
    // validated separately. ordered/retention are reported for
    // diagnostics only; acceptance is decided by fillersOnly, literals,
    // facts and terminals.
    static func judgePolish(_ input: String, _ output: String) -> PolishVerdict {
        let fillersOnly = fillerDeletionOnly(input, output)
        let ordered = isOrderedSubsequence(input, output)
        let retention = orderedRetention(input, output)
        let literals = LiteralText.preservesLiterals(input, output)
        let facts = protectedFactsIntact(input, output)
        let terminals = sentenceTerminalsMatch(input, output)
        return PolishVerdict(accepted: fillersOnly && literals && facts && terminals,
                             fillersOnly: fillersOnly, ordered: ordered, retention: retention,
                             literals: literals, facts: facts, terminals: terminals)
    }

    // Hard all-or-nothing protection for polish rewrites: every number,
    // negation, restrictive modifier and mid-sentence capitalized name in
    // the dictation must survive the rewrite. Unlike the retention
    // percentage these never compromise — one lost "200", "don't",
    // "unless" or "React" rejects the rewrite and the Clean output is
    // kept instead.
    private static let numberWords: [String: String] = [
        "zero":"0","one":"1","two":"2","three":"3","four":"4","five":"5",
        "six":"6","seven":"7","eight":"8","nine":"9","ten":"10",
        "eleven":"11","twelve":"12","thirteen":"13","fourteen":"14","fifteen":"15",
        "sixteen":"16","seventeen":"17","eighteen":"18","nineteen":"19","twenty":"20",
        "thirty":"30","forty":"40","fifty":"50","sixty":"60","seventy":"70",
        "eighty":"80","ninety":"90","hundred":"100","thousand":"1000",
        "million":"1000000","half":"0.5","quarter":"0.25"
    ]
    private static let negationWords: Set<String> = [
        "not","never","no","none","neither","nor","without","avoid",
        "don't","don’t","dont","doesn't","doesn’t","doesnt","didn't","didn’t","didnt",
        "cannot","can't","can’t","cant","won't","won’t","wont","shouldn't","shouldn’t",
        "shouldnt","mustn't","mustn’t","mustnt","isn't","isn’t","isnt","aren't","aren’t","arent"
    ]
    private static let digitsRegex = try! NSRegularExpression(pattern: #"\d+(?:[.,]\d+)*%?"#)

    // Restrictive and conditional modifiers — dropping one changes meaning
    // without touching negations ("only send…" vs "send…", "…unless…" vs
    // "…"). Multiset survival required, like negations.
    private static let protectedModifiers: Set<String> = [
        "only","unless","until","except","before","after","if","when",
        "must","should","may","never","shall","ought","merely","solely"
    ]

    private static func numberTokens(_ text: String) -> [String] {
        let ns = text as NSString
        var found = digitsRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range).lowercased() }
        for word in tokens(text) {
            if let mapped = numberWords[word] { found.append(mapped) }
        }
        return found
    }

    static func protectedFactsIntact(_ input: String, _ output: String) -> Bool {
        // Numbers (digits and number words, normalized) must all survive.
        var remainingNumbers = Dictionary(numberTokens(output).map { ($0, 1) }, uniquingKeysWith: +)
        for number in numberTokens(input) {
            guard let count = remainingNumbers[number], count > 0 else { return false }
            remainingNumbers[number] = count - 1
        }
        // Negations must all survive — dropping one can invert meaning.
        var remainingNegations = Dictionary(tokens(output).filter { negationWords.contains($0) }
            .map { ($0, 1) }, uniquingKeysWith: +)
        for token in tokens(input) where negationWords.contains(token) {
            guard let count = remainingNegations[token], count > 0 else { return false }
            remainingNegations[token] = count - 1
        }
        // Restrictive/conditional modifiers must all survive — dropping
        // "only" or "unless" changes meaning without touching negations.
        var remainingModifiers = Dictionary(tokens(output).filter { protectedModifiers.contains($0) }
            .map { ($0, 1) }, uniquingKeysWith: +)
        for token in tokens(input) where protectedModifiers.contains(token) {
            guard let count = remainingModifiers[token], count > 0 else { return false }
            remainingModifiers[token] = count - 1
        }
        // Mid-sentence capitalized words (names like React, Alex) must survive.
        let inputWords = input.split(separator: " ")
        var names = Set<String>()
        for (index, word) in inputWords.enumerated() {
            let stripped = word.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:\u{22}“”()"))
            guard let first = stripped.first, first.isUppercase,
                  stripped != "I", !stripped.hasPrefix("I'"), !stripped.hasPrefix("I’"),
                  index > 0, let prev = inputWords[index - 1].last, !".!?".contains(prev) else { continue }
            names.insert(stripped.lowercased())
        }
        let outputLower = output.lowercased()
        for name in names {
            let pattern = "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: name) + "(?![\\p{L}])"
            if outputLower.range(of: pattern, options: .regularExpression) == nil { return false }
        }
        return true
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
