# PurrType 0.4.4 • English Mac beta

Quit the previous PurrType from the cat menu. Extract the PurrType-044 folder into your Home folder. Run this without sudo.

    cd ~/PurrType-044 && bash run.sh

The installer checks text and audio fixtures, builds using Xcode, reuses compatible package caches and ad-hoc signs the app. It saves the previous installed 0.4.0, 0.4.1, 0.4.2 or 0.4.3 app in a uniquely named backup folder before installing 0.4.4 at ~/Applications/PurrType.app. Repeating the command opens 0.4.4. To roll back, quit and move 0.4.4 aside, then move the backup to the original location. Check build.log for compile errors.

## Quick ChatGPT check

Set Text to Smart and turn off “Always show copy bubble”. Choose **Test auto-paste (3s)** from the cat menu and click in a blank ChatGPT message field within three seconds. Expect “PurrType paste test.” once, with no copy bubble and no automatic submission. The menu shows the result, the detected field role when available, the method tried and the keyboard posting permission. If the test fails, report just that line and whether it was the desktop app or a browser. No prompt or screenshot of a conversation is necessary.

This version recognizes both com.openai.codex and com.openai.chat. It can wait for an Electron editor to expose accessibility information and look for the closest editable container around the focused node. It does not search for an arbitrary input elsewhere in the window. An editor that hides focus or appears protected may still require manual copy.

## Verify paste before using the microphone

1. Open a blank note. In the PurrType cat menu choose Settings. Leave “Always show copy bubble” off. The two status indicators show macOS Accessibility trust (AX) and event posting permission (Post) for this process.
2. If either is denied, use Open access settings. Show app reveals the running copy in Finder. Remove any stale PurrType entry, add the current app, enable it, then quit and reopen PurrType. Press Recheck.
3. Choose Test auto-paste and click inside the note within three seconds. The test inserts “PurrType paste test.” in the focused field. Escape cancels before delivery. A confirmed insertion and an unverified request have different status messages. The mic test is separate and always displays a bubble.
4. If the switch looks enabled but AX still reports denied, quit the app and optionally run the following command. This resets only the current user’s Accessibility grant for local.purrtype.mac. You must authorize it again. It never grants access automatically.

    cd ~/PurrType-044 && bash repair-access.sh

The default signature is ad hoc. If you have an Apple Development signing identity and want consistent signing across local builds, set PURRTYPE_SIGN_IDENTITY to that identity before building. The installer will never silently select a certificate. See [Apple’s code identity note](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

## Dictate into the app you already use

In Settings, leave “Always show copy bubble” off. Enable microphone and Accessibility. Each local rebuild may need permission again. In macOS System Settings → Privacy & Security → Accessibility, remove the old PurrType entry if necessary, add the app from ~/Applications, enable it, then quit and reopen PurrType.

Click a text field in Notes, ChatGPT, Chrome or VS Code, keep the field active, hold Control–Option–Space, speak and release. In toggle mode, press the shortcut twice instead. Fast remains the default.

PurrType identifies the field through macOS Accessibility. It can ask Chrome and Electron apps to expose their accessibility controls when necessary. It uses the standard Command-V shortcut when the posting permission is available, otherwise the application's accessibility Paste action when available. It waits for the physical modifiers to be released. Direct text insertion is optional in Settings and can be used as a fallback if event posting is denied. No Return key or send action is issued.

If the field remains active and a paste was sent, PurrType shows a short status instead of forcing a copy bubble. Some apps expose no reliable insertion confirmation. “Sent to field” means PurrType attempted insertion but could not verify it. This includes an Accessibility timeout. PurrType never automatically retries an ambiguous write. If the editor didn't accept it, the menu offers “Show last dictation” for up to 60 seconds. Check the original field before manually pasting. No persistent transcript history. Explicitly clicking a bubble copies the entire text, clicking × dismisses it.

When a field cannot be verified or permission is missing, PurrType shows the bubble with a reason; the last result also appears in the cat menu. Known secure fields and terminal/password apps are excluded. Detected selections and focus, caret or mouse changes cause review. Some custom editors hide the numeric caret or selection. For a verified editable field with no reported selection, normal paste can still be attempted. Do not select text or switch fields during dictation. Accessibility checks and event dispatch are separate operations. Never dictate secrets. Auto-paste temporarily stages the transcript on the system clipboard and attempts to restore prior items. Clipboard managers and Universal Clipboard may observe it. Restoration is best effort. A new copy is never deliberately overwritten. Sensitive, inaccessible or large clipboard items can cause review.

## Island entrance

The listening indicator grows from a nine-point circle to a fifty-point circle and widens to a 250-point pill in about 300 milliseconds. Recording starts before the animation. Reduce motion in PurrType or macOS skips this transition.

## Smart formatting

Text mode is independent of speech recognition.

- Smart (default) trims distinct fillers, selected false starts and common repeated words, then applies explicit list and layout cues.
- Clean removes distinct fillers without changing lists or structure.
- Verbatim returns the speech model's transcription as-is, apart from outer whitespace.

Smart recognizes repeated “then” transitions, including after a sentence introducing the list. A short comma series after a recognized lead-in can also form a list when the speech model omits “then”. For example, “The thing that I want is blue, yellow, green, red” becomes

The thing that I want is

1. Blue
2. Yellow
3. Green
4. Red

Examples

| Say | Result |
| --- | --- |
| First, it's tomato. Then, it's cucumber. Then, it's salad. | Three numbered items with the repeated lead-in removed |
| Do this, then this, then that. | Three numbered steps |
| First, fix login, then add tests, finally run lint. | 1. Fix login / 2. Add tests / 3. Run lint, on separate lines |
| Bullet point React, bullet point TypeScript. | Two Markdown bullets |
| Goal: fix checkout. Constraints: keep Stripe. Output format: a table. | Separate Markdown headings and their contents |
| This is the goal. New paragraph, keep all current routes. | A paragraph break |
| If the server is down, then wait. | Unchanged |

These are intentionally bounded rules. Ordinary sentences remain ordinary sentences. No second AI model, invented tasks, automatic prompt expansion, inferred dates or unknown self-correction rewrites. Smart can misinterpret speech cues, so use Clean or Verbatim for code, exact quotations, filenames and technical dictation where fidelity matters. Markdown is pasted as plain text, and individual editors render it differently. Recognition errors and ambiguity can remain.

## Mac test

- Notes and TextEdit, then the intended browser or chat field, and VS Code. Verify exact text arrives once with no automatic sending. If it doesn't, report the reason in the bubble or menu plus the app's name.
- Copy a test word first. After automatic paste, check clipboard restoration. Copy something new during paste to check that newer content survives.
- Move the caret, select text or switch apps before Stop. Expect review rather than a write. Test a secure field with dummy text only.
- With no typing field, click the bubble body to copy. Repeat and dismiss with ×.
- Check examples in Smart and Verbatim. Test Escape, both shortcut modes, the long scrolling bubble, declined Accessibility and a quiet microphone.
- The 60-second limit still requires review. The 5-second mic test always shows a bubble.

Local development build. Not notarized. Requires Apple silicon, Xcode and Metal. Model and dependency downloads may require internet. This release needs native build and app-by-app testing.

[MLX Audio Swift](https://github.com/Neywa-Labs/mlx-audio-swift/tree/v0.2.2) · [Voxtral weights](https://huggingface.co/mlx-community/Voxtral-Mini-4B-Realtime-2602-4bit) · [Electron Accessibility](https://www.electronjs.org/docs/latest/tutorial/accessibility) · [OpenAI prompt formatting guide](https://developers.openai.com/api/docs/guides/prompt-engineering/)
