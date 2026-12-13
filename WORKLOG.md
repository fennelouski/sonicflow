# SonicFlow work log

Running log of scheduled work rounds, newest first. Each round picks up the
"Next round" list from the one before. Rounds run every 5 hours until
Wednesday 16 December 2026, 10:00 UTC (11:00 Amsterdam).

There is no GitHub repository yet, so every round commits locally only.

## Round 1 — Sunday 13 December 2026

### Done
- Renamed the product from Patchbay (placeholder) to SonicFlow everywhere:
  bundle IDs `com.nathanfennel.sonicflow.*`, CLI `sonicflow-cli`, OSC
  `/sonicflow/run`, file types `.sonicflowpack` / `.sonicflowinvite`, invite
  codes `SF1-`, surface storage keys `sf.*`. Repo moved to `/home/user/sonicflow`.
- Build and tests after the rename: `swift build` ok, `swift test` 97 tests,
  0 failures; actions reference regenerated with no diff; 27 pack files lint
  clean; Surfaces TypeScript build, script prelude, surface e2e and site tests
  pass. App and Mac-only files pass `swiftc -parse` (no Mac here to compile
  them for real).

### Where the build stands against the PRD
V1 (Jeremy can switch): all rows are built — UI automation, smart waits,
keys and mouse, files and shell, run log, macro editor, scripting, AppleScript
import, UI inspector, variables and prompts, hotkeys, Stream Deck, MIDI and
OSC, decks, phone surfaces, palette, packs, import and export.

V2 status:
| Feature | State |
|---|---|
| Context switching | Built (decks follow the frontmost app) |
| Stream Deck Plus knobs | Protocol parses dials and touch; no mapping UI yet |
| Starter packs | Pro Tools and studio utilities only; Logic, Ableton, RX missing |
| Community index | Site lists bundled packs; no public index yet |
| App and window events | Not built |
| Schedule | Not built |
| Templates and presets | Not built |
| Record a macro | Not built (needs a Mac to test event taps) |
| Image and text matching | Actions exist in the catalog; Mac matcher unverified |
| Batch bounce, session setup | Not built |
| Surface designer | Not built |

### Unverified
Everything under `App/` and `*/Mac/` has only been syntax-checked. The first
time this is opened on a Mac, run `scripts/build-app.sh` and fix what breaks.
