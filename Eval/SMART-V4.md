# Adaptive Smart v4 on 20 new extreme dictations

**Keep the existing default.** Smart v4 achieved 10/20 exact answers versus 9/20 raw. That is one additional exact response, **+5 percentage points** or +11.1% relative to raw’s nine passes. The net difference is statistically inconclusive. The three gains fixed presentation requirements, and both regressions changed a correct answer to an incorrect one. This does not support advertising better reasoning or a general percentage improvement.

| Mode | Exact full response | Correct final value on manual review | Verdict on this set |
| --- | --- | --- | --- |
| Raw | 9/20 (45%) | 13/20 (65%) | Most correct underlying values, several extra wrappers or explanations |
| Smart v2 | 10/20 (50%) | 12/20 (60%) | Tied v4 on strict scoring |
| Smart v3 | 12/20 (60%) | 12/20 (60%) | Highest strict score, too small a sample to establish superiority |
| Smart v4 | 10/20 (50%) | 11/20 (55%) | No measurable advantage over raw, v2 or v3 |

The exact key was fixed before generation. The second column of scores is a post-run, unblinded diagnostic. It ignores presentation only when the intended final value is unambiguous. It adds 41, 47, 54 and 58 for raw, 47 and 58 for v2, none for v3 and 58 for v4. A decoded URL, changed order or incorrect list member still fails. On this check, v4 trails raw by 10 points. All 80 primary answers were reviewed against their keys. No key or score was edited.

## All five changes versus raw

| Case | Expected | Raw response | V4 response | Review |
| --- | --- | --- | --- | --- |
| 41 | `KIWI/FIG` | `**KIWI / FIG**` | `KIWI/FIG` | Both picked the corrected pair. V4 obeyed the spacing and exact-response requirements. |
| 47 | `QT` | Explanation ending in bold QT | `QT` | Both selected letters one and four. Only v4 returned the letters alone. |
| 54 | `zo%20zo` | Correct value in backticks | `zo%20zo` | Paragraph breaks preserved the literal URL. V4 omitted the unwanted backticks. |
| 43 | `17:35` | `17:35` | `18:35` | Subtracting 35 minutes from 18:10 crosses the hour. The actual question was grouped with a tangent. |
| 46 | `birch` | `birch` | `lime` | Birch fits seven with a lift. Lime fits only five. V4 kept the capacity rule and all numbers, yet the answer violated it. |

The XML route tied raw on 7 of 17 exact passes per arm. The one net gain came from case 54 on the paragraph route. These groups contain different tasks. They cannot establish that either presentation caused the result. V4 also lost three v3 passes (43, 46, 50) and recovered one (51). Against v2 it gained 47 and 54 and lost 43 and 46.

## Remaining failures

| Case | Independent check | Observed error |
| --- | --- | --- |
| 42 | Seven copies × four pages = 28 | All failed. V4 returned 36, consistent with the superseded nine copies. |
| 44 | Silver, silver, red produces `pine pine ash` | Every arm used the button name “silver” in the middle. |
| 45 | First surviving even digits in original order are `6,4,8` | Raw and v3 sorted them. V2 omitted 4. V4 gave words and included two. |
| 49 | Six boxes × five + three loose − ten = 23 | Every arm returned 35. |
| 50 | 135 available minutes − 20 − 10 = 105 | Only v3 passed. Raw and v4 gave 100. V2 gave 35. |
| 52 | Three microphones × two + four controllers + eight spare = 18 | All failed. V2 gave 32 and the other arms gave 30. |
| 58 | Updating the board yields `[7,1,6]` | Every arm added a forbidden code fence. V3 also changed the last value. |
| 59 | Ten successes × three − four penalties gives `26/4` | All arms got the failure count and missed the point total. |

Every arm passed 48, 53, 55, 56, 57 and 60. All arms except v3 passed 51, which requires four baskets for forty apples at eleven per basket.

## Blind judgment and cost

Both judges consistently favored v4 on 41, 47 and 54, and raw on 43 and 46. On 45 both answers failed. Medium called it a tie and Small preferred raw. Small also changed its verdict across orders on 44 and 59, so those two pairs are excluded from its win/tie/loss counts. Case 44 is a useful warning because the two answer strings were identical. Medium recorded 3 wins, 15 ties and 2 losses versus raw. Small recorded 3 wins, 12 ties and 3 losses. Neither provides convincing evidence of a general gain.

All five v4 repeats were identical at temperature zero. V2 changed text on two of five probes (45 and 49). Both judges repeated the same valid vote on four of four probes, although Small changed the wording of one assessment. The full set of swapped votes shows more variability than the repeat probes alone.

V4 used 162.6 mean input tokens versus 132.2 for raw, roughly 23% more. Average answer length fell from 10.8 to 4.6 tokens. The local v4 formatter averaged 10.32 ms in the evaluation executable. Median total time was 427 ms versus 424 ms raw. Network and server variation make this unsuitable for a speed claim.

For a new experiment, test a narrower change that isolates the speaker’s own final output instruction using only a blank line. Compare it to the same boundaries with XML on the same unseen prompts. Keep the final-value check separate from strict compliance and include realistic free-form tasks. There is no basis here for changing the app default.

## What changed in the app

Smart v4 is an optional text mode. It calls no model and adds no dependency. It uses the same literal-aware segmentation as v2, merges weak verb boundaries into the surrounding passage and keeps final response restrictions together. It leaves unsupported or casual input alone. For simple requests or text containing XML-sensitive characters, it can replace separating spaces with blank lines. For prompts with mixed material such as input, corrections, asides with requests or multiple constraints, it can insert paired XML-style tags. The tags delimit sections and are not intended to form a standalone XML document.

The Swift validator checks the recorded tags, reconstructs the original bytes, checks literal spans and walks the content graph. Failure sends the original text through the existing fallback. The Python harness independently removes only permitted tags and verifies ordered token reachability and exact reconstruction. No filler removal, reasoning prompt, generated list numbers or inferred answers are part of v4. The guarantee applies to the transcript after any user vocabulary replacements. The benchmark used an empty vocabulary and did not measure audio transcription accuracy.

## Why test selective XML

Mistral recommends clear section boundaries and explicit output requirements. Anthropic recommends tagging mixed instructions and data. V4 emphasizes the speaker's own output instruction without adding another demand. [Mistral prompting guide](https://docs.mistral.ai/inference/prompting) · [Anthropic prompting guide](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices)

Formatting effects vary across models in few-shot experiments. Those studies do not establish that XML improves short dictated prompts. PurrType’s earlier 60-case test also found no measurable advantage from switching headings to XML. This experiment evaluates the complete adaptive policy. A separate randomized comparison using identical boundaries would be needed to isolate XML. [Sclar et al., ICLR 2024](https://arxiv.org/abs/2310.11324)

## Preserving words and preserving intent

All 20 v4 prompts were changed. Seventeen used XML and three used paragraph breaks. All 60 formatted versions across v2–v4 recovered the exact original bytes. No validation failures occurred. Additional local checks on 110 earlier dictations also found exact recovery for v4. One of 18 historical prose cases, k05, gained a paragraph break before a prohibition. It stayed unnumbered. On new case 48, all four arms correctly counted two named edits despite the speaker forecasting three or four.

The tags can still suggest a misleading interpretation. In 42, “no wait” forms its own correction block before “scratch that”. In 43, the final question sits inside context. In 48, a story about how many videos is tagged as a request. In 50, “do not overlap” describes the breaks but begins a request block. In 52, “never going through that again” starts another. These are boundary errors even when the answer happened to be right. I left the formatter and the keys frozen.

## Experimental limits

The sample contains 20 new synthetic English run-ons and only short exact-answer tasks. Two exceed 200 words. The formatter and scoring code were hashed before writing the cases. The new data and keys were hashed before making calls. The same author designed the formatter and test set. There was one scored generation per prompt per arm, plus repeat probes. The separate judges share the same model provider as the answerer. The results cannot establish performance on free-form writing, general coding work, other models or actual customer dictations. Each prompt changes the overall success rate by five percentage points. A small gain on this sample would need independent replication.

# Full benchmark tables

20 synthetic English run-ons of 96–210 words each. One scored response per arm and prompt from `ministral-8b-2512`. All API calls used temperature zero.

## Exact task completion

Every speaker explicitly requested a precise, short response. A pass requires the entire response to match the answer key after trimming outer whitespace. Extra text, altered case, wrong punctuation, a wrong answer or a truncated completion fails. No partial credit. Only the judges saw the key.

| Category | Raw | Smart v2 | Smart v3 | Smart v4 |
| --- | --- | --- | --- | --- |
| All | 9/20 (45%) | 10/20 (50%) | 12/20 (60%) | 10/20 (50%) |
| constraints | 2/4 (50%) | 2/4 (50%) | 3/4 (75%) | 2/4 (50%) |
| correction | 1/4 (25%) | 2/4 (50%) | 2/4 (50%) | 1/4 (25%) |
| literals | 3/4 (75%) | 3/4 (75%) | 4/4 (100%) | 4/4 (100%) |
| multipart | 2/4 (50%) | 2/4 (50%) | 2/4 (50%) | 2/4 (50%) |
| quantities | 1/4 (25%) | 1/4 (25%) | 1/4 (25%) | 1/4 (25%) |

| V4 vs | New passes | Lost passes | Unchanged | Point change | Relative change | Exact p | Holm p |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Raw | 3 | 2 | 15 | +5.0 | +11.1% | 1.0000 | 1.0000 |
| Smart v2 | 2 | 2 | 16 | +0.0 | +0.0% | 1.0000 | 1.0000 |
| Smart v3 | 1 | 3 | 16 | -10.0 | -16.7% | 0.6250 | 1.0000 |

Relative change divides the net gain in passes by baseline passes. The percentage-point difference divides it by all prompts. The exact two-sided paired test uses only changed outcomes, with Holm adjustment across the reported comparisons. One case moves the overall score by five points. This is a small development benchmark. The formatter was frozen before the new dictations were written. It cannot establish an improvement on arbitrary prompts or other models.

## Content and cost

The byte test removes only recorded headings and rejoins contiguous spans with the original space. It is intentionally stricter than the token graph. A capitalization change can fail the byte test. The independent graph checks ordered tokens with recorded presentation cues and apostrophes. The production validator remains enabled. No vocabulary substitutions or boosters were configured.

| Mode | Changed | Exact recovery | Graph pass | Rejected | Other fallback |
| --- | --- | --- | --- | --- | --- |
| Smart v2 | 20 | 20 | 20 | 0/20 | 0 |
| Smart v3 | 20 | 20 | 20 | 0/20 | 0 |
| Smart v4 | 20 | 20 | 20 | 0/20 | 0 |

| Mode | Mean in | Mean out | Local ms | Mean s | Median s | P95 s | Capped | Retried |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Raw | 132.2 | 10.8 | 0.00 | 0.515 | 0.424 | 0.660 | 0 | 0 |
| Smart v2 | 155.8 | 12.9 | 9.89 | 0.497 | 0.421 | 0.923 | 0 | 0 |
| Smart v3 | 153.0 | 4.6 | 10.63 | 0.564 | 0.419 | 0.902 | 0 | 0 |
| Smart v4 | 162.6 | 4.6 | 10.32 | 0.442 | 0.427 | 0.575 | 0 | 0 |

Tokens are provider counts. Time adds local formatting and the API call through decoding, including retries. It excludes transcription, compilation, queueing and judging. P95 uses nearest rank.

## Blind comparisons

Each judge saw the original request, the answer key and two anonymous answers in both orders. W/T/L counts only consistent challenger wins, ties and losses. Unstable includes conflicting orders and tie-versus-preference. Invalid pairs are separate. A tie can mean both answers failed. These preferences do not change the exact scores.

### mistral-medium-3-5

| Category | Challenger | Baseline | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- | --- |
| All | Smart v2 | Raw | 1/17/0 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| All | Smart v3 | Raw | 4/13/2 | 19/20 (95.0%) | 1/20 (5.0%) | 0 |
| All | Smart v4 | Raw | 3/15/2 | 20/20 (100.0%) | 0/20 (0.0%) | 0 |
| All | Smart v3 | Smart v2 | 3/15/2 | 20/20 (100.0%) | 0/20 (0.0%) | 0 |
| All | Smart v4 | Smart v2 | 2/15/2 | 19/20 (95.0%) | 1/20 (5.0%) | 0 |
| All | Smart v4 | Smart v3 | 2/14/3 | 19/20 (95.0%) | 1/20 (5.0%) | 0 |
| constraints | Smart v2 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v3 | Raw | 1/2/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| constraints | Smart v4 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v3 | Smart v2 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v4 | Smart v2 | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v4 | Smart v3 | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| correction | Smart v2 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v3 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v4 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v3 | Smart v2 | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v4 | Smart v2 | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| correction | Smart v4 | Smart v3 | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v2 | Raw | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| literals | Smart v3 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v4 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v3 | Smart v2 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v4 | Smart v2 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v4 | Smart v3 | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v2 | Raw | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v3 | Raw | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v4 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v3 | Smart v2 | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v4 | Smart v2 | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v4 | Smart v3 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v2 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v3 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v4 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v3 | Smart v2 | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v4 | Smart v2 | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v4 | Smart v3 | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |

### mistral-small-2603

| Category | Challenger | Baseline | W/T/L | Consistent | Unstable | Invalid |
| --- | --- | --- | --- | --- | --- | --- |
| All | Smart v2 | Raw | 1/13/2 | 16/20 (80.0%) | 4/20 (20.0%) | 0 |
| All | Smart v3 | Raw | 4/11/2 | 17/20 (85.0%) | 3/20 (15.0%) | 0 |
| All | Smart v4 | Raw | 3/12/3 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| All | Smart v3 | Smart v2 | 4/12/2 | 18/20 (90.0%) | 2/20 (10.0%) | 0 |
| All | Smart v4 | Smart v2 | 2/12/2 | 16/20 (80.0%) | 4/20 (20.0%) | 0 |
| All | Smart v4 | Smart v3 | 2/14/4 | 20/20 (100.0%) | 0/20 (0.0%) | 0 |
| constraints | Smart v2 | Raw | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v3 | Raw | 1/2/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| constraints | Smart v4 | Raw | 1/1/2 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v3 | Smart v2 | 2/2/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| constraints | Smart v4 | Smart v2 | 1/1/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| constraints | Smart v4 | Smart v3 | 0/2/2 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v2 | Raw | 1/1/0 | 2/4 (50.0%) | 2/4 (50.0%) | 0 |
| correction | Smart v3 | Raw | 1/2/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| correction | Smart v4 | Raw | 1/1/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| correction | Smart v3 | Smart v2 | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| correction | Smart v4 | Smart v2 | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| correction | Smart v4 | Smart v3 | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v2 | Raw | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| literals | Smart v3 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v4 | Raw | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v3 | Smart v2 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v4 | Smart v2 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| literals | Smart v4 | Smart v3 | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v2 | Raw | 0/3/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| multipart | Smart v3 | Raw | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v4 | Raw | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v3 | Smart v2 | 0/2/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v4 | Smart v2 | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| multipart | Smart v4 | Smart v3 | 1/3/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v2 | Raw | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| quantities | Smart v3 | Raw | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v4 | Raw | 0/4/0 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |
| quantities | Smart v3 | Smart v2 | 1/1/1 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| quantities | Smart v4 | Smart v2 | 0/3/0 | 3/4 (75.0%) | 1/4 (25.0%) | 0 |
| quantities | Smart v4 | Smart v3 | 1/2/1 | 4/4 (100.0%) | 0/4 (0.0%) | 0 |

### Cross-model disagreement

| Challenger | Baseline | Both stable | Disagree | Opposite winners | Other |
| --- | --- | --- | --- | --- | --- |
| Smart v2 | Raw | 15 | 1 | 0 | 5 |
| Smart v3 | Raw | 17 | 0 | 0 | 3 |
| Smart v4 | Raw | 18 | 1 | 0 | 2 |
| Smart v3 | Smart v2 | 18 | 1 | 0 | 2 |
| Smart v4 | Smart v2 | 15 | 0 | 0 | 5 |
| Smart v4 | Smart v3 | 19 | 0 | 0 | 1 |

## Identical-request repeats

The first case of each category was repeated for each answer arm. Judge probes repeated the same order on every fifth raw-versus-Smart v2 case. These additional calls are excluded from primary scores.

| Mode or judge | Repeats | Exact text | Same valid vote |
| --- | --- | --- | --- |
| Raw | 5 | 5 | — |
| Smart v2 | 5 | 3 | — |
| Smart v3 | 5 | 5 | — |
| Smart v4 | 5 | 5 | — |
| mistral-medium-3-5 | 4 | 4 | 4 |
| mistral-small-2603 | 4 | 3 | 4 |

## Per-case results

| ID | Category | Words | Raw | Smart v2 | Smart v3 | Smart v4 |
| --- | --- | --- | --- | --- | --- | --- |
| 41 | correction | 129 | Fail | Pass | Pass | Pass |
| 42 | correction | 111 | Fail | Fail | Fail | Fail |
| 43 | correction | 130 | Pass | Pass | Pass | Fail |
| 44 | correction | 113 | Fail | Fail | Fail | Fail |
| 45 | constraints | 121 | Fail | Fail | Fail | Fail |
| 46 | constraints | 120 | Pass | Pass | Pass | Fail |
| 47 | constraints | 115 | Fail | Fail | Pass | Pass |
| 48 | constraints | 119 | Pass | Pass | Pass | Pass |
| 49 | quantities | 113 | Fail | Fail | Fail | Fail |
| 50 | quantities | 106 | Fail | Fail | Pass | Fail |
| 51 | quantities | 111 | Pass | Pass | Fail | Pass |
| 52 | quantities | 113 | Fail | Fail | Fail | Fail |
| 53 | literals | 100 | Pass | Pass | Pass | Pass |
| 54 | literals | 96 | Fail | Fail | Pass | Pass |
| 55 | literals | 103 | Pass | Pass | Pass | Pass |
| 56 | literals | 111 | Pass | Pass | Pass | Pass |
| 57 | multipart | 206 | Pass | Pass | Pass | Pass |
| 58 | multipart | 112 | Fail | Fail | Fail | Fail |
| 59 | multipart | 113 | Fail | Fail | Fail | Fail |
| 60 | multipart | 210 | Pass | Pass | Pass | Pass |

## Costs and validation by category

| Category | Mode | Mean in | Mean out | Local ms | Mean s | Median s | P95 s | Capped | Retried |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| constraints | Raw | 125.8 | 33.2 | 0.00 | 0.803 | 0.618 | 1.662 | 0 | 0 |
| constraints | Smart v2 | 147.8 | 46.0 | 9.23 | 0.677 | 0.627 | 1.162 | 0 | 0 |
| constraints | Smart v3 | 145.5 | 3.5 | 10.04 | 0.380 | 0.385 | 0.414 | 0 | 0 |
| constraints | Smart v4 | 158.5 | 3.8 | 9.89 | 0.483 | 0.509 | 0.575 | 0 | 0 |
| correction | Raw | 127.8 | 5.5 | 0.00 | 0.479 | 0.431 | 0.660 | 0 | 0 |
| correction | Smart v2 | 155.8 | 5.0 | 10.88 | 0.434 | 0.378 | 0.622 | 0 | 0 |
| correction | Smart v3 | 152.8 | 5.0 | 11.40 | 0.564 | 0.496 | 0.902 | 0 | 0 |
| correction | Smart v4 | 172.0 | 4.8 | 11.34 | 0.381 | 0.385 | 0.429 | 0 | 0 |
| literals | Raw | 125.8 | 5.5 | 0.00 | 0.486 | 0.452 | 0.637 | 0 | 0 |
| literals | Smart v2 | 144.8 | 4.2 | 8.36 | 0.423 | 0.419 | 0.503 | 0 | 0 |
| literals | Smart v3 | 142.8 | 5.0 | 9.10 | 0.875 | 0.522 | 2.064 | 0 | 0 |
| literals | Smart v4 | 143.5 | 5.0 | 8.53 | 0.437 | 0.453 | 0.518 | 0 | 0 |
| multipart | Raw | 165.8 | 6.5 | 0.00 | 0.430 | 0.421 | 0.492 | 0 | 0 |
| multipart | Smart v2 | 194.2 | 6.8 | 12.49 | 0.503 | 0.507 | 0.643 | 0 | 0 |
| multipart | Smart v3 | 189.0 | 6.5 | 13.40 | 0.504 | 0.512 | 0.606 | 0 | 0 |
| multipart | Smart v4 | 201.2 | 6.5 | 13.13 | 0.465 | 0.464 | 0.519 | 0 | 0 |
| quantities | Raw | 116.2 | 3.0 | 0.00 | 0.379 | 0.379 | 0.425 | 0 | 0 |
| quantities | Smart v2 | 136.8 | 2.8 | 8.49 | 0.447 | 0.407 | 0.652 | 0 | 0 |
| quantities | Smart v3 | 135.0 | 3.0 | 9.19 | 0.496 | 0.418 | 0.736 | 0 | 0 |
| quantities | Smart v4 | 137.5 | 3.0 | 8.73 | 0.444 | 0.399 | 0.658 | 0 | 0 |

| Category | Mode | Rejected | Other fallback | Graph failures |
| --- | --- | --- | --- | --- |
| constraints | Smart v2 | 0/4 | 0 | 0 |
| constraints | Smart v3 | 0/4 | 0 | 0 |
| constraints | Smart v4 | 0/4 | 0 | 0 |
| correction | Smart v2 | 0/4 | 0 | 0 |
| correction | Smart v3 | 0/4 | 0 | 0 |
| correction | Smart v4 | 0/4 | 0 | 0 |
| literals | Smart v2 | 0/4 | 0 | 0 |
| literals | Smart v3 | 0/4 | 0 | 0 |
| literals | Smart v4 | 0/4 | 0 | 0 |
| multipart | Smart v2 | 0/4 | 0 | 0 |
| multipart | Smart v3 | 0/4 | 0 | 0 |
| multipart | Smart v4 | 0/4 | 0 | 0 |
| quantities | Smart v2 | 0/4 | 0 | 0 |
| quantities | Smart v3 | 0/4 | 0 | 0 |
| quantities | Smart v4 | 0/4 | 0 | 0 |

## Adaptive routing

| Route | Cases | Raw | Smart v2 | Smart v3 | Smart v4 |
| --- | --- | --- | --- | --- | --- |
| XML | 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 52, 55, 56, 57, 58, 59, 60 | 7/17 (41%) | 8/17 (47%) | 10/17 (59%) | 7/17 (41%) |
| Paragraphs | 51, 53, 54 | 2/3 (67%) | 2/3 (67%) | 2/3 (67%) | 3/3 (100%) |

The route depends on the input. Comparing these groups cannot isolate the effect of XML.
