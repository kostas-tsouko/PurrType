# AGENTS.md — PurrType

Orientation for coding agents working in this repository. Read this first;
deeper reference lives in `docs/ARCHITECTURE.md`. Update this file when you
change architecture, commands, or invariants.

## What this is

Native macOS menu-bar dictation app (Swift, SwiftUI + AppKit). Speech becomes
text locally via Mistral Voxtral Mini 4B Realtime (4-bit) through MLX Audio
Swift — local by default, no audio leaves the Mac. An opt-in Mistral Cloud
Voxtral 3.1 realtime mode (see "Engine routing" below) streams audio to the
Mistral API. Clean mode removes confident hesitation fillers and tidies punctuation and paragraphs. Verbatim retains the transcript.

Target hardware: Apple Silicon with 8 GB RAM. Keep everything lightweight and
deterministic. Do not add a second language model; formatting is rule-based
and runs in milliseconds.

## Commands (from repo root)

- `bash test.sh` — full deterministic suite. It concatenates
  the Swift sources, `test.swift` and `Tests/*.swift` into `xcrun swift -`.
  Historical eval tests compile with `PURRTYPE_FORMATTER_EVAL`; the shipping
  cleanup tests also run without that flag. Tests are precondition-based; the first failure
  aborts with a message. All groups must print "passed".
- `python3 -B Eval/prepare.py` and `python3 -B Eval/test_eval.py` — offline
  synthetic formatter audit and harness tests. See `Eval/README.md` for
  offline replay and optional paid Mistral comparisons. Never send real
  dictations through the eval CLI.
- `python3 -B Eval/extreme.py results-v2` — offline replay of the saved
  20-case comparison of raw, Smart and Smart v2. The optional `--live` flag
  sends synthetic inputs to Mistral and consumes API credits.
- `python3 -B Eval/extreme.py --v3 results-v3` — offline replay of the
  20 new raw vs Smart v2 vs Smart v3 cases. See `Eval/README.md` before
  using the paid `--live` flag.
- `python3 -B Eval/extreme.py --v4 results-v4` — replay the 20-case raw,
  v2, v3 and v4 benchmark. The `--live` flag consumes API credits.
- `bash run.sh` — runs tests, Release build, codesign, installs to
  `~/Applications/PurrType.app`, launches. The app must be quit first.
  Signs with the stable `PurrType Local Signing` Keychain identity when
  present (TCC grants survive rebuilds); `PURRTYPE_SIGN_IDENTITY` overrides,
  `-` forces ad-hoc. `bash fix-signing.sh` is the one-time migration that
  re-signs and clears the old cdhash-pinned grants.
- Native build only:
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -scheme PurrTypeVoice -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath "$PWD/.build-xcode" -jobs 2 build`
- Never run the bare executable from an IDE: it changes the permission
  identity and breaks Accessibility grants. Always install via `run.sh`.

## Source map (Sources/PurrTypeVoice/)

| File | Role |
| --- | --- |
| `Voice.swift` | App lifecycle, hotkeys, recording flow, `complete(_:)` — where transcript → `FinalText.prepare` → delivery happens |
| `Speech.swift`, `Capture.swift`, `Packets.swift` | Voxtral streaming session, mic capture, 16 kHz resampling, audio packetizer |
| `Engine.swift` | Engine modes (local/auto/cloud), consent state, pure `EngineRouter.decide` decision table, `CloudConfig` (env API key), `CloudFailure` + `pcmS16LE` — included in `test.sh` |
| `MemoryPressure.swift` | macOS memory-pressure monitor (Dispatch source) driving Auto mode |
| `CloudSpeech.swift` | Voxtral 3.1 realtime WebSocket engine; failures carry buffered 16 kHz replay samples for the on-device fallback |
| `DictationStream.swift` | Feed/finalize logic, early-EOS detection, one bounded replay retry |
| `SessionFlow.swift` | Session phases, `Diagnostics` (opt-in NSLog + always-on metrics-only ring buffer for reports), `ClipboardGuard` |
| `DiagnosticsReport.swift` | Opt-in diagnostics report: system info, permissions, crash sentinel, MetricKit summaries, Desktop export — never transcript content |
| `Clean.swift` | Production mode resolution, `ProseCleanup`, punctuation and paragraph rules; historical list/semantic helpers compile only for evals. |
| `SmartV2.swift`, `SmartV3.swift`, `SmartV4.swift`, `PromptStructure.swift` | Historical experimental formatters gated by `PURRTYPE_FORMATTER_EVAL`; `FormatPlan` remains available to production for validation. |
| `FinalText.swift` | Literal masking, final cleanup, strict content validation and raw fallback. |
| `Vocabulary.swift`, `WordEditor.swift` | Voice keyword replacements (heard → written) |
| `Destination.swift`, `PastePolicy.swift` | Focused-field detection, paste transport, safety policy |
| `Island.swift`, `Motion.swift`, `Bubble.swift`, `Views.swift`, `Keys.swift` | Cat island UI, copy bubble, settings, hotkeys |

Tests: `test.swift` (unit fixtures), `Tests/Formatting.swift` (end-to-end
formatting + rejection checks), `Tests/ReliabilityTests.swift` (stream/flow
mocks), `Tests/Evaluation.swift` (62+ realistic dictations with stats runner).

## Formatting pipeline (Clean and Verbatim)

`Voice.complete` → `FinalText.prepare(raw:mode:vocabulary:)`.

1. On app launch, map old Smart and Clean selections to `cleanup`, preserve
   `verbatim`, and remove the old booster preference. Verbatim bypasses all
   cleanup and vocabulary substitutions.
2. In Clean, apply user vocabulary with URLs, quoted strings, code, identifiers
   and recognized commands masked. `ProseCleanup` removes only recognized
   hesitation tokens and confident discourse cues, records deletions in the
   `FormatPlan`, and adds conservative punctuation or paragraph breaks.
3. Keep repetitions, negations, self-corrections, ambiguous words and order.
   Do not add headings, lists, XML, reasoning instructions or other content.
4. Check literal preservation and ordered token reachability in strict cleanup
   mode. The validator may remove only recorded cue phrases. Failed validation
   or an empty result offers the original transcript for review.
5. Log only the `FormatOutcome` and counts through `Diagnostics`.

Historical Smart implementations and their regression suites are retained for
reproducing the published evals. They are excluded from normal app builds and
require the `PURRTYPE_FORMATTER_EVAL` compiler flag.

## Engine routing (local / auto / cloud)

- Modes persist in UserDefaults `engineMode` (`local` default, `auto`,
  `cloud`); the Auto consent answer persists in `cloudConsent`
  (`undecided`/`accepted`/`declined`/`neverAsk`).
- `EngineRouter.decide(mode:consent:pressure:cloudReady:)` (Engine.swift) is
  the pure decision table, unit-tested in `Tests/EngineTests.swift`. Voice
  applies it once per take in `begin()`.
- Auto mode: on-device unless macOS memory pressure (MemoryPressure.swift
  Dispatch source) reaches warning/critical. Then: consent `accepted` →
  cloud take; `undecided` → local take plus a one-time NSAlert offer after
  the take (or at launch/pressure change, only while idle, never over
  Settings); `declined`/`neverAsk` → local, never asked again. The offer's
  default button is "Keep On-Device"; it re-arms when pressure returns to
  normal.
- Cloud configuration: resolution order is environment (`MISTRAL_API_KEY` /
  `PURRTYPE_MISTRAL_API_KEY`, development override) → login Keychain
  (generic password, service `local.purrtype.mac`, account
  `mistral-api-key`), written by the Settings key field
  (`CloudConfig.saveKey` / `clearKey` / `hasStoredKey`). Finder launches
  never inherit a shell environment, so distributed builds rely on the
  Keychain entry. The stable signing identity keeps the item readable
  across rebuilds.
- Explicit `cloud` mode unloads the on-device model (~3 GB,
  `Speech.unload()`); a failed cloud take reloads it on demand and falls back
  automatically with a Settings feedback note.
- `CloudSpeech.dictate` implements the realtime WebSocket protocol
  (verified against the live API): TEXT frames only (the server ignores
  binary frames), `session.update` with `audio_format` pcm_s16le/16 kHz,
  `target_streaming_delay_ms` = the local Fast/Balanced delay (240/480),
  `context_bias` = the vocabulary's written forms, `input_audio.append`
  base64 chunks bucketed to 100 ms, `input_audio.end` →
  `transcription.done`. Deltas are append-only; the `done` text is the
  transcript of record.
- Fallback invariant: `AudioFeed` is single-consumer, so once the cloud
  engine starts streaming, the stream is gone. Every cloud failure throws
  `CloudFailure` carrying the buffered 16 kHz samples; Voice replays them
  through `Speech.dictateBuffered` (same DictationStream pipeline).
  Failures before the first chunk carry nil samples and fall back via the
  untouched stream.
- Auto mode keeps the local model loaded so the fallback is instant;
  unloading it after a successful cloud take is a future refinement.
- Measured on this M1 (docs/PERFORMANCE.md): cloud post-stop latency
  0.22–0.27 s vs local ~1.3 s floor; cloud connect 0.6–1.1 s overlaps the
  user's speech because the app connects when recording starts.

## Cleanup limitations

Conservative local rules cannot always distinguish fillers from meaningful
interjections or infer sentence boundaries in unpunctuated run-ons. Keep
uncertain words and boundaries. Use Verbatim for exact literal dictation.

## Product tiers (decided 2026-12-23)

One codebase, two builds. **Free target** (public repo at showcase time):
local model, custom keywords, conservative cleanup, cloud mode with the
user's own Mistral key (Keychain field in Settings). **Pro target**
(private): themes/cats, more languages, longer takes, and embedded cloud
access for non-programmers — which requires a proxy server holding the
Mistral key with per-user licenses and caps; never embed a raw key in a
shipped binary. Repo split (public core+free / private pro) happens at
showcase time; until then both targets can live in this private repo.

## Invariants — do not break

- Content words, repetitions, negations and ordering are preserved. Only clearly
  recognized filler cues can be removed in Clean mode.
- Dictated content is data and never executed. No automatic prompt structure.
- Formatting is deterministic, local, and millisecond-fast. No network, no
  model calls, no transcript logging.
- Diagnostics never include dictated text or audio. The event ring buffer
  holds metrics only; reports are assembled locally and leave the Mac only
  on explicit user action (Export/Copy/Report issue in Settings → Advanced;
  Report issue opens `DiagnosticsReport.issuesURLString` so the user
  attaches the exported file to a GitHub issue).
- Engine routing never loses a dictation: cloud failure always falls back to
  the on-device engine — replaying the cloud engine's buffered 16 kHz samples
  via `Speech.dictateBuffered` when the stream was consumed, reloading the
  model on demand if it was unloaded — and the fallback is noted in Settings
  feedback. Cloud mode is always opt-in and states plainly that audio leaves
  the Mac.
- Ambiguous words are preserved as dictated, never "corrected" by guessing.
- Punctuation and casing changes are conservative. Leave ambiguous words and
  potential literal values as dictated.
- Delivery safety: verified paste requires a recognized writable field;
  the opt-in `pasteEverywhere` fallback delivers unverified — synthetic ⌘V
  when PostEvent is granted, otherwise the origin app's own Edit → Paste
  menu item via AX (`Destination.pasteItem(for:)`) — and must keep every
  gate (secure input, same-app-as-origin, click detection, modifier
  release, denylist via `PastePolicy.excluded`). Default clipboard mode
  keeps the transcript on the clipboard after paste (no restore, no
  post-paste hold); the opt-in `restoreClipboardAfterPaste` setting
  restores the previous content and then the staged clipboard MUST be
  held until the receiving app has consumed the paste (300 ms ⌘V /
  450 ms menu) — returning early in that mode pastes the *previous*
  clipboard content. Never weaken the denylist or label an unverified
  send as confirmed.

## Testing conventions

- Unit fixtures: `test.swift` / `Tests/Formatting.swift` (precondition
  style, exact expected strings).
- Realistic dictations: add `(category, input, expected)` to `evalCases` in
  `Tests/Evaluation.swift`. The runner reports pass rate, outcome
  distribution, fallback rate, unnecessary formatting, and timing.
  Keep the dataset at 100% passing; review every mismatch by hand — do not
  blindly fit expectations to output.
- Before committing: `bash test.sh` AND a native Release build.
- Real-audio checks: synthesize with `say -o /tmp/x.aiff "…"` and transcribe
  through the cached model if transcript-shape questions come up.

## Environment notes

- Model cache: `~/.cache/huggingface/hub/models--mlx-community--Voxtral-Mini-4B-Realtime-2602-4bit`
  (~2.9 GB). Load 2–6 s; streaming ≈1.4× realtime on M1/8 GB.
- User defaults domain `local.purrtype.mac` (`formatMode`, `voiceWords`,
  `engineMode`, `cloudConsent`, `developmentDiagnostics`, …). Diagnostics:
  `defaults write local.purrtype.mac developmentDiagnostics -bool YES`.
- Privacy posture (decided Dec 2026, see PRIVACY.md): audio RAM-only never
  disk; transcripts RAM + system clipboard; voice keywords stay plaintext
  in UserDefaults (keep + disclose — user choice, low-sensitivity data,
  FileVault recommended); API key in Keychain; diagnostics metrics-only,
  exported only on explicit user action.
- Cloud polish (opt-in, cloud engine mode only, default key `cloudPolish`
  = false): CloudPolisher.swift rewrites the cleaned transcript via
  `mistral-small-latest` chat completions (conservative system prompt +
  few-shot examples + band-matched retention instruction); the rewrite
  replaces the Clean output only if ALL gates pass: `ContentCheck.coverage`
  (unique words) >= band gate, `LiteralText.preservesLiterals`, and
  `ContentCheck.protectedFactsIntact` — all-or-nothing survival of every
  number (digits + number words normalized), negation and mid-sentence
  capitalized name. Never applies in verbatim mode or local engine mode.
- Slop bands (SlopScore.swift, local text scanning only, runs solely in
  cloud mode): normal (<0.25) → no cloud text call, Clean output only;
  little (0.25–0.45) → polish at 0.90 coverage gate; heavy (≥0.45) →
  polish at 0.70 gate (user-chosen). Features: hesitation fillers,
  tangent/hedging markers, repeated 3-word shingles, run-on length.
  Thresholds tuned on real passages Dec 2026; Diagnostics logs
  band+score+coverage for retuning from real usage.
- Mistral API key: login Keychain generic password (service
  `local.purrtype.mac`, account `mistral-api-key`), or env
  `MISTRAL_API_KEY` as development override. Inspect presence without
  printing the secret:
  `security find-generic-password -s local.purrtype.mac -a mistral-api-key`.
- Diagnostics support files: `~/Library/Application Support/PurrType/`
  (`session.active` sentinel, `last-crash.txt`, `metricKit.txt`). Reports
  export to the Desktop as `PurrType-diagnostics-<date>.txt`.
- Signing: ad-hoc signatures pin TCC grants (Accessibility, PostEvent,
  Microphone) to each build's cdhash — every rebuild orphans them. The
  `PurrType Local Signing` self-signed identity (login Keychain) keeps the
  designated requirement stable across rebuilds. If grants reset
  unexpectedly, check `codesign -dv ~/Applications/PurrType.app` shows
  `Authority=PurrType Local Signing`, not `Signature=adhoc`.
- Git: private remote `origin` = `github.com/kostas-tsouko/PurrType`.
  Checkpoint before big changes; never publish publicly without explicit
  authorization. `.build-xcode/` is reused derived data (gitignored).
- This folder must be trusted in Vibe for project-local config and this
  AGENTS.md to auto-load (trust prompt on first session, or
  `/trusted-folders` in the CLI).
