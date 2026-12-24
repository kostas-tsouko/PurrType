# PurrType Privacy

PurrType is a local-first dictation app. This document states exactly what
data exists, where it lives, and when it leaves your Mac. Last updated:
December 2026.

## Audio

- Microphone audio is processed **in memory only** and is **never written to
  disk** — no recordings, no temp files, no cache.
- In the default **On this Mac** engine mode, audio is transcribed on-device
  by Voxtral and never leaves your Mac. No network calls are made.

## Transcripts

- Dictated text lives **in memory** while the app runs.
- To paste into other apps, the text is placed on the **system clipboard**
  (`NSPasteboard.general`), like any copy-paste. If you use Apple's
  Universal Clipboard / Handoff, clipboard content may sync to your other
  signed-in Apple devices — that is macOS behavior, not PurrType.
- The "copy original" recovery action and the diagnostics "Copy" button also
  use the system clipboard, only when you click them.
- Transcripts are **never logged, never written to disk, never included in
  diagnostics**, and never sent anywhere in local mode.

## Cloud mode (opt-in)

- If you select **Cloud** (or approve a one-time cloud offer in Auto mode),
  audio streams to Mistral's API (`api.mistral.ai`, Voxtral realtime
  transcription) over an encrypted WebSocket. **Audio leaves your Mac** in
  this mode; Mistral's own privacy policy applies to that processing.
- Your API key is stored in the **macOS Keychain** (service `local.purrtype.mac`,
  account `mistral-api-key`), never in the app binary or in plain files.
  A `MISTRAL_API_KEY` environment variable can override it for development.
- If you enable **AI polish** (cloud mode only, off by default), the cleaned
  transcript is additionally sent to a Mistral text model
  (`mistral-small-latest`) to be rewritten shorter — but only when the
  cleaned transcript still contains recognized filler words that can be
  safely removed; clean dictations never reach the text model. The rewrite replaces the
  Clean output only if local checks confirm — character by character, at each
  filler's original position — that it deleted nothing but recognized
  filler occurrences: hesitation sounds ("um", "uh", "ähm"…) may be removed
  anywhere they appear standalone; discourse markers ("okay", "so", "well",
  "honestly", "like", "you know", "I mean"…) only when set off by punctuation,
  and never inside quotes, code or command arguments. Every other character —
  words, punctuation, casing, operators, signs, numbers — must survive exactly,
  sentence-ending punctuation must match, and protected words ("only", "unless",
  "until", "except", "before", "after", "if", "when", "must", "should",
  "may", "never"…), numbers, negations, names, code, URLs and quoted text
  must all be intact. Any check failure — or any polish error or timeout —
  keeps the normal Clean output. These checks are strictly conservative:
  they reject any rewrite whose safety cannot be established, but they
  cannot guarantee meaning preservation in every case. Review important
  dictations before sending.
- Local mode remains fully offline and private; cloud is always your choice.

## Voice keywords

- Word replacements you teach PurrType are stored as **plaintext JSON in
  macOS UserDefaults** (`~/Library/Preferences/local.purrtype.mac.plist`).
- They are readable by anything running as your user account and are
  protected at rest by your login password / FileVault. We recommend keeping
  FileVault enabled.
- This was a deliberate choice: keywords are low-sensitivity word pairs, and
  plaintext keeps the app simple and your data easy to inspect and back up.

## Diagnostics (metrics only, opt-in export)

- A small in-memory ring buffer records **technical metrics only** — timings,
  engine choices, permission states, event counts. **No audio and no
  transcript content is ever recorded.**
- Nothing leaves your Mac automatically. There is no telemetry, no analytics,
  no crash reporting service.
- Only when you explicitly click **Export** or **Copy** in Settings ›
  Advanced does PurrType write a report file
  (`PurrType-diagnostics-<date>.txt`) to
  `~/Library/Application Support/PurrType/` — you then choose where it goes
  (e.g. a GitHub issue you file yourself).
- The same folder holds crash-debugging files (`session.active` sentinel,
  `last-crash.txt`, `metricKit.txt`) — system information and metrics only,
  never dictation content. You can delete the folder at any time.

## Summary

| Data | Where it lives | Leaves your Mac? |
|---|---|---|
| Audio | RAM only | Only in opt-in cloud mode |
| Transcripts | RAM + system clipboard | Only if you paste/send them yourself |
| Voice keywords | Preferences plist (plaintext) | No |
| API key | macOS Keychain | No (used to call Mistral in cloud mode) |
| Diagnostics | RAM; files only on your explicit export | Only when you share them |

Questions or reports: open an issue on the project's GitHub repository.
