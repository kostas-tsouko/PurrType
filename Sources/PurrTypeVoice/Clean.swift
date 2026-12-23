import Foundation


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


    static func render(_ input:String, mode:String) -> String {
        renderPlan(input, mode: mode).text
    }

    // Returns the rendered text plus the provenance plan describing every cue
    // consumed and heading added, for content-preservation validation.
    static func renderPlan(_ input:String, mode requestedMode:String) -> (text:String, plan:FormatPlan) {
        let mode = activeMode(requestedMode)
        if mode == "verbatim" { return (input.trimmingCharacters(in:.whitespacesAndNewlines), FormatPlan()) }
        return ProseCleanup.render(input)
    }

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
        #"(?i)(?<!\S)(?:um+|uh+|ähm+|eh{2,}|oh{2,}|ah{2,}|erm+|hm+)(?=[,;…\s]|$)|(?:^|(?<=, ))you know(?=,\s+(?:can you|could you|please|i\b|we\b|it\b|the\b|this\b|that\b))|(?:^|(?<=, ))like(?=,\s+(?:can you|could you|please)\b)"#)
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
