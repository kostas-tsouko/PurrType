import Foundation

// Only group consecutive clauses with explicit labels. Keep unknown clauses
// as independent prose instead of guessing at a misheard instruction.
enum PromptStructure {
    private struct Part {
        let label:String?
        var rows:[String]
        let ordinal:Int?
    }
    private static let ordinals = ["first","second","third","fourth","fifth","sixth"]
    private static let numbered = try! NSRegularExpression(pattern:
        #"(?i)^(?:the )?(first|second|third|fourth|fifth|sixth) (issue|task|step|question|requirement|example|constraint) is (?:that )?(.+)$"#)
    private static let labeled = try! NSRegularExpression(pattern:
        #"(?i)^(?:and then |then )?(?:the |my |our )?(goal|objective|task|constraint|requirement|technical requirement|technical requirements|acceptance criteria|expected behavio[u]?r|actual behavio[u]?r|current behavio[u]?r|problem|solution|example|question|pros?|cons?|advantage|disadvantage|steps to reproduce|bug report|checklist) (?:is|are|would be) (?:that )?(.+)$"#)
    private static let titles = ["issue":"Issues","step":"Steps","task":"Tasks","question":"Questions",
        "requirement":"Requirements","constraint":"Constraints","example":"Examples",
        "pro":"Pros","con":"Cons","advantage":"Pros","disadvantage":"Cons"]
    private static func title(_ input:String) -> String {
        let key = input.lowercased()
        return titles[key] ?? key.prefix(1).uppercased() + String(key.dropFirst())
    }

    private static func classify(_ text:String) -> Part {
        let ns = text as NSString
        let full = NSRange(location:0,length:ns.length)
        if let m = numbered.firstMatch(in:text,range:full),
           let n = ordinals.firstIndex(of:ns.substring(with:m.range(at:1)).lowercased()) {
            return Part(label:title(ns.substring(with:m.range(at:2))),
                        rows:[ns.substring(with:m.range(at:3))],ordinal:n+1)
        }
        if let m = labeled.firstMatch(in:text,range:full) {
            return Part(label:title(ns.substring(with:m.range(at:1))),
                        rows:[ns.substring(with:m.range(at:2))],ordinal:nil)
        }
        if let cue = text.range(of:#"(?i)^make sure you (?=don['’]t\b|do not\b|never\b)"#,options:.regularExpression) {
            let rows = String(text[cue.upperBound...]).replacingOccurrences(
                of:#"(?i),? and (?=don['’]t\b|do not\b|never\b)"#,with:"\n",options:.regularExpression)
                .components(separatedBy:"\n")
            return Part(label:"Constraints",rows:rows,ordinal:nil)
        }
        return Part(label:nil,rows:[text],ordinal:nil)
    }

    static func render(_ text:String) -> String? {
        let sentences = text.replacingOccurrences(of:#"(?<=[.!?])\s+(?=[\p{Lu}])"#,with:"\n",options:.regularExpression)
            .components(separatedBy:"\n")
        guard sentences.count >= 2 else { return nil }
        let parts = sentences.map(classify)
        guard parts.filter({ $0.label != nil }).count >= 2 else { return nil }
        var groups = [Part]()
        for part in parts {
            if let last = groups.last, last.label == part.label {
                if let n = part.ordinal, n != last.rows.count+1 { return nil }
                groups[groups.count-1].rows += part.rows
            } else {
                if let n = part.ordinal, n != 1 { return nil }
                groups.append(part)
            }
        }
        return groups.map { group -> String in
            guard let label = group.label else { return group.rows.joined(separator:" ") }
            let lines = group.rows.enumerated().map { index, row -> String in
                let content = DictationFormat.capital(row)
                let punctuated = index+1 < group.rows.count && content.last.map({ !".?!".contains($0) }) == true ? content+"." : content
                if label == "Checklist" { return "- [ ] " + punctuated }
                if group.ordinal != nil || ["Tasks","Issues","Steps","Questions"].contains(label) {
                    return "\(index+1). " + punctuated
                }
                if group.rows.count > 1 || ["Constraints","Requirements","Pros","Cons","Acceptance criteria","Technical requirements"].contains(label) {
                    return "- " + punctuated
                }
                return punctuated
            }
            return label + ":\n" + lines.joined(separator:"\n")
        }.joined(separator:"\n\n")
    }
}

// Lists with an explicit end can be followed by regular prose. Never swallow
// that prose into the last item. A sub-bullet must have an existing parent.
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
