
let proseVocabulary = Vocabulary([])
let proseCases: [(String,String)] = [
    ("umm, uhh, ehh, ohh, can you send me the file", "Can you send me the file?"),
    ("Hey Alex, umm, can you help?", "Hey Alex, can you help?"),
    ("I like, umm, coffee and run every day.", "I like coffee and run every day."),
    ("You know, we should leave now", "We should leave now."),
    ("Like, can you send me the file", "Can you send me the file?"),
    ("I mean, no wait, use doy instead.", "I mean, no wait, use doy instead."),
    ("I really really do not not want that.", "I really really do not not want that."),
    ("Please use the the exact label `uhh` and user_id.", "Please use the the exact label `uhh` and user_id."),
    ("doy", "doy"),
    ("Open quote umm and ehh close quote.", "Open quote umm and ehh close quote."),
    ("Code block, uh uh end code block.", "Code block, uh uh end code block."),
    ("Please use -i on this command.", "Please use -i on this command."),
    ("I want you to output exactly hi", "I want you to output exactly hi"),
    ("Type um in the field.", "Type um in the field."),
    ("The length is 5 um.", "The length is 5 um."),
    ("The code is UMM and the other one is EHH.", "The code is UMM and the other one is EHH."),
    ("I want it to look like this.", "I want it to look like this."),
    ("I know the guy you know called me.", "I know the guy you know called me."),
    ("I have three changes. First, fix the header. Then, add tests.", "I have three changes. First, fix the header. Then, add tests."),
    ("Goal: fix login. Constraints: don't change the API.", "Goal: fix login. Constraints: don't change the API."),
    ("I have six monitors and three PCs and two chairs.", "I have six monitors and three PCs and two chairs."),
    ("Task colon Fix login. Output format colon JSON.", "Task colon Fix login. Output format colon JSON."),
    ("Please keep https://example.com/a?clip=umm&x=3 and `say umm` unchanged.", "Please keep https://example.com/a?clip=umm&x=3 and `say umm` unchanged.")
]
for (raw, expected) in proseCases {
    let result = FinalText.prepare(raw: raw, mode: "cleanup", vocabulary: proseVocabulary)
    precondition(!result.usedRaw && result.text == expected, "Clean: \(raw) → \(result.text) [\(result.outcome)], expected \(expected)")
    precondition(FinalText.prepare(raw: raw, mode: "verbatim", vocabulary: proseVocabulary).text == raw)
}
let proseRunOn = "I have been looking at the same login page for most of today and the layout keeps moving when the page loads anyway can you fix the spacing"
let proseRunOnResult = FinalText.prepare(raw:proseRunOn, mode:"cleanup", vocabulary:proseVocabulary)
precondition(proseRunOnResult.text == "I have been looking at the same login page for most of today and the layout keeps moving when the page loads.\n\nAnyway, can you fix the spacing?", proseRunOnResult.text)
let proseLong = Array(repeating: "This sentence has ten words and describes a common issue.", count: 10).joined(separator: " ")
let proseLongResult = FinalText.prepare(raw:proseLong, mode:"cleanup", vocabulary:proseVocabulary)
precondition(!proseLongResult.usedRaw && proseLongResult.text.contains("\n\n") && proseLongResult.text.replacingOccurrences(of:"\n\n",with:" ") == proseLong)
for (raw, changed) in [("I mean we should wait", "We should wait"), ("You know the answer", "The answer"), ("Do not not deploy", "Do not deploy"), ("First run tests", "Run tests"), ("Use A and B", "Use A\n\nB"), ("1. Start here", "Start here"), ("Keep user_id", "Keep user_ID")] {
    let result = FinalText.prepare(raw: raw, mode: "cleanup", vocabulary: proseVocabulary, formatter: { _,_ in changed })
    precondition(result.usedRaw && result.text == raw, "Clean accepted changed meaning: \(raw) → \(changed)")
}
let oldModes = ["smart", "smart-boost", "smart-v2", "smart-v3", "smart-v4", "clean", "cleanup", "unknown"]
for mode in oldModes {
    precondition(DictationFormat.activeMode(mode) == "cleanup")
    #if !PURRTYPE_FORMATTER_EVAL
    let result = FinalText.prepare(raw: "Fix the bug. Don't deploy.", mode: mode, vocabulary: proseVocabulary)
    precondition(result.text == "Fix the bug. Don't deploy." && !result.usedRaw)
    #endif
}
precondition(DictationFormat.activeMode(nil) == "cleanup" && DictationFormat.activeMode("verbatim") == "verbatim")
print("Conservative prose cleanup, literal protection, paragraphs and legacy mode migration passed.")
