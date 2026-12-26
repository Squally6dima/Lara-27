#!/bin/bash
set -euo pipefail

rm -rf build/
mkdir -p build

echo "Build Started!"
echo

LOG_FILE="$PWD/build/xcodebuild.log"

# Keep the raw xcodebuild output for CI diagnostics while still rendering
# the normal concise xcpretty output. Capture xcodebuild's status explicitly
# so a failed compile is not hidden by the formatter pipeline.
set +e
xcodebuild \
  -project lara.xcodeproj \
  -scheme lara \
  -configuration Debug \
  -sdk iphoneos \
  -arch arm64e \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="Config/lara.entitlements" \
  archive \
  -archivePath "$PWD/build/lara.xcarchive" 2>&1 | tee "$LOG_FILE" | xcpretty
PIPE_STATUS=("${PIPESTATUS[@]}")
set -e

XCODEBUILD_STATUS="${PIPE_STATUS[0]:-1}"
if [ "$XCODEBUILD_STATUS" -ne 0 ]; then
  echo
  echo "ERROR: xcodebuild failed with exit code $XCODEBUILD_STATUS."
  echo "Relevant diagnostics from build/xcodebuild.log:"
  if ! grep -E "error:|fatal error:|BUILD FAILED|ARCHIVE FAILED|duplicate symbol|undefined symbols|linker command failed" "$LOG_FILE" | tail -n 100; then
    tail -n 120 "$LOG_FILE"
  fi
  exit "$XCODEBUILD_STATUS"
fi

APP_PATH="$PWD/build/lara.xcarchive/Products/Applications/lara.app"
if [ ! -d "$APP_PATH" ]; then
  echo "Missing app at $APP_PATH"
  exit 1
fi
rm -rf "$PWD/build/Payload"
mkdir -p "$PWD/build/Payload"
cp -R "$APP_PATH" "$PWD/build/Payload/"

plutil -replace UIFileSharingEnabled -bool YES "$PWD/build/Payload/lara.app/Info.plist"

if ! command -v ldid >/dev/null 2>&1; then
  echo "ERROR: ldid not installed. Install with: brew install ldid" >&2
  exit 1
fi
ldid -SConfig/lara.entitlements "$PWD/build/Payload/lara.app/lara"
(cd "$PWD/build" && /usr/bin/zip -qry lara.ipa Payload)

echo
echo "build successful!"
echo "ipa at: build/lara.ipa"
exit 0
