#!/bin/bash
# Every check that runs without a Mac app or a DAW, on Linux or a Mac. Needs Swift 5.10+, Node 18+ and zip.
#   scripts/check.sh            Swift tests, pack lint, generated docs, script, Pro Tools stand-in and website tests
#   scripts/check.sh --browser  also the phone surface and website layout tests, which need Playwright and Chromium
# These run on your own machine. SonicFlow doesn't use GitHub Actions or any other GitHub feature that can cost money.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v zip >/dev/null || { echo "Install zip first: the pack tests need it."; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

echo "• Swift tests"
swift test
echo "• Surfaces"
(cd Surfaces && npm ci --silent && npm run build --silent)
echo "• Command line tool"
swift build --product sonicflow-cli
CLI="$(swift build --show-bin-path)/sonicflow-cli"
"$CLI" lint Packs
"$CLI" actions --markdown > "$TMP/actions.md"; diff -u docs/actions.md "$TMP/actions.md"
"$CLI" compatibility Packs > "$TMP/compatibility.md"; diff -u docs/compatibility.md "$TMP/compatibility.md"
cp Packs/logic-pro-starter/commands/logic-save.json "$TMP/"
mkdir -p "$TMP/library/personal/commands"; mv "$TMP/logic-save.json" "$TMP/library/personal/commands/"
"$CLI" --library "$TMP/library" to-script logic-save > "$TMP/script.js"; grep -q 'keys.press("cmd+s")' "$TMP/script.js"
"$CLI" --library "$TMP/library" pack-index Packs/* --out .build/pack-index --name "SonicFlow packs"
echo "• Script API, app replies and design, Pro Tools stand-in and website"
node Tests/App/replies.test.js
node Tests/App/design.test.js
node Tests/ScriptAPI/prelude.test.js
node Tests/ScriptAPI/soundflow.test.js
node Tests/PTSL/ptsl.test.js
node Tests/Site/site.test.js
if [ "${1:-}" = "--browser" ]; then
  echo "• Phone surface and website in a browser"
  node Tests/Surface/e2e.js
  node Tests/Surface/e2e-osc.js
  node scripts/build-site.mjs
  node Tests/Site/layout.test.js
fi
echo "All checks passed."
