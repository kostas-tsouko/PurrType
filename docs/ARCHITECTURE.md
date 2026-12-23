# PurrType architecture reference

Deeper companion to `AGENTS.md`. Read `AGENTS.md` first.

## 1. Audio → transcript

```
Microphone (Capture.swift)
  → Mono16k resampler (Capture.swift, Core Audio converter)
  → Packets (240 ms chunks, Packets.swift)
  → DictationStream.append / feed (DictationStream.swift)
  → VoxtralRealtimeStreamSession.step (Speech.swift, MLXAudioSTT)
```

- `Speech` is the only actor touching the model. `Voice` owns the mic and UI.
- `DictationStream` retains the resampled take in memory (≤4 min ≈ 15 MB),
  verifies captured frame counts, detects early EOS / suspiciously short
  token streams, and performs one bounded replay: the take is re-decoded in
  ≤12 s strides cut near quiet 20 ms windows. Retried or incomplete results
  are never auto-pasted; they surface a review bubble.
- Statuses: `.final`, `.replayed`, `.incomplete` (`Transcription.Status`).
- Fast mode = 240 ms transcription delay; Balanced = 480 ms. "Batch queued
  audio after Stop" drains backlogged audio in ≤960 ms batches.

## 2. Transcript → final text

`Voice.complete(_:)` reads `formatMode` (Clean by default) and calls
`FinalText.prepare(raw:mode:vocabulary:)`. All previous Smart and Clean
preferences resolve to `cleanup`; Verbatim continues to bypass cleanup.

- `LiteralText.transform` masks protected spans (URLs, emails, backtick code,
  quoted strings, identifiers and recognized commands). User-configured
  vocabulary replacements run before cleanup and outside those spans.
- `ProseCleanup.render` removes confidently identified hesitation tokens and
  punctuation-anchored discourse fillers. Each removal is recorded in its
  `FormatPlan`. It applies conservative punctuation, capitalization and
  paragraph breaks at clear restarts or existing sentence boundaries.
- `ContentCheck.preserves(..., cleanup: true)` checks ordered tokens, allowing
  only recorded cue removals. `LiteralText.preservesLiterals` verifies exact
  protected spans in order. Failed validation or an empty result offers the
  original transcript for review.
- `FormatOutcome` distinguishes formatted, no format applicable, rejected by
  validation and raw fallback. Diagnostics log counts and outcomes only.

The earlier Markdown/XML formatters remain available only in the historical
`PURRTYPE_FORMATTER_EVAL` builds used by the eval harness. The app builds omit
those engines and expose only Clean and Verbatim.

## 3. Delivery

- `Destination.focused()` inspects the focused element via Accessibility;
  `PastePolicy` decides whether a role is a writable target (text areas
  yes; web areas/groups only in specific opt-in cases; buttons/secure
  fields never).
- Transport: native typing, ⌘V, or menu Paste (ChatGPT desktop routes).
  Clipboard is staged and restored best-effort; `ClipboardGuard` verifies
  read-back before claiming success.
- No recognized target → copy bubble; the user clicks to copy. Unverified
  sends are labeled as such in the menu line.
- Opt-in `pasteEverywhere` (`UserDefaults` key `pasteEverywhere`, Settings
  toggle): when `Destination.focused()` returns nil, `Voice.complete` calls
  `Destination.blindPaste(text, originPID:)` — stages the clipboard via
  `ClipboardBackup`, waits for shortcut modifiers to release, re-checks
  frontmost PID == originPID, click count unchanged, secure input off, and
  `PastePolicy.blindPasteAllowed` (opt-in, not self, not denylisted via
  `PastePolicy.excluded`), then posts ⌘V at `.cghidEventTap` and returns
  `.sent` (always labeled unverified, route "⌘V unverified"). Focus loss,
  review mode, interrupted/limited/incomplete/replayed/raw-fallback takes
  never reach the fallback. The denylist is shared with verified focus so
  the two cannot drift (a unit test once caught Microsoft RDC missing).
- Focus loss, space switch, sleep, or Escape during a take cancels
  delivery; a new take invalidates older jobs via `SessionFlow` tokens.

## 4. Testing map

- `test.sh` concatenation order: `Clean, FinalText, PromptStructure,
  Packets, DictationStream, SessionFlow, Capture, Motion, Vocabulary,
  PastePolicy` + `test.swift` + `Tests/*.swift` (alphabetical:
  Evaluation, Formatting, ReliabilityTests). Top-level code runs in that
  order; keep new test files free of name collisions with earlier files.
- `Tests/Evaluation.swift` — `evalCases` array of
  `(category, input, expected)`; runner prints pass/fail per case,
  outcome distribution, fallback rate, unnecessary-formatting count,
  avg/max format time, and a long-prompt timing check. Add cases for every
  behavior change; keep 100% passing and review mismatches manually.
- `Tests/ReliabilityTests.swift` — `MockStream` substitutes the MLX
  session to test packetizing, early EOS, replay, cancellation, session
  ordering, clipboard guard without audio hardware.
- `Tests/EngineTests.swift` — the `EngineRouter.decide` decision table
  (modes × consent × pressure × cloud readiness), pure logic, runs in both
  test.sh branches.
- Real-model checks: `say -o /tmp/x.aiff "text"` then transcribe via a
  temporary probe target (see git history `c885853` era notes) — remove
  the probe target and restore `Package.swift` afterwards.

## 5. Performance budget (M1, 8 GB)

- Model: ~2.9 GB weights, load 2–6 s, streaming ≈1.4× realtime.
- Formatting: avg ~2 ms, max ~8 ms per dictation; 1600-char prompt ~36 ms.
  One-time regex compilation is paid by a warm-up call in `Voice.load()`.
- Validator is capped at 4M state pairs; typical walks stay near the
  diagonal (thousands of states).
- Do not add model calls to the formatting path; do not log transcripts.

## 6. Transcription engine routing (skeleton)

- Modes: `local` (default), `auto`, `cloud` — UserDefaults `engineMode`;
  Auto consent answer in `cloudConsent`
  (`undecided`/`accepted`/`declined`/`neverAsk`).
- `EngineRouter.decide(mode:consent:pressure:cloudReady:)` (Engine.swift)
  is the pure, unit-tested decision table; `Voice.begin()` applies it once
  per take and stores the choice for the job.
- Auto mode reads macOS memory pressure via `MemoryPressureMonitor`
  (Dispatch source, main actor). At warning/critical: consent `accepted` →
  cloud take; `undecided` → local take + one-time NSAlert offer (only while
  idle, never over Settings, default button "Keep On-Device"); declined or
  neverAsk → local, never asked again. The offer re-arms when pressure
  returns to normal.
- Cloud config (`CloudConfig`): environment `MISTRAL_API_KEY` /
  `PURRTYPE_MISTRAL_API_KEY` (development override) → login Keychain
  generic password (service `local.purrtype.mac`, account
  `mistral-api-key`), written by the Settings key field
  (`saveKey`/`clearKey`/`hasStoredKey`). Finder launches never inherit
  shell env, so distributed builds use the Keychain entry.
- Explicit `cloud` mode unloads the on-device model (`Speech.unload()`, ~3 GB
  freed); a failed cloud take reloads on demand and falls back automatically
  with a Settings feedback note. Auto mode keeps the model loaded until the
  real cloud engine lands (the stub always fails, so unloading would force a
  reload per take).
- `CloudSpeech.dictate` implements the realtime WebSocket protocol (verified
  against the live API, December 2026): TEXT frames only — the server ignores
  binary frames; `session.update` carries `audio_format` pcm_s16le at 16 kHz,
  `target_streaming_delay_ms` = the local delay (240/480) and `context_bias`
  = vocabulary written forms; audio goes out as `input_audio.append` base64
  pcm_s16le in 100 ms buckets; `input_audio.end` yields `transcription.done`
  whose `text` is the transcript of record (deltas are append-only).
- Fallback: `AudioFeed` is single-consumer, so every cloud failure throws
  `CloudFailure` with the buffered 16 kHz samples; Voice replays them through
  `Speech.dictateBuffered` (same `DictationStream` pipeline). Failures before
  the first chunk carry nil and fall back via the untouched stream.
- Measured (docs/PERFORMANCE.md): cloud post-stop 0.22–0.27 s on 4.5–26 s
  clips vs local ~1.3 s floor; connect 0.6–1.1 s overlaps the user's speech.

## 7. Diagnostics & crash reporting

- `Diagnostics.event` always records a bounded (100) in-memory ring of
  metric-only lines; NSLog output stays opt-in (`developmentDiagnostics`).
- Crash capture: `session.active` sentinel (present while running; its
  existence at launch means the previous session ended unexpectedly),
  `NSUncaughtExceptionHandler` → `last-crash.txt`, and MetricKit
  (`MXMetricManagerSubscriber`) → `metricKit.txt` summaries (macOS payload
  members: crash / hang / cpuException / diskWriteException diagnostics).
- `DiagnosticsReport` assembles version, macOS, machine model, RAM,
  permission states, engine state, timing stats and the ring into a report;
  Export writes it to the Desktop, Copy puts it on the clipboard. Explicit
  user action only; never transcript content or audio.
