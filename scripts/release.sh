#!/bin/bash
# Publish the version in Resources/Info.plist: build, push main, and create a GitHub release with Rim.zip.
# Usage: scripts/release.sh [notes.md]   Commit everything and raise the version first.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
TAG="v$VERSION"
REPO="jsluvdog/rim"
# Every release has to use the same certificate, or users lose the Accessibility permission when they update.
export RIM_SIGN_IDENTITY="${RIM_SIGN_IDENTITY:-886184FF52319867B10EF014F0FE4BFA42DF32DE}"

fail() { echo "Error: $1" >&2; exit 1; }
[ "$(git branch --show-current)" = main ] || fail "switch to main first"
[ -z "$(git status --porcelain)" ] || fail "commit your changes first"
gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1 && fail "$TAG is already published; raise the version in Resources/Info.plist"
[ -z "${1:-}" ] || [ -f "$1" ] || fail "no such notes file: $1"

scripts/bundle.sh
git push origin main
if [ -n "${1:-}" ]; then NOTES=(--notes-file "$1"); else NOTES=(--generate-notes); fi
gh release create "$TAG" Rim.zip --repo "$REPO" --target "$(git rev-parse HEAD)" --title "Rim $VERSION" "${NOTES[@]}"
