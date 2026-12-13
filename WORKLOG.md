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
