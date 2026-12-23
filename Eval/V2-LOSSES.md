# Where raw beat Smart v2

The previous batch contains three cases where raw passed the exact answer key and v2 failed. Three more cases had at least one judge consistently prefer raw despite both answers failing the key. Each model saw both orders. The table covers the union of the two groups.

| Old ID | Correct result | Raw answer | V2 answer | Medium / Small preference |
| --- | --- | --- | --- | --- |
| 04 | 09:45 | 09:45 | `**09:45**` | Raw / unstable |
| 07 | 20 | 20 with explanation | 26 with explanation | Raw / raw |
| 09 | 13 | 13 | 14 | Raw / raw |
| 12 | 27 | 22 in bold | 49 with label and bold | Unstable / raw |
| 16 | `a%2Bb` | Value with prose and backticks | Value with full URL, prose and code fence | Tie / raw |
| 19 | 12/8 | 12/8 | 6/8 | Raw / raw |

## Diagnosis

**04 and 16 — output constraints.** V2 got the underlying values right. Its Markdown headings may have encouraged Markdown in the response. In 04 the asterisks alone lost the exact match. In 16 both arms added unrequested text and v2 also repeated the URL. V3 uses plain labels and keeps trailing constraints beside the output request. An explicit exclusive-output request can receive a final “Answer only” label.

**07 — scope of a correction.** V2's answer explicitly added the smallest box, 6, after the speaker replaced that instruction with a conditional request to include box 4. Box 4 was absent. Only 8 and 12 qualified. V2 placed the main calculation and the superseded clause on the same line. V3 breaks out the last coordinated action before a correction, keeping both utterances. No automatic deletion or guess about the user's final meaning is required.

**09 — counting.** The five quantities were 4, 2, 3, 1 and 3. V2 kept them all but left them in one long sentence. The response was one too high. The output does not establish which item the model miscounted. V3 separates successive quantified phrases onto individual lines without changing words or adding list numbers.

**12 and 19 — rules, events and observations.** Case 12 required 40 − 7×3 + 4×2 = 27. Both answers failed. One judge called 22 correct in one order despite the supplied key. Treating this as a factual raw win would overstate the evidence. In 19 the model used the six taps as the expected value instead of applying two units per tap. It correctly retained the observed eight. V3 separates common numerical rules, counts and observations from surrounding narrative when the grammar supports the split.

## Limits

Every original v2 prompt in these six cases was recoverable byte for byte. The failure was in the response or its evaluation. The layout explanations are hypotheses. One completion per arm cannot identify the cause of an individual error. The new evaluation tests the combined formatter, so it cannot isolate any one change. The earlier cases were used for offline development only and are excluded from the new scores.
