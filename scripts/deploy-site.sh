#!/bin/bash
# Builds the website and publishes it to Vercel at https://sonicflow.nathanfennel.com.
# Run it on a machine where the Vercel CLI is signed in (npx vercel login) to the account or team that holds
# nathanfennel.com; set VERCEL_SCOPE to that team's slug if it isn't the CLI's default.
#   scripts/deploy-site.sh             build, then deploy to production
#   PREVIEW=1 scripts/deploy-site.sh   build, then deploy a preview only (no domain change)
#   RELEASE_ZIP=build/SonicFlow-0.1.0.zip scripts/deploy-site.sh
#                                      also serve that zip at /download/<its name>; set downloadURL in Site/site.json to match
# The first run creates the Vercel project (VERCEL_PROJECT, default sonicflow-site) and adds the domain to it.
# nathanfennel.com uses Vercel DNS, so adding the subdomain to the project is all the DNS it needs.
set -euo pipefail
cd "$(dirname "$0")/.."
SCOPE=()
if [ -n "${VERCEL_SCOPE:-}" ]; then SCOPE=(--scope "$VERCEL_SCOPE"); fi
PROJECT="${VERCEL_PROJECT:-sonicflow-site}"
DOMAIN="${SITE_DOMAIN:-sonicflow.nathanfennel.com}"
VERCEL=(npx --yes vercel@latest ${SCOPE[@]+"${SCOPE[@]}"})

echo "• Building the pack index"
swift build --product sonicflow-cli >/dev/null
LIB="$(mktemp -d)"
rm -rf .build/pack-index
"$(swift build --show-bin-path)/sonicflow-cli" --library "$LIB" pack-index Packs/* --out .build/pack-index --name "SonicFlow packs"
rm -rf "$LIB"

echo "• Building the site"
node scripts/build-site.mjs
node Tests/Site/site.test.js

if [ -n "${RELEASE_ZIP:-}" ]; then
  mkdir -p Site/dist/download
  cp "$RELEASE_ZIP" Site/dist/download/
  echo "• Serving /download/$(basename "$RELEASE_ZIP")"
fi

echo "• Deploying Site/dist to $PROJECT"
cd Site/dist
# Create the project on the first run (an error just means it exists), then link this folder to it.
"${VERCEL[@]}" project add "$PROJECT" >/dev/null 2>&1 || true
"${VERCEL[@]}" link --yes --project "$PROJECT" >/dev/null
trap 'rm -rf .vercel' EXIT
if [ "${PREVIEW:-}" = 1 ]; then
  "${VERCEL[@]}" deploy --yes .
  exit 0
fi
"${VERCEL[@]}" deploy --prod --yes .
# Adding the domain again on later runs fails harmlessly.
"${VERCEL[@]}" domains add "$DOMAIN" "$PROJECT" || true
echo "Published https://$DOMAIN"
