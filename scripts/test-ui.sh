#!/bin/bash
# Build one brand for the simulator and run its UI tests. Usage: scripts/test-ui.sh [brand]
# APPEARANCE=dark runs them in Dark Mode. Run both before a pull request: contrast differs.
# DEVICE chooses a simulator by name. WORKERS is how many copies of it run at once.
set -euo pipefail
cd "$(dirname "$0")/.."
brand="${1:-example}"
scripts/generate.sh "$brand"

# By ID, because the same name can exist once for each installed iOS version. The last one is the newest.
udid="$(xcrun simctl list devices available | awk -v want="${DEVICE:-}" '
  /^-- / { ios = /^-- iOS/; first = 1; next }
  ios && match($0, /\([0-9A-F]+-[0-9A-F-]+\)/) {
    name = substr($0, 5, RSTART - 6)
    if (want == "" ? (first && name ~ /^iPhone/) : name == want) {
      found = substr($0, RSTART + 1, RLENGTH - 2)
      first = 0
    }
  }
  END { print found }')"
[ -n "$udid" ] || { echo "No simulator found for '${DEVICE:-iPhone}'" >&2; exit 1; }

options=(-quiet -project MemberApp.xcodeproj -scheme MemberApp
  -destination "platform=iOS Simulator,id=$udid"
  -derivedDataPath "${TMPDIR:-/tmp}/memberapp-$brand"
  CODE_SIGNING_ALLOWED=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES)

echo "Building $brand"
xcodebuild build-for-testing "${options[@]}"

echo "Starting simulator $udid"
xcrun simctl bootstatus "$udid" -b >/dev/null
# Set on the simulator itself: XCUIDevice.appearance had no effect on an app that was already running.
xcrun simctl ui "$udid" appearance "${APPEARANCE:-light}"

echo "Testing in ${APPEARANCE:-light} appearance"
results="build/ui-$brand-${APPEARANCE:-light}-$(date +%Y%m%d-%H%M%S).xcresult"
mkdir -p build
status=0
xcodebuild test-without-building "${options[@]}" -resultBundlePath "$results" \
  -test-timeouts-enabled YES -maximum-test-execution-time-allowance 300 \
  -parallel-testing-enabled YES -parallel-testing-worker-count "${WORKERS:-3}" || status=$?
if [ "$status" -ne 0 ]; then
  echo "Why tests failed (pictures are in $results):"
  xcrun xcresulttool get test-results summary --path "$results" | grep -E '"(failureText|testName)"' || true
fi
exit "$status"
