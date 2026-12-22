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

    static func transform(_ input:String, commands:Bool, _ render:(String)->String) -> String {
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
        var result = render(source)
        for i in values.indices.reversed() {
            let token = "\u{e000}\(i)\u{e001}"
            guard result.components(separatedBy:token).count == 2 else { return input }
            result = result.replacingOccurrences(of:token,with:values[i])
        }
        return result
    }
}

struct FinalText {
    let raw: String
    let text: String
    let usedRaw: Bool

    static func prepare(raw:String, mode:String, vocabulary:Vocabulary,
                        formatter:(String,String) throws -> String = DictationFormat.render) -> FinalText {
        if mode == "verbatim" { return FinalText(raw:raw,text:raw,usedRaw:false) }
        let replaced = LiteralText.transform(raw,commands:false) { vocabulary.apply($0,mode:mode) }
        let fallback = FinalText(raw:raw,text:raw,usedRaw:true)
        guard let output = try? formatter(replaced,mode),
              !output.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              LiteralText.preservesLiterals(replaced,output),
              ContentCheck.preserves(replaced,output) else { return fallback }
        return FinalText(raw:raw,text:output,usedRaw:false)
    }
}

// Compare ordered lexical content including duplicates and numbers. Only
// accepted presentation cues and label grammar may be consumed. A mismatch
// always goes to review with the untouched original.
enum ContentCheck {
    private static let lexical = try! NSRegularExpression(pattern:#"[\p{L}\p{M}\p{N}_]+(?:['’][\p{L}\p{M}]+)*|[=<>+%$@/\\]+"#)
    private static let labels = #"issue|task|constraint|goal|objective|requirement|example|question|step|technical requirements?|acceptance criteria|expected behavio[u]?r|actual behavio[u]?r|current behavio[u]?r|problem|solution|pros?|cons?|advantage|disadvantage|steps to reproduce|bug report|checklist"#
    private static func tokens(_ text:String) -> [String] {
        let ns = text as NSString
        return lexical.matches(in:text,range:NSRange(location:0,length:ns.length)).map {
            ns.substring(with:$0.range).lowercased()
        }
    }

    static func preserves(_ input:String,_ result:String) -> Bool {
        if input == result { return true }
        var source = LiteralText.transform(input,commands:false,clean)
        var output = result
        if output.contains("\n") || output.hasPrefix("1. ") {
            source = source.replacingOccurrences(of:#"(?im)^\d+\. "#,with:"",options:.regularExpression)
            output = output.replacingOccurrences(of:#"(?m)^\d+\. "#,with:"",options:.regularExpression)
            source = source.replacingOccurrences(of:#"(?i)(?:^|(?<=[.!?])\s+)(?:and then |then )?(?:the |our |my )?(?:(?:first|second|third|fourth|fifth|sixth) )?(?:"# + labels + #") (?:is|are|would be) (?:that )?"#,with:" ",options:.regularExpression)
            source = source.replacingOccurrences(of:#"(?i)(?:^|(?<=[.!?])\s+)make sure you (?=don['’]t\b|do not\b|never\b)"#,with:" ",options:.regularExpression)
            output = output.replacingOccurrences(of:#"(?im)^(?:"# + labels + #"|issues|tasks|steps|questions|examples|constraints|requirements):\n"#,with:" ",options:.regularExpression)
            if output.hasPrefix("Shopping list\n") {
                source = source.replacingOccurrences(of:#"(?i)^.*?(?:following is the list|supermarket list|shopping list|grocery list|list of supermarket)[.:,]\s+"#,with:"Shopping list ",options:.regularExpression)
            }
        }
        let expected = tokens(source)
        let actual = tokens(output)
        var i = 0, j = 0
        let cues = ["sub bullet point","sub bullet","sub-bullet","bullet point","check box","checkbox",
                    "new paragraph","new line","new section","numbered list","end list","heading","colon",
                    "start code block","open code block","code block","end code block","open quote","close quote",
                    "start bold","bold","end bold","first","firstly","and then","then","second","secondly","third",
                    "thirdly","fourth","fifth","sixth","next","after that","lastly","finally","it's","it’s","it is","and"]
        let permitted = cues.map { $0.components(separatedBy:" ") }
        while i < expected.count {
            if j < actual.count && expected[i] == actual[j] { i += 1; j += 1; continue }
            if i == 0 && (["okay","ok","so","well","basically"].contains(expected[i]) || expected.starts(with:["you","know"])) {
                i += expected.starts(with:["you","know"]) ? 2 : 1
                continue
            }
            guard (output.contains("\n") || output.hasPrefix("## ") || output.hasPrefix("- ") || result.hasPrefix("1. ") || output.contains("**") || output.contains("“") || output.contains("\u{60}\u{60}\u{60}")),
                  j < actual.count || ["end","close"].contains(expected[i]),
                  let match = permitted.first(where:{ expected[i...].starts(with:$0) }) else { return false }
            i += match.count
        }
        return j == actual.count
    }
}
