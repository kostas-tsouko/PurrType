# PurrType privacy

## Recording and transcription

PurrType buffers microphone samples in memory for transcription and recovery. It does not intentionally save audio recordings. macOS manages virtual memory and may swap memory to disk.

- **On this Mac** downloads model files when needed. After setup, transcription can run offline. PurrType processes speech locally in this mode.
- **Cloud** streams audio over an encrypted WebSocket to Mistral and sends the written forms of your voice keywords as vocabulary hints. Mistral receives your API key for authentication. Keys saved through Settings live in macOS Keychain. Development environment variables can override them.
- **Auto** starts locally. If a key is available and memory pressure rises, PurrType can offer cloud processing. Accepting saves consent for future low-memory takes. Select On this Mac to keep transcription local.
- **Fallback** may load or download the local model and retry a failed cloud take. Audio already transmitted remains subject to Mistral’s processing policies.
- **AI polish** is off by default. When enabled on a cloud take in Clean mode, the app may send the cleaned transcript to Mistral Small if recognized fillers remain. Local validation rejects edits outside its rules. Review important wording.

## Text delivery and storage

PurrType keeps recent text in memory for recovery. Paste and copy operations can put text on the system clipboard. Clipboard managers, Universal Clipboard and the receiving app may retain or sync that text. Voice keywords are stored as plaintext JSON in UserDefaults. Avoid putting secrets in them.

Accessibility lets PurrType inspect the focused field and deliver text. The app blocks recognized terminal apps and detected secure fields. With unverified paste enabled, it may send a paste shortcut without identifying the destination field. Use copy-only mode for sensitive workflows.

## Diagnostics

The app keeps recent technical events in memory. Development logging can also write events to the system log. PurrType does not automatically upload diagnostics.

The app can write a session marker, exception stack symbols and MetricKit counts to `~/Library/Application Support/PurrType/`. Older crash files may contain exception reasons. Reports indicate whether a crash file exists and omit its contents.

Export writes a report to the Desktop. Copy places one on the clipboard. Reports include system details, permission states, engine choices, timing and recent events. Review them before sharing, especially in public issues.
