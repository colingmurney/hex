# Phase 2 Mac handoff

Build and verify `personal/gemini-options`. Application source at `62d7c672`.
Start with a clean checkout, read AGENTS.md, ios/PERSONAL.md and the two area
docs linked there. Review the changes from `09c75d9f`. Preserve both
`~/HexBaseline` and `~/HexGemini`. Reuse the existing suffix, Personal Team,
App Group and XcodeGen wrapper. Keep any credentials, IDs, logs, transcripts,
audio and screenshots out of Git. Never ask for a key in chat or the terminal.
Have the owner enter it privately. Avoid screenshots during key entry.

## Build

Run from the clean Mac checkout. If already on the correct branch, check
the commit and skip branch creation. Stop on any error. Use a fresh build
directory if the example path is taken. The helper exports committed HEAD.

```sh
cd "$HOME/Developer/hex-personal"
git fetch origin refs/heads/personal/gemini-options:refs/remotes/origin/personal/gemini-options
git switch -c personal/gemini-options origin/personal/gemini-options
git log -1 --oneline
build="$HOME/HexGeminiOptions"
bash ios/scripts/personal-baseline.sh "$(cat "$HOME/.config/hex-personal/suffix")" "$build"
cd "$build/ios"
"$HOME/.local/bin/xcodegen" generate
xcrun simctl list devices available
xcrun devicectl list devices
```

Set SIM_UDID to an available simulator ID and DEVICE_UDID to the phone's
Xcode destination ID locally. Verify generated identities against ~/HexGemini.
Run tests before installing. Keep Xcode signed in and phone unlocked.

```sh
xcodebuild test -project HEXMobile.xcodeproj -scheme HEXMobile -configuration Debug \
  -destination "id=$SIM_UDID" -derivedDataPath "$build/DerivedData" \
  -only-testing:HEXMobileTests/GeminiTranscriptionTests \
  -only-testing:HEXMobileTests/CustomVocabularySettingsTests \
  -only-testing:HEXMobileTests/WordReplacementsTests \
  -only-testing:HEXMobileTests/SoundAlikeSpellingTests \
  -only-testing:HEXMobileTests/VocabularySpellingTests \
  -only-testing:HEXMobileTests/DictationControllerTests
xcodebuild build -project HEXMobile.xcodeproj -scheme HEXMobile -configuration Debug \
  -destination "id=$DEVICE_UDID" -derivedDataPath "$build/DerivedData" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$(cat "$HOME/.config/hex-personal/team")"
xcrun devicectl device install app --device "$DEVICE_UDID" \
  "$build/DerivedData/Build/Products/Debug-iphoneos/HEX.app"
```

Expect nine Gemini tests. Check new SwiftUI controls, Swift 6 isolation,
redirect callback dispatch and warnings. The redirect test calls the Apple
delegate with a suspended task. It does not send a live redirect. Don't
chase the unrelated Phase 1 apostrophe failure. If fixes are needed, commit
minimal changes on a separate local branch and export again. No push without
owner approval.

## Acceptance in priority order

1. **Key UX first.** On a clean simulator select Gemini without a key. Local
   should remain selected after Cancel. Use a disposable dummy value offline,
   never a real secret on the simulator. Check Save key and use Gemini, Add key
   without switching, Replace saved key, Cancel, removal and relaunch. Check
   dark-on-light action contrast while the keyboard is up. Save must work after
   a failed test. Verify Keychain status and a constant mask in both modes.
   On the phone confirm the existing saved key survives the update and Manage
   › Test saved key works. Leave the real key intact. Switch engines repeatedly
   with no Save and verify persistence. Confirm all new data-sharing options
   start off, with Verbatim and Automatic selected.
2. **Direct path.** Full Access on, Keep mic warm and Live words off. Terminate
   the containing app. Test insertion in two apps and cancellation, including
   process checks. Try a 0.3 s tap and a deliberate short word. Below 400 ms
   there should be no upload. Hex may discard very short clips.
3. **Formatting and translation.** Test Verbatim with two Hex styles. Compare
   Smart with a spoken correction and a coding instruction. Check local
   replacements and that Smart skips extra style and cleanup. With the owner,
   install necessary Apple packs, choose an explicit source hint and a different
   translation target. Confirm the switch stays on and translation works.
   Successful translations skip replacements by upstream design.
4. **Privacy.** Test a language hint and Automatic. Only enable Send custom
   vocabulary if the owner agrees to share the entire active vocabulary list.
   Use harmless terms. Verify changed choices survive reopening. Confirm by
   source and tests that learned corrections are excluded. Never dump payloads.
5. **Network recovery.** Use Airplane Mode with Wi-Fi off. Retry locally off
   should display a connection error. Turn it on and repeat. The same recording
   should insert once via Local. Reconnect and verify Gemini resumes. Check
   cancellation. Never deliberately exhaust quota.
6. **App scope.** Verify app and warm sessions stay local by default. With
   owner consent enable Include app and system dictation. Try Done in Hex, a
   warm keyboard session and Control Center if available. iPhone 13 has no
   Action Button. Mark unavailable hardware untested. Check automatic stop and
   interrupted recordings stay local. Keep the app's 60-second limit distinct
   from direct keyboard's 120-second cap. Check near-cap memory if practical.

Debug markers under subsystem `hex.personal`, category `dictation`, are
`Gemini upload requested`, `Retrying Gemini recording locally`, and
`Gemini app transcription completed`. The direct keyboard uses the original
`Gemini keyboard transcription completed` marker under `anomaly.hex.mobile.keyboard`,
category `capture-probe`. Isolate test windows because connection tests also
request uploads. A missing completion alone cannot prove no upload occurred.
Use filtered diagnostics and report only sanitized findings.

Restore the owner's chosen options after tests. Return PASS, FAIL or NOT
TESTED per item, commit and build folder, test counts, new warnings, UI
observations, device evidence, memory and remaining issues. If rollback is
needed, rebuild and install from ~/HexGemini using its existing identifiers.
