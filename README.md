<div align="center">
  <img src="docs/images/logo.png" alt="PurrType pixel cat" width="130"/>
  <h1>PurrType</h1>
  <p><strong>Private, local-first voice dictation for Mac.</strong><br/>
  Speak naturally — PurrType transcribes <strong>on your Mac</strong> with Mistral Voxtral,<br/>
  cleans the text, and pastes it into any app. A purple pixel cat confirms it's listening.</p>
</div>

![PurrType's recording island on a Mac desktop](docs/images/island.png)

| 1. Speak | 2. Clean | 3. Paste |
| --- | --- | --- |
| Press the hotkey and talk naturally — fillers and all | Hesitation fillers removed, punctuation and paragraphs tidied — your wording untouched | Text lands in whatever field you clicked; terminals and password fields are always refused |

### Watch PurrType in action

[![PurrType dictating a debugging prompt into Apple Notes](docs/images/purrtype-preview.gif)](docs/images/purrtype-demo.mp4)

[Watch the full 20-second demo with sound](docs/images/purrtype-demo.mp4)

This recording shows Cloud 3.1 in Apple Notes. The dictation is sped up to match the added Mac voiceover. The paste plays at normal speed.

## What it does

- **On-device transcription** — Voxtral Mini 4B Realtime (4-bit) via MLX Audio Swift. Audio never leaves your Mac. No account, no subscription, works offline.
- **Clean mode** — removes hesitation fillers (um, uh, ähm…), tidies punctuation and paragraphs, and keeps your wording, repetitions, negations and self-corrections exactly as dictated.
- **Verbatim mode** — every word exactly as transcribed.
- **Auto-paste everywhere** — text lands in whatever field you clicked (Accessibility, with a ⌘V fallback). Terminals and password fields are always refused.
- **Voice keywords** — teach it your words once ("purr type" → "PurrType"); replacements apply everywhere.
- **Optional cloud mode** — Voxtral 3.1 realtime for memory-restricted Macs, using your own Mistral API key (stored in the Keychain). Includes an opt-in **AI polish** for sloppy dictations — kept only if local checks confirm, character by character, that the rewrite deleted nothing but recognized filler occurrences at their original positions (hesitations like "um" anywhere; discourse markers like "honestly" only when set off by punctuation, never inside quotes or code), with every other character — words, punctuation, casing, operators, signs, numbers — surviving exactly. Anything else — rewording, reordering, dropped words like "only" or "unless", changed numbers, signs or names, dropped commas — falls back to the normal Clean output. The checks are strictly conservative but cannot guarantee meaning preservation in every case — review important dictations. Normal dictations never touch the cloud text model at all.
- **Diagnostics** — metrics-only, exported only by you; crash capture; Report-issue button.

## Example

You say:

> "Um, I need you to fix the login page. The first issue is that, uh, the button does not work. The second issue is that the validation message is missing. Make sure you don't change the backend, and don't add any new dependencies."

You get:

> "I need you to fix the login page. The first issue is that the button does not work. The second issue is that the validation message is missing. Make sure you don't change the backend, and don't add any new dependencies."

## Privacy

Audio is processed in memory and never written to disk. Transcripts live in RAM and the system clipboard. No telemetry, no analytics, no automatic network calls in local mode. Cloud mode is always opt-in. Full details and the data table: [`PRIVACY.md`](PRIVACY.md).

## Requirements

Apple silicon Mac (developed and tested on a MacBook Air M1 with 8 GB RAM), macOS 14+. Microphone permission for dictation; Accessibility permission for auto-paste.

## Install

This is a development build — locally signed and unnotarized, so macOS Gatekeeper will warn on first open. Build from source with `bash run.sh` (requires Xcode), or use the distributed build when available. Build/test details: [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md).

## Development

Read [`AGENTS.md`](AGENTS.md) first — it maps the source tree, commands and invariants for coding agents. `bash test.sh` runs the deterministic test suite; `bash run.sh` builds, signs and installs the app. Deep reference: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## License

[BSL 1.1](LICENSE) — personal and non-commercial use is granted; commercial use requires a separate license. See [`LICENSE`](LICENSE) for the full text.
