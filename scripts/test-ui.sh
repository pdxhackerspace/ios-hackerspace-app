#!/bin/bash
# Build one brand for the simulator and run its UI tests. Usage: scripts/test-ui.sh [brand]
# APPEARANCE=dark runs them in Dark Mode. Run both before a pull request: contrast differs.
set -euo pipefail
cd "$(dirname "$0")/.."
brand="${1:-example}"
scripts/generate.sh "$brand"
device="${DEVICE:-$(xcrun simctl list devices available | sed -nE 's/^ +(iPhone [^(]*[^ (]) \([0-9A-F-]+\).*/\1/p' | head -1)}"
# Set on the simulator itself: XCUIDevice.appearance had no effect on an app that was already running.
xcrun simctl bootstatus "$device" -b >/dev/null
xcrun simctl ui "$device" appearance "${APPEARANCE:-light}"
exec xcodebuild test -quiet -project MemberApp.xcodeproj -scheme MemberApp \
  -destination "platform=iOS Simulator,name=$device" \
  -derivedDataPath "${TMPDIR:-/tmp}/memberapp-$brand" \
  -parallel-testing-enabled YES -parallel-testing-worker-count "${WORKERS:-3}" \
  CODE_SIGNING_ALLOWED=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
