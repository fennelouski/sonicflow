#!/bin/bash
# Signs, notarizes and zips a SonicFlow release. Run on a Mac with Xcode 15.3+ and an Apple Developer account.
#
# One-time setup:
#   1. In Xcode > Settings > Accounts (or developer.apple.com > Certificates), create a
#      "Developer ID Application" certificate. It lands in your login keychain.
#   2. Make an app-specific password at account.apple.com, then store notary credentials:
#        xcrun notarytool store-credentials sonicflow-notary --apple-id <your Apple ID> --team-id <TEAMID>
#
# Each release:
#   scripts/release-app.sh
#     SIGN_ID       defaults to the first "Developer ID Application" identity in the keychain
#     NOTARY_PROFILE defaults to sonicflow-notary
# Output: build/SonicFlow-<version>.zip, signed, notarized and stapled.
set -euo pipefail
cd "$(dirname "$0")/.."
NOTARY_PROFILE="${NOTARY_PROFILE:-sonicflow-notary}"
if [ -z "${SIGN_ID:-}" ]; then
  SIGN_ID="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
fi
if [ -z "$SIGN_ID" ]; then
  echo "No Developer ID Application certificate in the keychain. See the setup steps at the top of this script." >&2
  exit 1
fi
echo "• Signing as: $SIGN_ID"
UNIVERSAL=1 SIGN_ID="$SIGN_ID" scripts/build-app.sh

APP=build/SonicFlow.app
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
ZIP="build/SonicFlow-$VERSION.zip"

# Validate actual packaged Mach-O files before notary submission.
python3 scripts/verify-release-architectures.py "$APP" > "build/SonicFlow-$VERSION-pre-notary-architecture.json"
echo "• Sending to Apple's notary service (usually a few minutes)"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait

echo "• Stapling the ticket and zipping again"
xcrun stapler staple "$APP"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

# Verify the actual final downloadable ZIP, not just the source .app.
CHECK="$(mktemp -d)"; trap 'rm -rf "$CHECK"' EXIT
ditto -x -k "$ZIP" "$CHECK"
python3 scripts/verify-release-architectures.py "$CHECK/SonicFlow.app" --compare "$APP" --zip "$ZIP" > "build/SonicFlow-$VERSION-architecture.json"
echo "• Checking Gatekeeper accepts it"
spctl --assess --type execute --verbose "$APP"
codesign --display --entitlements - "$APP" | grep -q automation.apple-events
shasum -a 256 "$ZIP"
echo "Released $ZIP. Upload it, set downloadURL and notarized: true in Site/site.json, then run scripts/deploy-site.sh with RELEASE_ZIP set."
