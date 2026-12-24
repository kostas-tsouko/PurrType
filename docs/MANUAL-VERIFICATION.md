# Manual verification checklist (hardware scenarios)

Automated coverage lives in `bash test.sh` — 26 groups covering cleanup,
content validation, polish safety (adversarial rewrites), the transcript
processor, delivery routing, the engine router, stream reliability
(including 4-minute takes, early EOS, replay, frame mismatch, silent audio,
hallucination guards), cancellation, packetizing, resampling and paste
policies. The scenarios below need real hardware, permissions or network and
are **manually verified** — run them before tagging a release. Build and
install with `bash run.sh` first. Automated and manual coverage are
deliberately kept distinct: a green suite does not prove these pass.

## Microphone and audio

- [ ] **Bluetooth mic disconnect mid-take**: start dictation on a BT headset,
  turn the headset off while speaking. Expected: the take ends interrupted
  ("Check microphone" / bubble); no partial text is auto-pasted; the next
  take works after reconnecting.
- [ ] **Mic permission denied**: revoke Microphone access in System Settings
  › Privacy & Security, then start dictation. Expected: Settings opens on the
  microphone card; no recording starts.
- [ ] **Silent take**: record ~5 seconds of silence. Expected: "No speech" /
  "Didn't hear anything" feedback; nothing is pasted.
- [ ] **4-minute limit**: dictate continuously past 4 minutes. Expected: the
  take stops at the limit with the "4 min limit" bubble; text is not
  auto-pasted. (The stream-level 240 s path is automated; the UI timer
  enforcement is manual.)

## Sleep, wake and focus

- [ ] **Sleep mid-take**: start dictation, sleep the Mac (lid close). Expected:
  on wake the take is discarded; no stale paste on the next take.
- [ ] **App switch mid-take**: start dictation, click another app before
  stopping. Expected: "Focus changed" — text goes to the copy bubble, never
  to the other app. (Routing logic automated in `Tests/ProcessorTests.swift`;
  the workspace-notification wiring is manual.)
- [ ] **Space switch mid-take**: same expectation as app switch.

## Permissions

- [ ] **Accessibility revoked while running**: remove PurrType in System
  Settings › Privacy & Security › Accessibility, then dictate into a text
  field. Expected: no verified paste; copy bubble or blind-paste refusal;
  Settings shows the denied state within ~1 s (permission watcher).
- [ ] **Post-events denied**: deny the keyboard-events prompt. Expected:
  verified paste falls back to the app's Edit → Paste menu where available;
  blind paste reports "Post denied".
- [ ] **Secure input field** (password field): dictate while focused.
  Expected: refused — nothing is typed or pasted.

## Cloud engine (needs a Mistral API key)

- [ ] **Cloud menu readiness** — Select Cloud with a valid key and restart. With the local model unloaded, verify Start dictation is enabled. Start from the menu, finish in a blank document, then repeat with the shortcut. Verify Mic test is available with microphone permission.
- [ ] **Cloud take happy path**: cloud mode with key; dictate. Expected: fast
  transcript; "Cloud · Voxtral 3.1" shown in the menu.
- [ ] **Network drop mid-take**: start a cloud take, disable Wi-Fi while
  speaking. Expected: automatic fallback to on-device Voxtral (model reloads
  if unloaded); Settings feedback notes the fallback; the dictation is not
  lost. (Fallback logic lives in `TranscriptionRunner`; actor-level path is
  manual.)
- [ ] **Cloud timeout / server error**: block api.mistral.ai and dictate in
  cloud mode. Expected: fallback as above within the watchdog window (~45 s);
  no lost dictation.
- [ ] **AI polish rejection**: enable AI polish, dictate a sloppy passage
  containing "do not send to alice send to bob". Expected: diagnostics show
  `polish rejected … ordered=false`; the delivered text keeps the original
  order (Clean output). (Gate logic automated in `Tests/PolishSafetyTests.swift`
  and `Tests/ProcessorTests.swift`; the live model round-trip is manual.)

## Paste safety

- [ ] **Clipboard restore mode**: enable "Restore my old clipboard after
  paste", copy something else, then dictate-paste. Expected: the dictated
  text arrives correctly and the previous clipboard content is restored
  afterwards (the staged clipboard is held until the paste is consumed).
- [ ] **Terminal denylist**: focus a terminal, enable auto-paste everywhere,
  dictate. Expected: refused — nothing is pasted into the terminal.
