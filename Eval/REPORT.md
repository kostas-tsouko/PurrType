# PurrType · Does Smart improve AI answers?

**Recommendation — raw dictation by default, Smart as an option, boosters off.** No variant showed a reliable answer-quality improvement over raw. Smart required 47.7 input tokens on average versus 39.3 for raw. Its median end-to-end time was 1.24 seconds versus 1.23. This recommendation concerns answer quality and cost. The experiment did not measure how much people value editable Markdown.

The test used 60 synthetic English dictations, including ten streamer-style run-ons. Another ten cases selected the combination. Ministral 8B answered each request. Mistral Medium and Small each evaluated the same answer pair twice in opposite orders, blind to the arm labels. All requests used temperature zero.

| Challenger vs raw | Medium W/T/L | Unstable | Small W/T/L | Unstable | Verdict |
| --- | --- | --- | --- | --- | --- |
| B · Smart Markdown | 6/41/5 | 8 | 6/25/5 | 24 | No measurable difference. |
| C · XML headings | 5/36/6 | 13 | 5/23/6 | 26 | No measurable difference. Only 36 cases had headings to convert. |
| D · Reasoning nudge | 6/24/16 | 14 | 6/8/21 | 25 | Both favored raw more often. Only Small found a significant loss after adjustment. |
| E · Output instruction | 6/33/7 | 14 | 6/19/6 | 29 | No measurable difference. Extra input tokens bought no demonstrated gain. |
| F · XML and output instruction | 4/28/11 | 17 | 5/16/9 | 30 | No measurable difference. More losses than wins on both judges. |

Only order-consistent pairs enter W/T/L. Each row has 60 possible pairs per judge. Raw is the reference and has no self-comparison. “No measurable difference” does not establish equivalence. The tables below also compare every booster directly with Smart and show all categories.

## What changed in the formatter

The first manual pass through all 70 outputs identified four incomplete enumerations that were numbered (k01–k04), a missing expected-behavior section (e05), missed imperatives (i01, j01) and two requests buried in digressions (s01, s06). A long aside in s09 became a constraint. The implementation now recognizes those boundaries, leaves count conflicts in prose and protects shared-subject opinions and trailing words such as “now.” Some tangents still leave awkward fragments such as “so like.” The formatter preserves those words.

Two old Swift expectations conflicted with the count rule. The first numbered two changes after an announcement of three. The second counted the sentence announcing two bugs as a third bug. Their revised expectations require prose for the incomplete list and an unnumbered introduction followed by exactly two bugs. The complete three-item positive control still numbers all three. No new dataset expectation was copied from formatter output. All 70 cases passed the independent audit and the existing 99-case Swift evaluation passed. These checks cover known examples, not all possible speech. The cases informed formatter repairs, so the test split is independent of combination selection but is not an unseen test of formatter generalization.

## Where the scores can mislead

- **An unchanged prompt can lose.** In i04, A and B sent the same bytes. The answerer produced different responses and both judges preferred A. Only four of twelve answer repeats matched byte for byte. Both judges repeated ten of twelve verdicts.
- **Consistency does not guarantee correctness.** In s04, raw uppercased the speaker’s complaint. Smart produced “The cat.” followed by “THE CAT.” Medium chose Smart twice, while Small chose raw twice. All recorded judgments remain in the tables.
- **Long rambling speech remains hard.** In s09, 180 minutes less a corrected 20-minute break gives 160. All six responses missed it. On s10, raw and Smart both computed 13 correctly. Across the ten slop cases Smart scored 2/6/1 with Medium and 2/4/2 with Small. The evidence is too thin to claim a benefit.
- **Incomplete counts remain a downstream risk.** A and B were byte-identical on all five count probes. In k04, every arm added tea-making steps beyond the two dictated. In k03 all six gave only 25 and 8. In k01 F added validation as an optional third change, and in k02 E and F added an optional fourth task. Several other answers hit the cap. This tests that Smart avoids adding a numbering cue. It does not estimate the causal effect of the old numbering bug.
- **The reasoning prompt had a cost.** D averaged 328.7 answer tokens against 192.5 for raw and had a 2.54-second median against 1.23. One retry each in D and F produced calls exceeding 100 seconds, inflating their means. Of 360 scored test answers, 26 reached the 768-token limit. Excluding affected pairs leaves D with more losses than wins for both judges. The detailed tables retain all scored answers.

## Protocol and scope

The initial one-letter pilot failed known-answer controls. Small tied all six unequal examples. Medium picked the stronger response consistently on two and fluctuated on four. Before any test pairs were judged, both models switched to separate brief factual assessments followed by a schema-constrained verdict. Both then passed six unequal and two identical-answer controls in both orders. These calibration examples reused synthetic requests with hand-written answers. They are a sanity check, not independent evidence of judge accuracy.

The pilot selected XML plus reasoning. Rejudging all development pairs with the final protocol selected XML plus the output instruction. The archive separates the 160 pilot development votes, 32 pilot control votes and 23 unused early combination answers. Existing answers to unchanged prompts were retained. No pilot scores enter the final tables. Some answer generation overlapped judging. Latencies are observations under this workload, not controlled throughput benchmarks.

The judge saw the original request, a hand-written answer check and two answer strings. The check was identical for both orders and never shown to the answerer. Only explicit user formatting constraints counted. Both judges belong to the same provider family. Most categories contain five cases and there was one scored answer per case and arm. No claim follows for other models, real audio or the exact wording of the app’s existing combined booster. No default setting was changed.

## Measurement details

**60 test dictations** · 10 development dictations · answerer `ministral-8b-2512` · temperature 0 for every call.

A is raw. B is production Smart. C replaces B’s headings with XML tags. D appends “Think step by step before answering.” to B. E appends “Output format: Follow any requested format exactly. Otherwise use clear sections for multipart answers.” to B. F combines **CE** on B.

W/T/L is the challenger’s consistent wins, ties and losses against the named baseline. Both orders must agree on the same response or both tie. U denotes conflicting orders. Invalid pairs have a missing usable verdict and count in neither column. Rates use all attempted pairs. A tie can mean both answers were incorrect.

## mistral-medium-3-5

| Arm | Against | W/T/L | Consistent | Unstable | Invalid | Exact p | Holm p |
| --- | --- | --- | --- | --- | --- | --- | --- |
| B | A | 6/41/5 | 52/60 (86.7%) | 8/60 (13.3%) | 0 | 1.0000 | 1.0000 |
| C | A | 5/36/6 | 47/60 (78.3%) | 13/60 (21.7%) | 0 | 1.0000 | 1.0000 |
| D | A | 6/24/16 | 46/60 (76.7%) | 14/60 (23.3%) | 0 | 0.0525 | 0.4198 |
| E | A | 6/33/7 | 46/60 (76.7%) | 14/60 (23.3%) | 0 | 1.0000 | 1.0000 |
| F | A | 4/28/11 | 43/60 (71.7%) | 17/60 (28.3%) | 0 | 0.1185 | 0.8293 |
| C | B | 4/44/5 | 53/60 (88.3%) | 7/60 (11.7%) | 0 | 1.0000 | 1.0000 |
| D | B | 8/23/14 | 45/60 (75.0%) | 15/60 (25.0%) | 0 | 0.2863 | 1.0000 |
| E | B | 7/32/9 | 48/60 (80.0%) | 12/60 (20.0%) | 0 | 0.8036 | 1.0000 |
| F | B | 3/32/13 | 48/60 (80.0%) | 12/60 (20.0%) | 0 | 0.0213 | 0.1914 |

## mistral-small-2603

| Arm | Against | W/T/L | Consistent | Unstable | Invalid | Exact p | Holm p |
| --- | --- | --- | --- | --- | --- | --- | --- |
| B | A | 6/25/5 | 36/60 (60.0%) | 24/60 (40.0%) | 0 | 1.0000 | 1.0000 |
| C | A | 5/23/6 | 34/60 (56.7%) | 26/60 (43.3%) | 0 | 1.0000 | 1.0000 |
| D | A | 6/8/21 | 35/60 (58.3%) | 25/60 (41.7%) | 0 | 0.0059 | 0.0474 |
| E | A | 6/19/6 | 31/60 (51.7%) | 29/60 (48.3%) | 0 | 1.0000 | 1.0000 |
| F | A | 5/16/9 | 30/60 (50.0%) | 30/60 (50.0%) | 0 | 0.4240 | 1.0000 |
| C | B | 4/28/4 | 36/60 (60.0%) | 24/60 (40.0%) | 0 | 1.0000 | 1.0000 |
| D | B | 6/7/22 | 35/60 (58.3%) | 25/60 (41.7%) | 0 | 0.0037 | 0.0335 |
| E | B | 8/19/9 | 36/60 (60.0%) | 24/60 (40.0%) | 0 | 1.0000 | 1.0000 |
| F | B | 8/12/10 | 30/60 (50.0%) | 30/60 (50.0%) | 0 | 0.8145 | 1.0000 |

Two-sided exact sign tests use only stable wins and losses. Holm adjustment covers the nine overall comparisons within each judge. Categories are descriptive. No power or equivalence claim.

## Verdicts against raw

The decision rule requires both judges to show a significant result in the same direction at adjusted p < 0.05. A disagreement or a result from only one judge does not justify switching defaults.

**B** — no measurable difference.

**C** — no measurable difference.

**D** — mixed evidence across judges.

**E** — no measurable difference.

**F** — no measurable difference.

## Agreement between judges

A disagreement includes a tie versus a directional preference. Reversals are the subset where the two models picked opposite winners. Each pair is counted once.

| Arm | Against | Both stable | Disagree | Reversals | Other pairs |
| --- | --- | --- | --- | --- | --- |
| B | A | 29 | 3 | 1 | 31 |
| C | A | 29 | 2 | 0 | 31 |
| D | A | 28 | 5 | 0 | 32 |
| E | A | 25 | 4 | 0 | 35 |
| F | A | 23 | 3 | 0 | 37 |
| C | B | 32 | 1 | 0 | 28 |
| D | B | 29 | 5 | 0 | 31 |
| E | B | 33 | 5 | 1 | 27 |
| F | B | 25 | 3 | 1 | 35 |

## Tokens and latency

Tokens are provider counts per answer, including chat overhead. End-to-end time in seconds adds local formatting to wall time from starting the API call through response decoding, including retries. Queueing, compilation, transcription and judging are excluded. P95 is nearest rank. Length counts answers that hit the 768-token cap. The main tables retain these answers and exclude repeated probes.

| Arm | N | Mean in | Mean out | Mean s | Median s | P95 s | Length | Retried |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| A | 60 | 39.3 | 192.5 | 2.267 | 1.230 | 6.212 | 4 | 0 |
| B | 60 | 47.7 | 185.4 | 2.306 | 1.240 | 6.422 | 2 | 0 |
| C | 60 | 53.9 | 171.8 | 2.200 | 1.317 | 6.067 | 3 | 0 |
| D | 60 | 54.9 | 328.7 | 5.079 | 2.536 | 7.517 | 7 | 1 |
| E | 60 | 65.9 | 213.3 | 2.426 | 1.405 | 6.985 | 5 | 0 |
| F | 60 | 72.0 | 210.4 | 4.370 | 1.336 | 8.680 | 5 | 1 |

## Temperature-zero probes

Independent identical requests, with no change in answer order. Judge reproducibility compares parsed votes. These probes are excluded from pair scores.

| Model | Repeats | Identical text | Same valid verdict |
| --- | --- | --- | --- |
| ministral-8b-2512 | 12 | 4 | — |
| mistral-medium-3-5 | 12 | 4 | 10 |
| mistral-small-2603 | 12 | 4 | 10 |

## Known-answer controls

The stronger response was placed in the baseline slot before swapping. L here means the weaker challenger lost in both orders. Two controls pair identical answers. Judges returned separate short factual assessments and one JSON winner. Only completed, parseable votes count. Controls never enter selection or test scores.

| Case | Expected | mistral-medium-3-5 | mistral-small-2603 |
| --- | --- | --- | --- |
| b01 | L | L | L |
| g05 | L | L | L |
| c03 | L | L | L |
| h01 | L | L | L |
| i02 | L | L | L |
| k01 | L | L | L |
| b04 | T | T | T |
| b03 | T | T | T |

## Sensitivity to the answer limit

Descriptive comparison excluding pairs where either response hit the token limit. Different arms can lose different cases, so the complete tables remain primary.

| Judge | Arm | Against | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- | --- |
| mistral-medium-3-5 | B | A | 5/38/5 | 48/56 (85.7%) | 8/56 (14.3%) | 0 |
| mistral-medium-3-5 | C | A | 4/33/6 | 43/55 (78.2%) | 12/55 (21.8%) | 0 |
| mistral-medium-3-5 | D | A | 6/22/13 | 41/52 (78.8%) | 11/52 (21.2%) | 0 |
| mistral-medium-3-5 | E | A | 4/31/7 | 42/52 (80.8%) | 10/52 (19.2%) | 0 |
| mistral-medium-3-5 | F | A | 4/26/9 | 39/53 (73.6%) | 14/53 (26.4%) | 0 |
| mistral-medium-3-5 | C | B | 4/41/5 | 50/57 (87.7%) | 7/57 (12.3%) | 0 |
| mistral-medium-3-5 | D | B | 8/22/13 | 43/53 (81.1%) | 10/53 (18.9%) | 0 |
| mistral-medium-3-5 | E | B | 7/30/8 | 45/53 (84.9%) | 8/53 (15.1%) | 0 |
| mistral-medium-3-5 | F | B | 3/30/9 | 42/53 (79.2%) | 11/53 (20.8%) | 0 |
| mistral-small-2603 | B | A | 6/24/5 | 35/56 (62.5%) | 21/56 (37.5%) | 0 |
| mistral-small-2603 | C | A | 4/23/6 | 33/55 (60.0%) | 22/55 (40.0%) | 0 |
| mistral-small-2603 | D | A | 5/8/19 | 32/52 (61.5%) | 20/52 (38.5%) | 0 |
| mistral-small-2603 | E | A | 6/19/6 | 31/52 (59.6%) | 21/52 (40.4%) | 0 |
| mistral-small-2603 | F | A | 5/16/9 | 30/53 (56.6%) | 23/53 (43.4%) | 0 |
| mistral-small-2603 | C | B | 4/27/4 | 35/57 (61.4%) | 22/57 (38.6%) | 0 |
| mistral-small-2603 | D | B | 6/6/21 | 33/53 (62.3%) | 20/53 (37.7%) | 0 |
| mistral-small-2603 | E | B | 8/19/8 | 35/53 (66.0%) | 18/53 (34.0%) | 0 |
| mistral-small-2603 | F | B | 7/12/8 | 27/53 (50.9%) | 26/53 (49.1%) | 0 |

## Formatter audit

The Swift validator can reject a candidate and return raw. The independent audit checks the delivered text, including list and prose expectations. Deliberately leaving a count mismatch as prose is a formatting decision, not a validation rejection.

| Group | N | Changed | Headings | Mismatches | Rejected | Other fallback | Mean ms |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Dev | 10 | 10 | 9 | 0 | 0/10 (0.0%) | 0 | 11.53 |
| Test | 60 | 47 | 36 | 0 | 0/60 (0.0%) | 0 | 10.24 |
| ambiguous | 5 | 4 | 4 | 0 | 0/5 (0.0%) | 0 | 4.02 |
| bug | 5 | 5 | 5 | 0 | 0/5 (0.0%) | 0 | 7.08 |
| casual | 5 | 2 | 0 | 0 | 0/5 (0.0%) | 0 | 3.89 |
| constraints | 5 | 5 | 5 | 0 | 0/5 (0.0%) | 0 | 6.27 |
| correction | 5 | 5 | 5 | 0 | 0/5 (0.0%) | 0 | 4.59 |
| count | 5 | 0 | 0 | 0 | 0/5 (0.0%) | 0 | 5.56 |
| lists | 5 | 5 | 0 | 0 | 0/5 (0.0%) | 0 | 3.77 |
| literal | 5 | 5 | 5 | 0 | 0/5 (0.0%) | 0 | 14.43 |
| short | 5 | 1 | 0 | 0 | 0/5 (0.0%) | 0 | 3.03 |
| slop | 10 | 10 | 7 | 0 | 0/10 (0.0%) | 0 | 29.25 |
| technical | 5 | 5 | 5 | 0 | 0/5 (0.0%) | 0 | 11.72 |

## When the prompt actually changed

Secondary view excluding byte-identical prompts. For C against B this isolates dictations that actually received XML tags. The primary tables always include all test cases.

### mistral-medium-3-5

| Arm | Against | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- |
| B | A | 6/31/4 | 41/47 (87.2%) | 6/47 (12.8%) | 0 |
| C | A | 5/26/4 | 35/47 (74.5%) | 12/47 (25.5%) | 0 |
| D | A | 6/24/16 | 46/60 (76.7%) | 14/60 (23.3%) | 0 |
| E | A | 6/33/7 | 46/60 (76.7%) | 14/60 (23.3%) | 0 |
| F | A | 4/28/11 | 43/60 (71.7%) | 17/60 (28.3%) | 0 |
| C | B | 3/23/5 | 31/36 (86.1%) | 5/36 (13.9%) | 0 |
| D | B | 8/23/14 | 45/60 (75.0%) | 15/60 (25.0%) | 0 |
| E | B | 7/32/9 | 48/60 (80.0%) | 12/60 (20.0%) | 0 |
| F | B | 3/32/13 | 48/60 (80.0%) | 12/60 (20.0%) | 0 |

### mistral-small-2603

| Arm | Against | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- |
| B | A | 6/16/4 | 26/47 (55.3%) | 21/47 (44.7%) | 0 |
| C | A | 5/16/5 | 26/47 (55.3%) | 21/47 (44.7%) | 0 |
| D | A | 6/8/21 | 35/60 (58.3%) | 25/60 (41.7%) | 0 |
| E | A | 6/19/6 | 31/60 (51.7%) | 29/60 (48.3%) | 0 |
| F | A | 5/16/9 | 30/60 (50.0%) | 30/60 (50.0%) | 0 |
| C | B | 4/12/4 | 20/36 (55.6%) | 16/36 (44.4%) | 0 |
| D | B | 6/7/22 | 35/60 (58.3%) | 25/60 (41.7%) | 0 |
| E | B | 8/19/9 | 36/60 (60.0%) | 24/60 (40.0%) | 0 |
| F | B | 8/12/10 | 30/60 (50.0%) | 30/60 (50.0%) | 0 |

## Selection on development cases

All four two- or three-booster combinations competed against raw. F maximizes the sum of stable wins minus losses across both judges. Unstable comparisons contribute zero. Ties favor fewer total input tokens, then the order shown. Development data is excluded above.

| Combination | Judge | W/T/L | Consistent | Unstable | Invalid | Input total |
| --- | --- | --- | --- | --- | --- | --- |
| CD | mistral-medium-3-5 | 1/3/4 | 8/10 (80.0%) | 2/10 (20.0%) | 0 | 571 |
| CD | mistral-small-2603 | 0/0/2 | 2/10 (20.0%) | 8/10 (80.0%) | 0 | 571 |
| CE | mistral-medium-3-5 | 3/3/2 | 8/10 (80.0%) | 2/10 (20.0%) | 0 | 681 |
| CE | mistral-small-2603 | 1/1/2 | 4/10 (40.0%) | 6/10 (60.0%) | 0 | 681 |
| DE | mistral-medium-3-5 | 1/2/6 | 9/10 (90.0%) | 1/10 (10.0%) | 0 | 656 |
| DE | mistral-small-2603 | 0/0/4 | 4/10 (40.0%) | 6/10 (60.0%) | 0 | 656 |
| CDE | mistral-medium-3-5 | 1/2/4 | 7/10 (70.0%) | 3/10 (30.0%) | 0 | 751 |
| CDE | mistral-small-2603 | 0/0/3 | 3/10 (30.0%) | 7/10 (70.0%) | 0 | 751 |

## Test outcomes by category

### mistral-medium-3-5 against A

| Category | Arm | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- |
| ambiguous | B | 1/2/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| ambiguous | C | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| ambiguous | D | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| ambiguous | E | 0/2/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| ambiguous | F | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| bug | B | 2/3/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| bug | C | 1/3/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| bug | D | 1/3/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| bug | E | 2/2/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| bug | F | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| casual | B | 1/3/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| casual | C | 1/3/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| casual | D | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| casual | E | 1/1/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| casual | F | 1/1/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| constraints | B | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| constraints | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| constraints | D | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| constraints | E | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| constraints | F | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| correction | B | 0/4/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| correction | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| correction | D | 0/1/2 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| correction | E | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| correction | F | 0/4/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| count | B | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| count | C | 0/4/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| count | D | 0/3/2 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| count | E | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| count | F | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| lists | B | 0/4/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| lists | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| lists | D | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| lists | E | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| lists | F | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| literal | B | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| literal | C | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| literal | D | 2/2/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| literal | E | 2/2/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| literal | F | 2/0/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| short | B | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | D | 2/0/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | E | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| short | F | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| slop | B | 2/6/1 | 9/10 (90.0%) | 1/10 (10.0%) | 0 |
| slop | C | 2/4/2 | 8/10 (80.0%) | 2/10 (20.0%) | 0 |
| slop | D | 0/5/3 | 8/10 (80.0%) | 2/10 (20.0%) | 0 |
| slop | E | 1/4/2 | 7/10 (70.0%) | 3/10 (30.0%) | 0 |
| slop | F | 1/2/3 | 6/10 (60.0%) | 4/10 (40.0%) | 0 |
| technical | B | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| technical | C | 0/3/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| technical | D | 1/2/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| technical | E | 0/3/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| technical | F | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |

### mistral-medium-3-5 against B

| Category | Arm | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- |
| ambiguous | C | 0/3/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| ambiguous | D | 1/2/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| ambiguous | E | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| ambiguous | F | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| bug | C | 1/3/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| bug | D | 1/2/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| bug | E | 1/2/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| bug | F | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| casual | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| casual | D | 0/1/2 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| casual | E | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| casual | F | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| constraints | C | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| constraints | D | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| constraints | E | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| constraints | F | 0/4/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| correction | C | 1/2/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| correction | D | 1/2/2 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| correction | E | 1/3/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| correction | F | 1/3/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| count | C | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| count | D | 0/3/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| count | E | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| count | F | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| lists | C | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| lists | D | 0/3/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| lists | E | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| lists | F | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| literal | C | 1/3/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| literal | D | 2/2/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| literal | E | 2/2/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| literal | F | 2/1/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | C | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| short | D | 2/0/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | E | 1/4/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| short | F | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| slop | C | 1/5/2 | 8/10 (80.0%) | 2/10 (20.0%) | 0 |
| slop | D | 0/5/3 | 8/10 (80.0%) | 2/10 (20.0%) | 0 |
| slop | E | 1/6/3 | 10/10 (100.0%) | 0/10 (0.0%) | 0 |
| slop | F | 0/6/4 | 10/10 (100.0%) | 0/10 (0.0%) | 0 |
| technical | C | 0/4/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| technical | D | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| technical | E | 1/2/2 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| technical | F | 0/3/2 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |

### mistral-small-2603 against A

| Category | Arm | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- |
| ambiguous | B | 1/1/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| ambiguous | C | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| ambiguous | D | 0/0/2 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| ambiguous | E | 1/1/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| ambiguous | F | 0/1/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| bug | B | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| bug | C | 1/2/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| bug | D | 1/1/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| bug | E | 0/1/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| bug | F | 1/2/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| casual | B | 0/2/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| casual | C | 0/1/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| casual | D | 0/0/2 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| casual | E | 1/0/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| casual | F | 1/0/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| constraints | B | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| constraints | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| constraints | D | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| constraints | E | 1/3/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| constraints | F | 0/3/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| correction | B | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| correction | C | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| correction | D | 0/0/2 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| correction | E | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| correction | F | 1/3/1 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| count | B | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| count | C | 0/2/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| count | D | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| count | E | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| count | F | 0/0/0 | 0/5 (0.0%) | 5/5 (100.0%) | 0 |
| lists | B | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| lists | C | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| lists | D | 0/2/3 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| lists | E | 1/2/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| lists | F | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| literal | B | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| literal | C | 1/0/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| literal | D | 2/0/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| literal | E | 0/1/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| literal | F | 0/0/0 | 0/5 (0.0%) | 5/5 (100.0%) | 0 |
| short | B | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| short | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | D | 1/0/3 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | E | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| short | F | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| slop | B | 2/4/2 | 8/10 (80.0%) | 2/10 (20.0%) | 0 |
| slop | C | 1/2/4 | 7/10 (70.0%) | 3/10 (30.0%) | 0 |
| slop | D | 0/1/5 | 6/10 (60.0%) | 4/10 (40.0%) | 0 |
| slop | E | 2/2/3 | 7/10 (70.0%) | 3/10 (30.0%) | 0 |
| slop | F | 1/1/5 | 7/10 (70.0%) | 3/10 (30.0%) | 0 |
| technical | B | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| technical | C | 1/2/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| technical | D | 2/1/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| technical | E | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| technical | F | 1/1/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |

### mistral-small-2603 against B

| Category | Arm | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- |
| ambiguous | C | 1/2/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| ambiguous | D | 1/0/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| ambiguous | E | 1/2/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| ambiguous | F | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| bug | C | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| bug | D | 1/0/2 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| bug | E | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| bug | F | 0/1/2 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| casual | C | 0/0/0 | 0/5 (0.0%) | 5/5 (100.0%) | 0 |
| casual | D | 0/0/2 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| casual | E | 0/0/2 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| casual | F | 1/0/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| constraints | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| constraints | D | 0/2/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| constraints | E | 1/4/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| constraints | F | 0/2/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| correction | C | 2/1/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| correction | D | 0/0/2 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| correction | E | 1/2/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| correction | F | 1/0/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| count | C | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| count | D | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| count | E | 0/1/1 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| count | F | 0/0/0 | 0/5 (0.0%) | 5/5 (100.0%) | 0 |
| lists | C | 0/5/0 | 5/5 (100.0%) | 0/5 (0.0%) | 0 |
| lists | D | 0/1/3 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| lists | E | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| lists | F | 0/2/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| literal | C | 1/1/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| literal | D | 2/0/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| literal | E | 1/0/0 | 1/5 (20.0%) | 4/5 (80.0%) | 0 |
| literal | F | 2/0/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| short | C | 0/4/0 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | D | 1/0/3 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| short | E | 0/3/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| short | F | 1/2/0 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| slop | C | 0/5/2 | 7/10 (70.0%) | 3/10 (30.0%) | 0 |
| slop | D | 0/2/4 | 6/10 (60.0%) | 4/10 (40.0%) | 0 |
| slop | E | 2/2/3 | 7/10 (70.0%) | 3/10 (30.0%) | 0 |
| slop | F | 1/2/4 | 7/10 (70.0%) | 3/10 (30.0%) | 0 |
| technical | C | 0/2/0 | 2/5 (40.0%) | 3/5 (60.0%) | 0 |
| technical | D | 1/1/1 | 3/5 (60.0%) | 2/5 (40.0%) | 0 |
| technical | E | 1/1/2 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |
| technical | F | 1/2/1 | 4/5 (80.0%) | 1/5 (20.0%) | 0 |

## Test costs by category

| Category | Arm | N | Mean in | Mean out | Mean s | Median s | P95 s | Length | Retried |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| ambiguous | A | 5 | 18.0 | 30.0 | 0.716 | 0.665 | 0.988 | 0 | 0 |
| ambiguous | B | 5 | 26.0 | 40.2 | 0.884 | 0.746 | 1.855 | 0 | 0 |
| ambiguous | C | 5 | 31.6 | 35.2 | 0.835 | 0.648 | 1.754 | 0 | 0 |
| ambiguous | D | 5 | 33.0 | 152.2 | 2.137 | 2.150 | 3.531 | 0 | 0 |
| ambiguous | E | 5 | 44.0 | 88.8 | 1.249 | 0.571 | 4.059 | 0 | 0 |
| ambiguous | F | 5 | 49.6 | 97.4 | 1.169 | 0.857 | 3.395 | 0 | 0 |
| bug | A | 5 | 40.0 | 443.0 | 4.053 | 2.945 | 7.063 | 1 | 0 |
| bug | B | 5 | 56.6 | 392.2 | 3.620 | 2.821 | 5.898 | 0 | 0 |
| bug | C | 5 | 76.2 | 374.4 | 4.335 | 4.240 | 7.364 | 0 | 0 |
| bug | D | 5 | 63.6 | 540.8 | 4.814 | 5.788 | 6.760 | 1 | 0 |
| bug | E | 5 | 74.6 | 408.4 | 4.034 | 2.714 | 6.985 | 1 | 0 |
| bug | F | 5 | 94.2 | 464.8 | 5.910 | 3.840 | 12.209 | 1 | 0 |
| casual | A | 5 | 16.6 | 294.0 | 3.078 | 2.614 | 5.847 | 0 | 0 |
| casual | B | 5 | 14.8 | 299.2 | 3.778 | 2.032 | 8.520 | 0 | 0 |
| casual | C | 5 | 14.8 | 293.6 | 3.200 | 1.958 | 7.881 | 1 | 0 |
| casual | D | 5 | 22.2 | 609.2 | 5.624 | 5.051 | 7.716 | 1 | 0 |
| casual | E | 5 | 33.2 | 485.6 | 4.396 | 4.632 | 6.417 | 2 | 0 |
| casual | F | 5 | 33.2 | 463.2 | 4.307 | 3.726 | 7.657 | 2 | 0 |
| constraints | A | 5 | 31.8 | 79.4 | 1.308 | 0.649 | 4.107 | 0 | 0 |
| constraints | B | 5 | 44.0 | 72.8 | 0.972 | 0.564 | 2.608 | 0 | 0 |
| constraints | C | 5 | 51.8 | 64.0 | 1.208 | 0.507 | 4.010 | 0 | 0 |
| constraints | D | 5 | 51.0 | 156.8 | 1.890 | 1.209 | 4.918 | 0 | 0 |
| constraints | E | 5 | 62.0 | 72.8 | 1.105 | 0.462 | 3.735 | 0 | 0 |
| constraints | F | 5 | 69.8 | 70.2 | 1.064 | 0.566 | 3.161 | 0 | 0 |
| correction | A | 5 | 21.4 | 36.6 | 0.653 | 0.628 | 1.061 | 0 | 0 |
| correction | B | 5 | 31.4 | 35.8 | 1.032 | 0.735 | 2.117 | 0 | 0 |
| correction | C | 5 | 38.4 | 23.4 | 0.640 | 0.513 | 1.092 | 0 | 0 |
| correction | D | 5 | 38.4 | 134.6 | 1.648 | 1.592 | 2.394 | 0 | 0 |
| correction | E | 5 | 49.4 | 31.2 | 0.706 | 0.658 | 1.296 | 0 | 0 |
| correction | F | 5 | 56.4 | 26.2 | 0.791 | 0.818 | 0.950 | 0 | 0 |
| count | A | 5 | 22.8 | 421.2 | 5.522 | 3.427 | 14.994 | 2 | 0 |
| count | B | 5 | 22.8 | 421.0 | 4.090 | 3.560 | 6.767 | 2 | 0 |
| count | C | 5 | 22.8 | 421.6 | 3.988 | 3.801 | 6.495 | 2 | 0 |
| count | D | 5 | 30.0 | 573.4 | 5.695 | 5.925 | 9.930 | 2 | 0 |
| count | E | 5 | 41.0 | 390.2 | 4.294 | 4.443 | 9.870 | 0 | 0 |
| count | F | 5 | 41.0 | 404.4 | 4.761 | 5.773 | 8.107 | 0 | 0 |
| lists | A | 5 | 21.8 | 55.8 | 0.983 | 0.894 | 1.331 | 0 | 0 |
| lists | B | 5 | 21.4 | 46.2 | 0.814 | 0.727 | 1.179 | 0 | 0 |
| lists | C | 5 | 21.4 | 46.2 | 0.774 | 0.752 | 1.070 | 0 | 0 |
| lists | D | 5 | 29.4 | 141.6 | 2.111 | 2.516 | 2.728 | 0 | 0 |
| lists | E | 5 | 40.4 | 50.2 | 0.992 | 0.965 | 1.402 | 0 | 0 |
| lists | F | 5 | 40.4 | 50.4 | 0.851 | 0.758 | 1.320 | 0 | 0 |
| literal | A | 5 | 31.8 | 231.8 | 2.716 | 2.729 | 5.602 | 0 | 0 |
| literal | B | 5 | 41.6 | 296.2 | 4.013 | 3.845 | 6.422 | 0 | 0 |
| literal | C | 5 | 48.6 | 223.0 | 2.855 | 2.331 | 5.373 | 0 | 0 |
| literal | D | 5 | 48.6 | 361.8 | 23.917 | 2.719 | 108.045 | 1 | 1 |
| literal | E | 5 | 59.6 | 218.8 | 2.478 | 1.069 | 7.046 | 1 | 0 |
| literal | F | 5 | 66.6 | 228.2 | 3.008 | 2.119 | 8.624 | 0 | 0 |
| short | A | 5 | 11.6 | 49.4 | 0.784 | 0.630 | 1.233 | 0 | 0 |
| short | B | 5 | 11.0 | 47.0 | 0.773 | 0.517 | 1.364 | 0 | 0 |
| short | C | 5 | 11.0 | 48.2 | 0.904 | 0.538 | 1.829 | 0 | 0 |
| short | D | 5 | 18.0 | 202.6 | 2.310 | 2.336 | 2.902 | 0 | 0 |
| short | E | 5 | 29.0 | 50.0 | 0.848 | 0.589 | 1.449 | 0 | 0 |
| short | F | 5 | 29.0 | 50.8 | 0.880 | 0.664 | 1.442 | 0 | 0 |
| slop | A | 10 | 95.6 | 146.2 | 1.739 | 1.125 | 6.942 | 1 | 0 |
| slop | B | 10 | 108.8 | 99.1 | 1.225 | 1.113 | 2.880 | 0 | 0 |
| slop | C | 10 | 114.7 | 99.4 | 1.402 | 1.383 | 2.560 | 0 | 0 |
| slop | D | 10 | 116.1 | 248.6 | 2.650 | 1.519 | 6.777 | 1 | 0 |
| slop | E | 10 | 127.1 | 173.0 | 1.970 | 1.452 | 5.919 | 1 | 0 |
| slop | F | 10 | 133.0 | 163.4 | 12.808 | 1.468 | 105.047 | 1 | 1 |
| technical | A | 5 | 65.0 | 376.8 | 3.908 | 3.787 | 5.864 | 0 | 0 |
| technical | B | 5 | 85.4 | 375.6 | 5.242 | 3.555 | 13.293 | 0 | 0 |
| technical | C | 5 | 100.2 | 332.8 | 4.854 | 4.657 | 5.837 | 0 | 0 |
| technical | D | 5 | 92.4 | 573.8 | 5.501 | 5.892 | 7.517 | 1 | 0 |
| technical | E | 5 | 103.4 | 417.8 | 5.069 | 4.402 | 10.284 | 0 | 0 |
| technical | F | 5 | 118.2 | 343.0 | 4.088 | 3.198 | 10.256 | 1 | 0 |

## Request accounting

Includes development, test, control and repeat calls for the final protocol. Excludes pilot-only calls. A retried call contributes the final successful response’s usage only.

| Model | Calls | Prompt tokens | Answer tokens |
| --- | --- | --- | --- |
| ministral-8b-2512 | 422 | 23595 | 93747 |
| mistral-medium-3-5 | 1188 | 788080 | 42653 |
| mistral-small-2603 | 1188 | 788080 | 45095 |
