# Personal Hex · Phase 1

**Next checkpoint — test Gemini on device.** Based on
[canonical dev at 7b17f790](https://github.com/anomalyco/hex/tree/7b17f790a2d7e36b7f3f51c9353c2e897855f9c2/ios).
The fork retains the [MIT notice](../LICENSE) and [acknowledgements](docs/acknowledgements.md).
GitHub Actions is disabled on the fork. Linux review and build-copy checks passed.
The 2026-12-20 Mac handoff confirmed Debug build, installation, free team signing
and App Groups at 25936edc (Xcode 27.3, iOS 27.2.1). Direct Apple Speech worked
with the app terminated, including offline, insertion in two apps, cancellation,
repeat and reopen. Both keyboards enabled together remain untested. Simulator
baseline reported 1,347 tests, 12 skips and one failure in
`AutocorrectEngineTests.testYourOwnApostropheFixesLeanItsTowardIts`.
Upstream comparison pending. Keep the original baseline build for rollback.

On this Mac use `~/.local/bin/xcodegen` (2.49.1 wrapper, not a symlink, which
can lose SettingPresets) and the installed Metal Toolchain. If missing, use
`xcodebuild -downloadComponent MetalToolchain`. For a group mismatch select
the Personal Team once in the affected target's Signing & Capabilities pane
so Xcode attaches the group. Reuse the saved team and suffix across builds.

## Mac setup

1. Check iOS under Settings › General › About. Direct recording needs iOS 26+.
   Install full stable Xcode 26 or newer with iOS support, matching the phone and
   macOS using [Apple's compatibility table](https://developer.apple.com/xcode/system-requirements).
   Prefer Xcode 26.6 for iOS 26 or a compatible Xcode 27 release for iOS 27.
   Launch it, finish component installation and add your Apple Account in Xcode ›
   Settings › Apple Accounts. Select Xcode under Settings › Locations › Command Line Tools.
2. In Terminal, with Homebrew installed, run the following once. XcodeGen 2.46.0+
   generates the project from project.yml. The helper exports committed files to a
   **new** folder outside Git and prints the IDs. Keep that folder for weekly installs.
   It changes signing identities and the app link scheme to avoid collisions with upstream.
   Use only Debug. The upstream Release audit expects upstream IDs.

```sh
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
brew install xcodegen
xcodegen --version
git clone --depth 1 --branch personal/ios-baseline https://github.com/colingmurney/hex.git hex-personal
cd hex-personal
suffix="p$(uuidgen | tr -d '-' | cut -c1-12 | tr 'A-Z' 'a-z')"
bash ios/scripts/personal-baseline.sh "$suffix" "$HOME/HexBaseline"
cd "$HOME/HexBaseline/ios"
xcodegen generate
open HEXMobile.xcodeproj
```

3. Let Swift Package Manager resolve FluidAudio. Select the blue HEXMobile project,
   then each of **HEXMobile, HEXKeyboard, HEXWidgets** under Targets › Signing &
   Capabilities. Leave automatic signing on and select the same Personal Team for
   all three. Each embedded extension needs its own signed bundle nested under
   the app ID. Skip Research. Regenerating the project can reset team selections.
4. Check **App Groups** on the app and keyboard only. Both must have the same
   checked group printed by the helper. If needed register that exact name with
   the + button. The shared Swift bridge also uses it. Changing only the Xcode
   checkbox can break setup. [Apple lists App Groups and Keychain Sharing for free
   accounts](https://developer.apple.com/help/account/reference/supported-capabilities-ios/).
   Only App Groups is in the two entitlements files today. If provisioning fails,
   check the account agreement, team, matching IDs and group registration, then
   retry automatic signing. If Xcode rejects the capability, stop and capture the
   first redacted error and target. Keep the group intact and defer any purchase.
5. Connect the unlocked iPhone by USB, trust the Mac and confirm pairing in Xcode.
   After pairing enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/)
   in Settings › Privacy & Security. Restart and confirm. Choose the **HEXMobile**
   scheme and the phone as destination. Run (⌘R) using Debug. If iOS asks to trust
   the developer, check Settings › General › VPN & Device Management. Reopen the
   same project and run again when the [seven-day profile](https://developer.apple.com/help/account/basics/about-your-developer-account)
   expires. Keep the IDs stable.

Optional simulator checks from the generated project folder use an installed simulator ID.

```sh
xcrun simctl list devices available
xcodebuild test -project HEXMobile.xcodeproj -scheme HEXMobile -destination "id=<SIM_UDID>"
```

## Phone acceptance test

- Complete onboarding, grant microphone access and let Apple speech assets finish
  downloading. Under Settings › General › Keyboard › Keyboards › Add New Keyboard,
  select the fork, then enable Allow Full Access for it. If two Hex keyboards appear,
  temporarily remove the upstream keyboard from the enabled list before adding this one.
- In Hex › Settings › Dictation › Microphone set **Keep mic warm** explicitly to
  **Off**. Leave Speech model in keyboard off. End any running warm session.
- In Notes, use the globe to choose Hex. Tap Dictate, wait for active recording,
  speak a harmless sentence and tap Done. Confirm the app stayed in Notes and text
  appeared once at the cursor. Repeat in a second supported app without sending
  anything. Cancel a third capture and confirm no insertion. With assets installed,
  repeat offline. A warm session or a switch to Hex doesn't prove direct capture.
- Record iOS and Xcode versions, signing outcome, app launch, keyboard visibility,
  direct recording, insertion and cancellation results. Omit device IDs, audio,
  dictated content and credentials. Simulator success cannot establish these results.

## Integration notes and remaining work

- [Project](project.yml) targets iOS 18+, Swift 6 and FluidAudio 0.18.5. HEXMobile
  embeds HEXKeyboard and HEXWidgets. HEXActivity supports Live Activities.
  HEXShared supplies the pipeline, App Group preferences and KeyboardBridge commands
  and snapshots. The app's SpeechEngineChoice handles Apple Speech, Parakeet and
  older on-device recognition. Warm sessions use the app's audio engine.
- [Direct capture](docs/dictation.md) uses KeyboardWebCapture's hidden WKWebView
  and getUserMedia under the app's microphone permission. This workaround can break
  across OS updates. [Full Access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard)
  permits networking and shared writes. It grants no normal keyboard microphone API.
  Preserve Open Hex and warm sessions. Hex estimates 60–90 MB extension limits,
  varying by device, and checks 32/24 MiB free for first/repeat starts. The 5 GiB
  physical RAM threshold for Parakeet excludes a 4 GB phone but doesn't gate capture.
- KeyboardLocalDictation.finishRecording closes a temporary PCM16 WAV. Route
  explicit cloud jobs there before KeyboardTranscription.transcribe in KeyboardParakeet.swift
  (optional Cohere, Parakeet, then Apple). Keep DictationPipeline formatting and
  KeyboardViewController's document checks and textDocumentProxy.insertText.
  Hiding can finalize audio, hold text or leave a recording for recovery. Keep
  recovered jobs local. Never upload cancelled or interrupted captures automatically.
- After acceptance, verify the dedicated Gemini Transcribe 1 API and free tier
  against official docs. Test with nonpersonal audio and no developer instruction.
  Add opt-in provider/model preferences, separate Test and Save, and a shared
  Keychain item for app and keyboard only. Update local-only privacy copy before
  enabling uploads. Send only selected audio, bound memory and time below Hex's
  120-second watchdog, handle cancellation and sanitized errors, then retest both
  engines on the phone. No API key is needed for this baseline.
