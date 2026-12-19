#!/bin/bash
# Build Rim.app and Rim.zip. The version comes from Resources/Info.plist.
# Set RIM_SIGN_IDENTITY to a certificate so macOS keeps the Accessibility permission between builds; the default is ad-hoc.
set -euo pipefail
cd "$(dirname "$0")/.."

SIGN_IDENTITY="${RIM_SIGN_IDENTITY:--}"
TARGET="arm64-apple-macosx14.0"

# The newest installed SDK can be too new for the installed compiler, so use the first one that works.
sdk_works() { echo 'import SwiftUI' | SDKROOT="$1" xcrun swiftc -typecheck -target "$TARGET" - >/dev/null 2>&1; }
find_sdk() {
  local sdk
  for sdk in "${SDKROOT:-}" "$(xcrun --show-sdk-path)" $(ls -d "$(xcode-select -p)"/SDKs/MacOSX*.sdk 2>/dev/null | sort -rV); do
    if [ -n "$sdk" ] && sdk_works "$sdk"; then echo "$sdk"; return; fi
  done
  echo "Error: no installed macOS SDK works with this Swift compiler" >&2
  return 1
}
SDKROOT="$(find_sdk)"
export SDKROOT
echo "==> Building with $(basename "$SDKROOT")"

rm -rf Rim.app Rim.zip
mkdir -p Rim.app/Contents/MacOS Rim.app/Contents/Resources
find Sources/Rim -name '*.swift' -print0 | sort -z | xargs -0 xcrun swiftc -O -wmo -swift-version 5 -parse-as-library \
  -module-name Rim -target "$TARGET" -file-prefix-map "$PWD=." -o Rim.app/Contents/MacOS/Rim
strip -rSTx Rim.app/Contents/MacOS/Rim
cp Resources/Info.plist Rim.app/Contents/
cp Resources/AppIcon.icns LICENSE Rim.app/Contents/Resources/

codesign --force --sign "$SIGN_IDENTITY" Rim.app
codesign --verify --strict Rim.app
ditto -c -k --keepParent Rim.app Rim.zip
echo "==> Built Rim.app and Rim.zip, version $(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
