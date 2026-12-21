# Personal Hex · Phase 2

**Installed checkpoint bf764039** in `~/HexGeminiPolish` (2026-12-21).
The Mac handoff reported 133/133 selected tests on a clean simulator,
including 10 Gemini tests. The installed build includes the Mac switch
tint and padding fix, confirmed in the simulator and on the iPhone 13.
The owner confirmed settings and key retention, engine labels, and an
explicit word replacement. Both formatting modes were covered by unit test.
Use Manage › Remove saved key to clear the credential. Reinstallation
preserved it during testing.

**Remaining checks** include a language hint, translation setting persistence,
the result label after offline retry, warm sessions, Control Center, interruption,
automatic stop, retry cancellation and near-limit memory. No Action Button
on this phone. See [Mac checks](MAC-HANDOFF.md), [settings](docs/settings-and-home.md)
and [dictation](docs/dictation.md).

**Earlier build 4d5407e5** in ~/HexGeminiOptions. The Dec 20–21 Mac handoff
reported 132 selected simulator tests passing, including all nine Gemini tests.
The physical iPhone 13 ran 17 direct Gemini completions with the app terminated,
one keyboard process, no memory warnings and a 38.6 MB peak. Keychain retention,
engine switching, Smart, Casual and Polished, English to French translation,
offline retry and the opt-in app route worked. Key removal was simulator-only.
Vocabulary benefit remains unproven. Smart can rewrite instructions, and
Gemini verbatim omitted some fillers in testing.

## Phase 1 results

**MVP verified on iPhone 13 on 2026-12-20.** Forked from
[dev at 7b17f790](https://github.com/anomalyco/hex/tree/7b17f790a2d7e36b7f3f51c9353c2e897855f9c2/ios).
Keep the [MIT notice](../LICENSE) and [acknowledgements](docs/acknowledgements.md).
Actions disabled. Debug only. The upstream Release audit expects upstream IDs.

- **Local baseline** at 25936edc confirmed by the 2026-12-20 Mac handoff.
  Xcode 27.3 and iOS 27.2.1, free team signing and App Groups passed. Direct
  Apple Speech worked with Hex terminated, offline, including insertion in two
  apps, cancellation, repeat and reopen. Both keyboards enabled together remain
  untested. Simulator reported 1,347 tests, 12 skipped and one failure in
  `AutocorrectEngineTests.testYourOwnApostropheFixesLeanItsTowardIts`.
  Upstream comparison pending.
- **Gemini MVP** at [bc421389](https://github.com/colingmurney/hex/commit/bc42138986c4effab8cddcae8773af7fdd2445b6)
  includes the Mac fix to the URLSession redirect delegate signature. Mac
  handoff confirmed 4/4 focused simulator tests, signed device install,
  synthetic test, Keychain save and reuse, and 10 keyboard completions with
  the containing app terminated. Insertion in two apps, cancellation, repeat,
  reopening, preview off/in bar, offline errors, switching back to Local and
  returning to Gemini passed. The owner confirmed offline Local dictation.
- **Debug observations** included 0.64–1.10 s after Done for 2–16 s clips,
  3.84 s for 54.9 s, a 45.8 MB peak footprint and no memory warnings or
  keyboard restarts. In Phase 1 a 0.3 s tap reached Gemini and failures required
  a new dictation. These observations do not establish safety near the cap.

## Renewal and rollback

The first profiles expire 2026-12-27. From the existing build folder use
the device build and install commands below with the saved team, same IDs
and unlocked phone. Skip export and project generation for renewal.

```sh
build="$HOME/HexGeminiPolish"
cd "$build/ios"
xcrun devicectl list devices
```

## Recreating the verified Phase 2 build from Git

Start from a clean checkout. Fetch the feature branch explicitly even in a
single-branch clone. Keep the original baseline folder for rollback. The new
build uses the same IDs and updates the installed personal app in place.
Keep the suffix, team, device identifiers and key outside Git.

```sh
cd "$HOME/Developer/hex-personal"
git fetch origin refs/heads/personal/gemini-settings-polish:refs/remotes/origin/personal/gemini-settings-polish
git switch --detach bf7640391158af34e252d50f5a8d8e6e46e30866
build="$HOME/HexGeminiPolish-Rebuild"
bash ios/scripts/personal-baseline.sh "$(cat "$HOME/.config/hex-personal/suffix")" "$build"
cd "$build/ios"
"$HOME/.local/bin/xcodegen" generate
xcrun simctl list devices available
xcrun devicectl list devices
```

This pins the verified source. Use a fresh directory for each new export. The script
exports committed HEAD only. Stop if export fails. Set SIM_UDID and DEVICE_UDID
locally from the lists above (use the Xcode destination ID for the phone).
Keep Xcode signed in and the paired phone connected and unlocked.

```sh
xcodebuild test -project HEXMobile.xcodeproj -scheme HEXMobile -configuration Debug \
  -destination "id=$SIM_UDID" -derivedDataPath "$build/DerivedData" \
  -only-testing:HEXMobileTests/GeminiTranscriptionTests
xcodebuild build -project HEXMobile.xcodeproj -scheme HEXMobile -configuration Debug \
  -destination "id=$DEVICE_UDID" -derivedDataPath "$build/DerivedData" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$(cat "$HOME/.config/hex-personal/team")"
xcrun devicectl device install app --device "$DEVICE_UDID" \
  "$build/DerivedData/Build/Products/Debug-iphoneos/HEX.app"
```

For renewal after [seven days](https://developer.apple.com/help/account/basics/about-your-developer-account),
repeat build and install with the same folder and identifiers. For Phase 1 rollback set
`build="$HOME/HexGemini"`, change to its ios directory and rebuild and install.

## Basic acceptance on the phone

1. Open Hex Fork › Dictation. Set Keep mic warm and Live words off for testing.
   Ensure Settings › General › Keyboard › Keyboards › Hex Fork Keyboard has
   Full Access. Verify Local first. Leave Speech model in keyboard off.
2. Select Gemini Transcribe 1. Enter the key privately on the phone. Test sends
   synthetic speech and doesn't save. Save separately, reopen and use Manage
   › Test saved key to check the Keychain read. Save works independently of Test.
3. Terminate the containing app. Dictate harmless speech in Notes and a second
   app. Confirm no app launch, one insertion at the cursor and the Debug marker
   `Gemini keyboard transcription completed` in the keyboard capture log or
   device console. This distinguishes cloud success from local recognition.
4. Test cancellation, repeated captures, dismissal, offline error and returning
   to Local while offline. Check for process restarts or memory warnings.
   Report pass/fail and sanitized errors only. No credentials, audio, transcripts
   or full logs. If the free tier is used, avoid sensitive speech.

## First-time setup and design

Use [compatible full Xcode](https://developer.apple.com/xcode/system-requirements)
with iOS support, Metal Toolchain (`xcodebuild -downloadComponent MetalToolchain`)
and XcodeGen 2.46+ (2.49.1 wrapper here, a symlink can lose SettingPresets).
Sign in, pair by USB and enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/).
For a fresh installation only, supply a unique lowercase alphanumeric suffix
starting with a letter (6–25 characters) and keep it. Open HEXMobile.xcodeproj.
Select Personal Team and automatic signing once for HEXMobile, HEXKeyboard and
HEXWidgets. Check the printed group in app and keyboard. If CLI signing reports
a mismatch, selecting the team in Xcode on that target can attach the group.

- [Direct dictation](docs/dictation.md) uses WebKit getUserMedia on iOS 26+.
  Preserve the warm app fallback and 32/24 MiB headroom checks. The Parakeet
  RAM requirement does not gate Gemini. The two-minute cap bounds base64 memory.
- [Settings](docs/settings-and-home.md) put the model in shared defaults and
  [share a Keychain item via the existing App Group](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps).
- [Google Transcribe](https://aistudio.google.com/docs/transcribe) uses
  POST /v1beta/interactions with x-goog-api-key, inline audio/wav, Verbatim or Smart
  and store=false. Only completed model output is accepted. No developer prompt.
  [Free tier](https://aistudio.google.com/docs/models/gemini-transcribe-1)
  data may be used for product improvement even with interaction storage off.
  [Published free limits](https://aistudio.google.com/docs/rate-limits#gemini-transcribe-1)
  are 30 requests/minute, 100,000 tokens/minute and 300 requests/day per
  project at review. Check AI Studio for the active project limits.
