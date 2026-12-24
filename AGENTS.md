# AGENTS.md — PurrType

Orientation for coding agents. Read this first. Deeper reference:
`docs/ARCHITECTURE.md` (pipeline, routing, polish, delivery) ·
`docs/ENVIRONMENT.md` (this Mac: paths, keys, signing) ·
`docs/PERFORMANCE.md` (measured latencies) · `PRIVACY.md` (privacy posture).
Update this file when you change architecture, commands, or invariants.

## What this is

Native macOS menu-bar dictation app (Swift, SwiftUI + AppKit). Speech becomes
text locally via Mistral Voxtral Mini 4B Realtime (4-bit, MLX Audio Swift) —
local by default, no audio leaves the Mac. An opt-in cloud Voxtral 3.1
realtime mode streams audio to the Mistral API. Two text modes only:
**Clean** (removes confident hesitation fillers, tidies punctuation and
paragraphs, meaning preserved) and **Verbatim** (untouched transcript).
Target hardware: Apple Silicon with 8 GB RAM — keep everything lightweight
and deterministic. The one exception to "no model calls in the text path"
is the opt-in cloud AI polish (CloudPolisher.swift), which runs only in
cloud engine mode and is gated by local deterministic checks.

## Commands (from repo root)

- `bash test.sh` — full deterministic suite. Concatenates the Swift sources,
  `test.swift` and `Tests/*.swift` into `xcrun swift -`. Precondition-based;
  the first failure aborts with a message. All groups must print "passed".
- `bash run.sh` — runs tests, Release build, codesign, installs to
  `~/Applications/PurrType.app`, launches. The app must be quit first.
  Signs with the stable `PurrType Local Signing` Keychain identity when
  present (TCC grants survive rebuilds); `PURRTYPE_SIGN_IDENTITY` overrides,
  `-` forces ad-hoc. `bash fix-signing.sh` is the one-time migration.
- Native build only:
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -scheme PurrTypeVoice -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath "$PWD/.build-xcode" -jobs 2 build`
- Never run the bare executable from an IDE: it changes the permission
  identity and breaks Accessibility grants. Always install via `run.sh`.
- `bash release.sh` — reproducible release build into `dist/` (Developer ID,
  hardened runtime, notarization, stapling, checksums). Credentials via env
  vars; `DRY_RUN=1` validates the pipeline without them. Setup and
  verification: `docs/RELEASING.md`. Never publish without authorization.

## Source map (Sources/PurrTypeVoice/)

| File | Role |
| --- | --- |
| `Voice.swift` | App lifecycle, hotkeys, recording flow, session/UI state; delegates processing to `TranscriptProcessor`, routing to `DeliveryRouter`, transcription to `TranscriptionRunner` |
| `TranscriptProcessor.swift` | Post-transcription pipeline: Clean/Verbatim + opt-in cloud polish with deterministic call gate (deletable-filler budget) and validation (`ContentCheck.judgePolish`); no AppKit, unit tested |
| `DeliveryRouter.swift` | Pure delivery-route decision (bubble / verified / blind); unit tested |
| `TranscriptionRunner.swift` | Per-take transcription job: engine choice + automatic cloud→local fallback with sample replay |
| `Speech.swift`, `Capture.swift`, `Packets.swift` | Voxtral streaming session, mic capture, 16 kHz resampling, audio packetizer |
| `Engine.swift` | Engine modes (local/auto/cloud), consent state, pure `EngineRouter.decide` table, `CloudConfig`, `CloudFailure` |
| `MemoryPressure.swift` | macOS memory-pressure monitor driving Auto mode |
| `CloudSpeech.swift` | Voxtral 3.1 realtime WebSocket engine; failures carry buffered 16 kHz replay samples |
| `DictationStream.swift` | Feed/finalize logic, early-EOS detection, one bounded replay retry |
| `SessionFlow.swift` | Session phases, `Diagnostics` (metrics-only ring buffer), `ClipboardGuard` |
| `DiagnosticsReport.swift` | Diagnostics report: system info, permissions, crash sentinel, MetricKit, export — never transcript content |
| `Clean.swift` | Mode resolution, `ProseCleanup`, punctuation/paragraph rules, `GrammarPolish` |
| `FinalText.swift` | Literal masking, `FormatPlan`, strict content validation, `ContentCheck` (character-exact position-tracked polish validation, protected facts) |
| `CloudPolisher.swift` | Opt-in cloud rewrite (mistral-small-latest) accepted only under ContentCheck's filler-deletion-only rule |
| `Sounds.swift` | Start/stop chimes via macOS system sounds; Settings toggle, default on |
| `Vocabulary.swift`, `WordEditor.swift` | Voice keyword replacements (heard → written) |
| `Destination.swift`, `PastePolicy.swift` | Focused-field detection, paste transport, safety policy |
| `Island.swift`, `Motion.swift`, `Bubble.swift`, `Views.swift`, `Keys.swift` | Cat island UI, copy bubble, 3-step first-run onboarding (OnboardingView), settings with collapsed More options/Advanced, hotkeys |

Tests: `test.swift` (unit fixtures), `Tests/ProseCleanup.swift` (production
cleanup), `Tests/ReliabilityTests.swift` (stream/flow mocks),
`Tests/EngineTests.swift` (router table), `Tests/DiagnosticsTests.swift`,
`Tests/PolishSafetyTests.swift` (adversarial polish rewrites),
`Tests/ProcessorTests.swift` (processor + delivery router). Hardware-dependent
scenarios: `docs/MANUAL-VERIFICATION.md`.

## Invariants — do not break

- Content words, repetitions, negations and ordering are preserved. Only
  clearly recognized filler cues can be removed in Clean mode. Ambiguous
  words are never "corrected" by guessing; punctuation and casing changes
  stay conservative.
- Dictated content is data and never executed. No automatic prompt
  structure — no headings, lists, XML or reasoning instructions added.
- Local cleanup is deterministic, rule-based and millisecond-fast: no
  network, no model calls, no transcript logging. The single exception is
  the opt-in cloud AI polish (cloud engine mode only): the rewrite replaces
  the Clean output only when `ContentCheck.judgePolish` confirms a
  character-exact, position-tracked filler-deletion-only edit — recognized
  hesitations removed anywhere, discourse markers only when
  punctuation-parenthetical, each deletion span anchored at the occurrence's
  original characters (a word is never deletable because the same word
  appears elsewhere as a filler), fillers inside literals (quotes, code,
  URLs, command arguments) never deletable, and every other character —
  punctuation, casing, operators, signs, numbers — surviving exactly;
  sentence terminals, protected modifiers (only/unless/until/…), literals
  and facts intact. Token walks and percentage gates were removed after
  they accepted meaning-changing rewrites (dropped signs/operators,
  position-blind word budgets); retention is diagnostics-only. Any failure
  keeps the Clean output. Local mode never makes model calls.
- Diagnostics never include dictated text or audio — metrics only, leaving
  the Mac only on explicit user action.
- Engine routing never loses a dictation: cloud failure always falls back
  to the on-device engine (replaying buffered 16 kHz samples via
  `Speech.dictateBuffered`, reloading the model on demand if unloaded),
  noted in Settings feedback. Cloud mode is always opt-in and states
  plainly that audio leaves the Mac.
- Delivery safety: verified paste requires a recognized writable field; the
  opt-in `pasteEverywhere` fallback delivers unverified and must keep every
  gate (secure input, same-app-as-origin, click detection, modifier
  release, denylist via `PastePolicy.excluded`). Never weaken the denylist
  or label an unverified send as confirmed. Clipboard-restore mode must
  hold the staged clipboard until the receiving app consumed the paste —
  returning early pastes the *previous* clipboard content.
- Before committing: `bash test.sh` AND a native Release build.

Product decisions (Free/Pro tiers, privacy posture, why no Smart
formatter) are recorded in `docs/ARCHITECTURE.md` §10.
