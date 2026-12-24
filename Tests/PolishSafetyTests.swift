// Adversarial regression tests for the cloud polish acceptance gate
// (ContentCheck.judgePolish). Each negative case mirrors a meaning-changing
// rewrite that the old unique-word coverage gate accepted. Rewrites that
// cannot be proven preservation-safe must be rejected; compliant
// deletion-only rewrites must still be accepted.

func polishSafetyChecks() {
    let little = CloudPolisher.minimumRetention      // 0.90
    let heavy = CloudPolisher.heavyMinimumRetention  // 0.70

    // 1. Swapped recipients — the original P0 reproduction. Unique-word
    // coverage returned 100% and protectedFactsIntact true; the ordered
    // subsequence check now rejects it.
    do {
        let input = "do not send to alice send to bob"
        let rewrite = "send to alice do not send to bob"
        let verdict = ContentCheck.judgePolish(input, rewrite, minimumRetention: heavy)
        precondition(!verdict.ordered, "swapped recipients must fail ordered subsequence")
        precondition(!verdict.accepted, "swapped recipients must be rejected")
        precondition(verdict.retention >= heavy,
                     "retention alone would have passed — subsequence is load-bearing")
    }

    // 2. Moved negation — scope inversion.
    do {
        let verdict = ContentCheck.judgePolish("do not delete the file", "delete the file do not",
                                               minimumRetention: little)
        precondition(!verdict.accepted, "moved negation must be rejected")
    }
    do {
        let verdict = ContentCheck.judgePolish("alice should not send bob the file",
                                               "alice should send bob not the file",
                                               minimumRetention: little)
        precondition(!verdict.accepted, "negation scope swap must be rejected")
    }

    // 3. Changed numbers.
    do {
        let verdict = ContentCheck.judgePolish("send 3 files to bob", "send 5 files to bob",
                                               minimumRetention: little)
        precondition(!verdict.facts, "number change must fail protected facts")
        precondition(!verdict.accepted, "changed numbers must be rejected")
    }

    // 4. Missing requirements — clause dropped entirely. Pure deletion is a
    // valid subsequence, so the retention gate is what rejects it.
    do {
        let input = "fix the button and add the validation message"
        let rewrite = "fix the button"
        precondition(ContentCheck.isOrderedSubsequence(input, rewrite), "pure deletion is a subsequence")
        let verdict = ContentCheck.judgePolish(input, rewrite, minimumRetention: heavy)
        precondition(!verdict.accepted, "dropped requirement must fail retention even at the heavy gate")
    }

    // 5. Reordered steps.
    do {
        let verdict = ContentCheck.judgePolish("first open the file then save it",
                                               "first save it then open the file",
                                               minimumRetention: little)
        precondition(!verdict.ordered, "reordered steps must fail ordered subsequence")
        precondition(!verdict.accepted, "reordered steps must be rejected")
    }

    // 6. Invented information.
    do {
        let verdict = ContentCheck.judgePolish("fix the button", "fix the button and update the tests",
                                               minimumRetention: little)
        precondition(!verdict.ordered, "invented words must fail ordered subsequence")
        precondition(!verdict.accepted, "invented information must be rejected")
    }

    // 7. Self-correction removed — conservative rejection (Clean keeps it).
    do {
        let verdict = ContentCheck.judgePolish("send to alice no wait send to bob", "send to bob",
                                               minimumRetention: heavy)
        precondition(!verdict.accepted, "dropping a self-correction must be rejected")
    }

    // 8. Dropped literal (URL) — literal gate.
    do {
        let verdict = ContentCheck.judgePolish("check https://example.com/docs and fix the button",
                                               "check and fix the button",
                                               minimumRetention: heavy)
        precondition(!verdict.literals, "dropped URL must fail literal preservation")
        precondition(!verdict.accepted, "dropped literal must be rejected")
    }

    // 9. Dropped negation — protected facts gate.
    do {
        let verdict = ContentCheck.judgePolish("don't change the backend", "change the backend",
                                               minimumRetention: little)
        precondition(!verdict.facts, "dropped negation must fail protected facts")
        precondition(!verdict.accepted, "dropped negation must be rejected")
    }

    // Positive controls — compliant deletion-only rewrites still pass.
    do {
        // Filler removal at the little band.
        let verdict = ContentCheck.judgePolish("um i need you to fix the login page uh the button does not work",
                                               "i need you to fix the login page the button does not work",
                                               minimumRetention: little)
        precondition(verdict.accepted, "filler-only removal must be accepted")
    }
    do {
        // Marker removal at the heavy band (retention ~0.93).
        let verdict = ContentCheck.judgePolish("um okay so the app keeps crashing and honestly it keeps crashing every time i open the settings page",
                                               "the app keeps crashing and it keeps crashing every time i open the settings page",
                                               minimumRetention: heavy)
        precondition(verdict.accepted, "marker removal must be accepted at the heavy gate")
    }
    do {
        // Unchanged text always passes (also exercises literal + name checks).
        let text = "Please review the React query hook in Jira."
        let verdict = ContentCheck.judgePolish(text, text, minimumRetention: little)
        precondition(verdict.accepted, "unchanged text must be accepted")
    }
    do {
        // Empty rewrite is never accepted.
        let verdict = ContentCheck.judgePolish("fix the button", "", minimumRetention: heavy)
        precondition(!verdict.accepted, "empty rewrite must be rejected")
    }
    print("Polish safety adversarial checks passed.")
}
polishSafetyChecks()
