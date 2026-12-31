#!/bin/bash
# Signs, notarizes and zips a SonicFlow release. Run on a Mac with Xcode 15.3+ and an Apple Developer account.
# Nothing is published: it leaves a zip in build/. docs/building.md has the one-time setup and how to publish.
#   scripts/release-app.sh --check   say whether the certificate and the notary login are ready, and build nothing
#   scripts/release-app.sh
#     SIGN_ID        defaults to the first "Developer ID Application" identity in the keychain
#     NOTARY_PROFILE defaults to sonicflow-notary
# Output: build/SonicFlow-<version>.zip, for Apple silicon and Intel, signed, notarized and stapled.
set -euo pipefail
cd "$(dirname "$0")/.."
NOTARY_PROFILE="${NOTARY_PROFILE:-sonicflow-notary}"
READY=1
if [ -z "${SIGN_ID:-}" ]; then
  SIGN_ID="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
fi
if [ -z "$SIGN_ID" ]; then
  echo "Missing: a Developer ID Application certificate in the keychain. See docs/building.md." >&2
  READY=0
fi
# Asked before the build, so a wrong password doesn't cost a build.
if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  echo "Missing: a working notary login named $NOTARY_PROFILE (or Apple can't be reached). See docs/building.md." >&2
  READY=0
fi
[ "$READY" = 1 ] || exit 1
echo "• Signing as: $SIGN_ID"
if [ "${1:-}" = "--check" ]; then echo "Ready to release."; exit 0; fi

PROJECT_URL="${PROJECT_URL:-$(node -p 'require("./Site/site.json").projectURL')}"
UNIVERSAL=1 SIGN_ID="$SIGN_ID" PROJECT_URL="$PROJECT_URL" scripts/build-app.sh

APP=build/SonicFlow.app
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
ZIP="build/SonicFlow-$VERSION.zip"
for PRODUCT in SonicFlow sonicflow-cli; do lipo "$APP/Contents/MacOS/$PRODUCT" -verify_arch arm64 x86_64; done

echo "• Sending to Apple's notary service (usually a few minutes)"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
RESULT=build/notary.plist
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait --output-format plist > "$RESULT" || true
STATUS="$(/usr/libexec/PlistBuddy -c 'Print :status' "$RESULT" 2>/dev/null || true)"
if [ "$STATUS" != "Accepted" ]; then
  rm -f "$ZIP"
  echo "Apple didn't accept it (${STATUS:-no answer}). What it said:" >&2
  ID="$(/usr/libexec/PlistBuddy -c 'Print :id' "$RESULT" 2>/dev/null || true)"
  if [ -n "$ID" ]; then xcrun notarytool log "$ID" --keychain-profile "$NOTARY_PROFILE" >&2 || true; else cat "$RESULT" >&2; fi
  exit 1
fi

echo "• Stapling the ticket and zipping again"
xcrun stapler staple "$APP"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "• Checking the zip as a download: unpacked elsewhere, and accepted by Gatekeeper"
CHECK="$(mktemp -d)"; trap 'rm -rf "$CHECK"' EXIT
ditto -x -k "$ZIP" "$CHECK"
xcrun stapler validate "$CHECK/SonicFlow.app"
spctl --assess --type execute --verbose "$CHECK/SonicFlow.app"
ENTITLEMENTS="$(codesign --display --entitlements - "$CHECK/SonicFlow.app" 2>/dev/null)"
case "$ENTITLEMENTS" in *automation.apple-events*) ;; *) echo "The Apple Events entitlement is missing." >&2; exit 1;; esac
shasum -a 256 "$ZIP"
echo "Made $ZIP. Nothing is published yet: docs/building.md says how."
