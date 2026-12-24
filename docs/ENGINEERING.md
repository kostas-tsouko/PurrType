# How a dictation travels through PurrType

Follow one request through [Voice.swift](../Sources/PurrTypeVoice/Voice.swift). Search for `begin(held:`, `finish()` and `complete(`. These correspond to starting capture, closing the audio input and handling the result.

```mermaid
flowchart TD
    A[Shortcut or menu] --> B[EngineRouter chooses the engine]
    B --> C[Microphone captures PCM]
    C --> D{TranscriptionRunner}
    D -->|local| E[Speech actor and MLX]
    D -->|cloud| F[CloudSpeech WebSocket]
    F -->|failure| E
    F --> G[TranscriptProcessor]
    E --> G
    G --> H[DeliveryRouter]
    H --> I[Focused field or review bubble]
```

The app delegate runs on the main actor because it owns windows, focus and UI state. The Speech actor isolates the mutable model. An actor serializes access to its isolated state, but an await can let another task run. A session UUID lets the app reject a late result after cancellation. [SessionFlow.swift](../Sources/PurrTypeVoice/SessionFlow.swift) also checks the order of recording, draining, transcription, formatting and delivery.

## 1. When a long dictation stopped mid-sentence

The decoder could signal end of speech while the microphone still had audio. A partial sentence looked plausible, so checking for a nonempty string missed the failure.

At Stop, the app seals the feed and drains queued samples. The resampler can still hold a tail. [DictationStream.finish](../Sources/PurrTypeVoice/DictationStream.swift) includes flushed samples and checks the expected frame count. A frame mismatch is a capture failure. If the samples are present but decoding ended early, the app can retry.

PurrType retains 16 kHz mono samples. Four minutes of Float32 audio takes about 15 MB. That buys one replay in shorter chunks, with cuts near quiet windows. A replay can still produce wrong words. Replayed and incomplete results require review.

**Try it.** Find `MockStream` and `last word` in [ReliabilityTests](../Tests/ReliabilityTests.swift). Identify which assertion proves the ending survived and which prevents an automatic paste. Then find the repeated-failure case. Why would an unlimited retry loop be worse?

## 2. Why a high percentage of matching words was unsafe

Compare “send only to Alice” with “send to Alice”. One deletion changes who may receive the message. Even perfect word counts can miss changes to signs and operators.

[TranscriptProcessor](../Sources/PurrTypeVoice/TranscriptProcessor.swift) runs deterministic cleanup first. On eligible cloud takes it checks for removable fillers before spending a text-model call. The same rules limit what the model can delete. [ContentCheck](../Sources/PurrTypeVoice/FinalText.swift) checks the proposed edit against the exact text sent to the model. A failed check or request keeps the Clean result. The cost is rejecting some helpful edits. A transcription mistake that happened upstream can still survive.

**Try it.** Read [PolishSafetyTests](../Tests/PolishSafetyTests.swift) for an unsafe deletion and [ProcessorTests](../Tests/ProcessorTests.swift) for the injected model response. Explain how a test can prove the model was skipped without making an API request.

## 3. Why cloud readiness differs from local readiness

On an 8 GB Mac, the OS, applications and local model share physical memory. Explicit Cloud can unload the local model. Auto keeps it available for fallback and consults saved consent under memory pressure. The trade-off is memory use versus reload delay. The application responds to OS pressure signals. macOS controls swap.

Previously the menu treated an unloaded model as a reason to retry loading, including when Cloud was configured. The shortcut could already start in this state. [EngineRouter](../Sources/PurrTypeVoice/Engine.swift) chooses a route first. Its availability check asks whether that route can start. A configured key permits a cloud attempt. The service can still fail.

[TranscriptionRunner](../Sources/PurrTypeVoice/TranscriptionRunner.swift) uses the untouched feed if the connection fails before consumption. After consumption, it uses buffered samples because a second reader cannot rewind the stream. Reloading the model can cost time or fail if the model is unavailable.

**Try it.** Predict the menu action for Cloud with a key and no local model, then remove the key and vary the loading flag. Check [EngineTests](../Tests/EngineTests.swift). The tests exercise the decision table. Use [manual verification](MANUAL-VERIFICATION.md) for the actual menu, network and microphone.
