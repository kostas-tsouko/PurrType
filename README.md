<div align="center">
  <img src="docs/images/logo.png" alt="PurrType pixel cat" width="104"/>
  <h1>PurrType</h1>
  <p>Voice dictation for Apple silicon Macs. Runs locally by default.</p>
</div>

Click a text field, hold **Control + Option + Space**, speak, then release to paste. The purple cat shows when the microphone is listening.

[![Watch PurrType dictate a debugging prompt into Apple Notes](docs/images/purrtype-preview.gif)](docs/images/purrtype-demo.mp4)

[Watch the 20-second demo with sound](docs/images/purrtype-demo.mp4) · Cloud 3.1 in Apple Notes. The dictation footage is sped up to match the added voiceover. The paste plays at normal speed.

## Features

- **Clean** removes common hesitations and tidies punctuation and paragraphs. **Verbatim** skips cleanup.
- **Voice keywords** let you supply preferred spellings for names and technical terms.
- **Delivery** uses macOS Accessibility and the clipboard. Review important text before sending. Optional unverified paste can target a sensitive field.

## Install from source

Development build for macOS 14 or later on Apple silicon. Install Xcode with Swift 6.3 or later and quit any running copy of PurrType.

```sh
git clone https://github.com/kostas-tsouko/PurrType.git
cd PurrType
bash run.sh
```

The script tests, builds, locally signs and installs the app in `~/Applications`. The build is unnotarized. Grant Microphone access to dictate and Accessibility access for automatic paste. The first local model download is about 3.15 GB. See [development setup](docs/DEVELOPMENT.md).

## Choose an engine

| Mode | Where speech goes | Requirements |
| --- | --- | --- |
| On this Mac (default) | Voxtral Mini 4B Realtime via MLX | Works offline after model setup |
| Cloud 3.1 | Mistral receives audio and vocabulary hints | Internet and your Mistral API key |
| Auto | Local unless memory pressure is high and you have approved cloud use | Saves your choice for future sessions |

Optional AI polish can send cleaned text to Mistral on cloud takes. PurrType checks proposed changes locally. See [privacy and data handling](PRIVACY.md).

## Performance and engineering

[Benchmarks](docs/BENCHMARKS.md) · [Engineering case studies](docs/ENGINEERING.md) · [Architecture](docs/ARCHITECTURE.md)

## Testing and contributing

Run `bash test.sh` for deterministic tests. For changes involving the microphone, focus or network, follow [manual verification](docs/MANUAL-VERIFICATION.md). Include reproduction steps and test results in your pull request.

## License

[Business Source License 1.1](LICENSE). Personal, non-commercial use is permitted. See the license for commercial terms.
