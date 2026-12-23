# PurrType answer eval

These are historical prompt-formatting experiments. Live and offline Swift
preparation use `PURRTYPE_FORMATTER_EVAL` to reproduce the original treatments.
Shipping builds expose Clean and Verbatim only.

Run from the repo root with Python 3.10+ and Swift. No packages to install. The included snapshot uses the same Swift formatter sources as the app and an empty vocabulary. It reads no user settings, audio, transcript history or Keychain entries.

## Offline

```sh
python3 -B Eval/test_eval.py
python3 -B Eval/prepare.py
python3 -B Eval/run.py results
```

The third command expects the saved results directory from the archive or an existing live run. It reconstructs the request hashes, checks model IDs, recomputes F and both vote orientations, and writes `metrics.md` and `pairs.csv`. No Swift compilation or API key is needed for replay. In the full app checkout, `bash test.sh` also runs formatter regressions and the original 99 cases.

## Live

```sh
python3 -B Eval/run.py --live .build/eval-01
```

This sends the contents of `Eval/cases.tsv` and model responses to Mistral using `MISTRAL_API_KEY` from the process environment. It consumes API credits. The current design makes 2,798 successful requests before any retries. Use synthetic data only. Keep the results directory local. Repeating the command resumes missing calls. Use a fresh directory for an independent replication or any protocol change. Run one writer per directory. If access or rate limits differ, adjust concurrency and pacing in `run.py` before a new run.

## Files and scoring

* `cases.tsv` holds stable IDs, split, category, expected layout, permissible presentation cues, raw dictation and a reference check. Each line contains a single dictation. A plus joins required section titles. Prose forbids any structural marker. A list needs at least two rows.
* `main.swift` runs `FinalText.prepare` with Smart mode, then replays the formatter to collect the plan outside the timer. `prepare.py` walks token positions independently. It accepts case and punctuation polish, recorded apostrophe insertions, listed cues, recorded coordinate joins, and the precise heading sequence. It checks code and URL literals and reverses every booster to require exact recovery of Smart. It stops live evaluation on a new audit mismatch. Review the input and candidate by hand. Do not copy formatter output into expectations.
* `api.py` defines the answerer and judges, temperature, blind rubric, response schema and retry handling. The judge sees only the original request, reference check and two answer strings. Each call is stateless. Arm IDs, transformed prompts, timings and categories stay local. Content in the answer can still reveal a treatment indirectly.
* `run.py` compares each candidate with raw, then each booster with Smart. F is chosen on development cases. A different completion is requested for each arm, even if the prompts match. Repeated probes use identical inputs and are excluded from outcomes. API order is shuffled within batches with a fixed seed. There is one scored completion per arm per case.
* `controls.py` tests known preferences and identical answers. `report.py` produces the tables. `test_eval.py` checks blind payloads, mutations, swapped votes, ties, invalid responses, booster reversal and statistics.
* `cases.json` records prompts, timing and provenance. `answers.jsonl` records completions. `votes.jsonl` records both judge assessments. A key such as `s04/A/B/mistral-small-2603/1` means the challenger B appeared first. Order 0 shows the baseline first. `controls.jsonl` stores separate calibration calls. W, T, L, U and ? mean win, tie, loss, unstable and invalid respectively.

C changes only generated Markdown headings to paired XML-style delimiters. It leaves prose, bare lists and literal text alone, including unescaped URL ampersands. It is a prompt convention, not a document serialization format. D and E append fixed lines on every case, even casual speech, to measure their unconditional effect. The app's existing combined smart-boost wording differs. These experimental arms never modify app settings.

## Smart v2 extreme benchmark

```sh
python3 -B Eval/extreme.py results-v2
python3 -B Eval/extreme.py --live .build/extreme-01
```

The first command verifies the saved API requests and rebuilds the tables and examples offline. The second runs a new paid benchmark with the same Mistral key as above. It sends 20 synthetic dictations from `extreme.tsv` and makes 323 successful requests including repeat probes. The new benchmark scores A raw, B original Smart and C Smart v2. These arm letters are specific to this experiment. Each primary answer gets one vote from each judge in each order per comparison. The strict answer-key metric is independent of those votes.

See [the Smart v2 report](SMART-V2.md) for run-specific findings. The Swift formatter keeps literal spans and allows only heading insertions. Rejoining the spans must exactly recover the text after any user-configured vocabulary changes. Existing line breaks, ambiguous layouts and unsupported inputs can remain unchanged. The benchmark uses an empty vocabulary. It measures text formatting only.

## Smart v3 extreme benchmark

From the repository or the v3 evaluation bundle, use Python 3.10+ and Swift for live runs. The first command is an offline replay with no key or Swift compiler required. The second command sends synthetic cases and responses to Mistral and consumes API credits.

```sh
python3 -B Eval/extreme.py --v3 results-v3
python3 -B Eval/extreme.py --v3 --live .build/extreme-v3-01
```

The `--v3` flag selects `extreme-v3.tsv` and the A raw, B Smart v2, C Smart v3 mapping. Omitting it preserves the original 20-case v2 experiment. Use a separate directory for each experiment. There are 60 scored answers, 15 repeat answers, 240 blind votes and 8 repeat votes. The key stays local during generation. Only judge prompts include the reference. Replaying reconstructs the API requests and checks their hashes against the saved records.

Read [the earlier loss review](V2-LOSSES.md) before interpreting [the new results](SMART-V3.md). The optional v3 answer label is part of the treatment. V3 retains the original case, spelling and order of all spans after any user-configured vocabulary changes. It adds plain labels, replaces some separating spaces with line breaks and validates byte-exact reconstruction before delivery. No app content is sent by the formatter.

## Adaptive Smart v4

Replay the four-arm experiment from the v4 archive without network access.

```sh
shasum -a 256 -c frozen.sha256
python3 -B Eval/test_eval.py
python3 -B Eval/extreme.py --v4 results-v4
```

For a new paid run with the existing Mistral setup and Swift compiler, use a fresh directory.

```sh
python3 -B Eval/extreme.py --v4 --live .build/extreme-v4-01
```

The `--v4` switch selects `extreme-v4.tsv`. The 20 synthetic cases each have an exact response key. A means raw, B means Smart v2, C means Smart v3 and D means adaptive Smart v4. The live harness runs 80 scored answers and 20 repeats. Each of six comparisons gets two orders per case from each of two judges, for 480 primary votes and 8 repeat probes. That totals 588 successful requests before retries. The API key is required only for live testing.

The new formatter reuses v2 boundaries and records any tag it adds. It can leave the text alone, separate paragraphs or tag spans. Swift checks exact recovery after vocabulary application. The Python harness checks recovery and token reachability separately. A paragraph boundary stands for one space. Unchanged input, validation rejections and exceptions are separate outcomes. The run uses no vocabulary substitutions. See [the findings](SMART-V4.md) for limitations, route counts and the manual review.
