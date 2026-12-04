#!/usr/bin/env bash
# Prints the ID of the first available iPhone simulator.
# The Makefile uses it as the xcodebuild destination: -destination id=<ID>
set -euo pipefail

id=$(xcrun simctl list devices available \
  | grep -E '^[[:space:]]+iPhone' \
  | head -n 1 \
  | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' || true)

if [[ -z "$id" ]]; then
  echo "No available iPhone simulator. Add one in Xcode: Settings, Components." >&2
  exit 1
fi

echo "$id"
