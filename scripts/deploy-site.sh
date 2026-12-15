#!/bin/bash
# Builds the website and copies it into the nathanfennel.com repository, which serves it at
# https://sonicflow.nathanfennel.com: its next.config.ts rewrites that host to public/sonicflow/.
#   WEBSITE_REPO=../nathanfennel.com scripts/deploy-site.sh
# Then commit and push in the website repository; Vercel deploys it from main.
set -euo pipefail
cd "$(dirname "$0")/.."
WEBSITE_REPO="${WEBSITE_REPO:-../nathanfennel.com}"
DEST="$WEBSITE_REPO/public/sonicflow"
if [ ! -f "$WEBSITE_REPO/next.config.ts" ]; then
  echo "No website repository at $WEBSITE_REPO (set WEBSITE_REPO)." >&2
  exit 1
fi

echo "• Building the pack index"
swift build --product sonicflow-cli >/dev/null
LIB="$(mktemp -d)"
rm -rf .build/pack-index
"$(swift build --show-bin-path)/sonicflow-cli" --library "$LIB" pack-index Packs/* --out .build/pack-index --name "SonicFlow packs"
rm -rf "$LIB"

echo "• Linting the packs (the site says every build does)"
"$(swift build --show-bin-path)/sonicflow-cli" lint Packs

echo "• Building the site"
node scripts/build-site.mjs
node Tests/Site/site.test.js

echo "• Copying Site/dist to $DEST"
rm -rf "$DEST"
mkdir -p "$DEST"
cp -R Site/dist/. "$DEST/"
if [ -n "${RELEASE_ZIP:-}" ]; then
  mkdir -p "$DEST/download"
  cp "$RELEASE_ZIP" "$DEST/download/"
  echo "• Serving /download/$(basename "$RELEASE_ZIP")"
fi
git -C "$WEBSITE_REPO" status --short -- public/sonicflow | head -20
echo "Now commit and push public/sonicflow in $WEBSITE_REPO."
