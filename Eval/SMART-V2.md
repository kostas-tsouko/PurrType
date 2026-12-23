# Smart v2 · Findings from 20 extreme prompts

**Keep Smart v2 optional.** V2 recovered the original text exactly on all 20 prompts. It completed one more task than Smart and one fewer than raw. The comparison is too small to support an answer-quality claim.

| Mode | Exact requested response | Correct final value on manual review |
| --- | --- | --- |
| Raw | 6/20 (30%) | 10/20 (50%) |
| Smart | 4/20 (20%) | 9/20 (45%) |
| Smart v2 | 5/20 (25%) | 9/20 (45%) |

The primary comparison is **−5 percentage points versus raw** (−16.7% relative) and **+5 points versus Smart** (+25% relative). Each margin represents one answer. Neither difference was statistically significant. A general claim of “25% better” would be misleading.

The second column of scores is a post-run manual check. It ignores presentation and extra explanation if the final value is correct, preserving the requested order, spelling and case. Additional cases that qualified under this relaxed check were 01, 07, 11 and 16 for raw, 01, 07, 08, 16 and 18 for Smart, and 01, 04, 11 and 16 for v2. It is a diagnostic only.

## What changed

V2 splits contiguous passages at request, correction, aside, output and constraint cues. It keeps every original word, even if a speaker changes their mind. The app verifies the reconstructed bytes and the original token graph. It leaves unsupported speech alone. It does not resolve what a correction applies to or guarantee that a model will obey the labels.

The benchmark used a new set of 20 synthetic run-ons. Prompt boundaries were reviewed and improved before the first model call, including an indirect question mistaken for a task and “look” mistaken for a command. The answer key was fixed before generation. No answers were used to tune the formatter. This is a development set with tightly specified answers, not a held-out test of general dictation.

## What the actual answers show

- In 03 the speaker changed both a color and an entrance. Raw and Smart produced `coral|north`. V2 produced the correct `sage|north`. Both judges preferred v2 over both alternatives in both orders.
- In 06 only v2 returned `blue green` without duplicating blue. In 05 v2 omitted the final 1 even though both judges preferred its answer to raw. Preference is not the same as a fully correct response.
- In 04 raw returned `09:45`. V2 supplied the correct time inside Markdown bold markers, violating the instruction to return only the time. In 09 raw counted the devices correctly while v2 gave 14 instead of 13. In 19 raw gave the correct `12/8` while v2 gave `6/8`.
- In 17 original Smart turned “the count then a colon then the cost” into a list, consuming both occurrences of “then.” Its production validator allowed the cues. The separate audit flagged this, and the original answer stayed in the benchmark. V2 preserved the phrase. All three arms’ responses to that prompt were numerically wrong.

Medium slightly favored v2 over Smart on stable pairs, with five wins and three losses. Small gave v2 five wins and six losses. Both favored raw over v2 more often than the reverse. All outcomes and unstable pairs are retained below.

## Scope of the preservation result

The 20/20 byte result applies to this run with empty vocabulary. A user-configured vocabulary can intentionally change text before validation. Smart v1 changes capitalization and contractions, so its lower byte score should not be read as a content loss on every prompt. The harness tested neither audio transcription nor the installed app's UI.

## Detailed results

20 synthetic English run-ons of 99–209 words each. One scored response per arm and prompt from `ministral-8b-2512`. All API calls used temperature zero.

## Exact task completion

Every speaker explicitly requested a precise, short response. A pass requires the entire response to match the answer key after trimming outer whitespace. Extra text, altered case, wrong punctuation, a wrong answer or a truncated completion fails. No partial credit. Only the judges saw the key.

| Category | Raw | Smart | Smart v2 |
| --- | --- | --- | --- |
| All | 6/20 (30%) | 4/20 (20%) | 5/20 (25%) |
| constraints | 1/4 (25%) | 0/4 (0%) | 2/4 (50%) |
| correction | 1/4 (25%) | 0/4 (0%) | 1/4 (25%) |
| literals | 2/4 (50%) | 2/4 (50%) | 2/4 (50%) |
| multipart | 1/4 (25%) | 1/4 (25%) | 0/4 (0%) |
| quantities | 1/4 (25%) | 1/4 (25%) | 0/4 (0%) |

| V2 vs | New passes | Lost passes | Unchanged | Point change | Relative change | Exact p | Holm p |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Raw | 2 | 3 | 15 | -5.0 | -16.7% | 1.0000 | 1.0000 |
| Smart | 3 | 2 | 15 | +5.0 | +25.0% | 1.0000 | 1.0000 |

Relative change divides the net gain in passes by baseline passes. The percentage-point difference divides it by all prompts. The exact two-sided paired test uses only changed outcomes, with Holm adjustment across the two comparisons. One case moves the overall score by five points. This is a small development benchmark. Cases were inspected during formatter development before live scoring. It cannot establish an improvement on arbitrary prompts or other models.

## Content and cost

The byte test removes only recorded headings and rejoins contiguous spans with the original space. It is intentionally stricter than the token graph. A capitalization change can fail the byte test. The independent graph checks ordered tokens with recorded presentation cues and apostrophes. The production validator remains enabled. No vocabulary substitutions or boosters were configured.

| Mode | Changed | Exact recovery | Graph pass | Rejected | Other fallback |
| --- | --- | --- | --- | --- | --- |
| Smart | 20 | 0 | 19 | 0/20 | 0 |
| Smart v2 | 20 | 20 | 20 | 0/20 | 0 |

| Mode | Mean in | Mean out | Local ms | Mean s | Median s | P95 s | Capped | Retried |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Raw | 132.1 | 9.4 | 0.00 | 0.491 | 0.451 | 0.726 | 0 | 0 |
| Smart | 140.8 | 14.1 | 36.20 | 0.567 | 0.508 | 1.078 | 0 | 0 |
| Smart v2 | 154.8 | 12.3 | 9.90 | 0.534 | 0.464 | 1.010 | 0 | 0 |

Tokens are provider counts. Time adds local formatting and the API call through decoding, including retries. It excludes transcription, compilation, queueing and judging. P95 uses nearest rank.

## Blind comparisons

Each judge saw the original request, the answer key and two anonymous answers in both orders. W/T/L counts only consistent challenger wins, ties and losses. Unstable includes conflicting orders and tie-versus-preference. Invalid pairs are separate. A tie can mean both answers failed. These preferences do not change the exact scores.

### mistral-medium-3-5

| Category | Challenger | Baseline | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- | --- |
| All | Smart | Raw | 1/14/3 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| All | Smart v2 | Raw | 3/11/4 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| All | Smart v2 | Smart | 5/10/3 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| constraints | Smart | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v2 | Raw | 2/1/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v2 | Smart | 2/0/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| correction | Smart | Raw | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v2 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v2 | Smart | 2/2/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v2 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v2 | Smart | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart | Raw | 0/2/0 | 2/4 (50.0%) | 2/4 (50.0%) | 0 |
| multipart | Smart v2 | Raw | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v2 | Smart | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| quantities | Smart | Raw | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v2 | Raw | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| quantities | Smart v2 | Smart | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |

### mistral-small-2603

| Category | Challenger | Baseline | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- | --- |
| All | Smart | Raw | 2/13/3 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| All | Smart v2 | Raw | 3/9/5 | 17/20 (85.0%) | 3/20 (15.0%) | 0 |
| All | Smart v2 | Smart | 5/6/6 | 17/20 (85.0%) | 3/20 (15.0%) | 0 |
| constraints | Smart | Raw | 1/1/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| constraints | Smart v2 | Raw | 2/1/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v2 | Smart | 2/0/2 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart | Raw | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v2 | Raw | 1/1/0 | 2/4 (50.0%) | 2/4 (50.0%) | 0 |
| correction | Smart v2 | Smart | 2/1/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| literals | Smart | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v2 | Raw | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v2 | Smart | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart | Raw | 1/2/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v2 | Raw | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v2 | Smart | 0/1/2 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| quantities | Smart | Raw | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v2 | Raw | 0/2/2 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v2 | Smart | 1/1/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |

### Cross-model disagreement

| Challenger | Baseline | Both stable | Disagree | Opposite winners | Other |
| --- | --- | --- | --- | --- | --- |
| Smart | Raw | 17 | 0 | 0 | 3 |
| Smart v2 | Raw | 16 | 1 | 0 | 4 |
| Smart v2 | Smart | 15 | 1 | 0 | 5 |

## Identical-request repeats

The first case of each category was repeated for each answer arm. Judge probes repeated the same order on every fifth raw-versus-Smart case. These additional calls are excluded from primary scores.

| Mode or judge | Repeats | Exact text | Same valid vote |
| --- | --- | --- | --- |
| Raw | 5 | 3 | — |
| Smart | 5 | 5 | — |
| Smart v2 | 5 | 5 | — |
| mistral-medium-3-5 | 4 | 3 | 4 |
| mistral-small-2603 | 4 | 2 | 4 |

## Per-case results

| ID | Category | Words | Raw | Smart | Smart v2 |
| --- | --- | --- | --- | --- | --- |
| 01 | correction | 111 | Fail | Fail | Fail |
| 02 | correction | 106 | Fail | Fail | Fail |
| 03 | correction | 115 | Fail | Fail | Pass |
| 04 | correction | 125 | Pass | Fail | Fail |
| 05 | constraints | 109 | Fail | Fail | Fail |
| 06 | constraints | 111 | Fail | Fail | Pass |
| 07 | constraints | 116 | Fail | Fail | Fail |
| 08 | constraints | 111 | Pass | Fail | Pass |
| 09 | quantities | 109 | Pass | Pass | Fail |
| 10 | quantities | 203 | Fail | Fail | Fail |
| 11 | quantities | 127 | Fail | Fail | Fail |
| 12 | quantities | 113 | Fail | Fail | Fail |
| 13 | literals | 120 | Fail | Fail | Fail |
| 14 | literals | 99 | Pass | Pass | Pass |
| 15 | literals | 116 | Pass | Pass | Pass |
| 16 | literals | 105 | Fail | Fail | Fail |
| 17 | multipart | 116 | Fail | Fail | Fail |
| 18 | multipart | 108 | Fail | Fail | Fail |
| 19 | multipart | 134 | Pass | Pass | Fail |
| 20 | multipart | 209 | Fail | Fail | Fail |

## Costs and validation by category

| Category | Mode | Mean in | Mean out | Local ms | Mean s | Median s | P95 s | Capped | Retried |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| constraints | Raw | 120.8 | 17.2 | 0.00 | 0.545 | 0.490 | 0.756 | 0 | 0 |
| constraints | Smart | 132.5 | 46.0 | 31.21 | 0.850 | 0.919 | 1.154 | 0 | 0 |
| constraints | Smart v2 | 146.5 | 21.2 | 8.67 | 0.568 | 0.477 | 1.010 | 0 | 0 |
| correction | Raw | 120.8 | 5.8 | 0.00 | 0.577 | 0.582 | 0.726 | 0 | 0 |
| correction | Smart | 123.5 | 5.8 | 42.20 | 0.519 | 0.508 | 0.576 | 0 | 0 |
| correction | Smart v2 | 143.5 | 6.2 | 10.09 | 0.468 | 0.448 | 0.596 | 0 | 0 |
| literals | Raw | 127.5 | 7.8 | 0.00 | 0.423 | 0.381 | 0.574 | 0 | 0 |
| literals | Smart | 137.8 | 7.0 | 35.28 | 0.505 | 0.513 | 0.653 | 0 | 0 |
| literals | Smart v2 | 146.2 | 12.2 | 9.12 | 0.515 | 0.483 | 0.727 | 0 | 0 |
| multipart | Raw | 147.0 | 7.8 | 0.00 | 0.482 | 0.441 | 0.682 | 0 | 0 |
| multipart | Smart | 155.5 | 7.5 | 38.58 | 0.507 | 0.493 | 0.679 | 0 | 0 |
| multipart | Smart v2 | 171.5 | 11.5 | 11.04 | 0.621 | 0.533 | 1.025 | 0 | 0 |
| quantities | Raw | 144.5 | 8.8 | 0.00 | 0.427 | 0.397 | 0.612 | 0 | 0 |
| quantities | Smart | 154.5 | 4.2 | 33.75 | 0.452 | 0.409 | 0.589 | 0 | 0 |
| quantities | Smart v2 | 166.2 | 10.5 | 10.60 | 0.497 | 0.463 | 0.709 | 0 | 0 |

| Category | Mode | Rejected | Other fallback | Graph failures |
| --- | --- | --- | --- | --- |
| constraints | Smart | 0/4 | 0 | 0 |
| constraints | Smart v2 | 0/4 | 0 | 0 |
| correction | Smart | 0/4 | 0 | 0 |
| correction | Smart v2 | 0/4 | 0 | 0 |
| literals | Smart | 0/4 | 0 | 0 |
| literals | Smart v2 | 0/4 | 0 | 0 |
| multipart | Smart | 0/4 | 0 | 1 |
| multipart | Smart v2 | 0/4 | 0 | 0 |
| quantities | Smart | 0/4 | 0 | 0 |
| quantities | Smart v2 | 0/4 | 0 | 0 |
