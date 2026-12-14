# Wispr Note

A native, offline iPhone voice workspace inspired by Remote Wispr. One microphone accepts Thai, English and mixed speech through **OpenThai 2.1 ASR Offline**. Optional translation uses **ChindaMT 0.8B**. The app includes a companion keyboard and a local Records page.

## Open on your M1 iMac

Requirements: macOS with full Xcode 16 or newer and its iOS SDK, Python 3.10+ (3.11 recommended), CMake, Git, roughly 15 GB of free working space, and internet for this one-time setup. The installed app operates offline. The development target is iOS 17+, iPhone only; iPhone 16 is the intended physical test device.

```bash
git clone https://github.com/amornj/wispr-note.git
cd wispr-note
brew install cmake python@3.11
PYTHON=python3.11 bash scripts/bootstrap.sh
cp Local.xcconfig.example Local.xcconfig
open WisprNote.xcodeproj
```

1. In `Local.xcconfig`, set your Apple team, a unique bundle prefix, and a unique App Group identifier.
2. In Xcode, select **WisprNote → Signing & Capabilities**. Select your team, enable automatic signing and register that App Group. Do the same for **WisprKeyboard**, using the **same group**.
3. A signing team with the App Groups capability is required for communication with the keyboard. Free Personal Team provisioning may not support this capability. The containing app can be developed independently, but the keyboard workflow requires correctly provisioned entitlements.
4. Connect the iPhone, enable Developer Mode if Xcode requests it, choose the **WisprNote** scheme and your phone, and press Run.
5. Allow Microphone access. Open Settings within Wispr Note for keyboard setup.

The checked-in `.xcodeproj` needs no project generator installation. Bootstrap regenerates it deterministically with Python. `Vendor/`, `Libraries/*.xcframework` and multi-GB weights are build inputs, excluded from Git. **Bootstrap actually downloads, verifies and converts the weights into `WisprNote/Resources/Models`, which Xcode copies into the main application bundle.** There is no on-phone download, remote PC, server, API key, native Apple recognition fallback, or Whisper tiny.

If setup stops part-way, run it again. Verified downloads are reused. A normal Xcode build fails if either real model is absent or does not match the generated manifest. The first setup can take substantial time and bandwidth. The Python converter maps one tensor at a time instead of loading a multi-GB PyTorch model into RAM.

To reuse the model files already prepared in the Windows project, copy **both** `WisprNote/Resources/Models` and `WisprNote/Resources/Licenses` into the Mac checkout. Then run `bash scripts/bootstrap.sh --skip-models` to build only the Apple libraries, followed by `python3 scripts/models.py verify`. Do not copy Windows `.build` caches to the Mac.

A successful GitHub Actions run also provides `apple-native-runtimes` as an artifact. Its tar archive preserves executable permissions. Extract `apple-native-runtimes.tar.gz` into `Libraries/` to reuse the iPhone and arm64 Simulator frameworks; with the verified model resources copied too, you can open the Xcode project directly. Source builds remain reproducible through bootstrap.

## Use

- Tap the microphone, speak naturally, and tap Stop. OpenThai produces the final transcript after recording stops. Thai mode preserves English words in mixed speech; no spoken-language buttons are shown.
- Edit text, Copy, Save to Records, or choose Translation. Translation direction is explicit and does not select a speech recognizer. A transcript edit invalidates its old translation.
- Records groups notes by date and supports search, editing, selection, copying, sharing, delete and undo. Main-app notes are saved explicitly. Successful keyboard dictations are saved automatically. Audio is not saved.
- Before a keyboard dictation replaces the workspace, an unsaved workspace draft is saved to Records. If saving fails, keyboard recording does not begin and the draft is preserved.
- Recordings are capped at five minutes. Audio is resampled to continuous 16 kHz mono and split at quiet boundaries into chunks of at most 28 seconds. This is a recording model; it does not generate live draft text.

## Dictate into another app

iOS custom keyboard extensions cannot access the microphone, even with Full Access. The main app owns the microphone and both models; the keyboard contains only its interface and a small shared-file protocol.

1. iPhone Settings → General → Keyboard → Keyboards → Add New Keyboard → **Wispr Note**.
2. Select Wispr Note in that list and enable **Allow Full Access**. Full Access is required to write commands to the shared App Group; this app does not send your text over a network.
3. In Wispr Note → Settings, start a keyboard session for 1, 5 or 15 minutes.
4. Return to the app where you want to type, hold the globe key, and choose **Wispr Note**.
5. Tap Dictate, speak, then Stop. The final mixed-language transcript is inserted and saved to Records.

The microphone remains active for the chosen session, including while the app is backgrounded. iOS displays its orange microphone indicator. Audio outside actual dictation is discarded. Ending a session cancels unfinished dictation; reaching the timeout during dictation finishes that recording before releasing the microphone. Calls, route changes and memory warnings stop the session. Restart explicitly in Wispr Note after an interruption.

If you hide the keyboard during processing, use **Insert** on return; the app avoids automatically inserting an old result after switching fields. An unfinished recording continues until stopped, cancelled or its five-minute recording limit. There is no private URL-opening or host-app identification workaround: reopening the app to arm a session is a deliberate step. Secure/password fields, phone pads, and apps that disable third-party keyboards use the system keyboard.

### Performance limits to validate on the phone

The baseline uses CPU/Accelerate for both models, including the foreground app. iOS disallows Metal GPU work while an app is backgrounded; a foreground GPU benchmark does not establish keyboard performance. The two model contexts are released between recognition and translation to reduce peak memory. Q8 OpenThai and Q4 Chinda require roughly 1.5–1.8 GB for model storage; the exact manifest reports real files. Runtime memory and latency are larger than weight size and need physical iPhone measurement. Long recordings may take significant processing time. Keep the app open for long standalone notes; iOS grants only a finite processing window after it backgrounds without a live keyboard session.

This repository's CI compiles the iPhone app and keyboard, tests the shared protocol and storage, and tests the real converted models through the native C bridges on a Linux CPU. This does **not** validate iPhone audio routing, background execution, provisioning, battery use, or accuracy on your voice. See [the device checklist](docs/DEVICE-TESTING.md).

## Develop

```bash
swift test
python3 -m unittest discover -s Tests/Python -v
python3 scripts/typecheck_ios.py  # quick app + keyboard check with the iPhone SDK
python3 scripts/generate_project.py  # after adding/removing source files
.venv/bin/python scripts/models.py verify
```

The app uses SwiftUI and AVAudioEngine. `Shared/` contains the App Group protocol, `Core/` contains the Foundation-only note and chunking logic, `WisprKeyboard/` contains the extension, and `Native/` contains C bridges. Native runtimes are built as isolated dynamic frameworks so their separate GGML implementations do not collide. No model inference runs in the keyboard extension.

Do not commit your `Local.xcconfig`, signing files, notes, model downloads or credentials. Model versions, original checkpoint identity and runtime source revisions are locked in [models.lock.json](models.lock.json).

## Licensing

App source: MIT. OpenThai weights and derivatives: OpenThai Community License 1.1, including its attribution and commercial-use conditions. ChindaMT: Apache 2.0. Native runtimes: MIT with their bundled notices. Bootstrap packages original model licenses and modification notices in the installed app. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
