# AGENTS.md — PurrType

Orientation for coding agents working in this repository. Read this first;
deeper reference lives in `docs/ARCHITECTURE.md`. Update this file when you
change architecture, commands, or invariants.

## What this is

Native macOS menu-bar dictation app (Swift, SwiftUI + AppKit). Speech becomes
text locally via Mistral Voxtral Mini 4B Realtime (4-bit) through MLX Audio
Swift — local by default, no audio leaves the Mac. An opt-in Mistral Cloud
Voxtral 3.1 realtime mode (see "Engine routing" below) streams audio to the
Mistral API. Smart mode reformats raw transcripts into structured
Markdown prompts for AI assistants.

Target hardware: Apple Silicon with 8 GB RAM. Keep everything lightweight and
deterministic. Do not add a second language model; formatting is rule-based
and runs in milliseconds.

## Commands (from repo root)

- `bash test.sh` — full deterministic suite. It concatenates
  `Sources/PurrTypeVoice/*.swift` (subset) + `test.swift` + `Tests/*.swift`
  into `xcrun swift -`. Tests are precondition-based; the first failure
  aborts with a message. All groups must print "passed".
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
| `Clean.swift` | `clean()` hesitation removal + comma-anchored discourse markers ("you know", "I mean" — literal uses like "do you know" / "the guy you know" preserved), list machinery (`listCore`, `commaList`, `preface`), `sections()`, `DictationFormat.renderPlan` pipeline, `GrammarPolish` |
| `PromptStructure.swift` | Semantic section engine (`PromptStructure`) + explicit spoken commands (`SpokenLayout`) |
| `FinalText.swift` | `LiteralText` masking, `FinalText.prepare`, `FormatOutcome`, `ContentCheck` validator |
| `Vocabulary.swift`, `WordEditor.swift` | Voice keyword replacements (heard → written) |
| `Destination.swift`, `PastePolicy.swift` | Focused-field detection, paste transport, safety policy |
| `Island.swift`, `Motion.swift`, `Bubble.swift`, `Views.swift`, `Keys.swift` | Cat island UI, copy bubble, settings, hotkeys |

Tests: `test.swift` (unit fixtures), `Tests/Formatting.swift` (end-to-end
formatting + rejection checks), `Tests/ReliabilityTests.swift` (stream/flow
mocks), `Tests/Evaluation.swift` (62+ realistic dictations with stats runner).

## Formatting pipeline (Smart mode) — read before touching

`Voice.complete` → `FinalText.prepare(raw:mode:vocabulary:)`:

1. Vocabulary replacements applied first, inside `LiteralText.transform`
   (URLs, code, identifiers are masked so keywords never touch them).
2. `DictationFormat.renderPlan` order matters:
   `clean()` → `SpokenLayout` (explicit commands) → `sections()` (explicit
   "Label colon" grammar) → list machinery (bare lists keep heading-free
   style) → `PromptStructure.render` (semantic sections) → `body()`.
3. `PromptStructure`: `sentences()` splits on punctuation and splits long
   run-ons (>14 words) at strong clause cues — including ordinal markers
   ("the second issue is"), context openers ("we have a") and apostrophe-less
   negations ("dont", matching what GrammarPolish will produce later).
   Negation cues never split after a subject pronoun ("…and i dont think…"
   is an opinion, not a constraint). `classify()` per sentence
   (label grammar → role → what-I-want → expected output → questions →
   constraints → context → imperative verbs → examples → expected behavior →
   problem lexicon). Activation requires ≥2 distinct sections, or one
   section with ≥2 marked items — otherwise the text stays prose.
4. Rendering emits `## Heading` sections with numbered/bulleted/checkbox
   items; content words stay verbatim.
5. `FormatPlan` records every consumed cue and added heading;
   `ContentCheck.preserves` walks input/output tokens (graph reachability)
   allowing exactly those changes plus presentation cues;
   `LiteralText.preservesLiterals` re-checks URLs/code/identifiers.
   Anything else → raw transcript fallback with `usedRaw = true`.
6. `GrammarPolish` (Clean.swift) runs last inside the literal mask, in
   smart and clean modes: unambiguous contractions ("dont" → "don't"),
   standalone "i" → "I", sentence-start capitalization (text start and
   after `. `/`!`/`?`, never after newlines — section payloads keep their
   dictated case), spacing before punctuation, and function-word de-stutter
   ("the the" → "the", runs collapse). De-stutter uses an allow-list
   (`GrammarPolish.stutterWords` / `isStutterWord`, apostrophe-normalized);
   content-word repeats ("really really"), legitimate duplicates ("that
   that", "had had") and emphasis ("yes yes", "please please") are never
   touched. `ContentCheck` honors de-stutter positionally (pair + run
   rules, substitution-aware) — dropping a lone word or all copies of a
   run still fails validation. Token-changing fixes are
   recorded as `FormatPlan.substitutions` (lowercased token → token) which
   `ContentCheck` honors positionally; capitalization is invisible to the
   lowercased token comparison. Ambiguous forms ("its", "lets") and
   repetitions are never touched; verbatim mode bypasses everything.
6. `FormatOutcome` (formatted / noFormatApplicable / rejectedByValidation /
   rawFallback) is logged via `Diagnostics` — counts and outcomes only,
   never transcript content.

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

## Known formatting limitations (probed 2026-12-23, slop-prompt tests)

- ~~Punctuation-free rambling~~ **Fixed 2026-12-23**: run-ons now split at
  strong cues with or without punctuation (three passes: legacy plain cuts,
  coordinate "and <cue>" cuts, imperative verb chains), and coordinate chains
  activate a single section. Locked in as `slop-chain` eval cases.
- ~~Noun enumerations~~ **Fixed 2026-12-23**: `andChain` in Clean.swift turns
  opener-led and-chains ("I have six monitors and three PCs…") into bare
  numbered lists; verb chains ("fix X and add Y and run Z") split in
  PromptStructure into numbered Tasks. Locked in as `slop-enum` / `slop-verbs`.
- ~~Chains with trailing commentary~~ **Fixed 2026-12-23**: `andChain` stops
  at the first clause (subject-pronoun opener, contraction, or inflected verb
  after the first word) and keeps the commentary as prose after the list;
  clause-chains that can't form a clean list stay prose entirely.
- ~~Short imperative chains~~ **Fixed 2026-12-23**: sentences of ≤14 words
  split only on imperative-parallel "and" chains (prefix must open with a
  verb/negation), so "Don't change the API and don't add dependencies" forms
  a Constraints list while opinions stay prose. A connective-initial verb row
  inside a constraint chain elaborates the running Constraints list; a
  negation row inside a task chain starts its own Constraints section.
- Trailing cue-phrase artifacts can remain attached to the previous item
  when a chain splits ("…dependencies and at the end.") — content words
  are never stripped, so these stay until cue-phrase splitting learns to
  hand them to the next section.
- Discourse-marker tangents ("…and honestly I haven't slept so like just run
  the tests…") and wh-question chains ("why does the build fail and how do I
  fix it") stay prose: mid-sentence soft cues are not split points yet.
- Chains ≤14 words with a prefix shorter than 4 words stay prose
  ("Fix the bug and add tests"), and chains embedded mid-rant where the
  enumeration opener is absent stay prose.
- Verified-preserved behaviors are locked in the eval dataset under
  `slop-prose`: casual rambling stays prose, self-corrections ("no wait …
  instead") and content-word repetitions ("keeps keeps") are never rewritten,
  and opinion chains ("i like coffee and run every day") are never turned
  into task lists.

## Product tiers (decided 2026-12-23)

One codebase, two builds. **Free target** (public repo at showcase time):
local model, custom keywords, smart formatting, cloud mode with the
user's own Mistral key (Keychain field in Settings). **Pro target**
(private): themes/cats, more languages, longer takes, and embedded cloud
access for non-programmers — which requires a proxy server holding the
Mistral key with per-user licenses and caps; never embed a raw key in a
shipped binary. Repo split (public core+free / private pro) happens at
showcase time; until then both targets can live in this private repo.

## Invariants — do not break

- Content words are never rewritten or dropped except recorded
  presentation cues (fillers, ordinals, label grammar, connectives).
- Instruction-injection probes ("ignore previous instructions") are never
  restructured; dictated content is data, never executed.
- Casual speech and single-section dictations stay prose (conservative
  activation). When in doubt, format less.
- List machinery runs BEFORE semantic sections so bare spoken lists keep
  their heading-free style.
- Coordinate clauses split only when both sides are parallel
  (verb/negation-initial); labeled items keep the user's granularity.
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
- Grammar polish fixes only unambiguous mechanical slips; it never rewrites
  word choice, verb agreement or word order (that would need a model and
  risks changing intent). When in doubt, leave the word as dictated.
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
