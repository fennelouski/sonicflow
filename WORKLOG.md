# SonicFlow work log

Running log of scheduled work rounds, newest first. Each round picks up the
"Next round" list from the one before. Rounds run every 2 hours (every 5 hours until 13 December, 09:12 UTC) until
Wednesday 16 December 2026, 10:00 UTC (11:00 Amsterdam).

There is no GitHub repository yet, so every round commits locally only.

## Round 1 — Sunday 13 December 2026

### Done
- Renamed the product from Patchbay (placeholder) to SonicFlow everywhere:
  bundle IDs `com.nathanfennel.sonicflow.*`, CLI `sonicflow-cli`, OSC
  `/sonicflow/run`, file types `.sonicflowpack` / `.sonicflowinvite`, invite
  codes `SF1-`, surface storage keys `sf.*`. Repo moved to `/home/user/sonicflow`.
- **Event triggers (PRD V2):** run a command when an app opens, quits or comes
  forward, when a window opens or closes, when a file lands in a folder and
  stops growing (finished bounces), or at a time ("weekdays 9:30",
  "2026-12-24 03:00"). Missed schedule times are skipped, never run late.
  Commands get `{{triggerFile}}`, `{{triggerApp}}`, `{{triggerWindow}}`.
  Portable logic tested; the Mac window poller (`Triggers/Mac/AppEvents.swift`)
  is unverified.
- **Command presets (PRD V2 "templates and presets"):** `commandID#preset`
  works on deck keys, triggers, OSC, palette, phone search,
  `flow.runCommand` and the CLI. Editor on the command's Inputs tab; lint
  checks presets.
- **Marketing page for sonicflow.nathanfennel.com:** comparison with SoundFlow
  (dated, sourced, with a not-affiliated note), "Coming from SoundFlow?"
  section, FAQ, download details, canonical links, Open Graph and a social
  card (`scripts/make-social-card.mjs`), sitemap, robots.txt, 404 page.
  Fonts are now self-hosted, so the site makes no third-party requests,
  matching the privacy page.
- **Onboarding:** permissions list now matches the app (Input Monitoring
  added; the microphone row for voice, which isn't built, removed). The tour's
  first run clicks Finder's Go > Home menu instead of only writing to the log.
- **Pro Tools starter pack:** 20 more commands (solo/mute/input monitor
  selected, duplicate track, make inactive, split into mono, separate, heal,
  duplicate, repeat and group with presets, rename clip, import audio and
  session data, save, undo and more); the decks' empty keys are filled. 40
  commands in all. Shortcuts and menu names are from Pro Tools' standard set
  but haven't been run against a real Pro Tools yet.
- **Research:** two subagents compared SonicFlow with SoundFlow on product,
  utility, onboarding and marketing site. Notes in
  `docs/research/soundflow-comparison.md`.
- Checks at the end of the round: `swift build` ok; `swift test` 116 tests,
  0 failures; 28 pack files lint clean; actions reference matches; Surfaces
  build, script prelude, surface e2e and site tests pass; every App and Mac
  file passes `swiftc -parse`.

### Next round: prioritized build list
From the research and the PRD, highest value first. S/M/L is rough size.
1. **Bigger Pro Tools library (L).** SoundFlow's free tier ships 1,700 Pro
   Tools macros; ours had 20. Grow the Pro Tools starter pack further (40 commands after round 1) with menu-driven
   commands (menus survive updates best): track create/duplicate/delete,
   colours, aux sends, AudioSuite render, memory locations, bounce dialog
   filling, consolidate, playlists. Add matching decks.
2. **SoundFlow script compatibility layer (L).** Make common `sf.*` calls
   (`sf.ui.proTools.menuClick`, `sf.keyboard.press`, `sf.wait`,
   `sf.ui.app(...)`, `sf.interaction.notify`, `sf.system.exec`, element
   `whoseTitle...elementClick`) map to SonicFlow actions, with clear errors
   for the rest, so forum scripts move over. Only public API names; no copied
   code.
3. **Logic Pro, iZotope RX and Ableton Live starter packs (M each).**
4. **Version-aware element maps and update fixes (M).** Pair the existing
   post-update dry run with per-version label fixes a pack can ship
   ("Plug-in" became "Plugin").
5. **Stream Deck + knobs and touch strip mapping (M).** The protocol already
   parses dials; add triggers for dial turn/press and a mapping UI.
6. **Pro Tools PTSL integration (L).** gRPC on localhost; needs protobuf
   codegen and a Mac with Pro Tools to test. Design the action layer now,
   implement when a Mac is available.
7. **Community pack index (M).** A git-backed JSON index, no account; the
   site's packs page reads it.
8. **Surfaces with live state (L)**, then the surface designer (V2).
9. **Batch bounce and session setup workflows (M)** as pack commands built
   on presets, forEach and the new file trigger.
10. **Macro recorder (L)** — needs a Mac to build and test event taps.

### What going live needs (not done: no domain, DNS, publishing or spending)
- Point `sonicflow.nathanfennel.com` at a static host (any of GitHub Pages,
  Netlify, Cloudflare Pages, Vercel) and publish `Site/dist` from
  `node scripts/build-site.mjs`. `Site/site.json` already has the siteURL.
- A public GitHub repository; then set `projectURL` in `Site/site.json` and
  push this repo (CI in `.github/workflows/ci.yml` builds and tests on macOS).
- Choose the license (MIT or GPL, PRD open question) and add `LICENSE`; set
  `license` in `Site/site.json`.
- An Apple Developer ID ($99/year) to sign and notarize the app; build with
  `scripts/build-app.sh` using `SIGN_ID`, notarize, staple, then set
  `downloadURL` and `notarized: true`.
- Build and test the Mac app on a real Mac first: everything under `App/` and
  `*/Mac/` has only been syntax-checked here.
- Review the SoundFlow comparison table and FAQ wording before publishing;
  prices and plan details come from soundflow.org as of December 2026.
- Optional: demo video or GIF for the hero, screenshots of the real app.

### Where the build stands against the PRD
V1 (Jeremy can switch): all rows are built — UI automation, smart waits,
keys and mouse, files and shell, run log, macro editor, scripting, AppleScript
import, UI inspector, variables and prompts, hotkeys, Stream Deck, MIDI and
OSC, decks, phone surfaces, palette, packs, import and export.

V2 status:
| Feature | State |
|---|---|
| Context switching | Built (decks follow the frontmost app) |
| App and window events, schedule, file arrival | Built in round 1 (Mac parts unverified) |
| Templates and presets | Built in round 1 |
| Stream Deck Plus knobs | Protocol parses dials and touch; no mapping UI yet |
| Starter packs | Pro Tools and studio utilities only; Logic, Ableton, RX missing |
| Community index | Site lists bundled packs; no public index yet |
| Record a macro | Not built (needs a Mac to test event taps) |
| Image and text matching | Actions exist in the catalog; Mac matcher unverified |
| Batch bounce, session setup | Not built |
| Surface designer | Not built |

### Unverified
Everything under `App/` and `*/Mac/` has only been syntax-checked. The first
time this is opened on a Mac, run `scripts/build-app.sh` and fix what breaks.

## Round 2 — Sunday 13 December 2026

Started 09:41 UTC. Rounds now start every 2 hours (asked for on 13 December).
No GitHub repository showed up in repo access, so everything is committed locally.

### Done
- **Stream Deck + dials and touch strip (build list item 5):** a deck can map
  each dial's left turn, right turn, press and touch to commands. Turns pass
  `{{dialSteps}}`, and the new `{{name ?? fallback}}` template lets one command
  serve both a dial and a key. The touch strip shows the dial labels. The deck
  editor has a dial row and an inspector. The Pro Tools pack gained a Stream
  Deck + deck (zoom, nudge, undo/redo, clip edges) and 7 commands. Fixed a
  history-sort bug that sometimes kept the older of two same-millisecond saves.
- **Version-aware label fixes (item 4):** a `fixes.json` in a pack, team or
  personal folder renames menu items, control labels and window titles for an
  app version range. The engine applies these per step, using the installed
  app version, and the run log notes each swap. Lint checks these files, pack
  review lists them, and pack export includes them.
- **Logic Pro and Ableton Live 12 starter packs (item 3):** 28 and 22 commands,
  with decks. Built only from Apple's Logic Pro guide (11.2 and 13.0 compared)
  and the Live 12 manual. The Logic pack's fixes.json covers a real rename:
  Edit > "Bounce and Join" in Logic 11 became "Bounce or Join" in 12. Picking
  a DAW in onboarding now picks its pack. **iZotope RX was left out:** only
  RX 9 docs are readable online, and nothing could be confirmed for RX 11.
- **SoundFlow script compatibility (item 2):** `sf.*` scripts run as they are,
  through a synchronous bridge, so they need no `await`.
  - Covered: app, window and control lookups (`whoseTitle` and the other
    filters, mapped to role, label and window targets), `menuClick` with
    `targetValue`, `elementClick`, `elementWaitFor`, `checkboxSet`, one-level
    `popupMenuSelect`, text fields, `sf.keyboard`, `sf.wait`/`waitFor`,
    `sf.soundflow.runCommand`, dialogs, `sf.system.exec`, clipboard, files,
    `globalState`, `event.props` and `throw 0`.
  - Every action also accepts SoundFlow's `onError` and its error callback or
    message argument.
  - Unsupported calls (Pro Tools track helpers, `sf.app.proTools`,
    `whoseValue`, …) fail with advice.
  - To bring a script in: Library > New > Paste SoundFlow script, opening a
    SoundFlow `.js` file, or `sonicflow-cli import-soundflow`. All three list
    the lines that won't run yet before saving.
  - In SonicFlow's own API, `confirm()` now returns right away and `log(...)`
    is callable. New help page: `docs/soundflow-scripts.md`.
- **Marketing page:** updated the "Coming from SoundFlow?" copy, the FAQ and
  the comparison table (SoundFlow scripts row; packs for three DAWs), and
  mentioned label fixes in the Pro Tools FAQ. Checked at 390px wide: no
  overflow.
- **Research:** two subagents. One read official Logic, Ableton and iZotope
  docs for menus and shortcuts. The other measured SoundFlow's `sf.*` API
  against its reference and 1,075 forum code samples. Notes are in
  `docs/research/daw-shortcuts.md` and `docs/research/soundflow-script-api.md`.
- **Checks at the end of the round:**
  - `swift build` ok; `swift test` 135 tests, 0 failures.
  - 102 pack files lint clean.
  - Script prelude and SoundFlow compatibility tests pass (Node).
  - Surface e2e and site tests pass.
  - Every changed App, ScriptAPI and Mac file passes `swiftc -parse`.

### Next round: prioritized build list
1. **Fill the biggest SoundFlow-script gaps (M).** Pro Tools
   `trackSelectByName`/`selectedTrackNames` through the Edit window's track
   name buttons, `popupMenuSelect` with submenu paths (plug-in inserts need
   this), and `allItems` on controls. The forum sample suggests these are the
   most-used calls still missing.
2. **Bigger Pro Tools library (L).** About 47 commands now. Add menu-driven
   commands for colours, sends, AudioSuite, memory locations, playlists and
   bounce-dialog filling.
3. **Pro Tools PTSL design (L).** Design the action layer now; build it when
   there's a Mac with Pro Tools. This would also back `sf.app.proTools`.
4. **iZotope RX 11 pack (M).** Needs the RX 11 PDF manual (over 10 MB) read
   to confirm menus and shortcuts first.
5. **Community pack index (M).** A git-backed JSON index, no account. The
   site's packs page reads it.
6. **Surfaces with live state (L)**, then the surface designer.
7. **Batch bounce and session setup (M)**, built on presets, forEach and file
   triggers.
8. **Macro recorder (L).** Needs a Mac.

### What going live needs (unchanged; nothing done)
No domain bought, DNS changed, page published, email sent or money spent.
- Host `Site/dist` at sonicflow.nathanfennel.com (static host plus a DNS record).
- A public GitHub repository, then set `projectURL`.
- Choose a license and add `LICENSE`.
- An Apple Developer ID to sign and notarize, then set `downloadURL`.
- Build and test on a real Mac first.
- Review the comparison table: it now also claims SoundFlow-script support,
  which should be tried with real forum scripts on a Mac before publishing.

### Where the build stands against the PRD (V2)
| Feature | State |
|---|---|
| Stream Deck Plus knobs | Built in round 2 (Mac HID parts unverified) |
| Starter packs | Pro Tools, Logic Pro, Ableton Live, studio utilities; RX missing |
| Version-aware fixes | Built in round 2 |
| Other rows | As in round 1 |

### Unverified
- Everything under `App/`, `*/Mac/` and `ScriptAPI/JSRunner.swift` has only
  been syntax-checked. That includes the synchronous script bridge, which
  blocks the script's own queue while a step runs.
- Check these on a Mac:
  - The Ableton bundle ID `com.ableton.live`.
  - Logic's exact menu titles, including trailing "…".
  - Every Pro Tools shortcut.
