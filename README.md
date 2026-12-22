# PurrType 0.5.0

A local English dictation app for Apple silicon. Speak into the purple cat island to turn speech into editable text. Mistral Voxtral Mini Realtime 4B runs through MLX Audio Swift on the Mac. This is a development build, signed locally and unnotarized.

## One working copy

Quit PurrType from the cat menu. Use Finder to move PurrType.gitbundle into Home (⇧⌘H). In Terminal run these commands once. An existing nonempty project folder will be left alone.

    mkdir -p ~/Developer
    git clone ~/PurrType.gitbundle ~/Developer/PurrType && cd ~/Developer/PurrType && bash setup.sh

For Xcode use bash setup.sh xcode. The default opens VS Code if installed and otherwise tries Xcode. Setup disconnects the local bundle remote. The Git history, tags and project files stay in the clone. The bundle is no longer needed after a successful clone.

The build uses Apple silicon Xcode, Swift 6.3 and the Metal toolchain. It runs tests, reuses compatible package caches, builds the Swift package, signs a proper app with the microphone usage description and launches ~/Applications/PurrType.app. Keep your 0.4.4 folder while its package cache is in use. The installer saves the prior release inside backup-prior.*. Rebuilding 0.5.0 replaces the current development build. To roll back, quit PurrType, move the new app aside and move the saved PurrType.app back into ~/Applications.

### Everyday development

Quit the running app before building changed code. Use ⇧⌘B in VS Code, or use these commands from the same folder.

    cd ~/Developer/PurrType
    bash test.sh
    bash run.sh

Unchanged builds reopen immediately. Pass --rebuild to force an Xcode build. Use the script for installation even if you edit in Xcode. Running the bare Swift executable from the IDE can change its permission identity. Build failures are in build.log. The install is ad hoc by default. Set PURRTYPE_SIGN_IDENTITY to a valid signing identity to use it consistently.

Run git status and git diff before committing. Stage only the intended files. For example, after a formatter change and a passing test run, use these commands.

    git add Sources/PurrTypeVoice/Clean.swift test.swift
    git commit -m "Handle spoken list transitions"

There is no hosted repository configured. To publish privately with an authenticated GitHub CLI when ready, run the command below once. It creates a new remote repository and pushes the existing commits. If you already have a repository, check its history and connect it separately. Never force-push over existing work.

    gh repo create PurrType --private --source=. --remote=origin --push

For later updates use git push. Once the remote is connected, use an editor agent inside the checkout or grant your coding tool access to that repository. A conversation outside the project cannot directly change the local Mac files.

### Source map

| File under Sources/PurrTypeVoice | Purpose |
| --- | --- |
| Voice.swift | App lifecycle, capture, hotkeys, timers and results |
| Destination.swift, PastePolicy.swift | Editor focus, safety checks and paste transport |
| Clean.swift | Smart formatting and list detection |
| WordEditor.swift, Vocabulary.swift | Voice keyword settings and local matching |
| Speech.swift, Capture.swift, Packets.swift | Voxtral streaming, resampling, queue handling |
| Island.swift, Motion.swift, Bubble.swift, Views.swift | Animation, fallback and settings |

## Test the ChatGPT desktop app

1. Open Settings in PurrType. Enable Microphone and Accessibility. Turn off Always show copy bubble. The regular mic test intentionally shows a bubble, so use Test auto-paste instead.
2. In ChatGPT desktop choose Edit menu. When the test says “No focused control”, turn on “Allow ChatGPT to paste when the field is hidden”. The option is off by default. It affects only the allowlisted desktop app IDs.
3. Choose Test auto-paste (3s) in the cat menu and click the blank message editor within three seconds. Keep the ChatGPT window and field active. Expect “PurrType paste test.” once without sending. If it fails, check the last cat-menu line. No conversation text is needed.
4. A status such as “Test unverified · AXWindow · Chat menu” indicates that PurrType invoked the menu without a readable caret. Check the visible result. If it says “No enabled Paste”, check whether ChatGPT's Edit → Paste is enabled with ordinary text on the clipboard. If it says “Chat window missing”, the app did not expose an active window. The hidden-field mode does not blindly post keys.
5. For a visible, verified editor the available preferences are Edit menu, ⌘V and Native (when writable). Hidden controls always require the enabled Paste menu. Notes and browsers still use their own routes. No automatic Return key or second paste is issued.

**Hidden-field limitation.** When macOS does not expose a focused control, the app can verify the window and menu but cannot prove where text will land inside that window. Use the option only with an active blank composer. A selection may be replaced. Avoid sensitive fields, terminals, embedded tools and changing focus via the keyboard. Switch the option off to require a recognized editor. Switching apps, spaces or clicking during dictation can cancel delivery.

The regular shortcut is Control–Option–Space. Hold to speak, or enable toggle mode. Escape discards the recording. The four-minute limit stops recording and forces manual review. Silence alone never stops capture. Processing continues until it completes or you cancel with Escape. With no supported destination click the fallback bubble to copy, or × to dismiss. Show last dictation and Copy original transcript in the cat menu recover the most recent formatted result and the original model output for up to 60 seconds or until another take starts. Check the field before pasting again.

If Accessibility shows a stale grant after rebuilding, use Show app and authorize the installed copy in System Settings → Privacy & Security → Accessibility. Quit and reopen. Only if still necessary, bash repair-access.sh resets the current user's Accessibility grant for local.purrtype.mac and requires explicit reauthorization.

## Speak structured prompts

Choose Smart. Say the labels and pause between sections. At least two recognized labels are needed for section headings, except for an explicit checklist. “Colon” or punctuation can follow a label. The actual transcript determines formatting.

| Dictate | Expected structure |
| --- | --- |
| Task colon Fix login. Current behavior colon Blank screen. Expected behavior colon Show the account. | Three Markdown headings for a bug report |
| Role colon Reviewer. Constraints colon Do not change the API. Output format colon A diff. | Role, constraints and output format |
| Goal colon Compare plans. Audience colon Founders. Tone colon Direct. | Goal, audience and tone |
| Checklist colon First build then run tests. | Markdown checkboxes |
| First do this, then this, then that. | Numbered steps |
| Bullet point Swift. Bullet point React. | Bullets |
| Keep the API. New paragraph, explain the tradeoffs. | Paragraph break |

Other section labels include Input, Instructions, Context, Requirements, Acceptance criteria, Reproduction steps, Test cases and Examples. Smart organizes text without a second model or invented requirements. Clean removes distinct fillers. Verbatim skips formatting and voice keywords. Use it for precise quotations or code.

## Voice keywords

In Settings expand Voice keywords. Enter the exact written form, such as PurrType. Click Record, say the phrase as usual and stop within five seconds. Check or edit the transcript, for example “purr type”, and save. Repeat with other common recognition variants if needed. You can also type the heard phrase without recording. Edit and delete entries here.

Only the text pair is stored locally in user defaults. This is editable recognition correction, not acoustic training. Longer phrases match first, case-insensitively at word boundaries, in Smart and Clean. No audio sample is saved. Avoid private information and passwords in keywords.

## Dictation reliability

The pinned MLX Audio Swift streaming session ignores further samples after its decoder reaches EOS or the token limit. PurrType now checks that state while feeding audio. It retains the resampled audio in memory, verifies the captured frame count against the drained stream, flushes the converter and checks for early termination or a suspiciously short token stream. One retry uses shorter segments, chosen near quiet audio where possible. Retried text is always reviewed manually. A failed or suspicious result is never automatically pasted. Segmentation can affect words near segment boundaries. Audio is not saved to disk. A silent recognition failure, driver interruption or queue overflow is surfaced rather than reported as success.

The old 60-second recording cap and 30-second post-stop timeout were possible cutoff paths. Neither proves what happened in a particular previous recording. There is still a four-minute per-take cap to bound memory. Escape cancels the current take, including an ongoing retry between inference calls.

Smart formatting recognizes paired spoken layout commands (open/close quote, bold/end bold, code block/end code block), numbered lists with an end-list command, explicit nested sub-bullets, introductory phrases, and clear semantic labels such as the first issue or the goal is. Unknown clauses stay as dictated. The formatter uses local deterministic rules and checks ordered content and protected literals before delivery. This is a conservative heuristic, not a guarantee of semantic equivalence or transcription accuracy. On a failed check it offers the complete available raw transcript for review.

### Mac regression check

1. Quit PurrType and run bash test.sh and bash run.sh --rebuild from the checkout.
2. In Notes and in Verbatim mode, speak for 30, 60 and 120 seconds. Include a natural pause of five to ten seconds, multiple sentences, a short list and a distinctive final phrase. Verify recording stays active, then verify the last phrase is present.
3. Repeat with Smart and with a saved voice keyword. Test “I need you to list cut, then doy, then sun” and a spoken bug report with two numbered issues and two constraints. Use Copy original transcript to check the source.
4. Test a new take immediately after cancelling the previous one, and test a long recording with manual copy. The old take must not paste. Use Test auto-paste in Notes and the ChatGPT editor with the currently configured compatibility mode.
5. For a replay or incomplete result, review the bubble and retry if needed. No automatic paste should occur.
6. To collect timing and frame diagnostics, quit the app, enable the user default and reopen it. The logs contain phase names, duration, frame/token/character counts and status, without transcript text.

       defaults write local.purrtype.mac developmentDiagnostics -bool YES
       open ~/Applications/PurrType.app
       log stream --style compact --predicate 'process == "PurrTypeVoice" AND eventMessage CONTAINS "PurrType"'

   Disable diagnostics and restart the app when finished.

       defaults delete local.purrtype.mac developmentDiagnostics

The portable test script covers the production packetizer and session flow using deterministic audio and model substitutes. It does not evaluate Voxtral accuracy or simulate the actual macOS clipboard and driver. Core Audio conversion tests also run on macOS. A native signed build and real microphone tests are required before release.

## M1 speed test

Fast keeps the model's 240 ms streaming delay. Balanced uses 480 ms. These are model settings, not measured finish times. The default combines backlogged audio after Stop into batches of up to 960 ms of audio without waiting for more input. The final model pass still runs.

After one warm-up, dictate the same short sentence five times in Notes. Repeat with Batch queued audio after Stop disabled, keeping the model settings and destination constant. Compare the median Stop to request and check the last words for accuracy. Repeat separately for ChatGPT. Settings shows the most recent timings without storing transcripts.

- Speech includes queued audio and the final pass. The final pass is a subset of Speech.
- Format covers Smart layout and voice keyword lookup.
- Stop to request ends when PurrType issues the write. It excludes confirmation.
- Verification includes waiting for the app and clipboard restoration. It does not measure when the text first appeared.

Use these measurements before changing model size. No M1 speedup has been established for this build.

## Privacy and references

The model and Swift dependencies need internet for initial download. Audio is processed locally. System clipboard staging is temporary and restoration is best effort. Clipboard history tools and Universal Clipboard may observe it. Sensitive, inaccessible and large clipboard items can force manual review. Keep recordings, personal dictionary exports, signing identities and local build data out of Git.

[MLX Audio Swift v0.2.2](https://github.com/Neywa-Labs/mlx-audio-swift/tree/v0.2.2) · [Voxtral model](https://huggingface.co/mistralai/Voxtral-Mini-4B-Realtime-2602) · [4-bit weights](https://huggingface.co/mlx-community/Voxtral-Mini-4B-Realtime-2602-4bit) · [Electron accessibility](https://www.electronjs.org/docs/latest/tutorial/accessibility) · [Prompt organization](https://developers.openai.com/api/docs/guides/prompt-engineering/) · [Apple accessibility actions](https://developer.apple.com/documentation/applicationservices/1462091-axuielementperformaction)
