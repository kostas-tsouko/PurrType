
let cases = [
    ("Hey, um, Alex, can you, uh, send me the latest version of the website by Friday morning?", "Hey Alex, can you send me the latest version of the website by Friday morning?"),
    ("Um, can we, uh, move the demo to Friday at 3?", "Can we move the demo to Friday at 3?"),
    ("Please do not deploy the update today.", "Please do not deploy the update today."),
    ("Send it to Anna, not Alex.", "Send it to Anna, not Alex."),
    ("The total is 2,400 euros.", "The total is 2,400 euros."),
    ("Please review the React query hook in Jira.", "Please review the React query hook in Jira."),
    ("Ah, we might be late.", "Ah, we might be late."), // lone interjection kept — deliberate conservative choice in ProseCleanup (ah{2,} only)
    ("I like humming.", "I like humming.")
]
for (input, expected) in cases {
    let result = FinalText.prepare(raw: input, mode: "cleanup", vocabulary: Vocabulary([]))
    precondition(result.text == expected, "Unexpected result for \(input) → \(result.text)")
}
print("Eight cleanup checks passed.")

for ms in [240, 480] {
    for count in [0, 1, 1280, 3839, 3840, 3841, 16000, 319999, 320000] {
        let signal = (0..<count).map { Float($0) }
        var packetizer = Packets(milliseconds: ms)
        var received = [Float]()
        var index = 0
        while index < signal.count {
            let upper = min(signal.count, index + 997)
            packetizer.append(Array(signal[index..<upper])) { part in
                precondition(part.count == ms * 16)
                received.append(contentsOf: part)
            }
            index = upper
        }
        received += packetizer.drain()
        precondition(received == signal, "Chunk order or audio tail changed")
        precondition(packetizer.drain().isEmpty)
    }
}
print("Audio ordering and final chunk checks passed.")

// Exercise the actual Core Audio converter without requesting microphone access.
for rate in [16_000, 44_100, 48_000] {
    let source = try Mono16k(rate: Double(rate))
    var output: [Float] = []
    for offset in stride(from: 0, to: rate, by: 1024) {
        let count = min(1024, rate - offset)
        let chunk: [Float] = (0..<count).map { index in
            let angle = Double(offset + index) * 2.0 * Double.pi * 440.0 / Double(rate)
            return Float(sin(angle) * 0.3)
        }
        output.append(contentsOf: try source.process(chunk))
    }
    output.append(contentsOf: try source.process(nil))
    precondition(abs(output.count - 16_000) < 160, "Unexpected frame count at \(rate) Hz")
    precondition(output.contains { abs($0) > 0.1 }, "Empty resampled signal")
}
print("16, 44.1 and 48 kHz converter checks passed.")

var gate = Activity()
gate.add(Array(repeating:0, count:80_000))
precondition(!gate.detected)
gate.add([1] + Array(repeating:0,count:319))
precondition(!gate.detected)
gate.add(Array(repeating:0.02,count:1600))
precondition(gate.detected)
print("Audio activity checks passed.")


let opening = IslandMotion.sample(elapsed:0,reduced:false)
let circle = IslandMotion.sample(elapsed:0.085,reduced:false)
let middle = IslandMotion.sample(elapsed:0.19,reduced:false)
let finished = IslandMotion.sample(elapsed:IslandMotion.duration,reduced:false)
let reducedMotion = IslandMotion.sample(elapsed:0,reduced:true)
precondition(opening.width == opening.height && opening.height == 9)
precondition(abs(circle.width-circle.height) < 0.001 && circle.height > 49)
precondition(middle.width > 50 && middle.width < 250 && middle.height == 50)
precondition(abs(finished.width-250) < 0.001 && finished.content > 0.99)
precondition(abs(finished.catCenter-33) < 0.001 && reducedMotion.width == finished.width)
print("Five motion geometry checks passed.")


for id in ["com.openai.codex","com.openai.chat","com.openai.chatgpt"] {
    precondition(PastePolicy.isChat(id) && PastePolicy.preferPaste(id))
}
precondition(PastePolicy.preferPaste("com.google.chrome"))
precondition(!PastePolicy.preferPaste("com.apple.notes"))
precondition(PastePolicy.input(role:"AXTextArea",editable:nil,writable:false,composer:false))
precondition(PastePolicy.input(role:"AXGroup",editable:nil,writable:false,composer:true))
precondition(!PastePolicy.input(role:"AXWebArea",editable:nil,writable:false,composer:false))
precondition(!PastePolicy.input(role:"AXButton",editable:nil,writable:false,composer:true))
precondition(PastePolicy.advanced(from:0,to:10))
precondition(!PastePolicy.advanced(from:nil,to:10))
precondition(!PastePolicy.advanced(from:4,to:4))
for native in [true,false] {
    precondition(PastePolicy.dispatched(native:native,observed:false) == .sent)
    precondition(PastePolicy.dispatched(native:native,observed:true) == (native ? .typed : .pasted))
}
print("ChatGPT routing, editor and post-dispatch checks passed.")
precondition(PastePolicy.chatContainer(bundle:"com.openai.codex",enabled:true,role:"AXGroup"))
precondition(!PastePolicy.chatContainer(bundle:"com.openai.codex",enabled:false,role:"AXGroup"))
precondition(!PastePolicy.chatContainer(bundle:"com.openai.chat",enabled:true,role:"AXButton"))
precondition(!PastePolicy.chatContainer(bundle:"net.fake.chatgpt",enabled:true,role:"AXGroup"))
print("ChatGPT compatibility boundaries passed.")
for bundle in ["com.openai.codex","com.openai.chat","com.openai.chatgpt","com.apple.notes","com.apple.terminal","net.fake.chatgpt"] {
    for enabled in [true,false] {
        for active in [true,false] {
            for reason in ["No focused control","Protected or read-only","Selection active","Secure input","No input (AXButton)"] {
                let allowed = PastePolicy.hiddenChat(bundle:bundle,enabled:enabled,reason:reason,windowActive:active)
                precondition(allowed == (bundle.hasPrefix("com.openai.") && enabled && active && reason == "No focused control"))
            }
        }
    }
}
print("120 missing-control policy checks passed.")
let vocab = Vocabulary([VoiceWord(heard:"purr",written:"Cat"),VoiceWord(heard:"purr type",written:"PurrType"),
                        VoiceWord(heard:"jajiki",written:"Tzatziki"), VoiceWord(heard:"dollar",written:"$1"),
                        VoiceWord(heard:"Cat",written:"Kitten"),VoiceWord(heard:"όνομα",written:"Κώστας")])
precondition(VoiceWord.phrase("  Purr  type. ") == "Purr type")
precondition(vocab.apply("Purr type, purr and purring. Jajiki!",mode:"smart") == "PurrType, Cat and purring. Tzatziki!")
precondition(vocab.apply("DOLLAR. Όνομα.",mode:"clean") == "$1. Κώστας.")
precondition(vocab.apply("Purr type",mode:"verbatim") == "Purr type")
precondition(vocab.apply("https://purr.app purr@site.com",mode:"smart") == "https://purr.app purr@site.com")
precondition(vocab.apply("I use " + "\u{60}purr\u{60}",mode:"smart") == "I use " + "\u{60}purr\u{60}")
print("Voice keyword, case, boundary, URL and verbatim checks passed.")
let stopSignal = CaptureEnd()
precondition(!stopSignal.isSet)
stopSignal.mark()
precondition(stopSignal.isSet)
for stop in [0,1,3839,3840,3850,9999,32000,64000] {
    var packets = Packets(milliseconds:240)
    let signal = (0..<64000).map { Float($0) }
    var output = [Float]()
    packets.append(Array(signal.prefix(stop))) { output += $0 }
    packets.finishInBatches()
    packets.append(Array(signal.dropFirst(stop))) { output += $0 }
    output += packets.drain()
    precondition(output == signal)
}
print("Post-stop batching preserves every sample.")

// Paste-everywhere fallback policy: every gate must pass, denylist shared.
precondition(PastePolicy.blindPasteAllowed(enabled:true,secureInput:false,bundle:"com.apple.notes",isSelf:false,sameAppAsOrigin:true))
precondition(PastePolicy.blindPasteAllowed(enabled:true,secureInput:false,bundle:"com.google.chrome",isSelf:false,sameAppAsOrigin:true))
precondition(!PastePolicy.blindPasteAllowed(enabled:false,secureInput:false,bundle:"com.apple.notes",isSelf:false,sameAppAsOrigin:true))
precondition(!PastePolicy.blindPasteAllowed(enabled:true,secureInput:true,bundle:"com.apple.notes",isSelf:false,sameAppAsOrigin:true))
precondition(!PastePolicy.blindPasteAllowed(enabled:true,secureInput:false,bundle:"local.purrtype.mac",isSelf:true,sameAppAsOrigin:true))
precondition(!PastePolicy.blindPasteAllowed(enabled:true,secureInput:false,bundle:"com.apple.notes",isSelf:false,sameAppAsOrigin:false))
for bundle in ["com.apple.terminal","com.googlecode.iterm2","org.alacritty","com.onepassword.1password","com.bitwarden.desktop","com.microsoft.rdc.macos"] {
    precondition(PastePolicy.excluded(bundle), "denylist missed \(bundle)")
    precondition(!PastePolicy.blindPasteAllowed(enabled:true,secureInput:false,bundle:bundle,isSelf:false,sameAppAsOrigin:true))
}
for bundle in ["com.apple.notes","com.apple.mail","com.tinyspeck.slackft","com.openai.chat","org.mozilla.firefox"] {
    precondition(!PastePolicy.excluded(bundle), "false denylist hit \(bundle)")
}
print("Paste-everywhere policy checks passed.")

// End-to-end: literal payloads must survive cleaning and validation.
let quotedFinal = FinalText.prepare(raw: "say \"dont stop\" now", mode: "cleanup", vocabulary: Vocabulary([]))
precondition(quotedFinal.text == "Say \"dont stop\" now" && !quotedFinal.usedRaw,
             "Quoted payload changed: \(quotedFinal.text)")
print("Literal payload checks passed.")

// Mid-sentence discourse markers: removed only in comma-anchored positions;
// literal uses ("do you know", "what I mean is", "the guy you know") stay.
let fillerFinal = FinalText.prepare(raw: "hey, you know, can you send me the report",
                                    mode: "cleanup", vocabulary: Vocabulary([]))
precondition(fillerFinal.text == "Hey can you send me the report" && !fillerFinal.usedRaw,
             "Filler drop rejected by validation: \(fillerFinal.text)")
print("Mid-sentence filler checks passed.")

// Validator teeth: synthetic rewrites that drop content words must be
// rejected and fall back to the raw transcript.
let dropContent = FinalText.prepare(raw: "the button is broken", mode: "cleanup", vocabulary: Vocabulary([]),
                                    formatter: { _,_ in "the is broken" })
precondition(dropContent.usedRaw, "content-word drop must be rejected")
let dropBoth = FinalText.prepare(raw: "the the button", mode: "cleanup", vocabulary: Vocabulary([]),
                                 formatter: { _,_ in "button" })
precondition(dropBoth.usedRaw, "dropping both copies must be rejected")
print("Validator rejection checks passed.")

// Cloud polish validation: rewrites must be deletion-only edits — an
// ordered subsequence of the input — and retain enough content words
// (multiset, order-aware). Fillers never count against retention.
precondition(ContentCheck.isOrderedSubsequence("the button is broken", "the button is broken"))
precondition(ContentCheck.isOrderedSubsequence("um the button is broken", "the button is broken"))
precondition(!ContentCheck.isOrderedSubsequence("do not send to alice send to bob",
                                                "send to alice do not send to bob"),
             "swapped recipients must fail the ordered-subsequence check")
precondition(!ContentCheck.isOrderedSubsequence("fix the button", "fix the button and update tests"),
             "invented words must fail the ordered-subsequence check")
precondition(!ContentCheck.isOrderedSubsequence("fix the button", ""), "empty rewrites must fail")
let retFull = ContentCheck.orderedRetention("the button is broken and the validation message is missing",
                                            "the button is broken and the validation message is missing")
precondition(retFull == 1.0)
let retDrop = ContentCheck.orderedRetention("the button is broken and the validation message is missing",
                                            "the button is broken")
precondition(retDrop < 0.9, "dropping most content must fail the 90% gate")
let retFiller = ContentCheck.orderedRetention("um the button is broken", "the button is broken")
precondition(retFiller == 1.0, "fillers are excluded from the retention denominator")
let retRepeat = ContentCheck.orderedRetention("the build is slow the build is slow", "the build is slow")
precondition(retRepeat < 0.9, "collapsing an exact repetition now counts as loss (multiset basis)")
let retUnique = ContentCheck.orderedRetention("the build is slow and the cache is stale", "the build is slow")
precondition(retUnique < 0.9, "dropping a unique content clause must fail the gate")
// Retention alone is not sufficient: the swapped-recipient rewrite keeps
// 75% ordered retention — percentage gates accepted meaning changes, which
// is why acceptance is now the filler-deletion-only walk, not retention.
let retSwapped = ContentCheck.orderedRetention("do not send to alice send to bob",
                                               "send to alice do not send to bob")
precondition(retSwapped >= 0.70, "demonstrates retention alone would have passed the old percentage gate")
precondition(!ContentCheck.judgePolish("do not send to alice send to bob",
                                       "send to alice do not send to bob").accepted)
print("Ordered polish validation checks passed.")

// Polish call gate: the cloud text model is called only when the cleaned
// text still contains recognized filler occurrences the validator could
// accept removing. Regression: the old heuristic slop score ran on raw ASR
// text and skipped real slop dictations after transcription errors mangled
// the filler words (measured 0.17 vs 0.32 on the same passage).
let gateClean = "I need to fix the login page. The button does not work."
precondition(ContentCheck.deletableFillerCount(gateClean) == 0, "clean text must not trigger polish")
let gateParenthetical = "the app, honestly, keeps crashing every time i open the settings page"
precondition(ContentCheck.deletableFillerCount(gateParenthetical) == 1, "parenthetical marker must trigger polish")
let gateHesitation = "um the app keeps crashing"
precondition(ContentCheck.deletableFillerCount(gateHesitation) == 1, "standalone hesitation must trigger polish")
let gateMidClause = "and I haven't slept, so just fix it"
precondition(ContentCheck.deletableFillerCount(gateMidClause) == 0, "mid-clause so is not deletable and must not trigger polish")
let gateASRMangled = "Am Víab keeps crashing, honestly, every time I open the settings page. It started after the last update and I'm I haven't slept the in three days, well, please just run the test first."
precondition(ContentCheck.deletableFillerCount(gateASRMangled) == 2, "ASR-mangled slop with parenthetical markers must still trigger polish")
print("Polish call gate checks passed.")

// Protected facts gate: numbers, negations and names are all-or-nothing.
precondition(ContentCheck.protectedFactsIntact("we have 200 packages and 3 servers", "we have 200 packages and 3 servers"))
precondition(!ContentCheck.protectedFactsIntact("we have 200 packages and 3 servers", "we have many packages and servers"), "dropped numbers must reject")
precondition(ContentCheck.protectedFactsIntact("we have three servers", "we have 3 servers"), "number words normalize to digits")
precondition(!ContentCheck.protectedFactsIntact("don't change the backend", "change the backend"), "dropped negation must reject")
precondition(!ContentCheck.protectedFactsIntact("act as a senior React developer", "act as a senior developer"), "dropped name must reject")
precondition(ContentCheck.protectedFactsIntact("act as a senior React developer", "act as a senior React developer"))
precondition(ContentCheck.protectedFactsIntact("I'm sure don't touch the API v2.5", "I'm sure don't touch the API v2.5"), "I-contractions are not names")
print("Protected facts checks passed.")

// ProseCleanup (production Clean mode) removes ähm/hm fillers too.
let aehmClean = FinalText.prepare(raw: "Okay, so, ähm, the app keeps crashing", mode: "cleanup", vocabulary: Vocabulary([]))
precondition(!aehmClean.text.contains("ähm"), "ähm filler must be removed in Clean mode")
let hmClean = FinalText.prepare(raw: "um the button, hm, is broken", mode: "cleanup", vocabulary: Vocabulary([]))
precondition(!hmClean.text.contains("hm,"), "hm filler must be removed in Clean mode")
print("Ähm filler checks passed.")
