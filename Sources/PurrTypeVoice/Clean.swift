import Foundation

// Only remove distinct hesitation tokens. Leave ambiguous words like "like" alone.
// A comma paired with a removed filler is preserved when it belongs to the
// preceding word (a capitalized name such as "Hey Alex, um, can you…"); it is
// dropped when it merely punctuates the disfluency ("can you, uh, send…").
func clean(_ input: String) -> String {
    let source = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let leading = #"(?i)^(?:um+|uh+|ah+|erm+|you know|i mean)[,;…]+\s*"#
    let paired = try! NSRegularExpression(pattern:
        #"(?i)(^|(?<=[.!?])\s+|\s)([\p{L}'’]+),\s+(?:um+|uh+|ah+|erm+|you know|i mean),(\s+)"#)
    let standalone = #"(?i)(?<!\S)(?:um+|uh+|ah+|erm+)(?:[,;…]+)?(?=\s|$)"#
    let discourse: Set<String> = ["hey","hi","hello","well","okay","ok","so","yes","no","right","look",
                                  "i","you","he","she","it","we","they","this","that","there","here"]
    var result = source.replacingOccurrences(of: leading, with: "", options: .regularExpression)
    do {
        let ns = result as NSString
        let modified = NSMutableString(string: result)
        for match in paired.matches(in: result, range: NSRange(location: 0, length: ns.length)).reversed() {
            let word = ns.substring(with: match.range(at: 2))
            let prefix = ns.substring(with: match.range(at: 1))
            let trailing = ns.substring(with: match.range(at: 3))
            let keepsComma = match.range.location > 0 && !prefix.isEmpty && word.first?.isUppercase == true &&
                !discourse.contains(word.lowercased())
            let replacement = prefix + word + (keepsComma ? "," : "") + trailing
            modified.replaceCharacters(in: match.range, with: replacement)
        }
        result = modified as String
    }
    result = result.replacingOccurrences(of: standalone, with: "", options: .regularExpression)
    if result == source { return source }
    result = result.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    return result.prefix(1).uppercased() + String(result.dropFirst())
}

enum DictationFormat {
    static func activeMode(_ saved: String?) -> String {
        saved == "verbatim" ? "verbatim" : "cleanup"
    }

    static func capital(_ s:String) -> String {
        let word = s.prefix(while:{ !$0.isWhitespace }).trimmingCharacters(in:CharacterSet(charactersIn:".,!?;:"))
        if word.contains(where:{ "_./@=-()".contains($0) }) || word.first?.isNumber == true { return s }
        if s.prefix(while:{ !$0.isWhitespace }).dropFirst().contains(where:{ $0.isUppercase }) { return s }
        return s.prefix(1).uppercased() + String(s.dropFirst())
    }

    #if PURRTYPE_FORMATTER_EVAL
    // A spoken list can introduce its subject inside or before the first item.
    // Split only explicit lead-ins, and only when multiple list entries are present.
    private static func preface(_ text:String) -> (String,String)? {
        let lead = #"(?i)^(?:i need you to list|the following items are|here are the things|let['’]s say (?:that )?we have|we need to do the following|my requirements are)\b[\s,:.]+"#
        if let range = text.range(of:lead,options:.regularExpression) {
            let heading = String(text[range]).trimmingCharacters(in:CharacterSet(charactersIn:" \t\n,:."))
            let rest = String(text[range.upperBound...])
            if !rest.isEmpty { return (capital(heading)+":",rest) }
        }
        let pattern = #"(?i)^(?:(?:the\s+(?:things?|items?|colors?|colours?|changes?|features?|requirements?|tasks?|steps?)\s+(?:that\s+)?(?:i|we)\s+(?:want|need|would like)|what\s+(?:i|we)\s+(?:want|need|would like))\s+(?:is|are)\b)[\s,:-]+"#
        guard let range = text.range(of:pattern,options:.regularExpression) else { return nil }
        let heading = String(text[range]).trimmingCharacters(in:CharacterSet(charactersIn:" \t\n,:-"))
        let item = String(text[range.upperBound...]).trimmingCharacters(in:.whitespacesAndNewlines)
        guard !item.isEmpty else { return nil }
        return (capital(heading),item)
    }

    private static func unsafeSequence(_ text:String) -> Bool {
        text.range(of:#"(?i)\b(if|unless|until|rather than|instead of|by then|since then|back then|now and then|every now and then|only then)\b"#,options:.regularExpression) != nil
    }

    private static func numbered(_ items:[String]) -> String {
        var rows = items
        // Drop repeated spoken labels only for short parallel entries.
        let label = #"(?i)^it(?:['’]s| is)\s+"#
        let nouns = rows.map { $0.replacingOccurrences(of:label,with:"",options:.regularExpression) }
        if rows.count >= 3, zip(nouns,rows).allSatisfy({ item, original in
            item != original && !item.isEmpty && item.split(separator:" ").count <= 3 &&
            item.range(of:#"(?i)\b(not|never|no|probably|maybe|really|too|very|going|been)\b"#,options:.regularExpression) == nil
        }) { rows = nouns }
        return rows.enumerated().map { "\($0.offset+1). " + capital($0.element) }.joined(separator:"\n")
    }

    // Only infer a comma list after an explicit lead-in. Leave thousands separators intact.
    static func commaList(_ body:String) -> String? {
        guard !unsafeSequence(body), !body.contains("\n") else { return nil }
        var rest = body.replacingOccurrences(of:#"(?i)^first(?:ly)?[,\s]+"#,with:"",options:.regularExpression)
        if rest.hasSuffix(".") { rest.removeLast() }
        var rows = rest.components(separatedBy:", ").map { $0.trimmingCharacters(in:.whitespaces) }
        guard (2...16).contains(rows.count), let last = rows.last else { return nil }
        if let and = last.range(of:#"(?i)^and\s+"#,options:.regularExpression) {
            rows[rows.count-1] = String(last[and.upperBound...])
        } else if let and = last.range(of:#"(?i)\s+and\s+"#,options:.regularExpression),
                  rows.dropLast().allSatisfy({ !$0.contains(" ") }) {
            // "red, green and blue" is parallel. Avoid splitting compound phrases.
            let left = String(last[..<and.lowerBound])
            let right = String(last[and.upperBound...])
            if !left.contains(" ") && !right.contains(" ") {
                rows[rows.count-1] = left
                rows.append(right)
            }
        }
        guard (3...16).contains(rows.count) else { return nil }
        guard rows.allSatisfy({ row in
            !row.isEmpty && row.split(separator:" ").count <= 4 &&
            row.range(of:#"(?i)[.!?;:]|^(?:or|and|but|except|not|then|which|who|so|because|though|while|when|where|with|without|instead|however|please|in fact)\b"#,options:.regularExpression) == nil
        }) else { return nil }
        return numbered(rows)
    }

    // And-chain enumerations: "I have six monitors and three PCs and two
    // consoles" → intro + numbered list. Conservative: requires an
    // enumeration opener, ≥3 short noun-phrase items, and no verb-initial
    // items (verb chains belong to the semantic engine). The chain stops at
    // the first clause — trailing commentary ("…and honestly it's too
    // much") stays prose after the list instead of becoming a list item.
    // "And" dividers are validator-safe via structuredDrops.
    static func andChain(_ text: String) -> String? {
        guard !unsafeSequence(text), !text.contains("\n") else { return nil }
        let opener = try! NSRegularExpression(pattern:
            #"(?i)\b(?:i|we)\s+(?:have|need|want|would like|got|'ve got|’ve got)\b"#)
        let ns = text as NSString
        guard let m = opener.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let intro = ns.substring(to: m.range.upperBound).trimmingCharacters(in: .whitespaces)
        let chain = String(ns.substring(from: m.range.upperBound)).trimmingCharacters(in: .whitespaces)
        guard !intro.isEmpty, !chain.isEmpty,
              chain.range(of: #"[.!?]"#, options: .regularExpression) == nil else { return nil }
        let rawParts = chain.replacingOccurrences(of: #"(?i)\s+and\s+"#, with: "\n", options: .regularExpression)
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        // The enumeration ends at the first clause; everything from there
        // on is commentary that keeps its original wording as prose.
        let splitAt = rawParts.firstIndex { !isNounPhrase($0) } ?? rawParts.count
        let parts = Array(rawParts[..<splitAt])
        let remainder = splitAt < rawParts.count ? rawParts[splitAt...].joined(separator: " and ") : nil
        guard (3...8).contains(parts.count) else { return nil }
        let badStart = #"(?i)^(?:or|and|but|except|not|then|which|who|so|because|though|while|when|where|with|without|instead|however|please|in fact)\b"#
        guard parts.allSatisfy({ part in
            !part.isEmpty && part.split(separator: " ").count <= 5 &&
            part.range(of: #"[.!?;:]"#, options: .regularExpression) == nil &&
            part.range(of: badStart, options: .regularExpression) == nil &&
            !PromptStructure.verbs.contains(part.split(separator: " ").first.map { String($0).lowercased() } ?? "")
        }) else { return nil }
        var result = capital(intro) + ":\n\n" + numbered(parts)
        if let remainder = remainder, !remainder.isEmpty {
            result += "\n\n" + capital(remainder)
        }
        return result
    }

    // Noun-phrase test for enumeration items. Rejects clause signals:
    // subject-pronoun openers ("I don't know why"), contractions ("it's",
    // "don't" — GrammarPolish has already restored apostrophes), and
    // inflected verbs after the first word ("the build takes forever").
    // Exact verb matches only count at the first word (the caller's
    // verb-initial guard), so noun items like "a morning run" stay lists.
    private static func isNounPhrase(_ part: String) -> Bool {
        let words = part.lowercased().split(separator: " ").map { String($0) }
        guard let first = words.first else { return false }
        if ["i","we","you","he","she","it","they","there"].contains(first) { return false }
        if part.range(of: #"['’](?:s|re|ve|ll|d|m)\b|\b\w+n['’]t\b"#, options: .regularExpression) != nil { return false }
        if part.range(of: #"(?i)\b(?:dont|doesnt|didnt|isnt|arent|wasnt|werent|cant|couldnt|wont|wouldnt|shouldnt)\b"#, options: .regularExpression) != nil { return false }
        for (index, word) in words.enumerated() where index >= 1 {
            let cleaned = word.trimmingCharacters(in: CharacterSet(charactersIn: ",.!?;:"))
            if isInflectedVerb(cleaned) { return false }
        }
        return true
    }

    // Stems of inflected verb forms ("takes"→"take", "crashes"→"crash",
    // "failing"→"fail", "stopped"→"stop") matched against the semantic
    // engine's verb lexicon and a small problem-word set.
    private static func isInflectedVerb(_ word: String) -> Bool {
        var stems: [String] = []
        if word.hasSuffix("ing"), word.count > 4 {
            let stem = String(word.dropLast(3))
            stems += [stem, stem + "e"]
            if stem.count > 1, stem.last == stem.dropLast().last { stems.append(String(stem.dropLast())) }
        }
        if word.hasSuffix("ed"), word.count > 3 {
            let stem = String(word.dropLast(2))
            stems += [stem, stem + "e"]
            if stem.count > 1, stem.last == stem.dropLast().last { stems.append(String(stem.dropLast())) }
        }
        if word.hasSuffix("es"), word.count > 3 { stems.append(String(word.dropLast(2))) }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 2 { stems.append(String(word.dropLast())) }
        let problemWords: Set<String> = ["crash","fail","failure","error","bug","broken","freeze",
            "hang","stuck","missing","wrong","slow"]
        return stems.contains { PromptStructure.verbs.contains($0) || problemWords.contains($0) }
    }

    private static func list(_ text:String) -> String {
        if let (heading,rest) = preface(text) {
            let explicit = rest.range(of:#"(?i)^(?:first(?:ly)?|bullet point)\b"#,options:.regularExpression) != nil
            let candidate = explicit ? rest : "First, " + rest
            if let formatted = listCore(candidate) ?? commaList(rest) {
                return heading + "\n\n" + formatted
            }
        }
        if let result = listCore(text) { return result }
        // Without "first", require two actual transitions, never just a single "then".
        if text.range(of:#"(?i)^(?:first|firstly|bullet point|then)\b"#,options:.regularExpression) == nil,
           let result = listCore("First, " + text, implicit:true) { return result }
        return text
    }

    static func listCore(_ text:String, implicit:Bool = false) -> String? {
        let bullet = text.lowercased().hasPrefix("bullet point")
        let intro = bullet ? #"(?i)^bullet point[,:.\s]+"# : #"(?i)^first(?:ly)?\b[,:.\s]+"#
        guard let start = text.range(of:intro,options:.regularExpression) else { return nil }
        let rest = String(text[start.upperBound...])
        if !bullet && unsafeSequence(rest) { return nil }
        let pattern = bullet ? #"(?i)[,;.\s]+(bullet point)[,:.\s]+"# :
            #"(?i)[,;.\s]+(?:and\s+)?(then|after that|next|finally|lastly|second(?:ly)?|third(?:ly)?|fourth|fifth|sixth)\b[,:.\s]+"#
        guard let re = try? NSRegularExpression(pattern:pattern) else { return nil }
        let ns = rest as NSString
        let matches = re.matches(in:rest,range:NSRange(location:0,length:ns.length))
        guard !matches.isEmpty else { return nil }
        if implicit {
            let transitions = matches.filter { ns.substring(with:$0.range(at:1)).lowercased() == "then" }
            guard matches.count >= 2, transitions.count >= 2 else { return nil }
        }
        var offset = 0
        var rows = [String]()
        let ordinals = ["second":2,"secondly":2,"third":3,"thirdly":3,"fourth":4,"fifth":5,"sixth":6]
        for (i,m) in matches.enumerated() {
            let marker = ns.substring(with:m.range(at:1)).lowercased()
            let divider = ns.substring(with:m.range)
            if let n = ordinals[marker], n != i+2 { return nil }
            if ["finally","lastly"].contains(marker) && i != matches.count-1 { return nil }
            if !bullet && !["then","after that","finally","lastly"].contains(marker) && !divider.contains(where:{",.;:".contains($0)}) { return nil }
            rows.append(ns.substring(with:NSRange(location:offset,length:m.range.location-offset)))
            offset = NSMaxRange(m.range)
        }
        rows.append(ns.substring(from:offset))
        guard rows.allSatisfy({ !$0.isEmpty && $0.range(of:#"[.!?]\s+"#,options:.regularExpression) == nil }) else { return nil }
        if let last = rows.last, last.hasSuffix(".") && last.filter({$0 == "."}).count == 1 {
            rows[rows.count-1] = String(last.dropLast())
        }
        var heading = ""
        if let first = rows.first, let (intro,item) = preface(first) {
            heading = intro + "\n\n"
            rows[0] = item
        }
        if bullet { return heading + rows.map { "- " + $0 }.joined(separator:"\n") }
        return heading + numbered(rows)
    }

    // Section names are spoken explicitly. Keep the payload exactly as dictated,
    // including negations, code and URLs. A single ordinary label stays prose.
    private static let sectionRegex = try! NSRegularExpression(
        pattern:#"(?i)(?:^|[.!?;]\s+)(?:new section[,:]?\s+)?(role|goal|task|context|background|input|instructions|requirements|constraints|output format|expected output|steps|examples?|audience|tone|avoid|acceptance criteria|pros|cons|objectives?|bug report|technical requirements|actual behavior|current behavior|expected behavior|reproduction steps|test cases|non-goals|questions|deliverables|checklist)(?:\s+colon[,:]?|:|,|\.)\s+"#)
    private static func layout(_ text:String) -> String {
        text.replacingOccurrences(of:#"(?i)([.!?])\s+new paragraph[,. :]\s*"#,with:"$1\n\n",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)([.!?])\s+new line[,. :]\s*"#,with:"$1\n",options:.regularExpression)
    }

    static func body(_ text:String, checklist:Bool = false) -> String {
        let safe = !text.contains("://") && !text.contains("\u{60}") && !text.contains("\"") && !text.contains("“")
        guard safe else { return text }
        let formatted = layout(text).components(separatedBy:"\n").map { line -> String in
            let check = line.range(of:#"(?i)^check\s?box[,:.\s]+"#,options:.regularExpression) != nil
            let source = check ? line.replacingOccurrences(of:#"(?i)\bcheck\s?box\b"#,with:"bullet point",options:.regularExpression) : line
            let result = list(source)
            if result == source { return line }
            if !check && !checklist { return result }
            return result.replacingOccurrences(of:#"(?m)^(?:-|\d+\.) "#,with:"- [ ] ",options:.regularExpression)
        }
        return formatted.joined(separator:"\n")
    }

    private static func sections(_ text:String) -> String? {
        let ns = text as NSString
        let matches = sectionRegex.matches(in:text,range:NSRange(location:0,length:ns.length))
        guard let first = matches.first, first.range.location == 0,
              matches.count >= 2 || ns.substring(with:first.range(at:1)).lowercased() == "checklist" else { return nil }
        var result = [String]()
        for (i,m) in matches.enumerated() {
            let start = NSMaxRange(m.range)
            let end = i+1 == matches.count ? ns.length : matches[i+1].range.location + 1
            guard end > start else { return nil }
            let content = ns.substring(with:NSRange(location:start,length:end-start)).trimmingCharacters(in:.whitespaces)
            let title = capital(ns.substring(with:m.range(at:1)).lowercased())
            result.append("## " + title + "\n\n" + body(content,checklist:title == "Checklist"))
        }
        return result.joined(separator:"\n\n")
    }

    #endif

    static func render(_ input:String, mode:String) -> String {
        renderPlan(input, mode: mode).text
    }

    // Returns the rendered text plus the provenance plan describing every cue
    // consumed and heading added, for content-preservation validation.
    static func renderPlan(_ input:String, mode requestedMode:String) -> (text:String, plan:FormatPlan) {
        #if PURRTYPE_FORMATTER_EVAL
        let mode = requestedMode
        #else
        let mode = activeMode(requestedMode)
        #endif
        if mode == "verbatim" { return (input.trimmingCharacters(in:.whitespacesAndNewlines), FormatPlan()) }
        if mode == "cleanup" { return ProseCleanup.render(input) }
        #if PURRTYPE_FORMATTER_EVAL
        if mode == "smart-v3" { return SmartV3.render(input) }
        if mode == "smart-v4" { return SmartV4.render(input) }
        if mode == "smart-v2" { return SmartV2.render(input) }
        var plan = FormatPlan()
        let text = LiteralText.transform(input,commands:mode.hasPrefix("smart")) { masked in
            var rendered = renderPlain(masked,mode:mode)
            if mode.hasPrefix("smart"), rendered.text != masked,
               mismatchedListCount(masked, rendered.text) {
                rendered = (clean(masked), FormatPlan())
            }
            let polished = GrammarPolish.apply(rendered.text)
            plan = rendered.plan
            for (key,value) in polished.substitutions { plan.substitutions[key] = value }
            return polished.text
        }
        return (text, plan)
        #else
        return ProseCleanup.render(input)
        #endif
    }

    #if PURRTYPE_FORMATTER_EVAL
    // A numbered list signals completeness. Keep an incomplete dictation in
    // prose so the assistant has no additional cue to fill the missing slots.
    private static let declaredCount = try! NSRegularExpression(pattern:
        #"(?i)\b(\d+|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)\s+(?:changes|tasks|steps|items|things|fixes|requests|issues|problems|points|questions|features|requirements)\b"#)

    private static func mismatchedListCount(_ source: String, _ result: String) -> Bool {
        guard result.contains("1. "),
              let match = declaredCount.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)) else { return false }
        let count = (source as NSString).substring(with: match.range(at: 1)).lowercased()
        let names = ["zero","one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"]
        let lines = result.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.hasPrefix("1. ") }) else { return false }
        let rows = lines[start...].prefix { $0.range(of: #"^\d+\. "#, options: .regularExpression) != nil }
        return rows.count != (Int(count) ?? names.firstIndex(of: count)) ||
            declaredCount.firstMatch(in: lines[start], range: NSRange(lines[start].startIndex..., in: lines[start])) != nil
    }

    private static func renderPlain(_ input:String, mode:String) -> (text:String, plan:FormatPlan) {
        if mode == "verbatim" { return (input.trimmingCharacters(in:.whitespacesAndNewlines), FormatPlan()) }
        let base = clean(input)
        guard mode.hasPrefix("smart") else { return (base, FormatPlan()) }
        let boost = mode.hasSuffix("-boost")
        if base.contains("\n") {
            let rows = base.components(separatedBy:"\n")
            if rows.count >= 2, rows[0].hasPrefix("1. "),
               let (intro,first) = preface(String(rows[0].dropFirst(3))),
               rows.enumerated().allSatisfy({ $0.element.hasPrefix("\($0.offset+1). ") }) {
                return (intro + "\n\n1. " + capital(first) + "\n" + rows.dropFirst().joined(separator:"\n"), FormatPlan())
            }
            return (base, FormatPlan())
        }
        if base.contains("://") || base.contains("\u{60}") || base.contains("\"") || base.contains("“") {
            return (sections(base) ?? base, FormatPlan())
        }
        var s = base.replacingOccurrences(of:#"(?i)^(?:okay|ok|so|well|basically|you know),\s+(?=(?:first|please|can you|could you|i need|we need|bullet point|goal)\b)"#,with:"",options:.regularExpression)
        if s != base { s = capital(s) }
        // A shared first-person subject also governs "and don't ..." in
        // opinions. It does not turn the rest of that sentence into commands.
        if s.range(of: #"(?i)^(?:i|we) (?:like|love|hate|enjoy|prefer|think|feel)\b[^.!?]*[.!?]?$"#,
                   options: .regularExpression) != nil { return (s, FormatPlan()) }
        if let explicit = SpokenLayout.render(s) { return (explicit, FormatPlan()) }
        if let formatted = sections(s) { return (formatted, FormatPlan()) }
        // The established list machinery runs before semantic sections so bare
        // spoken lists keep their heading-free style.
        if preface(s) != nil {
            let formatted = list(s)
            if formatted != s { return (formatted, FormatPlan()) }
        }
        if let direct = listCore(s) { return (direct, FormatPlan()) }
        // Preserve the request's introductory sentence when it enumerates tasks afterwards.
        if let split = s.range(of:#"(?i)(?:[.!?:]|\blist,)\s+(?=first(?:ly)?\b|bullet point\b)"#,options:.regularExpression) {
            let tail = String(s[split.upperBound...])
            let formatted = list(tail)
            if formatted != tail {
                var heading = String(s[..<split.upperBound]).trimmingCharacters(in:.whitespaces)
                let grocery = #"(?i)^(?:(?:okay|ok),?\s+)?(?:so\s+)?(?:let['’]s say (?:that )?)?(?:we have |i have )?(?:a |the )?(?:list of supermarket|supermarket list|shopping list|grocery list)(?:,? (?:and|in) the following is the list)?[.:,]?$"#
                if heading.range(of:grocery,options:.regularExpression) != nil { heading = "Shopping list" }
                return (heading + "\n\n" + formatted, FormatPlan())
            }
        }
        // Without "first", require two actual transitions, never just a single "then".
        if s.range(of:#"(?i)^(?:first|firstly|bullet point|then)\b"#,options:.regularExpression) == nil,
           let implicit = listCore("First, " + s, implicit:true) { return (implicit, FormatPlan()) }
        // And-chain enumerations keep the bare-list style, before semantic sections.
        if let chain = andChain(s) { return (chain, FormatPlan()) }
        if let semantic = PromptStructure.render(s, xml: boost) {
            guard boost else { return (semantic.text, semantic.plan) }
            // Prompt booster: evidence-backed practices from vendor docs and
            // benchmarking research — XML section tags plus one explicit
            // reasoning / output-format nudge. The nudge is recorded as a
            // plan addition so content validation allows exactly this
            // sentence and nothing else.
            var plan = semantic.plan
            let nudge = "Think step by step, then answer with clear sections addressing every point above."
            plan.adds.append(nudge)
            return (semantic.text + "\n\n" + nudge, plan)
        }
        return (body(s), FormatPlan())
    }
    #endif
}

// Conservative, deterministic grammar polish for dictated text. Only
// unambiguous mechanical slips are fixed: missing apostrophes in common
// contractions, the standalone pronoun "i", spacing before punctuation and
// sentence-start capitalization. Ambiguous forms ("its" vs "it's", "lets")
// and meaningful repetitions stay exactly as dictated. Runs while literals
// are masked, so code, URLs and quoted payloads are never touched. Token-
// changing fixes are recorded as plan substitutions for ContentCheck;
// capitalization is invisible to the lowercased token comparison.
enum GrammarPolish {
    // Function words whose immediate duplication is a speech stutter, never
    // emphasis or grammar. Content words ("really really") and legitimate
    // duplicates ("that that", "had had") are deliberately absent, and so are
    // emphasis words ("yes yes", "please please", "so so", "well well").
    static let stutterWords: Set<String> = [
        "the","a","an","is","are","was","were","be","been","being",
        "to","of","and","or","but","if","then","than","when","what","who",
        "in","on","at","for","with","from","by",
        "it","this","these","those","i","we","you","he","she","they",
        "my","your","our","his","her","their","its",
        "have","has","do","does","did","not","just",
        "can","could","will","would","should","may","might","must",
        // Apostrophe-less contraction forms ("dont dont" → "don't").
        "dont","cant","wont","doesnt","didnt","isnt","arent","wasnt","werent",
        "havent","hasnt","hadnt","couldnt","shouldnt","wouldnt",
        "im","ive","thats","whats","youre","youve","weve","theyre","theyve"
    ]

    // Membership test shared by the de-stutter pass and ContentCheck:
    // lowercased, apostrophes stripped, so "don't" and "dont" agree.
    static func isStutterWord(_ word:String) -> Bool {
        let normalized = word.lowercased()
            .replacingOccurrences(of:"'",with:"")
            .replacingOccurrences(of:"’",with:"")
        return stutterWords.contains(normalized)
    }

    private static let contractions: [String:String] = [
        "dont":"don't","cant":"can't","wont":"won't","doesnt":"doesn't","didnt":"didn't",
        "isnt":"isn't","arent":"aren't","wasnt":"wasn't","werent":"weren't",
        "havent":"haven't","hasnt":"hasn't","hadnt":"hadn't",
        "couldnt":"couldn't","shouldnt":"shouldn't","wouldnt":"wouldn't",
        "im":"I'm","ive":"I've","thats":"that's","whats":"what's",
        "youre":"you're","youve":"you've","weve":"we've","theyre":"they're","theyve":"they've"
    ]

    static func apply(_ text:String, legacy: Bool = true) -> (text:String, substitutions:[String:String]) {
        var s = text.replacingOccurrences(of:#"(?<=\S)[ \t]{2,}"#,with:" ",options:.regularExpression)
        s = s.replacingOccurrences(of:#"([\p{L}\p{N}])[ \t]+([,;:.!?])"#,with:"$1$2",options:.regularExpression)
        // Immediate function-word stutters ("the the" → "the"), keeping the
        // first occurrence's casing. Repeats until stable for triple stutters.
        if legacy {
            let re = try! NSRegularExpression(pattern:#"(?i)(?<![\p{L}'’])([\p{L}'’]+)[ \t]+\1(?![\p{L}'’])"#)
            for _ in 0..<4 {
                let ns = s as NSString
                let modified = NSMutableString(string:s)
                var changed = false
                for m in re.matches(in:s,range:NSRange(location:0,length:ns.length)).reversed() {
                    let word = ns.substring(with:m.range(at:1))
                    guard isStutterWord(word) else { continue }
                    modified.replaceCharacters(in:m.range,with:word)
                    changed = true
                }
                s = modified as String
                if !changed { break }
            }
        }
        var substitutions = [String:String]()
        if legacy {
            let keys = contractions.keys.sorted().joined(separator:"|")
            let re = try! NSRegularExpression(pattern:"(?i)(?<![\\p{L}'’])(\(keys))(?![\\p{L}'’])")
            let ns = s as NSString
            let modified = NSMutableString(string:s)
            for m in re.matches(in:s,range:NSRange(location:0,length:ns.length)).reversed() {
                let found = ns.substring(with:m.range(at:1))
                guard let replacement = contractions[found.lowercased()], replacement != found else { continue }
                let cased = found.first?.isUppercase == true
                    ? replacement.prefix(1).uppercased() + String(replacement.dropFirst()) : replacement
                substitutions[found.lowercased()] = replacement.lowercased()
                modified.replaceCharacters(in:m.range,with:cased)
            }
            s = modified as String
        }
        if legacy {
            s = s.replacingOccurrences(of:#"(?<![\p{L}'’])i(?![\p{L}'’])"#,with:"I",options:.regularExpression)
            s = s.replacingOccurrences(of:#"(?<![\p{L}'’])i(['’])(m|ve|d|ll)(?![\p{L}])"#,with:"I$1$2",options:.regularExpression)
        } else {
            // Avoid changing a bare value, an option such as -i, or a path component.
            if s.split(whereSeparator: { $0.isWhitespace }).count <= 2 { return (s, substitutions) }
            s = s.replacingOccurrences(of:#"(?<!\S)i(?=\s|[,.!?;:]|$)"#,with:"I",options:.regularExpression)
            s = s.replacingOccurrences(of:#"(?<!\S)i(['’])(m|ve|d|ll)(?![\p{L}])"#,with:"I$1$2",options:.regularExpression)
        }
        do {
            let re = try! NSRegularExpression(pattern:#"(?:^|(?<=[.!?…])[ \t]+)([a-z])"#)
            let ns = s as NSString
            let modified = NSMutableString(string:s)
            for m in re.matches(in:s,range:NSRange(location:0,length:ns.length)).reversed() {
                let location = m.range(at:1).location
                let word = ns.substring(from:location).prefix(while:{ !$0.isWhitespace })
                    .trimmingCharacters(in:CharacterSet(charactersIn:".,!?;:"))
                if word.contains(where:{ "_./@=-()".contains($0) }) || word.first?.isNumber == true { continue }
                if word.dropFirst().contains(where:{ $0.isUppercase }) { continue }
                modified.replaceCharacters(in:m.range(at:1),with:ns.substring(with:m.range(at:1)).uppercased())
            }
            s = modified as String
        }
        return (s, substitutions)
    }
}

// The shipping formatter preserves the original clauses and only changes
// punctuation, whitespace, and explicitly recognized hesitation cues.
enum ProseCleanup {
    private static let fillers = try! NSRegularExpression(pattern:
        #"(?i)(?<!\S)(?:um+|uh+|eh{2,}|oh{2,}|ah{2,}|erm+)(?=[,;…\s]|$)|(?:^|(?<=, ))you know(?=,\s+(?:can you|could you|please|i\b|we\b|it\b|the\b|this\b|that\b))|(?:^|(?<=, ))like(?=,\s+(?:can you|could you|please)\b)"#)
    private static let literalCue = try! NSRegularExpression(pattern:
        #"(?i)(?:\b(?:say|said|type|write|print|return|output|echo|repeat|spell|use|keep|word|literal|named|called|token|key|value|label|code|variable|with|is|as)\s+|\d+\s+)$"#)
    private static let restart = try! NSRegularExpression(pattern:
        #"(?i)[ \t]+(?=anyways?[, ]+\s*(?:can you|could you|please|i need you to|i want you to)\b)"#)
    private static let sentenceBoundary = try! NSRegularExpression(pattern: #"(?<=[.!?])[ \t]+(?=[\p{L}])"#)

    static func render(_ input: String) -> (text: String, plan: FormatPlan) {
        var plan = FormatPlan()
        let output = LiteralText.transform(input, commands: false, preserveSpokenLiterals: true) { masked in
            let source = masked.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !source.isEmpty else { return source }
            let ns = source as NSString
            let text = NSMutableString(string: source)
            let matches = fillers.matches(in: source, range: NSRange(location: 0, length: ns.length))
            for (index, match) in matches.enumerated().reversed() {
                let cue = ns.substring(with: match.range)
                let before = ns.substring(to: match.range.location)
                let after = text.substring(from: NSMaxRange(match.range))
                // Uppercase abbreviations and explicitly referenced words may be literal data.
                if cue == cue.uppercased() || literalCue.firstMatch(in: before, range: NSRange(before.startIndex..., in: before)) != nil { continue }
                // A disfluency by itself can be a meaningful reaction.
                if before.trimmingCharacters(in: .whitespaces).isEmpty &&
                    after.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
                var range = match.range
                if after.hasPrefix(",") || after.hasPrefix(";") || after.hasPrefix("…") {
                    range.length += 1
                    // Paired comma is usually punctuation of the removed filler.
                    // Retain a comma after a name or other capitalized word.
                    let previousIsFiller = index > 0 && NSMaxRange(matches[index-1].range) == match.range.location - 2
                    if before.hasSuffix(", "), !previousIsFiller,
                       let word = before.dropLast(2).split(whereSeparator: { $0.isWhitespace }).last,
                       word.first?.isUppercase != true || ["I", "Hey", "Hi", "So", "Okay"].contains(String(word)) {
                        range.location -= 2
                        range.length += 2
                    }
                }
                text.replaceCharacters(in: range, with: "")
                plan.drops.append(cue)
            }
            var prose = String(text).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !prose.isEmpty else { return source }
            prose = GrammarPolish.apply(prose, legacy: false).text

            // Break a long unpunctuated tangent only at a clear return to a request.
            let run = prose as NSString
            let separated = NSMutableString(string: prose)
            for match in restart.matches(in: prose, range: NSRange(location: 0, length: run.length)).reversed() {
                let prefix = run.substring(to: match.range.location)
                guard prefix.split(whereSeparator: { $0.isWhitespace }).count >= 12,
                      let last = prefix.last, last.isLetter || last.isNumber || ".!?".contains(last) else { continue }
                let punctuation = ".!?".contains(last) ? "" : "."
                let next = NSMaxRange(match.range)
                let suffix = run.substring(from: next)
                let cue = String(suffix.prefix(while: { $0.isLetter }))
                let afterCue = suffix.dropFirst(cue.count)
                let comma = afterCue.hasPrefix(",") ? "" : ","
                separated.replaceCharacters(in: NSRange(location: match.range.location, length: match.range.length + cue.utf16.count),
                                            with: punctuation + "\n\n" + DictationFormat.capital(cue) + comma)
            }
            prose = String(separated)

            // Form paragraphs at existing sentence boundaries in long dictations.
            let paragraphs = NSMutableString(string: prose)
            let full = prose as NSString
            var start = 0
            var breaks: [NSRange] = []
            for match in sentenceBoundary.matches(in: prose, range: NSRange(location: 0, length: full.length)) {
                let passage = full.substring(with: NSRange(location: start, length: match.range.location - start))
                if passage.split(whereSeparator: { $0.isWhitespace }).count >= 55,
                   full.substring(from: NSMaxRange(match.range)).split(whereSeparator: { $0.isWhitespace }).count >= 15 {
                    breaks.append(match.range)
                    start = NSMaxRange(match.range)
                }
            }
            for range in breaks.reversed() { paragraphs.replaceCharacters(in: range, with: "\n\n") }
            prose = String(paragraphs)
            // Add a sentence terminator only for recognizable complete prose.
            let finalParagraph = prose.components(separatedBy: "\n\n").last ?? prose
            if finalParagraph.split(whereSeparator: { $0.isWhitespace }).count >= 4,
               finalParagraph.range(of: #"(?i)^(?:anyways?,\s+)?(?:i|we|you|he|she|they|it|this|that|please|can you|could you|would you)\b"#, options: .regularExpression) != nil,
               let last = prose.last, last.isLetter, !finalParagraph.contains("\u{e000}"),
               finalParagraph.range(of: #"(?i)\b(?:exactly|verbatim|literal|only|word|name|code)\b"#, options: .regularExpression) == nil {
                let question = finalParagraph.range(of: #"(?i)^(?:anyways?,\s+)?(?:can|could|would) you\b"#, options: .regularExpression) != nil
                prose += question ? "?" : "."
            }
            return prose
        }
        return (output, plan)
    }
}
