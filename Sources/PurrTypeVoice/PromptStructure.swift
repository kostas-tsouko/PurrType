import Foundation

// Provenance for content-preservation validation. The engine records every
// cue phrase it consumes from the dictation and every heading it adds, so the
// validator can allow exactly those changes and reject anything else.
struct FormatPlan {
    var drops: [String] = []   // phrases consumed from the input
    var adds: [String] = []    // phrases introduced in the output (headings)
    var substitutions: [String:String] = [:]  // lowercased token → lowercased token (grammar polish)
}

#if PURRTYPE_FORMATTER_EVAL
// Semantic section detection over dictated sentences. Natural phrasing
// ("I want you to act as…", "We have a slow checkout page", "Don't change
// the API") is classified into prompt sections; explicit label grammar
// ("the first issue is that…") keeps working. Rendering emits Markdown
// headings. Content words are preserved verbatim: only presentational cues
// (fillers, ordinals, label grammar, discourse connectives) are consumed,
// and every consumption is recorded in the FormatPlan.
//
// Activation is deliberately conservative: a dictation is restructured only
// when at least two distinct sections are detected, one section with at
// least two explicitly labeled items, or one section holding a coordinate
// chain. Ordinary conversation and bare lists (handled earlier by the list
// machinery) stay untouched.
enum PromptStructure {
    struct Rendered {
        let text: String
        let plan: FormatPlan
    }

    enum Section {
        case role, context, tasks, constraints, expectedOutput, questions
        case examples, goal, issues, pros, cons, requirements
        case actualBehavior, expectedBehavior, acceptanceCriteria, checklist, steps, technicalRequirements

        var title: String {
            switch self {
            case .role: return "Role"
            case .context: return "Context"
            case .tasks: return "Tasks"
            case .constraints: return "Constraints"
            case .expectedOutput: return "Expected output"
            case .questions: return "Questions"
            case .examples: return "Examples"
            case .goal: return "Goal"
            case .issues: return "Issues"
            case .pros: return "Pros"
            case .cons: return "Cons"
            case .requirements: return "Requirements"
            case .technicalRequirements: return "Technical requirements"
            case .actualBehavior: return "Actual behavior"
            case .expectedBehavior: return "Expected behavior"
            case .acceptanceCriteria: return "Acceptance criteria"
            case .checklist: return "Checklist"
            case .steps: return "Steps"
            }
        }
        var numbered: Bool {
            switch self {
            case .tasks, .issues, .questions, .steps: return true
            default: return false
            }
        }
        var bullets: Bool {
            switch self {
            case .constraints, .requirements, .pros, .cons, .examples, .acceptanceCriteria, .technicalRequirements: return true
            default: return false
            }
        }
        var checklist: Bool { self == .checklist }
    }

    private struct Item {
        var text: String
        var ordinal: Int?       // numeric ordinal marker (first=1 … sixth=6)
        var continuation: Bool  // then/next/after that/finally/lastly marker
        var labeled: Bool       // explicit label grammar ("the first issue is that…")
        var problemCue: Bool    // problem lexicon ("the button does not work")
        var chained = false     // produced by a coordinate-chain split ("X and Y and Z")
        var marked: Bool { labeled || ordinal != nil || problemCue }
    }
    private struct Group {
        var section: Section?
        var items: [Item] = []
        var prose: [String] = []
    }
    private struct Classification {
        var section: Section?
        var text: String = ""
        var ordinal: Int?
        var continuation = false
        var labeled = false
        var problemCue = false
        var drops: [String] = []
    }

    // MARK: Lexicons

    // Sentence-initial action verbs that mark an imperative task.
    static let verbs: Set<String> = [
        "fix","add","remove","update","check","test","run","build","deploy","investigate",
        "find","improve","review","refactor","implement","create","delete","rename","move",
        "change","make","ensure","use","write","read","open","close","send","call","handle",
        "validate","verify","measure","optimize","document","explain","list","show","give",
        "provide","compare","analyze","analyse","debug","trace","log","print","return","start",
        "stop","enable","disable","install","configure","set","get","put","merge","rebase",
        "commit","push","pull","clone","download","upload","import","export","convert","parse",
        "render","load","save","store","cache","fetch","inspect","examine","wait","try",
        "include","exclude","replace","insert","append","sort","filter","join","split","count",
        "extract","repeat","calculate","compute","generate","produce","display","highlight","simplify","clarify",
        "describe","summarize","summarise","outline","define","design","plan","prepare","organize",
        "organise","structure","format","edit","modify","adjust","correct","repair","solve",
        "resolve","address","focus","prioritize","prioritise","schedule","arrange","cancel",
        "confirm","inform","notify","remind","ask","answer","reply","contact","discuss","tell",
        "mention","note","record","report","submit","share","publish","release","launch","ship",
        "deliver","demonstrate","prove","manage","process","cover","support","allow","prevent",
        "block","restrict","limit","increase","decrease","reduce","expand","extend","raise",
        "lower","drop","boost","cut","trim","fill","clear","clean","align","position","place",
        "take","bring","carry","leave","go","come","work","look","help","email","e-mail"
    ]

    // Problem statements that mark an issue or actual behavior.
    private static let problemPhrases = [
        "does not work","doesn't work","doesnt work","not working","won't work","wont work",
        "would not work","is missing","are missing","missing","is broken","are broken","broken",
        "crash","crashes","crashed","crashing","fail","fails","failed","failing","failure",
        "error","errors","bug","bugs","wrong","incorrect","too slow","really slow","slow",
        "stuck","freeze","freezes","freezing","hang","hangs","hanging","does not load",
        "doesn't load","not loading","is down","are down","not responding","is unresponsive",
        "problem","problems","issue","issues"
    ]
    private static let problemRegexes: [NSRegularExpression] = problemPhrases.map { phrase in
        try! NSRegularExpression(pattern: "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: phrase) + "(?![\\p{L}])",
                                 options: .caseInsensitive)
    }

    private static let contextCues = [
        "we have","we've got","we have got","there is","there's",
        "currently","right now","as of now","at the moment","we're working on",
        "we are working on","so far","up to now","for context","the background is"
    ]

    private static let whWords: Set<String> = ["why","how","what","when","where","which","who","whose","whom"]

    // Leading discourse connectives consumed when a sentence is classified.
    private static let connectives: Set<String> = ["and","also","plus","so","okay","ok","well","now","anyway","anyways","please"]

    // Imperative clause opener for short-chain splits: a verb or negation,
    // skipping leading connectives that rode along from a chain split
    // ("and don't …"). Opinions ("i like …") never qualify.
    private static func startsImperative(_ prefix: String) -> Bool {
        let words = prefix.lowercased().split(separator: " ").map { String($0) }
        var index = 0
        while index < words.count && (connectives.contains(words[index]) || words[index] == "just") { index += 1 }
        guard index < words.count else { return false }
        let word = words[index]
        return verbs.contains(word) || word.hasPrefix("don") ||
            ["do","never","avoid","cannot","cant","wont"].contains(word)
    }

    private static let ordinalWords = ["first":1,"firstly":1,"second":2,"secondly":2,"third":3,"thirdly":3,
                                       "fourth":4,"fourthly":4,"fifth":5,"fifthly":5,"sixth":6,"sixthly":6]
    private static let continuationWords = ["after that","then","next","finally","lastly"]

    // MARK: Sentence splitting (case-tolerant)

    static func sentences(_ text: String) -> [String] {
        text.replacingOccurrences(of: #"(?<=[.!?])\s+"#, with: "\n", options: .regularExpression)
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .flatMap { splitRunOn($0) }
    }

    // Strong clause cues that almost always start a new thought when they
    // appear mid-sentence in an unpunctuated run-on dictation.
    private static let runOnCues = [
        "what i want is to", "what i need is to", "what we want is to", "what we need is to",
        "at the end i want", "at the end i need", "at the end we want", "at the end we need",
        "i want you to", "i need you to", "make sure you", "don't", "don’t", "do not", "dont",
        "i want an explanation", "i want a summary", "i want a list", "i want a table",
        "i want a report", "i want a breakdown", "i want an analysis", "i want the output",
        "i need an explanation", "i need a summary", "i need the output",
        // Ordinal markers almost always open a new item inside a run-on.
        "the first issue is", "the second issue is", "the third issue is", "the fourth issue is",
        "first issue is", "second issue is", "third issue is",
        "the first problem is", "the second problem is",
        "the first step is", "the second step is", "the third step is",
        // Context openers that follow a role or goal inside a run-on.
        "we have a", "we have an"
    ]
    // Negation cues must not split after a subject pronoun: "…and i dont
    // think…" is an opinion, not an imperative constraint.
    private static let negationCues: Set<String> = ["don't","don’t","do not","dont"]
    private static let subjectPronouns: Set<String> = ["i","we","you","they","he","she","it"]

    // Long run-ons are split at the earliest strong cue that leaves a real
    // clause before it. Three passes, in order: plain cue cuts (legacy
    // behavior — coordinate prefixes ending in "and" are rejected), then
    // coordinate cuts ("… and <cue>"), then imperative verb chains
    // ("fix X and add Y and run Z"). Later passes run only when earlier ones
    // found nothing. In coordinate and verb cuts the connective rides along
    // to the right piece, where classify() consumes and records it. Negation
    // cues still never split after a subject pronoun ("…and i dont think…"
    // is an opinion, not a constraint). Short sentences and cue-free text
    // are returned untouched.
    private static func splitRunOn(_ sentence: String) -> [String] {
        let wordCount = sentence.split(separator: " ").count
        guard wordCount > 14 else { return splitShortChain(sentence) }
        // A speaker returning from an aside may qualify the instruction
        // with "just". Keep that qualifier and the entire aside verbatim.
        if let boundary = sentence.range(of: #"(?i)\bso (?:like )?(?=just \w+ )| (?=and look (?:i|we)\b)"#, options: .regularExpression) {
            let tail = String(sentence[boundary.upperBound...])
            if tail.lowercased().hasPrefix("and look ") || verbs.contains(firstWord(String(tail.dropFirst(5)))) {
                let head = sentence[..<boundary.upperBound].trimmingCharacters(in: .whitespaces)
                if !head.isEmpty { return splitRunOn(head) + splitRunOn(tail) }
            }
        }
        let cuts = [bestRunOnCut(in: sentence, coordinate: false),
                    bestRunOnCut(in: sentence, coordinate: true),
                    bestVerbChainCut(in: sentence)]
        for case let cut? in cuts {
            let before = String(sentence[..<cut]).trimmingCharacters(in: .whitespaces)
            let after = String(sentence[cut...]).trimmingCharacters(in: .whitespaces)
            guard !before.isEmpty, !after.isEmpty else { continue }
            return splitRunOn(before) + splitRunOn(after)
        }
        return [sentence]
    }

    // Short sentences only split on imperative-parallel "and" chains
    // ("Don't change the API and don't add dependencies"): the clause before
    // the divider must open with a verb or negation, so opinions ("i like
    // coffee and run every day") and casual speech stay prose. Long run-ons
    // keep the three-pass behavior above.
    private static func splitShortChain(_ sentence: String) -> [String] {
        guard sentence.split(separator: " ").count >= 6 else { return [sentence] }
        let cut = bestRunOnCut(in: sentence, coordinate: true, imperativePrefix: true)
            ?? bestVerbChainCut(in: sentence, imperativePrefix: true)
        guard let cut = cut else { return [sentence] }
        let before = String(sentence[..<cut]).trimmingCharacters(in: .whitespaces)
        let after = String(sentence[cut...]).trimmingCharacters(in: .whitespaces)
        guard !before.isEmpty, !after.isEmpty else { return [sentence] }
        return splitRunOn(before) + splitRunOn(after)
    }

    // Imperative verb chains: "fix the login and add tests and run the build".
    // Only cuts when the clause before the divider already starts with a
    // verb, so opinions ("i like coffee and run every morning") stay prose.
    // One alternation regex over the verb lexicon keeps long prompts fast.
    private static let verbChainRegex = try! NSRegularExpression(pattern:
        "(?i) and (?:" + verbs.sorted { $0.count > $1.count }.map {
            NSRegularExpression.escapedPattern(for: $0)
        }.joined(separator: "|") + ")(?=[\\s,.:;!?]|$)")

    private static func bestVerbChainCut(in sentence: String, imperativePrefix: Bool = false) -> String.Index? {
        let ns = sentence as NSString
        let matches = verbChainRegex.matches(in: sentence, range: NSRange(location: 0, length: ns.length))
        var best: String.Index?
        for m in matches {
            guard let r = Range(m.range, in: sentence) else { continue }
            let prefix = sentence[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
            let prefixWords = prefix.split(separator: " ")
            let chainStart = imperativePrefix ? startsImperative(prefix)
                : prefixWords.first.map { verbs.contains($0.lowercased()) } == true
            guard prefixWords.count >= 4 && chainStart else { continue }
            let cut = sentence.index(after: r.lowerBound)
            if best == nil || cut < best! { best = cut }
        }
        return best
    }

    private static func bestRunOnCut(in sentence: String, coordinate: Bool, imperativePrefix: Bool = false) -> String.Index? {
        var best: String.Index?
        for cue in runOnCues {
            let pattern = coordinate ? " and " + cue : " " + cue
            var searchStart = sentence.startIndex
            while let r = sentence.range(of: pattern, options: .caseInsensitive,
                                          range: searchStart..<sentence.endIndex) {
                let after = r.upperBound
                let boundaryOK = after == sentence.endIndex ||
                    sentence[after].isWhitespace || ",.:;!?".contains(sentence[after])
                let prefix = sentence[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
                let prefixWords = prefix.split(separator: " ")
                let endsWithAnd = prefixWords.last.map { ["and","or"].contains($0.lowercased()) } == true
                let pronounBefore = prefixWords.last.map { subjectPronouns.contains($0.lowercased()) } == true
                if negationCues.contains(cue) && pronounBefore {
                    searchStart = after
                    continue
                }
                if imperativePrefix && !startsImperative(prefix) {
                    searchStart = after
                    continue
                }
                // For the coordinate pattern the cut sits after the leading
                // space, so the right piece keeps its "and …" connective.
                let cut = coordinate ? sentence.index(after: r.lowerBound) : r.lowerBound
                if boundaryOK && prefixWords.count >= 4 && !endsWithAnd {
                    if !coordinate, prefix.lowercased().hasSuffix(" and please") {
                        return sentence.index(r.lowerBound, offsetBy: -"and please".count)
                    }
                    if best == nil || cut < best! { best = cut }
                    break
                }
                searchStart = after
            }
        }
        return best
    }

    // MARK: Classification

    private static let numberedLabel = try! NSRegularExpression(pattern:
        #"(?i)^(?:the\s+)?(first|second|third|fourth|fifth|sixth)\s+(issue|task|step|question|requirement|example|constraint|item|point)s?\s+is\s+(?:that\s+)?(.+)$"#)
    private static let labeled = try! NSRegularExpression(pattern:
        #"(?i)^(?:and then |then |also )?(?:the |my |our )?(goal|objective|task|constraint|requirement|technical requirement|technical requirements|acceptance criteria|expected behavio[u]?r|actual behavio[u]?r|current behavio[u]?r|problem|solution|example|question|pros?|cons?|advantage|disadvantage|steps to reproduce|bug report|checklist|context|background|role|audience|tone|output format|expected output|deliverable|non-goal)s?\s+(?:is|are|would be)\s+(?:that\s+)?(.+)$"#)
    private static let roleCue = try! NSRegularExpression(pattern:
        #"(?i)^(?:(i (?:want|need) you to|i'd like you to|please|(?:can|could|would) you)\s+)?act as\s+(.+)$"#)
    private static let whatIWant = try! NSRegularExpression(pattern:
        #"(?i)^what (?:i|we) (?:want|need|would like) is to\s+(.+)$"#)
    private static let expectedCue = try! NSRegularExpression(pattern:
        #"(?i)^(?:at the end,?\s+)?(?:i|we)\s+(?:want|need|would like)\s+(?:an?\s+)?(?:explanation|summary|list|table|report|output|result|breakdown|analysis|review|feedback)\b"#)
    private static let constraintCue = try! NSRegularExpression(pattern:
        #"(?i)^(make sure (?:you )?)?(don['’]t|dont|do not|never|avoid|must not|should not|shouldn['’]t|shouldnt|cannot|can't|cant|couldnt|wouldnt|won't|wont|without)\b"#)
    private static let expectedBehaviorCue = try! NSRegularExpression(pattern:
        #"(?i)^i expected\b"#)
    private static let mustNotCue = try! NSRegularExpression(pattern:
        #"(?i)\b(?:must|should) not\b"#)

    private static func labelSection(_ word: String) -> Section? {
        let key = word.lowercased()
        let singular = key.hasSuffix("s") && !key.hasSuffix("ss") ? String(key.dropLast()) : key
        switch singular {
        case "goal","objective": return .goal
        case "task": return .tasks
        case "step","steps to reproduce": return .steps
        case "constraint": return .constraints
        case "requirement": return .requirements
        case "technical requirement": return .technicalRequirements
        case "acceptance criteria": return .acceptanceCriteria
        case "expected behavior","expected behaviour": return .expectedBehavior
        case "actual behavior","actual behaviour","current behavior","current behaviour": return .actualBehavior
        case "problem","issue","item","point","bug report": return .issues
        case "example": return .examples
        case "question": return .questions
        case "pro","pros","advantage": return .pros
        case "con","cons","disadvantage": return .cons
        case "checklist": return .checklist
        case "context","background": return .context
        case "role": return .role
        case "output format","expected output","deliverable": return .expectedOutput
        case "non-goal": return .constraints
        default: return nil
        }
    }

    private static func firstWord(_ sentence: String) -> String {
        sentence.split(separator: " ").first.map {
            String($0).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",.:;!?"))
        } ?? ""
    }

    private static func starts(with phrase: String, in sentence: String) -> Bool {
        let lower = sentence.lowercased()
        guard lower.hasPrefix(phrase) else { return false }
        if phrase.last?.isWhitespace == true { return true }
        if lower.count == phrase.count { return true }
        let next = lower[lower.index(lower.startIndex, offsetBy: phrase.count)]
        return next.isWhitespace || ",:.;".contains(next)
    }

    private static func containsProblem(_ sentence: String) -> Bool {
        let ns = sentence as NSString
        let full = NSRange(location: 0, length: ns.length)
        return problemRegexes.contains { $0.firstMatch(in: sentence, range: full) != nil }
    }

    // Strips leading discourse connectives; returns the remainder and the
    // consumed words (recorded as drops only when the sentence classifies).
    private static func stripConnectives(_ sentence: String) -> (rest: String, dropped: [String]) {
        var rest = sentence
        var dropped: [String] = []
        while true {
            let word = firstWord(rest)
            guard connectives.contains(word), !rest.isEmpty else { break }
            if word == "so" && starts(with: "so that", in: rest) { break }
            let consumed = rest.prefix { $0.isLetter || $0 == "'" || $0 == "’" }.count
            dropped.append(String(rest.prefix(consumed)))
            rest = rest.dropFirst(consumed).trimmingCharacters(in: CharacterSet(charactersIn: " ,:"))
                .trimmingCharacters(in: .whitespaces)
        }
        return (rest, dropped)
    }

    // Consumes an ordinal or continuation marker at the start of a sentence.
    private static func stripMarker(_ text: String) -> (rest: String, word: String?, ordinal: Int?, continuation: Bool) {
        let lower = text.lowercased()
        for (word, n) in ordinalWords {
            if lower.hasPrefix(word) {
                let after = text.dropFirst(word.count)
                if after.isEmpty || after.first.map({ $0.isWhitespace || ",:".contains($0) }) == true {
                    return (after.trimmingCharacters(in: CharacterSet(charactersIn: " ,:")).trimmingCharacters(in: .whitespaces),
                            word, n, false)
                }
            }
        }
        for word in continuationWords {
            if lower.hasPrefix(word) {
                let after = text.dropFirst(word.count)
                if after.isEmpty || after.first.map({ $0.isWhitespace || ",:".contains($0) }) == true {
                    return (after.trimmingCharacters(in: CharacterSet(charactersIn: " ,:")).trimmingCharacters(in: .whitespaces),
                            word, nil, true)
                }
            }
        }
        return (text, nil, nil, false)
    }

    private static func classify(_ original: String) -> Classification {
        let ns = original as NSString
        let full = NSRange(location: 0, length: ns.length)
        var result = Classification(section: nil)

        // 1. Explicit label grammar keeps working exactly as before.
        if let m = numberedLabel.firstMatch(in: original, range: full),
           let section = labelSection(ns.substring(with: m.range(at: 2))),
           let n = ordinalWords[ns.substring(with: m.range(at: 1)).lowercased()] {
            result.section = section
            result.text = ns.substring(with: m.range(at: 3))
            result.ordinal = n
            result.labeled = true
            result.drops.append(ns.substring(with: NSRange(location: 0, length: m.range(at: 3).location)))
            return result
        }
        if let m = labeled.firstMatch(in: original, range: full),
           let section = labelSection(ns.substring(with: m.range(at: 1))) {
            result.section = section
            result.text = ns.substring(with: m.range(at: 2))
            result.labeled = true
            result.drops.append(ns.substring(with: NSRange(location: 0, length: m.range(at: 2).location)))
            return result
        }

        let (stripped, connectiveDrops) = stripConnectives(original)
        guard !stripped.isEmpty else { return result }
        let (body, markerWord, ordinal, continuation) = stripMarker(stripped)
        guard !body.isEmpty else { return result }
        let work = body
        let endsQuestion = work.hasSuffix("?")

        func accept(_ section: Section, _ text: String, extraDrops: [String] = [], problemCue: Bool = false) -> Classification {
            var r = Classification(section: section)
            r.text = text
            r.ordinal = ordinal
            r.continuation = continuation
            r.problemCue = problemCue
            r.drops = connectiveDrops + (markerWord.map { [$0] } ?? []) + extraDrops
            return r
        }

        // 2. Role: "I want you to act as a senior React developer."
        if let m = roleCue.firstMatch(in: work, range: NSRange(location: 0, length: (work as NSString).length)) {
            let wns = work as NSString
            var extra: [String] = []
            if m.range(at: 1).location != NSNotFound { extra.append(wns.substring(with: m.range(at: 1))) }
            return accept(.role, "act as " + wns.substring(with: m.range(at: 2)), extraDrops: extra)
        }
        if starts(with: "you are a ", in: work) || starts(with: "you are an ", in: work) ||
           starts(with: "you are the ", in: work) {
            return accept(.role, work)
        }

        // 3. "What I want is to investigate the performance."
        if let m = whatIWant.firstMatch(in: work, range: NSRange(location: 0, length: (work as NSString).length)) {
            let wns = work as NSString
            let cue = wns.substring(with: NSRange(location: 0, length: m.range(at: 1).location))
            return accept(.tasks, wns.substring(with: m.range(at: 1)), extraDrops: [cue])
        }

        // 4. Expected output: "At the end I want an explanation of what changed."
        if expectedCue.firstMatch(in: work, range: NSRange(location: 0, length: (work as NSString).length)) != nil {
            if let r = work.range(of: #"(?i)^at the end,?\s+"#, options: .regularExpression) {
                let cue = String(work[..<r.upperBound])
                return accept(.expectedOutput, String(work[r.upperBound...]), extraDrops: [cue])
            }
            return accept(.expectedOutput, work)
        }
        if starts(with: "the output should ", in: work) || starts(with: "the output must ", in: work) ||
           starts(with: "the expected output is ", in: work) || starts(with: "the output is ", in: work) ||
           starts(with: "i want the output ", in: work) || starts(with: "i need the output ", in: work) {
            return accept(.expectedOutput, work)
        }

        // 5. Direct questions win over imperative/negation readings.
        if endsQuestion { return accept(.questions, work) }

        // 6. Constraints: sentence-initial negation.
        if let m = constraintCue.firstMatch(in: work, range: NSRange(location: 0, length: (work as NSString).length)) {
            let wns = work as NSString
            if m.range(at: 1).location != NSNotFound {
                // "Make sure you don't X" → item "don't X"; the wrapper is presentation.
                let wrapper = wns.substring(with: m.range(at: 1))
                return accept(.constraints, String(work.dropFirst(wrapper.count)), extraDrops: [wrapper])
            }
            return accept(.constraints, work)
        }
        if mustNotCue.firstMatch(in: work, range: NSRange(location: 0, length: (work as NSString).length)) != nil {
            return accept(.constraints, work)
        }

        // 7. Wh-initial questions without a question mark.
        if whWords.contains(firstWord(work)) { return accept(.questions, work) }

        // 8. Context and background.
        if contextCues.contains(where: { starts(with: $0, in: work) }) { return accept(.context, work) }

        // "Look I ..." introduces commentary, even if it mentions a bug.
        if work.range(of: #"(?i)^look (?:i|we)\b"#, options: .regularExpression) != nil { return result }
        if starts(with: "just ", in: work), verbs.contains(firstWord(String(work.dropFirst(5)))) {
            return accept(.tasks, work)
        }
        // 9. Imperative tasks.
        if verbs.contains(firstWord(work)) { return accept(.tasks, work) }

        // 10. Examples.
        if starts(with: "for example", in: work) || starts(with: "for instance", in: work) ||
           starts(with: "such as", in: work) || starts(with: "like when", in: work) ||
           starts(with: "e.g.", in: work) {
            return accept(.examples, work)
        }

        // 11. Expected behavior in bug reports.
        if expectedBehaviorCue.firstMatch(in: work, range: NSRange(location: 0, length: (work as NSString).length)) != nil {
            return accept(.expectedBehavior, work)
        }

        // A count introduces the issues and must not become issue number one.
        if work.range(of: #"(?i)\b(?:has|have|are) (?:\d+|two|three|four|five|six|seven|eight|nine|ten) (?:problems|issues)[.:]?$"#,
                      options: .regularExpression) != nil { return result }
        // 12. Problem statements.
        if containsProblem(work) { return accept(.issues, work, problemCue: true) }

        return result
    }

    // Splits coordinate clauses on " and " or on comma joins, only when both
    // sides are parallel. Comma splits are stricter on the right side (verb
    // or don't/do-not, never a bare "not") and never split self-corrections
    // ("Fix X, no wait, fix Y" stays one verbatim item). Only real "and"
    // dividers are recorded as validator drops — commas are punctuation.
    private static let correctionMarkers = try! NSRegularExpression(pattern:
        #"(?i)\b(no wait|wait|sorry|actually|i mean)\b"#)

    private static func splitCoordinates(_ item: String) -> (parts: [String], droppedAnd: Bool) {
        guard let regex = try? NSRegularExpression(pattern: #"(?i),?\s+and\s+|,\s+"#) else { return ([item], false) }
        let ns = item as NSString
        let matches = regex.matches(in: item, range: NSRange(location: 0, length: ns.length))
        var parts: [String] = []
        var offset = 0
        var droppedAny = false
        var droppedAnd = false
        for m in matches {
            let divider = ns.substring(with: m.range)
            let isAnd = divider.lowercased().contains("and")
            let left = ns.substring(with: NSRange(location: offset, length: m.range.location - offset))
            let right = ns.substring(from: NSMaxRange(m.range))
            let leftWord = firstWord(left)
            let rightWord = firstWord(right)
            let leftParallel = verbs.contains(leftWord) || leftWord.hasPrefix("don") ||
                ["do","never","avoid","not","cannot","cant","wont"].contains(leftWord)
            let rightParallel = isAnd
                ? (verbs.contains(rightWord) || rightWord.hasPrefix("don") ||
                   ["do","never","avoid","not","cannot","cant","wont"].contains(rightWord))
                : (verbs.contains(rightWord) || rightWord.hasPrefix("don") || rightWord == "do")
            var ok = leftParallel && rightParallel && !left.isEmpty && !right.isEmpty
            if ok && !isAnd,
               correctionMarkers.firstMatch(in: left, range: NSRange(location: 0, length: (left as NSString).length)) != nil {
                ok = false
            }
            guard ok else { continue }
            parts.append(left)
            offset = NSMaxRange(m.range)
            droppedAny = true
            if isAnd { droppedAnd = true }
        }
        guard droppedAny else { return ([item], false) }
        parts.append(ns.substring(from: offset))
        return (parts, droppedAnd)
    }

    // Capitalizes, trims stray trailing commas/colons from run-on dication
    // (including before a final period: "time,." → "time."), and adds a
    // terminal period when missing.
    private static func polished(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespaces)
        while let last = s.last {
            if ",;:".contains(last) { s.removeLast(); continue }
            if ".!?…".contains(last), let prev = s.dropLast().last, ",;:".contains(prev) {
                s = String(s.dropLast(2)) + String(last)
                continue
            }
            break
        }
        guard !s.isEmpty else { return s }
        s = DictationFormat.capital(s)
        if s.last.map({ !".?!…".contains($0) }) == true { s += "." }
        return s
    }

    // MARK: Rendering

    static func render(_ text: String, xml: Bool = false) -> Rendered? {
        // Instruction-injection probes stay verbatim: the formatter treats
        // dictated content as data and never restructures meta-instructions.
        if text.range(of: #"(?i)\b(ignore|disregard|forget)\b[^.!?]{0,40}\b(previous|prior|above|all)\b[^.!?]{0,20}\binstructions?\b|\bdo not answer\b|\bdon['’]t answer\b"#, options: .regularExpression) != nil {
            return nil
        }
        let rows = sentences(text)
        guard rows.count >= 2 else { return nil }

        var plan = FormatPlan()
        var groups: [Group] = []
        for row in rows {
            let c = classify(row)
            // Rows that begin with a connective are coordinate continuations
            // produced by a chain split ("and don't …", "and add …").
            let rowChained = connectives.contains(firstWord(row))
            guard var section = c.section else {
                if let last = groups.last, last.section == nil {
                    groups[groups.count - 1].prose.append(row)
                } else {
                    groups.append(Group(section: nil, prose: [row]))
                }
                continue
            }
            // A connective-initial verb row inside a constraint chain
            // ("don't X and make sure Y") elaborates the running constraint
            // list, mirroring how splitCoordinates parts inherit their
            // row's section. The reverse — a negation row inside a task
            // chain — starts its own Constraints section.
            if rowChained, section == .tasks,
               let last = groups.last, last.section == .constraints {
                section = .constraints
            }
            plan.drops += c.drops
            var expanded: [Item] = []
            // Explicitly labeled items keep the user's own granularity.
            let (parts, droppedAnd) = c.labeled ? ([c.text], false) : splitCoordinates(c.text)
            if droppedAnd { plan.drops.append("and") }
            for (index, part) in parts.enumerated() {
                expanded.append(Item(text: part,
                                     ordinal: index == 0 ? c.ordinal : nil,
                                     continuation: c.continuation,
                                     labeled: c.labeled,
                                     problemCue: c.problemCue,
                                     chained: parts.count > 1 || rowChained))
            }
            if let last = groups.last, last.section == section {
                groups[groups.count - 1].items += expanded
            } else {
                groups.append(Group(section: section, items: expanded))
            }
        }

        // Bug-report relabel: problem statements become "Actual behavior"
        // when an expected-behavior sentence is present.
        let hasExpected = groups.contains { $0.section == .expectedBehavior }
        if hasExpected {
            for i in groups.indices where groups[i].section == .issues {
                groups[i].section = .actualBehavior
            }
        }

        let sections = groups.filter { $0.section != nil }
        let distinct = Set(sections.map { $0.section! })
        let markedMulti = sections.contains {
            $0.items.count >= 2 && $0.items.allSatisfy { $0.marked }
        }
        // Coordinate chains ("don't X and don't Y and don't Z") are real
        // lists even without explicit markers.
        let chainMulti = sections.contains {
            $0.items.count >= 2 && $0.items.contains { $0.chained }
        }
        guard distinct.count >= 2 || (distinct.count == 1 && (markedMulti || chainMulti)) else { return nil }

        // Numeric ordinals must match their position within a group.
        for group in sections {
            var position = 0
            for item in group.items {
                position += 1
                if let n = item.ordinal, n != position { return nil }
            }
        }

        var blocks: [String] = []
        for group in groups {
            guard let section = group.section else {
                blocks.append(group.prose.map { polished($0) }.joined(separator: " "))
                continue
            }
            // XML mode wraps each section in tags (vendor prompt guidance:
            // Anthropic trains Claude on XML, Mistral accepts Markdown or
            // XML) instead of Markdown headings. Tags are recorded as plan
            // additions so content validation allows exactly them.
            let tag = section.title.lowercased().replacingOccurrences(of: " ", with: "-")
            if xml {
                plan.adds.append("<" + tag + ">")
                plan.adds.append("</" + tag + ">")
            } else {
                plan.adds.append(section.title)
            }
            let rendered = group.items.map { item -> String in
                let body = polished(item.text)
                if section.checklist { return "- [ ] " + body }
                if section.bullets { return "- " + body }
                return body
            }
            let content: String
            if section.numbered {
                content = rendered.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            } else if section.bullets || section.checklist {
                content = rendered.joined(separator: "\n")
            } else {
                content = rendered.joined(separator: " ")
            }
            if xml {
                blocks.append("<" + tag + ">\n" + content + "\n</" + tag + ">")
            } else {
                blocks.append("## " + section.title + "\n\n" + content)
            }
        }
        return Rendered(text: blocks.joined(separator: "\n\n"), plan: plan)
    }
}

// Explicit spoken layout commands (heading, bullet point, numbered list,
// checkbox, sub-bullet, end list, new paragraph, new line). Behavior unchanged
// from the original implementation.
enum SpokenLayout {
    static func render(_ input:String) -> String? {
        // A single item or heading is only a command when it has a delimiter.
        if let cue = input.range(of:#"(?i)^(heading|numbered list|bullet point|check ?box)[:,]\s+"#,options:.regularExpression) {
            let item = String(input[cue.upperBound...])
            if !item.isEmpty && item.range(of:#"(?i)\b(?:then|bullet point|check ?box|sub[ -]?bullet|end list|new paragraph|new line)\b|[.!?]\s+"#,options:.regularExpression) == nil,
               !item.contains(",") {
                let marker = input[..<cue.upperBound].lowercased()
                let prefix = marker.hasPrefix("heading") ? "## " : marker.hasPrefix("numbered") ? "1. " : marker.hasPrefix("check") ? "- [ ] " : "- "
                return prefix + item
            }
        }
        let heading = #"(?i)^heading(?:[,:]\s*|\s+)([^.!?]+)[.!?]\s+(.+)$"#
        if let re = try? NSRegularExpression(pattern:heading),
           let match = re.firstMatch(in:input,range:NSRange(input.startIndex...,in:input)),
           input.lowercased().hasPrefix("heading,") || input.lowercased().hasPrefix("heading:") ||
           input.range(of:#"(?i)\b(?:bullet point|numbered list|new paragraph|checkbox)\b"#,options:.regularExpression) != nil {
            let ns = input as NSString
            let body = ns.substring(with:match.range(at:2))
            return "## " + ns.substring(with:match.range(at:1)) + "\n\n" + (explicitList(body) ?? DictationFormat.body(body))
        }
        return explicitList(input)
    }

    private static func explicitList(_ input:String) -> String? {
        guard let start = input.range(of:#"(?i)^(?:numbered list|bullet point|check ?box)\b[,:. ]+"#,options:.regularExpression) else { return nil }
        let end = input.range(of:#"(?i)[,. ]+end list\b[,. ]*"#,options:.regularExpression)
        let numbered = input.lowercased().hasPrefix("numbered list")
        let nested = input.range(of:#"(?i)\bsub[ -]?bullet(?: point)?\b"#,options:.regularExpression) != nil
        guard numbered || nested || end != nil else { return nil }
        let tail = end.map { String(input[$0.upperBound...]) } ?? ""
        let limit = end?.lowerBound ?? input.endIndex
        guard start.upperBound < limit else { return nil }
        let list = String(input[..<limit])
        var output:String
        if numbered {
            let body = String(input[start.upperBound..<limit])
            let hasFirst = body.range(of:#"(?i)^first\b"#,options:.regularExpression) != nil
            let sequence = hasFirst ? body : "First, " + body
            guard let rows = DictationFormat.listCore(sequence) ?? DictationFormat.commaList(body) else { return nil }
            output = rows
        } else {
            let regex = try! NSRegularExpression(pattern:#"(?i)(?:^|[,;. ]+)(sub[ -]?bullet(?: point)?|bullet point|check ?box)\b[.:, ]+"#)
            let ns = list as NSString
            let markers = regex.matches(in:list,range:NSRange(location:0,length:ns.length))
            guard !markers.isEmpty else { return nil }
            var lines = [String]()
            for (i,m) in markers.enumerated() {
                let from = NSMaxRange(m.range)
                let to = i+1 < markers.count ? markers[i+1].range.location : ns.length
                guard to > from else { return nil }
                let cue = ns.substring(with:m.range(at:1)).lowercased()
                let prefix = cue.hasPrefix("sub") ? "  - " : cue.hasPrefix("check") ? "- [ ] " : "- "
                lines.append(prefix + ns.substring(with:NSRange(location:from,length:to-from)))
            }
            output = lines.joined(separator:"\n")
        }
        return tail.isEmpty ? output : output + "\n\n" + tail
    }
}

#endif
