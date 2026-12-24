# PurrType architecture reference

Deeper companion to `AGENTS.md`. Read `AGENTS.md` first.
Machine-specific notes (paths, keys, signing) live in `docs/ENVIRONMENT.md`.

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

`TranscriptProcessor.process` (called from `Voice.complete`) reads
`formatMode` (Clean by default) and calls
`FinalText.prepare(raw:mode:vocabulary:)`, then applies the opt-in cloud
polish gate (§8). All previous Smart and Clean preferences resolve to
`cleanup`; Verbatim continues to bypass cleanup.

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

The earlier Markdown/XML formatters were purged in the Dec 2026 dead-code
cleanup (recoverable from git history). The app exposes only Clean and
Verbatim.

Limitations: conservative local rules cannot always distinguish fillers
from meaningful interjections or infer sentence boundaries in unpunctuated
run-ons. Keep uncertain words and boundaries as dictated; Verbatim is the
exact-literal option.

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

- `test.sh` concatenation order: `Clean, FinalText, CloudPolisher,
  TranscriptProcessor, DeliveryRouter, Packets, DictationStream, SessionFlow,
  Capture, Motion, Vocabulary, PastePolicy, Engine` + `test.swift` +
  `Tests/*.swift` (alphabetical: DiagnosticsTests, EngineTests,
  PolishSafetyTests, ProcessorTests, ProseCleanup, ReliabilityTests), then a
  second pass of `Clean, FinalText, Vocabulary` + `Tests/ProseCleanup.swift`.
  `TranscriptionRunner.swift` is deliberately excluded (it references the
  MLX-backed actors); its fallback path is covered by
  `docs/MANUAL-VERIFICATION.md`. Top-level code runs in that order; keep new
  test files free of name collisions with earlier files.
- `test.swift` — unit fixtures for cleanup and validation (precondition
  style, exact expected strings).
- `Tests/ProseCleanup.swift` — production cleanup behavior. Review every
  mismatch by hand — do not blindly fit expectations to output. The
  pre-purge 99-case formatter dataset lives on in git history.
- `Tests/ReliabilityTests.swift` — `MockStream` substitutes the MLX
  session to test packetizing, early EOS, replay, cancellation, session
  ordering, clipboard guard without audio hardware.
- `Tests/EngineTests.swift` — the `EngineRouter.decide` decision table
  (modes × consent × pressure × cloud readiness), pure logic, runs in both
  test.sh branches.
- `Tests/DiagnosticsTests.swift` — diagnostics ring buffer checks.
- Real-audio checks: synthesize with `say -o /tmp/x.aiff "text"`
  (optionally `afconvert` to 16 kHz WAV) and transcribe through the cloud
  API or a temporary probe script piped into `xcrun swift -`; keep probes
  in /tmp, out of the repo.

## 5. Performance budget (M1, 8 GB)

- Model: ~2.9 GB weights, load 2–6 s, streaming ≈1.4× realtime.
- Formatting: avg ~2 ms, max ~8 ms per dictation; 1600-char prompt ~36 ms.
  One-time regex compilation is paid by a warm-up call in `Voice.load()`.
- Validator is capped at 4M state pairs; typical walks stay near the
  diagonal (thousands of states).
- Do not add model calls to the formatting path; do not log transcripts.

## 6. Transcription engine routing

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
- Explicit `cloud` mode unloads the on-device model (`Speech.unload()`,
  ~3 GB freed); a failed cloud take reloads on demand and falls back
  automatically with a Settings feedback note. Auto mode keeps the local
  model loaded so the fallback is instant; unloading it after a successful
  cloud take is a future refinement.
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

## 8. Cloud AI polish (opt-in)

- Settings toggle `cloudPolish` (default false), shown only in cloud engine
  mode; never applies in verbatim mode or local engine mode. The call itself
  is gated by the deterministic deletable-filler check (see §9).
- `CloudPolisher.swift` rewrites the cleaned transcript via
  `mistral-small-latest` chat completions (POST
  `https://api.mistral.ai/v1/chat/completions`, 30 s timeout, silent
  failure → Clean output). System prompt: remove only hesitation fillers
  and punctuation-parenthetical discourse markers, keep every other word
  exactly as-is in original order, never reorder/rephrase/add, never
  collapse repetitions, never change numbers, names, negations or
  sentence-ending punctuation, plus few-shot messages (rewrites,
  leave-unchanged examples, and a stutter case teaching the model that
  disfluencies and transcription errors are not its to fix — aligned with
  what the validator can accept).
- The rewrite replaces the Clean output only if `ContentCheck.judgePolish`
  accepts it — ALL of: `fillerDeletionOnly` (a character-exact walk proving
  the output equals the input with only recognized filler occurrences
  deleted at their original positions: each occurrence contributes candidate
  deletion spans — the word plus adjacent spaces/tabs/commas/semicolons/
  colons in any combination, never newlines or sentence terminals;
  hesitations like um/uh/ähm anywhere they appear standalone; discourse
  markers like okay/so/well/honestly/like/you know/i mean ONLY when
  punctuation-parenthetical — ambiguous mid-clause uses are never
  deletable; occurrences inside protected literals — code, URLs, quotes,
  identifiers, command lines via `LiteralText.protectedRanges` — are never
  deletable, so a meaningful word is never deleted because the same word
  appears elsewhere as a filler), `sentenceTerminalsMatch` (`.?!…` sequences
  must match exactly), `LiteralText.preservesLiterals` (code, URLs,
  identifiers, quoted spans), and `ContentCheck.protectedFactsIntact` —
  all-or-nothing survival of every number (digits + number words
  normalized, "three" = "3"), negation, mid-sentence capitalized name, and
  protected modifiers (only, unless, until, except, before, after, if, when,
  must, should, may, never, shall, ought, merely, solely). Validation
  compares the rewrite against the cleaned text the model received. Any
  failure or polish error keeps the Clean output. Ordered-subsequence and
  retention are still computed for diagnostics only — percentage gates were
  removed after they accepted meaning-changing deletions at 91–93% retention
  (dropped "only" / dropped "unless"; regression tests in
  `Tests/PolishSafetyTests.swift`) and would have rejected legitimate
  parenthetical-marker removal at 87.5%. The earlier unique-word
  `coverage` gate was removed after it accepted a recipient-swapping
  rewrite ("do not send to alice send to bob" → "send to alice do not
  send to bob"). The token walk itself was later replaced by the
  character-exact walk after it accepted dropped signs ("-1" → "1"),
  dropped operators ("x * 2" → "x 2"), position-blind word-budget
  deletions (the verb "like" deleted via the parenthetical ", like,"),
  and dropped vocative commas ("let's eat, Grandma" → "let's eat
  Grandma"). The checks are strictly conservative — they reject any
  rewrite whose safety cannot be established — but cannot guarantee
  meaning preservation in every case (documented in README and PRIVACY.md).
- Prompt instructions steer but the local walk enforces — models cannot
  be trusted to count or to judge which words are safe to drop. The
  acceptance rule is purely structural: output must equal input minus
  recognized filler occurrences, nothing else.

## 9. Polish call gate (deterministic)

Whether the cloud text model is called at all is decided by
`ContentCheck.deletableFillerCount` on the **cleaned** text — the same
filler budget the validator walks (§8):

- Count > 0 → polish call made (there is something recognized the rewrite
  may legitimately delete).
- Count = 0 → call skipped: no cloud text cost, and clean dictations never
  touch the text model (the README/PRIVACY promise holds by construction).
- Gate and validator agree by construction: the gate opens exactly when
  the validator has something it could accept removing.

This replaced a heuristic slop score (SlopScore.swift, removed Dec 2026)
that scored raw ASR text with exact-match features (filler word lists,
marker phrases, repeated shingles, run-on length) and banded at 0.25/0.45.
It misfired on real dictation: transcription errors mangle filler words
("Um, the app, uh" → "Am Víab"), destroying the exact-match signals —
measured on a real passage: 0.32 as intended vs 0.17 as transcribed
(band normal → call skipped). Heuristic scoring of noisy ASR output is
fundamentally fragile; the deterministic gate has no thresholds to tune.
Diagnostics logs the removable-filler count and the verdict fields.

## 10. Product decisions (recorded Dec 2026)

- **Tiers:** one codebase, two builds. Free target (public repo at
  showcase time): local model, custom keywords, conservative cleanup,
  cloud mode with the user's own Mistral key (Keychain field in Settings).
  Pro target (private): themes/cats, more languages, longer takes, and
  embedded cloud access for non-programmers — which requires a proxy
  server holding the Mistral key with per-user licenses and caps; never
  embed a raw key in a shipped binary. Repo split (public core+free /
  private pro) happens at showcase time; until then both targets live in
  this private repo.
- **Privacy posture** (see PRIVACY.md): audio RAM-only, never disk;
  transcripts RAM + system clipboard; voice keywords stay plaintext in
  UserDefaults (keep + disclose — user choice, low-sensitivity data,
  FileVault recommended); API key in Keychain; diagnostics metrics-only,
  exported only on explicit user action.
- **No Smart formatter:** A/B evals (blind judges, order-swapped) showed
  no defensible answer-quality win from prompt structuring; all
  Smart/Markdown/XML formatter code was purged (recoverable from git
  history). Do not rebuild it. Sell: fast local dictation, clean readable
  text, privacy — never claim answer-quality or token-savings gains.
