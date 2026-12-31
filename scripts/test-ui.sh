#!/bin/bash
# Build one brand for the simulator and run its UI tests. Usage: scripts/test-ui.sh [brand]
set -euo pipefail
cd "$(dirname "$0")/.."
brand="${1:-example}"
scripts/generate.sh "$brand"
device="${DEVICE:-$(xcrun simctl list devices available | sed -nE 's/^ +(iPhone [^(]*[^ (]) \([0-9A-F-]+\).*/\1/p' | head -1)}"
exec xcodebuild test -quiet -project MemberApp.xcodeproj -scheme MemberApp \
  -destination "platform=iOS Simulator,name=$device" \
  -derivedDataPath "${TMPDIR:-/tmp}/memberapp-$brand" \
  CODE_SIGNING_ALLOWED=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
