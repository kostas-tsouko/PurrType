// Adversarial regression tests for the cloud polish acceptance gate
// (ContentCheck.judgePolish). Acceptance now requires the output to equal
// the input with only explicitly recognized filler occurrences removed —
// retention percentages are diagnostics, not gates. Each negative case is a
// meaning-changing rewrite that a percentage gate accepted. Positive
// controls cover clearly identifiable filler removal.

func polishSafetyChecks() {
    // P0 reproduction 1: dropped restrictive "only" (retention was 0.9167,
    // accepted by the old percentage gate).
    do {
        let verdict = ContentCheck.judgePolish(
            "only send the report to alice after the weekly project status review meeting",
            "send the report to alice after the weekly project status review meeting")
        precondition(!verdict.fillersOnly, "dropping 'only' must fail filler-deletion-only")
        precondition(!verdict.facts, "dropping 'only' must fail protected modifiers")
        precondition(!verdict.accepted, "dropped restriction must be rejected")
    }

    // P0 reproduction 2: dropped conditional "unless" (retention was
    // 0.9333, accepted by the old percentage gate).
    do {
        let verdict = ContentCheck.judgePolish(
            "do not deploy to production unless the security review has been completed by the team",
            "do not deploy to production the security review has been completed by the team")
        precondition(!verdict.fillersOnly, "dropping 'unless' must fail filler-deletion-only")
        precondition(!verdict.facts, "dropping 'unless' must fail protected modifiers")
        precondition(!verdict.accepted, "dropped condition must be rejected")
    }

    // Removed conditions and restrictions (protected modifiers).
    for (input, rewrite) in [
        ("send the file only after the review", "send the file after the review"),
        ("wait until the build finishes", "wait the build finishes"),
        ("deploy every friday except holidays", "deploy every friday holidays"),
        ("if the tests pass merge the branch", "the tests pass merge the branch"),
        ("you must not skip the validation", "you not skip the validation"),
        ("never delete the backup", "delete the backup")
    ] {
        let verdict = ContentCheck.judgePolish(input, rewrite)
        precondition(!verdict.accepted, "removed condition/restriction must be rejected: \(input)")
    }

    // Changed recipients.
    do {
        let verdict = ContentCheck.judgePolish("send the report to alice", "send the report to bob")
        precondition(!verdict.accepted, "changed recipient must be rejected")
    }

    // Dropped requirements (clause deletion).
    do {
        let verdict = ContentCheck.judgePolish("fix the button and add the validation message",
                                               "fix the button")
        precondition(!verdict.accepted, "dropped requirement must be rejected")
    }

    // Moved negations (scope inversion).
    do {
        let verdict = ContentCheck.judgePolish("do not delete the file", "delete the file do not")
        precondition(!verdict.accepted, "moved negation must be rejected")
    }
    do {
        let verdict = ContentCheck.judgePolish("alice should not send bob the file",
                                               "alice should send bob not the file")
        precondition(!verdict.accepted, "negation scope swap must be rejected")
    }

    // Altered numbers.
    do {
        let verdict = ContentCheck.judgePolish("send 3 files to bob", "send 5 files to bob")
        precondition(!verdict.facts, "number change must fail protected facts")
        precondition(!verdict.accepted, "changed numbers must be rejected")
    }

    // Repeated clauses must not be collapsed.
    do {
        let verdict = ContentCheck.judgePolish("the app keeps crashing the app keeps crashing",
                                               "the app keeps crashing")
        precondition(!verdict.accepted, "collapsing repeated clauses must be rejected")
    }

    // Self-corrections must be preserved.
    do {
        let verdict = ContentCheck.judgePolish("send to alice no wait send to bob", "send to bob")
        precondition(!verdict.accepted, "dropping a self-correction must be rejected")
    }

    // Reordered steps.
    do {
        let verdict = ContentCheck.judgePolish("first open the file then save it",
                                               "first save it then open the file")
        precondition(!verdict.accepted, "reordered steps must be rejected")
    }

    // Invented information.
    do {
        let verdict = ContentCheck.judgePolish("fix the button", "fix the button and update the tests")
        precondition(!verdict.accepted, "invented information must be rejected")
    }

    // Literal changes (URL dropped / altered).
    do {
        let verdict = ContentCheck.judgePolish("check https://example.com/docs and fix the button",
                                               "check and fix the button")
        precondition(!verdict.literals, "dropped URL must fail literal preservation")
        precondition(!verdict.accepted, "dropped literal must be rejected")
    }
    do {
        let verdict = ContentCheck.judgePolish("check https://example.com/docs and fix the button",
                                               "check https://example.com/other and fix the button")
        precondition(!verdict.literals, "altered URL must fail literal preservation")
        precondition(!verdict.accepted, "altered literal must be rejected")
    }

    // Punctuation changes that alter meaning: statement → question.
    do {
        let verdict = ContentCheck.judgePolish("fix the button", "fix the button?")
        precondition(!verdict.terminals, "added question mark must fail terminal match")
        precondition(!verdict.accepted, "punctuation meaning change must be rejected")
    }
    do {
        let verdict = ContentCheck.judgePolish("fix the button.", "fix the button")
        precondition(!verdict.terminals, "dropped terminal must fail terminal match")
        precondition(!verdict.accepted, "dropped terminal must be rejected")
    }

    // Ambiguous markers handled conservatively: mid-clause deletion of
    // "so"/"okay"/"well" is rejected; only punctuation-parenthetical
    // occurrences are deletable.
    do {
        let verdict = ContentCheck.judgePolish("okay so the app keeps crashing", "the app keeps crashing")
        precondition(!verdict.accepted, "mid-clause 'okay so' deletion must be rejected")
    }
    do {
        let verdict = ContentCheck.judgePolish("the app so keeps crashing", "the app keeps crashing")
        precondition(!verdict.accepted, "mid-clause 'so' deletion must be rejected")
    }
    do {
        let verdict = ContentCheck.judgePolish("i well know the answer", "i know the answer")
        precondition(!verdict.accepted, "mid-clause 'well' deletion must be rejected")
    }
    do {
        let verdict = ContentCheck.judgePolish("hey you know can you send the file", "hey can you send the file")
        precondition(!verdict.accepted, "mid-clause 'you know' deletion must be rejected")
    }
    do {
        let verdict = ContentCheck.judgePolish("i like humming", "i humming")
        precondition(!verdict.accepted, "substantive 'like' deletion must be rejected")
    }

    // Positive controls — clearly identifiable filler removal is accepted.
    do {
        // Hesitation vocalizations anywhere.
        let verdict = ContentCheck.judgePolish(
            "um i need you to fix the login page uh the button does not work",
            "i need you to fix the login page the button does not work")
        precondition(verdict.accepted, "hesitation removal must be accepted")
    }
    do {
        // Elongated hesitation.
        let verdict = ContentCheck.judgePolish("umm the button, uhh, is broken", "the button is broken")
        precondition(verdict.accepted, "elongated hesitation removal must be accepted")
    }
    do {
        // Punctuation-parenthetical discourse marker.
        let verdict = ContentCheck.judgePolish("the app, honestly, keeps crashing every time i open settings.",
                                               "the app keeps crashing every time i open settings.")
        precondition(verdict.accepted, "parenthetical marker removal must be accepted")
    }
    do {
        // Sentence-initial marker followed by a comma.
        let verdict = ContentCheck.judgePolish("Okay, the app keeps crashing.", "the app keeps crashing.")
        precondition(verdict.accepted, "sentence-initial 'Okay,' removal must be accepted")
    }
    do {
        // Parenthetical two-word marker.
        let verdict = ContentCheck.judgePolish("hey, you know, can you send the file",
                                               "hey can you send the file")
        precondition(verdict.accepted, "parenthetical 'you know' removal must be accepted")
    }
    do {
        // Unchanged text always passes (exercises literal + name checks).
        let text = "Please review the React query hook in Jira."
        let verdict = ContentCheck.judgePolish(text, text)
        precondition(verdict.accepted, "unchanged text must be accepted")
    }
    do {
        // Empty rewrite is never accepted.
        let verdict = ContentCheck.judgePolish("fix the button", "")
        precondition(!verdict.accepted, "empty rewrite must be rejected")
    }
    print("Polish safety adversarial checks passed.")
}
polishSafetyChecks()
