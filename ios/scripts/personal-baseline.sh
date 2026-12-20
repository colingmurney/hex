#!/bin/bash
# Export a signing-only Debug build tree. Leave the checkout and upstream IDs intact.
set -euo pipefail
cd "$(dirname "$0")/../.."
if [[ $# != 2 || ! $1 =~ ^[a-z][a-z0-9]{5,24}$ ]]; then
    echo "Usage: $0 uniqueLowercaseSuffix newBuildDirectory" >&2
    exit 2
fi
out=$2
mkdir "$out"
git archive HEAD ios app/AppIcon.icon tests/fixtures/vocabulary/audio/term-hex-1.wav \
    tests/fixtures/hex-words src/dictation/cleanup/v2/fixtures scripts/audit-ios-privacy.{sh,py} |
    tar -xf - -C "$out"
cd "$out/ios"
python3 - "$1" <<'PY'
from pathlib import Path
import sys

suffix = sys.argv[1]
base = "org.personal.hex." + suffix
scheme = "hex-dictation-" + suffix

def replace(path, old, new, count=1):
    path = Path(path)
    source = path.read_text()
    if source.count(old) != count:
        sys.exit(f"Upstream identity changed in {path}. Check the build copy before proceeding.")
    path.write_text(source.replace(old, new))

replace("project.yml", "CFBundleDisplayName: Hex\n", "CFBundleDisplayName: Hex Fork\n", 2)
replace("project.yml", "CFBundleDisplayName: Hex Keyboard\n", "CFBundleDisplayName: Hex Fork Keyboard\n")
for path in ("HEXMobile/Onboarding.swift", "HEXMobile/KeyboardSetup.swift"):
    replace(path, 'title: "Hex Keyboard"', 'title: "Hex Fork Keyboard"')
replace("HEXMobile/Onboarding.swift", "›  Hex Keyboard  ›", "›  Hex Fork Keyboard  ›")
replace("project.yml", "    DEVELOPMENT_TEAM: 5NZ4Q7NXJ4\n", "")
replace("project.yml", "PRODUCT_BUNDLE_IDENTIFIER: anomaly.hex.mobile",
        "PRODUCT_BUNDLE_IDENTIFIER: " + base, 8)
replace("HEXMobile/KeyboardSetup.swift", '"anomaly.hex.mobile.', f'"{base}.', 2)
for path in ("HEXMobile/HEXMobile.entitlements", "HEXKeyboard/HEXKeyboard.entitlements",
             "HEXShared/KeyboardBridge.swift"):
    replace(path, "group.anomaly.hex.mobile", "group." + base)
# Avoid routing Open Hex to an installed upstream copy.
replace("project.yml", " - hex-dictation\n", " - " + scheme + "\n")
replace("HEXMobile/Info.plist", ">hex-dictation<", ">" + scheme + "<")
for path, count in (("HEXShared/KeyboardBridge.swift", 2), ("HEXShared/KeyboardParakeetSettings.swift", 1),
                    ("HEXMobileTests/KeyboardBridgeTests.swift", 6), ("HEXMobileTests/HexInboxTests.swift", 1)):
    replace(path, '"hex-dictation', '"' + scheme, count)
print(f"App ID {base}   App Group group.{base}")
PY
echo "Build copy ready in $PWD"
