#!/bin/bash
# Builds SonicFlow.app from source. macOS 14+, Xcode 15.3+ command line tools, Node 18+.
#   scripts/build-app.sh            release build into build/SonicFlow.app, ad-hoc signed
#   SIGN_ID="Developer ID Application: …" scripts/build-app.sh   sign for distribution
#   UNIVERSAL=1 scripts/build-app.sh   build for Intel Macs too (release-app.sh does this)
#   BUNDLE_ID=com.example.SonicFlowTest APP_NAME="SonicFlow Test" scripts/build-app.sh   a test copy that macOS keeps
#                                   apart from your own SonicFlow, with its own permissions and preferences.
#                                   Start it with SONICFLOW_LIBRARY=/some/folder to keep it off your own library too.
#   scripts/release-app.sh          sign, notarize and zip a release (see docs/building.md)
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
CONFIG="${CONFIG:-release}"
OUT="$ROOT/build/SonicFlow.app"

echo "• Building the phone and tablet app"
(cd Surfaces && npm ci --silent && npm run build --silent)

echo "• Building Swift ($CONFIG)"
# UNIVERSAL=1 builds for Apple silicon and Intel, one after the other, and joins them below.
# Each gets a build folder of its own: Swift 6.4 puts both in the same one otherwise, and the second replaces the first.
BINS=()
if [ -n "${UNIVERSAL:-}" ]; then
  for ARCH in arm64 x86_64; do
    FLAGS="-c $CONFIG --triple $ARCH-apple-macosx14.0 --scratch-path .build/$ARCH"
    for PRODUCT in SonicFlow sonicflow-cli; do swift build $FLAGS --product "$PRODUCT"; done
    BINS+=("$(swift build $FLAGS --show-bin-path)")
  done
else
  for PRODUCT in SonicFlow sonicflow-cli; do swift build -c "$CONFIG" --product "$PRODUCT"; done
  BINS+=("$(swift build -c "$CONFIG" --show-bin-path)")
fi
BIN="${BINS[0]}"

echo "• Assembling $OUT"
rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
# The command line tool rides along beside the app, so it finds the same resource bundles. It's what
# `claude mcp add sonicflow -- /Applications/SonicFlow.app/Contents/MacOS/sonicflow-cli mcp` runs.
for PRODUCT in SonicFlow sonicflow-cli; do
  if [ "${#BINS[@]}" -gt 1 ]; then
    lipo -create "${BINS[0]}/$PRODUCT" "${BINS[1]}/$PRODUCT" -output "$OUT/Contents/MacOS/$PRODUCT"
  else
    cp "$BIN/$PRODUCT" "$OUT/Contents/MacOS/$PRODUCT"
  fi
done
cp App/Info.plist "$OUT/Contents/Info.plist"
VERSION="$(sed -n 's/.*version = "\(.*\)".*/\1/p' Engine/Library.swift | head -1)"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$OUT/Contents/Info.plist"
if [ -n "${BUNDLE_ID:-}" ]; then /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$OUT/Contents/Info.plist"; fi
if [ -n "${APP_NAME:-}" ]; then /usr/libexec/PlistBuddy -c "Set :CFBundleName $APP_NAME" -c "Set :CFBundleDisplayName $APP_NAME" "$OUT/Contents/Info.plist"; fi
if [ -n "${PROJECT_URL:-}" ]; then /usr/libexec/PlistBuddy -c "Set :PBProjectURL $PROJECT_URL" "$OUT/Contents/Info.plist"; fi

RES="$OUT/Contents/Resources"
cp -R Surfaces/dist "$RES/Surface"
cp -R Packs "$RES/Packs"
cp -R docs "$RES/Docs"
mkdir -p "$RES/Fonts"
# IBM Plex (OFL), and any other .ttf/.otf files put in third_party/fonts. The license goes with them.
if [ -d third_party/fonts ]; then cp third_party/fonts/*.[ot]tf "$RES/Fonts/" 2>/dev/null || true; cp third_party/fonts/OFL.txt "$RES/Fonts/" 2>/dev/null || true; fi
# Color icons (MIT), with their license.
mkdir -p "$RES/Art"
cp third_party/art/*.png third_party/art/LICENSE "$RES/Art/"
# SwiftPM resource bundles (built-in themes and the like).
for b in "$BIN"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$RES/"; done

echo "• Signing"
# Hardened runtime with the Apple Events entitlement; a secure timestamp when signing for distribution (notarization needs it).
# (A plain string, not an array: macOS's bash 3.2 treats an empty array as unset under set -u.)
TIMESTAMP=""
if [ -n "${SIGN_ID:-}" ]; then TIMESTAMP="--timestamp"; fi
# The helper first, then the app around it.
if [ -n "${BUNDLE_ID:-}" ]; then
  # A test copy, and the tool in it, both signed with the copy's ID, so a permission given to the copy covers the tool.
  # Signed one by one: --deep would sign the tool again under its own name.
  for CODE in "$OUT/Contents/MacOS/sonicflow-cli" "$OUT"; do
    if [ -n "${SIGN_ID:-}" ]; then
      codesign --force --options runtime --entitlements App/SonicFlow.entitlements --identifier "$BUNDLE_ID" $TIMESTAMP --sign "$SIGN_ID" "$CODE"
    else
      # Without a certificate, macOS ties a permission to one exact build, so each update would ask again. Here it's tied
      # to the ID instead. Any app can claim an ID, so this is only for copies on your own Mac: never ship one, and take
      # its permissions away when you're done testing.
      codesign --force --options runtime --entitlements App/SonicFlow.entitlements --identifier "$BUNDLE_ID" \
        --requirements "=designated => identifier \"$BUNDLE_ID\"" --sign - "$CODE"
    fi
  done
else
  codesign --force --options runtime --entitlements App/SonicFlow.entitlements $TIMESTAMP --sign "${SIGN_ID:--}" "$OUT/Contents/MacOS/sonicflow-cli"
  codesign --force --deep --options runtime --entitlements App/SonicFlow.entitlements $TIMESTAMP --sign "${SIGN_ID:--}" "$OUT"
fi
codesign --verify --deep --strict "$OUT"
echo "Built $OUT ($VERSION)"
