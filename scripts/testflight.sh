#!/bin/bash
# Build one brand and send it to TestFlight. Usage: scripts/testflight.sh [brand]
# CHECK_ONLY=1 builds and signs it, and does not send it.
# Uses the Apple account signed in to Xcode, or an App Store Connect key if ASC_KEY_PATH, ASC_KEY_ID and
# ASC_ISSUER_ID are set. Inviting testers and submitting for review stay manual. See docs/releasing.md.
set -euo pipefail
if [ -n "${ASC_KEY_PATH:-}" ]; then
  [ -f "$ASC_KEY_PATH" ] || { echo "There is no key file at $ASC_KEY_PATH." >&2; exit 1; }
  # xcodebuild needs the full path, and the next line changes folder.
  ASC_KEY_PATH="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)/$(basename "$ASC_KEY_PATH")"
fi
cd "$(dirname "$0")/.."
brand="${1:-pdxhackerspace}"
build="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
out="$PWD/build/$brand-$build"

if [ -z "${CHECK_ONLY:-}" ] && [ -n "$(git status --porcelain)" ]; then
  echo "There are changes that are not committed. Commit them first, so the build can be traced." >&2
  exit 1
fi

scripts/generate.sh "$brand"
team="$(xcodebuild -project MemberApp.xcodeproj -target MemberApp -showBuildSettings 2>/dev/null |
  sed -n 's/^ *DEVELOPMENT_TEAM = //p' | head -1)"
[ -n "$team" ] || { echo "Set DEVELOPMENT_TEAM in Local.xcconfig." >&2; exit 1; }

signing=(-allowProvisioningUpdates)
if [ -n "${ASC_KEY_PATH:-}" ]; then
  signing+=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID"
    -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

mkdir -p "$out"
destination=upload
[ -z "${CHECK_ONLY:-}" ] || destination=export
cat > "$out/options.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$destination</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

echo "Building $brand, build $build"
xcodebuild archive -quiet -project MemberApp.xcodeproj -scheme MemberApp \
  -destination 'generic/platform=iOS' -archivePath "$out/app.xcarchive" \
  "${signing[@]}" CURRENT_PROJECT_VERSION="$build"

echo "Signing for the App Store ($destination)"
# Apple's tools first: Xcode's packaging fails ("Copy failed") if it finds Homebrew's rsync.
PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH" xcodebuild -exportArchive -archivePath "$out/app.xcarchive" -exportPath "$out" \
  -exportOptionsPlist "$out/options.plist" "${signing[@]}"
echo "Done: $brand, build $build, from commit $(git rev-parse --short HEAD)"
