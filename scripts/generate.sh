#!/bin/bash
# Write MemberApp.xcodeproj for one brand. Usage: scripts/generate.sh [brand]
set -euo pipefail
cd "$(dirname "$0")/.."
export BRAND="${1:-pdxhackerspace}"
[ -f "Config/Brands/$BRAND/space.json" ] || { echo "No brand '$BRAND' in Config/Brands" >&2; exit 1; }
xcodegen generate --quiet
# Keep the committed dependency versions when the project is regenerated.
resolved=MemberApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$resolved"
[ -f Package.resolved ] && cp Package.resolved "$resolved/"
echo "MemberApp.xcodeproj is ready for $BRAND"
