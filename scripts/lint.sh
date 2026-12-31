#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/check-names.sh
swiftformat --lint --quiet .
swiftlint lint --strict --quiet
