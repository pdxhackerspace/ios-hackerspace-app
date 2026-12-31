#!/bin/bash
# Package tests on the Mac. Build output goes outside the project, which may be in a synced folder.
set -euo pipefail
cd "$(dirname "$0")/../Packages/SpaceKit"
exec swift test --parallel --scratch-path "${TMPDIR:-/tmp}/memberapp-spacekit" "$@"
