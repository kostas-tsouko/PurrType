
let cases = [
    ("Hey, um, Alex, can you, uh, send me the latest version of the website by Friday morning?", "Hey Alex, can you send me the latest version of the website by Friday morning?"),
    ("Um, can we, uh, move the demo to Friday at 3?", "Can we move the demo to Friday at 3?"),
    ("Please do not deploy the update today.", "Please do not deploy the update today."),
    ("Send it to Anna, not Alex.", "Send it to Anna, not Alex."),
    ("The total is 2,400 euros.", "The total is 2,400 euros."),
    ("Please review the React query hook in Jira.", "Please review the React query hook in Jira."),
    ("Ah, we might be late.", "We might be late."),
    ("I like humming.", "I like humming.")
]
for (input, expected) in cases {
    precondition(clean(input) == expected, "Unexpected result for " + input)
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

let formattingCases = [
    ("First we need this then this then this", "1. We need this\n2. This\n3. This"),
    ("Um, first, fix login, then add tests, and then open a PR.", "1. Fix login\n2. Add tests\n3. Open a PR"),
    ("First, check Jira. Second, email Anna. Finally, do not deploy.", "1. Check Jira\n2. Email Anna\n3. Do not deploy"),
    ("Bullet point React, bullet point TypeScript", "- React\n- TypeScript"),
    ("Goal: Review the PR. Constraints: Do not deploy. Output format: A table.", "## Goal\n\nReview the PR.\n\n## Constraints\n\nDo not deploy.\n\n## Output format\n\nA table."),
    ("Okay, please please keep the API.", "Please please keep the API."),
    ("First if it fails then retry then stop.", "First if it fails then retry then stop."),
    ("First check the logs then call Alex.", "1. Check the logs\n2. Call Alex"),
    ("Please send 2,400 euros to Anna, not Alex.", "Please send 2,400 euros to Anna, not Alex."),
    ("Keep https://example.com/v1.2 intact.", "Keep https://example.com/v1.2 intact."),
    ("If the server is down, then wait.", "If the server is down, then wait.")
]
for (input,expected) in formattingCases {
    let output = DictationFormat.render(input,mode:"smart")
    precondition(output == expected, "Unexpected formatting for \(input) → \(output)")
    precondition(DictationFormat.render(input,mode:"verbatim") == input)
    precondition(DictationFormat.render(input,mode:"clean") == GrammarPolish.apply(clean(input)).text)
}
print("Formatting and verbatim checks passed.")
precondition(DictationFormat.render("Bullet point, no tracking. Bullet point, no accounts.",mode:"smart") == "- no tracking\n- no accounts")
precondition(DictationFormat.render("Goal colon fix checkout. Constraints colon keep Stripe.",mode:"smart") == "## Goal\n\nfix checkout.\n\n## Constraints\n\nkeep Stripe.")

precondition(DictationFormat.render("I need three changes. First, fix login. Then, add tests. Finally, run lint.",mode:"smart") == "I need three changes.\n\n1. Fix login\n2. Add tests\n3. Run lint")
precondition(DictationFormat.render("This is the goal. New paragraph, keep all current routes.",mode:"smart") == "This is the goal.\n\nkeep all current routes.")
precondition(DictationFormat.render("First, update macOS, then fix iOS, then do not deploy.",mode:"smart") == "1. Update macOS\n2. Fix iOS\n3. Do not deploy")
print("Additional layout checks passed.")

let colors = "The thing that I want is\n\n1. Blue\n2. Yellow\n3. Red\n4. Green"
for input in [
    "First, the thing that I want is blue, then yellow, then red, then green.",
    "The thing that I want is first blue, then yellow, then red, then green.",
    "The thing that I want is blue, then yellow, then red, then green."
] {
    precondition(DictationFormat.render(input,mode:"smart") == colors, "List lead-in was not preserved: \(input)")
}
precondition(DictationFormat.render("The thing that I want is blue.",mode:"smart") == "The thing that I want is blue.")
precondition(DictationFormat.render("First, fix login, then create tests.",mode:"smart") == "1. Fix login\n2. Create tests")
print("Five additional list lead-in checks passed.")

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

let sequenceCases = [
    ("Okay, so let's say that we have a list of supermarket and the following is the list. First, it's tomato. Then, it's iajiki. Then, it's aguri. Then, it's salad.",
     "Shopping list\n\n1. Tomato\n2. Iajiki\n3. Aguri\n4. Salad"),
    ("The thing that I want is blue, yellow, green, red.",
     "The thing that I want is\n\n1. Blue\n2. Yellow\n3. Green\n4. Red"),
    ("The thing that I want is blue, yellow, green and red.",
     "The thing that I want is\n\n1. Blue\n2. Yellow\n3. Green\n4. Red"),
    ("What we need is React, TypeScript, and macOS.",
     "What we need is\n\n1. React\n2. TypeScript\n3. macOS"),
    ("First this then this then that", "1. This\n2. This\n3. That"),
    ("This, then this, then that.", "1. This\n2. This\n3. That"),
    ("Check the build. Then, fix tests. Then, do not deploy.", "1. Check the build\n2. Fix tests\n3. Do not deploy"),
    ("Here's my plan. First, open Xcode. Then build. Then test.", "Here's my plan.\n\n1. Open Xcode\n2. Build\n3. Test"),
    ("First, it’s red. Then, it’s yellow. Then, it’s green.", "1. Red\n2. Yellow\n3. Green"),
    ("First it's fine, then it's not fine, then it's fine.", "1. It's fine\n2. It's not fine\n3. It's fine")
]
for (input,expected) in sequenceCases {
    let output = DictationFormat.render(input,mode:"smart")
    precondition(output == expected, "Unexpected list for \(input) → \(output)")
    precondition(DictationFormat.render(input,mode:"verbatim") == input)
    precondition(DictationFormat.render(input,mode:"clean") == GrammarPolish.apply(clean(input)).text)
}
for input in ["If it fails then retry then stop.", "We met then went home.", "Back then it worked, then it broke.",
              "The thing that I want is blue, not yellow, not green.", "What I need is 2,400 euros, by Friday.",
              "I sent an email, read a book, went home.", "The thing that I want is blue, yellow.",
              "Open a file, then if it fails, then stop.", "I said \"this then this then that\"."] {
    precondition(DictationFormat.render(input,mode:"smart") == input, "False list: \(input)")
}
print("Screenshot, sequence and ordinary prose checks passed.")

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
let promptCases = [
    ("Okay, so let's say that we have a list of supermarket in the following is the list. First, it's tomato. Then, it's jajiki. Then, it's anguri. Then, it's salad.", "Shopping list\n\n1. Tomato\n2. Jajiki\n3. Anguri\n4. Salad"),
    ("Task: Fix paste. Current behavior: Nothing happens. Expected behavior: Paste once. Acceptance criteria: First, keep focus, then do not submit.", "## Task\n\nFix paste.\n\n## Current behavior\n\nNothing happens.\n\n## Expected behavior\n\nPaste once.\n\n## Acceptance criteria\n\n1. Keep focus\n2. Do not submit"),
    ("Role colon Editor. Audience colon Developers. Tone colon Direct. Output format colon Three bullets.", "## Role\n\nEditor.\n\n## Audience\n\nDevelopers.\n\n## Tone\n\nDirect.\n\n## Output format\n\nThree bullets."),
    ("Input: https://example.com/v1.2. Task: Check it. Constraints: Do not deploy.", "## Input\n\nhttps://example.com/v1.2.\n\n## Task\n\nCheck it.\n\n## Constraints\n\nDo not deploy."),
    ("Checklist: First check focus then run tests.", "## Checklist\n\n- [ ] Check focus\n- [ ] Run tests"),
    ("Checkbox keep Swift. Check box add tests.", "- [ ] keep Swift\n- [ ] add tests"),
    ("Task: Fix login. New section, test cases: First check iOS then check macOS.", "## Task\n\nFix login.\n\n## Test cases\n\n1. Check iOS\n2. Check macOS"),
    ("Check the checkbox before continuing.", "Check the checkbox before continuing."),
    ("I have a goal. Context matters.", "I have a goal. Context matters.")
]
for (input,expected) in promptCases {
    let output = DictationFormat.render(input,mode:"smart")
    precondition(output == expected, "Unexpected prompt \(input) → \(output)")
}
print("Prompt layout checks passed.")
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

// Grammar polish: unambiguous mechanical fixes only, in clean and smart
// modes; verbatim and quoted/code payloads stay byte-identical.
let grammarCases = [
    ("i dont think we cant ship", "I don't think we can't ship"),
    ("im ready and ive already started", "I'm ready and I've already started"),
    ("tell me when i am done", "Tell me when I am done"),
    ("first. second thing", "First. Second thing"),
    ("hello , world .", "Hello, world."),
    ("she said its fine and lets go", "She said its fine and lets go"),
    ("say \"dont stop\" now", "Say \"dont stop\" now"),
    ("we couldnt shouldnt wouldnt haven\'t", "We couldn't shouldn't wouldn't haven't")
]
for (input, expected) in grammarCases {
    let output = DictationFormat.render(input, mode: "clean")
    precondition(output == expected, "Grammar polish for \(input) → \(output)")
    precondition(DictationFormat.render(input, mode: "verbatim") == input)
}
// End-to-end: recorded substitutions must pass content validation.
let grammarFinal = FinalText.prepare(raw: "i dont know", mode: "clean", vocabulary: Vocabulary([]))
precondition(grammarFinal.text == "I don't know" && !grammarFinal.usedRaw,
             "Substitution rejected by validation: \(grammarFinal.text)")
let quotedFinal = FinalText.prepare(raw: "say \"dont stop\" now", mode: "smart", vocabulary: Vocabulary([]))
precondition(quotedFinal.text == "Say \"dont stop\" now" && !quotedFinal.usedRaw,
             "Quoted payload changed: \(quotedFinal.text)")
print("Grammar polish checks passed.")

// Mid-sentence discourse markers: removed only in comma-anchored positions;
// literal uses ("do you know", "what I mean is", "the guy you know") stay.
let fillerCases = [
    ("You know, we should leave.", "We should leave."),
    ("it's, you know, really slow", "It's really slow"),
    ("Hey Alex, you know, can you help?", "Hey Alex, can you help?"),
    ("I mean, we should wait", "We should wait"),
    ("do you know the way?", "do you know the way?"),
    ("what I mean is we wait", "what I mean is we wait"),
    ("the guy you know called me", "the guy you know called me")
]
for (input, expected) in fillerCases {
    precondition(clean(input) == expected, "Filler removal for \(input) → \(clean(input))")
}
let fillerFinal = FinalText.prepare(raw: "hey, you know, can you send me the report",
                                    mode: "smart", vocabulary: Vocabulary([]))
precondition(fillerFinal.text == "Hey can you send me the report" && !fillerFinal.usedRaw,
             "Filler drop rejected by validation: \(fillerFinal.text)")
print("Mid-sentence filler checks passed.")

// Function-word de-stutter: allow-listed words only, runs collapse, emphasis
// and legitimate duplicates preserved, validation keeps its teeth.
let stutterCases = [
    ("the the button is broken", "The button is broken"),
    ("the the the button", "The button"),
    ("i i think we we should go", "I think we should go"),
    ("dont dont change the api", "Don't change the api"),
    ("don't don't change the api", "Don't change the api"),
    ("it was really really good", "It was really really good"),
    ("i know that that button is broken", "I know that that button is broken"),
    ("i had had enough of the the noise", "I had had enough of the noise"),
    ("Okay, please please keep the API.", "Okay, please please keep the API.")
]
for (input, expected) in stutterCases {
    let output = DictationFormat.render(input, mode: "clean")
    precondition(output == expected, "De-stutter for \(input) → \(output)")
    precondition(DictationFormat.render(input, mode: "verbatim") == input)
}
let stutterFinal = FinalText.prepare(raw: "the the button is broken", mode: "clean", vocabulary: Vocabulary([]))
precondition(stutterFinal.text == "The button is broken" && !stutterFinal.usedRaw)
let stutterSub = FinalText.prepare(raw: "dont dont change the api", mode: "clean", vocabulary: Vocabulary([]))
precondition(stutterSub.text == "Don't change the api" && !stutterSub.usedRaw)
let dropContent = FinalText.prepare(raw: "the button is broken", mode: "smart", vocabulary: Vocabulary([]),
                                    formatter: { _,_ in "the is broken" })
precondition(dropContent.usedRaw, "content-word drop must be rejected")
let dropBoth = FinalText.prepare(raw: "the the button", mode: "smart", vocabulary: Vocabulary([]),
                                 formatter: { _,_ in "button" })
precondition(dropBoth.usedRaw, "dropping both copies must be rejected")
print("Function-word de-stutter checks passed.")

// Cloud polish coverage gate: a rewrite must retain >= 90% of dictated
// content words; fillers and presentation cues never count against it.
let covFull = ContentCheck.coverage("the button is broken and the validation message is missing",
                                    "the button is broken and the validation message is missing")
precondition(covFull == 1.0)
let covDrop = ContentCheck.coverage("the button is broken and the validation message is missing",
                                    "the button is broken")
precondition(covDrop < 0.9, "dropping most content must fail the 90% gate")
let covFiller = ContentCheck.coverage("um the button is broken", "the button is broken")
precondition(covFiller == 1.0, "fillers are excluded from the coverage denominator")
let covRepeat = ContentCheck.coverage("the build is slow the build is slow", "the build is slow")
precondition(covRepeat == 1.0, "collapsing an exact repetition must not count as loss")
let covUnique = ContentCheck.coverage("the build is slow and the cache is stale", "the build is slow")
precondition(covUnique < 0.9, "dropping a unique content clause must fail the gate")
print("Coverage gate checks passed.")

// Slop score bands, tuned on real dictation passages (Dec 2026).
let slopNormal = "I need to fix the login page. The first issue is that the button does not work. The second issue is that the validation message is missing. Make sure you don't change the backend. And don't add any new dependencies."
precondition(SlopScore.band(slopNormal) == .normal)
let slopLittle = "Okay, so the app keeps crashing, it keeps crashing every time, I open the settings page, I expected it to open normally. It started after the last update, and honestly, I haven't slept, so like just fix it first, and then we'll see."
precondition(SlopScore.band(slopLittle) == .little)
let slopHeavy = "So like the build is failing and I think it's the cast but maybe it's the local file. I haven't slept in three days and my card is sitting in the keyboard. I'm just around the test first. Okay and then we'll see what happens. And also don't touch the backend okay."
precondition(SlopScore.band(slopHeavy) == .heavy)
let slopShort = "Hey Alex, can you send me the file?"
precondition(SlopScore.band(slopShort) == .normal, "short dictations never polish")
print("Slop score band checks passed.")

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
