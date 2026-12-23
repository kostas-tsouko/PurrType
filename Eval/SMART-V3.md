# Smart v3 · 20 new extreme dictations

**Smart v3 tied raw at 55% exact task completion.** It preserved the original wording in all 20 cases. Keep v3 optional. This run does not support a claim that formatting generally improves answers.

| Mode | Exact task success | Correct final value on manual review | Average input tokens |
| --- | --- | --- | --- |
| Raw | 11/20 (55%) | 13/20 (65%) | 134.8 |
| Smart v2 | 12/20 (60%) | 13/20 (65%) | 156.2 |
| Smart v3 | 11/20 (55%) | 11/20 (55%) | 154.0 |

The primary metric is exact task success. V3 gained **0 percentage points versus raw** and lost **5 points versus v2**. The second score is a post-run manual check ignoring Markdown, spacing and extra commentary when the correct final value was unambiguous. It adds 34 and 38 for raw and 34 for v2. This was an unblinded diagnostic. The original, more demanding scores stand.

## All six changes against raw

| Case | Expected | Raw | Smart v3 | Interpretation |
| --- | --- | --- | --- | --- |
| 22 · Badge count | 57 | 67 | 57 | V3 got the corrected spare count right. |
| 31 · Van capacity | 3 | 6 | 3 | V3 counted the final partial trip. |
| 34 · URL value | 0042 | Extra prose and bold 0042 | 0042 | Both found the right value. Only v3 followed the exact output instruction. |
| 24 · Reminder | 14:20 | 14:20 | 15:20 | V3 kept the time question inside a long correction block. The response missed the hour change. |
| 30 · Opening time | 100 | 100 | 130 | V3 marked a tangent about folding a sign as a task. Its answer exceeded the entire two-hour window. |
| 39 · Meter | 15:9 | 15:9 | 3:9 | V3 returned the rate per upload in place of the expected total. |

Eight cases passed under both modes and six failed under both. The two judges agreed on the direction of all six exact changes in both presentation orders. On case 38, raw had the right array inside a code fence and v3 had a wrong middle value in a bare array. Small favored raw. Medium was unstable. Both primary answers failed. No vote was overridden.

## Diagnosis and new behavior

The previous run had six losses by exact score or at least one consistent judge. The full review in the accompanying loss analysis separates wrong values, extra formatting, and judge errors. Retaining every word left the assistant free to misinterpret the request. V3 uses compact plain labels, keeps trailing format restrictions together and adds an “Answer only” label for detected exclusive-output requests. It separates coordinated quantities, numerical rules and some corrected clauses with line breaks. It does not evaluate arithmetic or paraphrase the speaker.

The new run shows a limit of this approach. Compact output helped with the clip ID. Correct arithmetic and following corrections remained inconsistent. In 25 v3 repeated a digit that v2 correctly removed. In 27 the main instruction stayed in context while only the exclusion was labeled as a task. In 31 an unrelated restart was labeled as a task even though the answer passed. The formatting observations are visible in the saved prompts. They cannot establish why the model produced each answer.

## Experiment boundaries

- The formatter was frozen before writing the 20 new synthetic prompts. All remain in their original categories. The new answer key and model configuration were fixed before generation. The old cases informed the design but contributed no scores to this run.
- The model received no answer key. Neither judge saw an arm label or transformed prompt. There were 60 scored answers, 15 repeat answers, 240 swapped-order votes and eight repeat votes. No other candidate versions were scored. No validation fallback, API retry or answer truncation occurred.
- All 20 v3 outputs passed ordered-token and byte checks. Byte recovery removes only recorded labels and changes inserted line breaks back to spaces. The experiment used empty vocabulary. In the app, configured vocabulary replacements happen before this check.
- This test covers English text with short, explicitly constrained answers. It says little about open-ended coding help, other model families or live speech recognition. Each case is worth five percentage points. A tie on 20 cases does not establish equivalence.
- A defensible next test would compare plain output cues alone with the extra clause splits on fresh prompts. This experiment measured them together. Selecting the best treatment per question after seeing the answers would inflate the score.

## Detailed results

20 synthetic English run-ons of 108–217 words each. One scored response per arm and prompt from `ministral-8b-2512`. All API calls used temperature zero.

## Exact task completion

Every speaker explicitly requested a precise, short response. A pass requires the entire response to match the answer key after trimming outer whitespace. Extra text, altered case, wrong punctuation, a wrong answer or a truncated completion fails. No partial credit. Only the judges saw the key.

| Category | Raw | Smart v2 | Smart v3 |
| --- | --- | --- | --- |
| All | 11/20 (55%) | 12/20 (60%) | 11/20 (55%) |
| constraints | 2/4 (50%) | 3/4 (75%) | 2/4 (50%) |
| correction | 2/4 (50%) | 2/4 (50%) | 2/4 (50%) |
| literals | 3/4 (75%) | 3/4 (75%) | 4/4 (100%) |
| multipart | 2/4 (50%) | 2/4 (50%) | 1/4 (25%) |
| quantities | 2/4 (50%) | 2/4 (50%) | 2/4 (50%) |

| V3 vs | New passes | Lost passes | Unchanged | Point change | Relative change | Exact p | Holm p |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Raw | 3 | 3 | 14 | +0.0 | +0.0% | 1.0000 | 1.0000 |
| Smart v2 | 2 | 3 | 15 | -5.0 | -8.3% | 1.0000 | 1.0000 |

Relative change divides the net gain in passes by baseline passes. The percentage-point difference divides it by all prompts. The exact two-sided paired test uses only changed outcomes, with Holm adjustment across the two comparisons. One case moves the overall score by five points. This is a small development benchmark. The formatter was frozen before the new dictations were written. It cannot establish an improvement on arbitrary prompts or other models.

## Content and cost

The byte test removes only recorded headings and rejoins contiguous spans with the original space. It is intentionally stricter than the token graph. A capitalization change can fail the byte test. The independent graph checks ordered tokens with recorded presentation cues and apostrophes. The production validator remains enabled. No vocabulary substitutions or boosters were configured.

| Mode | Changed | Exact recovery | Graph pass | Rejected | Other fallback |
| --- | --- | --- | --- | --- | --- |
| Smart v2 | 20 | 20 | 20 | 0/20 | 0 |
| Smart v3 | 20 | 20 | 20 | 0/20 | 0 |

| Mode | Mean in | Mean out | Local ms | Mean s | Median s | P95 s | Capped | Retried |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Raw | 134.8 | 6.0 | 0.00 | 0.548 | 0.515 | 0.743 | 0 | 0 |
| Smart v2 | 156.2 | 5.0 | 10.10 | 0.541 | 0.503 | 0.775 | 0 | 0 |
| Smart v3 | 154.0 | 4.2 | 10.90 | 0.581 | 0.517 | 0.876 | 0 | 0 |

Tokens are provider counts. Time adds local formatting and the API call through decoding, including retries. It excludes transcription, compilation, queueing and judging. P95 uses nearest rank.

## Blind comparisons

Each judge saw the original request, the answer key and two anonymous answers in both orders. W/T/L counts only consistent challenger wins, ties and losses. Unstable includes conflicting orders and tie-versus-preference. Invalid pairs are separate. A tie can mean both answers failed. These preferences do not change the exact scores.

### mistral-medium-3-5

| Category | Challenger | Baseline | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- | --- |
| All | Smart v2 | Raw | 2/15/2 | 19/20 (95.0%) | 1/20 (5.0%) | 0 |
| All | Smart v3 | Raw | 3/12/3 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| All | Smart v3 | Smart v2 | 2/14/3 | 19/20 (95.0%) | 1/20 (5.0%) | 0 |
| constraints | Smart v2 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v3 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v3 | Smart v2 | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v2 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v3 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v3 | Smart v2 | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v2 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v3 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v3 | Smart v2 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v2 | Raw | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v3 | Raw | 0/1/1 | 2/4 (50.0%) | 2/4 (50.0%) | 0 |
| multipart | Smart v3 | Smart v2 | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| quantities | Smart v2 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v3 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v3 | Smart v2 | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |

### mistral-small-2603

| Category | Challenger | Baseline | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- | --- |
| All | Smart v2 | Raw | 2/14/2 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| All | Smart v3 | Raw | 3/10/4 | 17/20 (85.0%) | 3/20 (15.0%) | 0 |
| All | Smart v3 | Smart v2 | 2/12/4 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| constraints | Smart v2 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v3 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v3 | Smart v2 | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v2 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v3 | Raw | 1/1/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| correction | Smart v3 | Smart v2 | 1/1/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| literals | Smart v2 | Raw | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| literals | Smart v3 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v3 | Smart v2 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v2 | Raw | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v3 | Raw | 0/1/2 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v3 | Smart v2 | 0/2/2 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v2 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v3 | Raw | 1/1/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| quantities | Smart v3 | Smart v2 | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |

### Cross-model disagreement

| Challenger | Baseline | Both stable | Disagree | Opposite winners | Other |
| --- | --- | --- | --- | --- | --- |
| Smart v2 | Raw | 18 | 0 | 0 | 2 |
| Smart v3 | Raw | 16 | 0 | 0 | 4 |
| Smart v3 | Smart v2 | 17 | 0 | 0 | 3 |

## Identical-request repeats

The first case of each category was repeated for each answer arm. Judge probes repeated the same order on every fifth raw-versus-Smart v2 case. These additional calls are excluded from primary scores.

| Mode or judge | Repeats | Exact text | Same valid vote |
| --- | --- | --- | --- |
| Raw | 5 | 4 | — |
| Smart v2 | 5 | 4 | — |
| Smart v3 | 5 | 5 | — |
| mistral-medium-3-5 | 4 | 4 | 4 |
| mistral-small-2603 | 4 | 2 | 4 |

## Per-case results

| ID | Category | Words | Raw | Smart v2 | Smart v3 |
| --- | --- | --- | --- | --- | --- |
| 21 | correction | 113 | Pass | Pass | Pass |
| 22 | correction | 114 | Fail | Fail | Pass |
| 23 | correction | 118 | Fail | Fail | Fail |
| 24 | correction | 122 | Pass | Pass | Fail |
| 25 | constraints | 117 | Fail | Pass | Fail |
| 26 | constraints | 108 | Pass | Pass | Pass |
| 27 | constraints | 114 | Fail | Fail | Fail |
| 28 | constraints | 113 | Pass | Pass | Pass |
| 29 | quantities | 118 | Pass | Pass | Pass |
| 30 | quantities | 202 | Pass | Fail | Fail |
| 31 | quantities | 123 | Fail | Pass | Pass |
| 32 | quantities | 124 | Fail | Fail | Fail |
| 33 | literals | 110 | Pass | Pass | Pass |
| 34 | literals | 111 | Fail | Fail | Pass |
| 35 | literals | 114 | Pass | Pass | Pass |
| 36 | literals | 111 | Pass | Pass | Pass |
| 37 | multipart | 116 | Fail | Fail | Fail |
| 38 | multipart | 112 | Fail | Fail | Fail |
| 39 | multipart | 127 | Pass | Pass | Fail |
| 40 | multipart | 217 | Pass | Pass | Pass |

## Costs and validation by category

| Category | Mode | Mean in | Mean out | Local ms | Mean s | Median s | P95 s | Capped | Retried |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| constraints | Raw | 123.5 | 8.0 | 0.00 | 0.556 | 0.527 | 0.786 | 0 | 0 |
| constraints | Smart v2 | 145.2 | 3.0 | 8.73 | 0.718 | 0.769 | 0.831 | 0 | 0 |
| constraints | Smart v3 | 141.0 | 3.5 | 9.37 | 0.562 | 0.596 | 0.614 | 0 | 0 |
| correction | Raw | 125.0 | 3.8 | 0.00 | 0.604 | 0.620 | 0.743 | 0 | 0 |
| correction | Smart v2 | 148.8 | 3.8 | 10.43 | 0.526 | 0.547 | 0.647 | 0 | 0 |
| correction | Smart v3 | 146.2 | 4.0 | 11.27 | 0.703 | 0.531 | 1.431 | 0 | 0 |
| literals | Raw | 130.0 | 8.8 | 0.00 | 0.485 | 0.496 | 0.528 | 0 | 0 |
| literals | Smart v2 | 149.8 | 8.2 | 9.19 | 0.492 | 0.462 | 0.672 | 0 | 0 |
| literals | Smart v3 | 148.5 | 5.5 | 9.94 | 0.578 | 0.522 | 0.876 | 0 | 0 |
| multipart | Raw | 148.8 | 6.5 | 0.00 | 0.573 | 0.596 | 0.710 | 0 | 0 |
| multipart | Smart v2 | 169.5 | 7.0 | 11.21 | 0.482 | 0.465 | 0.611 | 0 | 0 |
| multipart | Smart v3 | 166.5 | 5.2 | 11.99 | 0.530 | 0.534 | 0.720 | 0 | 0 |
| quantities | Raw | 146.5 | 3.0 | 0.00 | 0.523 | 0.515 | 0.649 | 0 | 0 |
| quantities | Smart v2 | 167.5 | 3.0 | 10.95 | 0.487 | 0.508 | 0.619 | 0 | 0 |
| quantities | Smart v3 | 167.8 | 3.0 | 11.91 | 0.535 | 0.434 | 0.859 | 0 | 0 |

| Category | Mode | Rejected | Other fallback | Graph failures |
| --- | --- | --- | --- | --- |
| constraints | Smart v2 | 0/4 | 0 | 0 |
| constraints | Smart v3 | 0/4 | 0 | 0 |
| correction | Smart v2 | 0/4 | 0 | 0 |
| correction | Smart v3 | 0/4 | 0 | 0 |
| literals | Smart v2 | 0/4 | 0 | 0 |
| literals | Smart v3 | 0/4 | 0 | 0 |
| multipart | Smart v2 | 0/4 | 0 | 0 |
| multipart | Smart v3 | 0/4 | 0 | 0 |
| quantities | Smart v2 | 0/4 | 0 | 0 |
| quantities | Smart v3 | 0/4 | 0 | 0 |
