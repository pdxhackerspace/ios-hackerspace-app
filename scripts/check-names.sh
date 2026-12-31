#!/bin/bash
# Fail if anything specific to a real space appears in code. It belongs in Config/Brands.
set -euo pipefail
cd "$(dirname "$0")/.."
if grep -rniE 'pdx|ctrl-?h\b|portland' App Widgets UITests Packages project.yml Config/Base.xcconfig \
    --include='*.swift' --include='*.json' --include='*.yml' --include='*.xcconfig' --include='*.xcstrings'; then
  echo "Space-specific text found outside Config/Brands." >&2
  exit 1
fi
