# Performance measurements

## Local Clean processing

Apple M1 MacBook Air, 8 GB unified memory, Swift 6.3.2, optimized build. Run `bash scripts/benchmark-clean.sh` from the repository root. The [fixture](../scripts/benchmark-clean.swift) repeats one debugging prompt with an empty custom vocabulary. Each row excludes one warm-up and measures 101 calls to `FinalText.prepare` with a monotonic clock.

| Input words | Median | 95th percentile |
| ---: | ---: | ---: |
| 35 | 0.89 ms | 1.04 ms |
| 175 | 5.56 ms | 5.65 ms |
| 350 | 14.74 ms | 14.93 ms |

The measurements cover text cleanup and validation. Speech recognition, model loading, network time and paste are outside the measured interval. Repetition limits how well this fixture represents spontaneous speech.

## End-to-end protocol

The README video has edited timing. A comparable local versus cloud measurement still needs matched audio and reference transcripts.

1. Record consented 10, 30 and 60 second clips. Manually transcribe each one. Keep recordings, keys and personal text outside Git.
2. Use identical PCM samples for both engines. Record the model revision, network conditions, memory pressure and streaming delay. Disable optional polish and custom vocabulary. Confirm the actual engine and report fallbacks separately.
3. Run at least five trials per clip and engine. Separate launch-to-ready with the model cached from subsequent warm starts. Record initial download separately.
4. Measure stop-to-delivery and peak process memory. Report sample counts, median latency, failures, retries and unverified pastes. Compare raw recognition against the references using a fixed normalization policy. Word error rate is the sum of substitutions, deletions and insertions divided by reference word count.
