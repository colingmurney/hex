# Phase 2 Mac handoff

The installed `personal/gemini-settings-polish` checkpoint is `bf764039`.
For renewal use [the existing build](PERSONAL.md#renewal-and-rollback).
The steps below are for a fresh verification build.
Start with a clean checkout, read AGENTS.md, ios/PERSONAL.md and the two area
docs linked there. Review the changes from `4d5407e5`. Preserve
`~/HexBaseline`, `~/HexGemini` `~/HexGeminiOptions` and `~/HexGeminiPolish`. Reuse the existing suffix, Personal Team,
App Group and XcodeGen wrapper. Keep any credentials, IDs, logs, transcripts,
audio and screenshots out of Git. Never ask for a key in chat or the terminal.
Have the owner enter it privately. Avoid screenshots during key entry.

## Build

Run from the clean Mac checkout. If already on the correct branch, check
the commit and skip branch creation. Stop on any error. Use a fresh build
directory if the example path is taken. The helper exports committed HEAD.

```sh
cd "$HOME/Developer/hex-personal"
git fetch origin refs/heads/personal/gemini-settings-polish:refs/remotes/origin/personal/gemini-settings-polish
git switch --detach bf7640391158af34e252d50f5a8d8e6e46e30866
git log -1 --oneline
build="$HOME/HexGeminiPolish-Rebuild"
bash ios/scripts/personal-baseline.sh "$(cat "$HOME/.config/hex-personal/suffix")" "$build"
cd "$build/ios"
"$HOME/.local/bin/xcodegen" generate
xcrun simctl list devices available
xcrun devicectl list devices
```

Set SIM_UDID to an available simulator ID and DEVICE_UDID to the phone's
Xcode destination ID locally. Verify generated identities against ~/HexGeminiOptions.
Use a clean simulator before onboarding. Shared settings caused capitalization
failures in `testCustomVocabularyAppliesOnlyWhenCaptured` and
`testCleanupRunsBeforeFormattingOnlyWhenCapturedAndSkipsVerbatim` on both
4d5407e5 and the polish branch. The clean run passed all 133 selected tests.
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

Expect ten Gemini tests. Check new SwiftUI controls, Swift 6 isolation,
redirect callback dispatch and warnings. The redirect test calls the Apple
delegate with a suspended task. It does not send a live redirect. Don't
chase the unrelated Phase 1 apostrophe failure. If fixes are needed, commit
minimal changes on a separate local branch and export again. No push without
owner approval.

## Acceptance in priority order

1. On a clean simulator verify that Save key is visible and disabled before
   entry, including whitespace. Rapidly tap Gemini then Add key. The first
   sheet must stay Save key and use Gemini. Cancel must leave Local selected.
   Use dummy values in the simulator only. Verify the action remains legible
   with the keyboard up. Check replacement and removal there. Keep the real
   phone key intact. Verify existing option values survive the update.
2. Check that Hex formatting and Gemini Smart are clearly distinct from the
   Style picker. Expand Gemini options. Check active vocabulary sharing,
   retry, app scope and hint summaries at iPhone 13 width. Confirm the scope
   remains visible while collapsed. Check a language hint and Automatic.
3. Compare the in-app result label with the Debug markers for an explicit
   app dictation with app scope off and on, and an offline local retry.
   Changing settings afterwards should leave the old result label intact.
4. With app terminated and Keep mic warm off, confirm direct dictation and
   insertion. Test an explicit Custom vocabulary › Word replacements pair
   (quibble → kwibble) mid-sentence with translation off. Try both formatting
   modes. Confirm translation with installed packs and check the setting after
   reopening. Keep test terms harmless and avoid sharing any new private terms.
5. If practical test remaining coverage from the last session. Try warm mic,
   Control Center, cancellation during retry, automatic stop, interruption and
   near-cap memory (60 s app, 120 s keyboard). The iPhone 13 has no Action
   Button. Do not deliberately exhaust quota. Mark missing coverage untested.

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
needed, rebuild and install from ~/HexGeminiOptions using its existing identifiers.
