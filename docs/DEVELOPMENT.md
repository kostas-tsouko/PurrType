# Developing PurrType

Use an Apple silicon Mac, macOS 14 or newer and full Xcode with Swift 6.3 or later. Run commands from the repository root. Check the active toolchain with `xcodebuild -version` and `swift --version`.

## First run

1. Run `bash test.sh`. The tests use fixtures and injected responses. You can run them before downloading the speech model or configuring a key.
2. Quit PurrType from the cat menu before installing a changed build. Run `bash run.sh`. The script can reuse a matching installation. Otherwise it tests, builds, signs and replaces `~/Applications/PurrType.app`. Allow network access for package resolution and the initial model download.
3. Grant microphone access. Enable Accessibility for automatic delivery. With ad-hoc signing you may need to grant permissions again after rebuilding.
4. Open an empty TextEdit document and dictate a short phrase. Check the transcript, the stop indicator and where the text landed.

For optional cloud tests, enter a Mistral key in Settings. Use a disposable phrase and review [what gets transmitted](../PRIVACY.md). Cloud usage can incur API charges.

## How to change one behavior

Start with [the case studies](ENGINEERING.md). Find the decision in [the architecture reference](ARCHITECTURE.md), then reproduce the failure with a small fixture before changing code.

- Routing decisions belong in `Engine.swift`. Exercise them in `Tests/EngineTests.swift`.
- Streaming failures belong in `Tests/ReliabilityTests.swift`. A mock decoder can finish early even when more audio arrives.
- For AI polish, use `Tests/ProcessorTests.swift` to check call counts and fallback. Use `Tests/PolishSafetyTests.swift` to challenge the validator directly.

The current runner joins selected Swift files and top-level fixtures into an executable script. A new fixture must invoke its checks. Add new dependencies to both runner branches where appropriate. The separate cleanup invocation catches accidental dependencies on the rest of the app.

Run `bash test.sh` and `git diff --check` before submitting. Include the failing input, expected behavior, observed result and [manual checks](MANUAL-VERIFICATION.md) in the pull request. CI also checks dependency resolution, the native build and packaging. See [release instructions](RELEASING.md).
