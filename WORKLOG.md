# SonicFlow work log

Running log of scheduled work rounds, newest first. Each round picks up the
"Next round" list from the one before. Rounds ran every 2 hours (every 5 hours until 13 December, 09:12 UTC) until
Wednesday 16 December 2026, 10:00 UTC (11:00 Amsterdam). A second run of rounds, every 2 hours, started on
23 December 2026 and ends on 24 December at 20:21 UTC. Its work is on the branch `claude/v1-rounds`.

The repository is public at https://github.com/fennelouski/sonicflow (since 15 December 2026). Each round merges the Mac agent's `mac-testing` branch, if there is one, and pushes `main` at the end.

**Standing decision (from the owner, 23 December 2026):** nothing that can
cost money on GitHub. Don't add Actions workflows, Codespaces, Packages, Git
LFS or paid runners. Checks run locally with `scripts/check.sh`.

**Standing decision (from the owner, 14 December 2026):** SonicFlow is free
for everyone, forever. There are no paid tiers, plans, trials, add-ons or
paywalled features, and none should be proposed. Every feature, team sharing
and sync included, is in the one free version. SoundFlow's prices appear only
as facts in the comparison.

## Round 38 — Thursday 24 December 2026

Started at 00:21 UTC, with the Mac Studio's findings from the hour before. New
work is on `claude/v1-rounds-3`.

### Found (Mac Studio)
- A first start could hang for 36 seconds: `ProcessInfo.hostName` waits behind
  macOS's local network prompt.
- macOS looks up Accessibility for the app around `sonicflow-cli`, by app ID
  and exact build. Copies that share an ID get in each other's way.

### Done
- `MachineName` reads the Mac's name from its settings. A first start took 0.9
  seconds on the Mac Studio, down from 36.
- `BUNDLE_ID`, `APP_NAME` and `SONICFLOW_LIBRARY` let a test copy run beside
  the real one. Build warnings are cleared.
- A dry run, and so the update check, names the menu item each shortcut
  belongs to. New: `sonicflow-cli check-shortcuts`, `shortcuts` on `menu.list`,
  and shortcuts in the menu probes. Not yet tried in a real app.
- `to-script`, `report` and `compatibility` read their arguments again.

- 02:21 UTC round: double-clicks, right-clicks, pop-up menus and typed fields
  bring the app to the front before they send a click or a key. Found by
  reading every place that does. `menuSelector` and `popupMenuFetchAllItems` on
  right-click menus, and `files.trash`, which `sf.file.delete` uses. Not yet
  tried in a real app.

- 04:21 UTC round: `AXNode.perform` treats `cannotComplete` as pressed and
  waits less. From how macOS documents and people report blocking presses, not
  yet seen here, so check it first on the Mac: a menu item and a button that
  open a dialog, and a pop-up. Notify logs instead of failing when
  notifications are off. Hold and Scroll bring the app forward.
- The trial merge of pull requests 12, 13 and 14 passed on the Mac Studio.

- 08:21 UTC round: a press that makes its app quit counts as done (the check
  added at 04:21 looked after the press). `sf.file.copyToClipboard`, seen in
  SoundFlow's own Ableton round-trip script. The import report still called
  `sf.file.delete` unsupported; fixed. The Mac Studio's session was paused, so
  none of this is built or tried there yet.

- 09:08 UTC: pull requests 12, 13 and 14 merged with the owner's approval.
  Later work is on `claude/v1-rounds-4`.
- 09:20 UTC on, first run in a real app: Logic Pro 13.0.1 on the Mac Studio,
  empty project. Menus read in 1.3 seconds, all 5 menu paths right, 27
  commands passed. That Logic uses an edited key set, so keys were compared
  with the U.S. set inside the app (`Resources/Key Commands/U.S..logikcs`).
  Fixed from it: folder stack and loop regions, menu items before keys for 31
  commands, the buffer size pop-up, the track header, searches that outlived
  their time limit, the Globe key.

- 10:15 to 14:30 UTC: the owner wants one test copy, not a new one per build, so
  `SonicFlow Check` is updated in place and signed by its ID. It waits for its
  Accessibility switch; nothing in this branch has been tried in Logic yet.
  About 70 commands passed in Logic with the code before it. Pull request 16
  (color icons) is merged into this branch.

- 14:30 to 15:45 UTC: more of SoundFlow's script calls (see the changelog), checked
  against a stand-in for Pro Tools: names of controls come from scripts, so Pro
  Tools itself has the last word. `Target.inside` holds every level of a nested
  control. `ui.list` with `refs` gives controls short names (`AXRefs`), so a script
  that walks a table or a strip doesn't search the window for each cell. A long
  script can take over 1,000 steps; time it in Pro Tools.

- 15:45 to 16:00 UTC, and 19:23 UTC: a script's run says how many steps ran. The
  phone page's certificate is made from settings of our own and renewed in time,
  with the same key (`Server/SurfaceCertificate.swift`). In the iOS 26.4
  simulator Safari pairs, runs a press and reconnects over the secure connection.
  Its warning can stay until the page is reloaded, with the old certificate too.

### Next round
1. **Build `claude/v1-rounds-4` on the Mac and try it in Logic:** the 31 menu
   commands, Buffer size, Save track as patch, `ui.table` on the Key Commands
   window. A rebuilt test copy needs its Accessibility switch again.
2. **The phone page on a real iPhone,** over Wi-Fi; the simulator passed.
3. **Pro Tools:** the script calls, once the trial is on the Mac Studio.
4. **RX 8:** the menu probe, then the starter commands on a generated file.

## Round 37 — Wednesday 23 December 2026

Started at 21:38 UTC, when the owner's Mac Studio connected. Pull requests 1,
2 and 5 were merged to `main` at the owner's request. New work is on
`claude/v1-rounds-2`.

### Found
- **First full build of the redesign on a Mac:** no compile errors, 453 tests
  pass, and `scripts/smoke-app.sh` draws all 49 pictures without a crash
  (macOS 26.6.2, Xcode 27.3).
- Layout problems at 1280 × 720 went to the redesign.

### Done
- Steps on controls with no title name the control in the Library and run log.
- Browsing packs shows that the list is loading, and the screen tour waits for
  it. A compiler warning in `MacActions.swift` is cleared.
- Key and mouse steps check Accessibility, that the command's app is open and
  that it's in front before sending anything. `sonicflow-cli` runs the main
  run loop while it waits, so clipboard steps no longer hang.
- `sonicflow-cli` registers the Mac steps and the script runner. It never had
  them, so `run` and `probe` could only do portable steps on a real Mac.
- The picture kept with a failed run shows only the app's own window. It fell
  back to the whole screen, and feedback attached it.
- SoundFlow scripts (22:21 UTC round): `menuSelector`,
  `popupMenuFetchAllItems`, held keys on pop-ups, `frame`, `position`,
  `isEnabled`, `trackListMenu` and `trackOpenListPopupMenu`. New action
  `ui.popUpItems`. Not yet tried in a real app.

### Next round
1. **On the Mac:** the feedback window, the install page's commands, then
   SonicFlow's commands against the installed audio apps in throwaway sessions.

## Round 36 — Wednesday 23 December 2026

Started at 20:21 UTC. `main` and `mac-testing` are unchanged.

### Found
- SoundFlow scripts posted since 2024 mostly use `sf.app.proTools.tracks` and
  `memoryLocations`, which stopped with advice here.

### Done
- **Those scripts run:** both lists, `renameTrack`, `importAudio`,
  `clearSpecial`, `hasOpenSession`, `isPlaying`, `trackShowByName`, regular
  expressions in filters, file reads and writes, pickers and `frontmostApp`.
  Sources are in `docs/research/soundflow-script-api.md`.
- **The import names every `sf.ui.proTools` call that won't run,** checked by a
  test against the script layer itself.
- **File steps:** Create folder, Read text, Write text, and List in
  subfolders. Packs that write text files are reviewed (permission `files`).

### Checks
- 453 Swift tests pass, two after their expectations were updated or a
  mistake in the new test was fixed. The other `scripts/check.sh` steps
  and the phone surface's browser test pass. The website's script check follows
  the same rules.
- The scripts ran against a stand-in, not Pro Tools. The pickers and the Finder
  calls use AppleScript and need a Mac to try.

### Next round
1. **When a Mac is available:** build the redesign's branch, run
   `scripts/smoke-app.sh`, and fix what it shows.
2. **SoundFlow scripts, continued (M):** `popupMenuSelect` with `menuSelector`
   and held keys, an element's `frame`, `trackListMenu`.
3. **Fixture Mac app for UI automation tests (M)**, which needs the Mac.

## Round 35 — Wednesday 23 December 2026

Started at 18:21 UTC. `mac-testing` is unchanged. Merged `main` (website only).

### Done
- **Track bank decks.** `Track bank` (4 tracks on 15 keys) and `Track bank XL`
  (8 on 32) in Pro Tools starter 1.25.0: a column per track with its own solo,
  mute and record arm. List decks gained `parts` (`Engine/DeckList.swift`).
- **State watches can ask a read-only action** (`Engine/StateWatch.swift`), at
  most every 2 seconds and only while a deck or phone could show the answer.
- **Fixed:** track names with a comma were split in solo, mute and arm by name.

### Checks
- 451 Swift tests. One failed because it listed the pack's old state watches;
  with its expectation updated it passes. The other steps of
  `scripts/check.sh` and the phone surface's browser test pass on Linux.
- `App/AppModel.swift` passes `swiftc -parse`. Not compiled on a Mac or tried
  in Pro Tools, so how fast a large session answers is unknown.

### Next round
1. **When a Mac is available:** build the redesign's branch, run
   `scripts/smoke-app.sh`, and fix what it shows.
2. **SoundFlow import gaps (M):** go through what SoundFlow scripts call most
   and fill in what the compatibility layer still refuses.
3. **Fixture Mac app for UI automation tests (M)**, which needs the Mac.

## Round 34 — Wednesday 23 December 2026

Started at 16:21 UTC. `mac-testing` is unchanged. Merged `main` (the new
website). The redesign is on its own branch, stacked on this one.

### Done
- **Pro Tools answers first in setup.** `Engine/ProToolsFirstRun.swift` picks
  the tracks worth offering (audible, not muted, hidden, already soloed or
  sharing a name), makes a one-step solo toggle and reads the result back.
  `App/Onboarding/ProToolsFirstRunCard.swift` shows it on setup's last page.

### Checks
- 442 Swift tests, 0 failures (5 new). The Pro Tools stand-in test solos a
  track with a comma in its name, undoes it, and checks another solo stays.
- The other steps of `scripts/check.sh` pass on Linux. App files pass
  `swiftc -parse`; not compiled on a Mac or tried in Pro Tools.

### Next round
1. **When a Mac is available:** build the redesign's branch, run
   `scripts/smoke-app.sh`, and fix what it shows.
2. **Track bank deck (M):** eight tracks at a time, each key showing its own
   solo and mute.
3. **Fixture Mac app for UI automation tests (M)**, which needs the Mac.

## Round 33 — Wednesday 23 December 2026

Started at 14:21 UTC. `mac-testing` is still at `9f85aff`, already merged.

### Found
- **GitHub has never built the app:** Actions isn't running for this
  repository, and the owner decided on 23 December to do without it. Compiling
  and opening the app needs a Mac.
- **The Mac job would have failed anyway:** it asked for `macos-14`, which
  GitHub retired on 2 November 2026.

### Done
- **CI on `macos-26`** with the runner's own Xcode, in place of `macos-14`
  and Xcode 15.4.
- **`scripts/smoke-app.sh`** opens the built app, goes through setup and all
  12 screens in all 4 designs, and saves 49 pictures. A crash names its screen
  and prints the crash report. The app side is `App/ScreenTour.swift`, on only
  when `SONICFLOW_SCREENS` is set; it uses its own library and saves no
  settings. CI runs it and keeps the pictures.
- **Read through the App and Mac changes since `9f85aff`** (about 1,200 added
  lines that no Mac has compiled), looking for compile errors, and found none.
  That is a reading, not a build.

- **GitHub Actions removed.** The owner wants nothing on GitHub that can cost
  money, now or later: no Actions, Codespaces, Packages or Git LFS. The
  workflow file is gone (which also undoes the first item above), and
  `scripts/check.sh` runs the same checks on your own machine.

### Checks
- `swift build` ok; `swift test` 437 tests, 0 failures. In the plain
  `swift:6.0` image, 5 tests fail until `zip` is installed; CI installs it.
- 646 pack files lint clean; Surfaces build. The changed App files pass
  `swiftc -parse`. `smoke-app.sh` was tried with stand-in programs for a clean
  finish and a crash, not with the real app.

### Next round
1. **Pro Tools answers first in setup (M)**, from round 32's list.
2. When a Mac is available: `scripts/build-app.sh`, then
   `scripts/smoke-app.sh`, and fix whatever they show.
3. **Fixture Mac app for UI automation tests**, which the PRD asks for (M).
4. **Track bank deck (M)** and **one status box on the site (S)**.

## Round 32, the last scheduled round — Wednesday 16 December 2026

Started at 09:41 UTC, the last round before the 10:00 UTC end of the
schedule. `mac-testing` is still at `9f85aff`; nothing to merge. The
schedule ("SonicFlow work round") was turned off at the end of this round,
so no more rounds run on their own. It was turned off rather than deleted
because it fires into this session, and deleting a schedule can delete the
sessions tied to it; it can be deleted from the scheduled tasks list.

### Done
- **Phone certificate warning** (`740ea9f`): the pairing card on Devices and
  the user guide say which taps go on past the browser's warning (Safari on
  iPhone and iPad: Show Details, then visit this website; Chrome on Android:
  Advanced, then Proceed), after checking the fingerprint. Not checked on a
  real phone. Research item 4 from round 31.
- **Site published** with round 31's migration table, Reset and ask again
  docs and this round's phone steps; round 31's verification is in the
  release record.

### Checks
- `swift build` ok; `swift test` 437 tests, 0 failures.
- 646 pack files lint clean; `docs/actions.md` and `docs/compatibility.md`
  match.
- Surfaces build and check; surface and OSC e2e; script API, SoundFlow,
  templates and PTSL Node tests; site build and both site tests: all pass.
- Every file under App, Actions/Mac and Triggers/Mac passes `swiftc -parse`.

### Where SonicFlow stands
- A free, GPL-3.0 Mac app with the PRD's V1 feature set: library, macro and
  script editors, dry runs and the run log, triggers, Stream Deck (MK.2, XL,
  Mini, +, Neo, Pedal, Modules), phone surfaces and a surface designer, teams
  and sync, themes, packs, SoundFlow script and AppleScript import, the Pro
  Tools scripting SDK, and an MCP server for AI coding agents.
- Eight packs: Pro Tools starter 1.24.0 plus Logic Pro, Ableton Live (and
  AbletonOSC), Cubase, Nuendo, iZotope RX and studio utilities.
- Built and 384 engine tests passed on a Mac at `866cfe6`. Later `App/`
  changes haven't been compiled on a Mac. The app hasn't been launched there,
  and nothing has run against a real DAW, Stream Deck or phone.
- The site is live at https://sonicflow.nathanfennel.com/ (last push
  `49706cc8`, production `dpl_9YhxrVrwMFivWifDqpX5XFuXLL67` READY, verified
  at about 09:46 UTC: `/`, `/docs/`, the migration guide and
  `/packs/index.json` 200, a missing page 404, `nathanfennel.com/sonicflow/`,
  `nathanfennel.com/`, `/super-kid-maker`, `superkidmaker.` and `weather.`
  200). That verification is recorded here, not yet in the website repo's
  release record.

### Next, for whoever picks it up
1. **On the Mac:** build the latest `main` and fix any compile errors, launch
   it, and walk through setup, the editors, decks, triggers and settings.
   Then run `sonicflow-cli probe all` in throwaway Logic and RX sessions, and
   Pro Tools when it's installed; try the Stream Deck XL; try Reset and ask
   again on a rebuilt copy.
2. **Pro Tools SDK in a real Pro Tools:** the SDK deck, Print mix (SDK),
   Track Pin labels in 2026.4, Check my DAW.
3. **Sign and notarize** with `scripts/release-app.sh`, then set
   `downloadURL` and `notarized` in `Site/site.json` and republish the site.
4. **Pro Tools answers first in setup (M)**, the **track bank deck (M)** and
   **one status box on the site (S)**, from round 31's list.
5. **Stop Elgato's app reopening at login (S, needs Mac)** and **Stream
   Deck + XL** (needs the hardware).

### What going live needs
- **Site: done** and live, as above. **Repository: done.** **License: done**
  (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac with the
  owner's Developer ID, after the one-time setup in `docs/building.md`.
- **Real-Mac testing:** launch, DAWs, Stream Deck and phones, as above.
- **Then:** a download link on the site and a first release on GitHub.

## Round 31 — Wednesday 16 December 2026

`mac-testing` is still at `9f85aff`; nothing to merge. Its handoff says the
app built and 384 engine tests passed on a Mac at `866cfe6`, so this round
made the site and docs say exactly that.

### Done
- **Accurate Mac status** (`90ef907`, `94f66b7` README): the site's status
  line, comparison and FAQ, `docs/building.md`, `docs/known-issues.md` and the
  README now say the app builds and passes its tests on a Mac but hasn't been
  launched there or tried with a DAW or Stream Deck. `docs/building.md` warns
  that later `App/` changes haven't all been compiled on a Mac.
- **Site** (`90ef907`): a **Help test it** section (build, probe a throwaway
  session, dry-run the starter pack, report in a GitHub issue without
  sessions or audio). The first comparison table now leads with the deciding
  rows, adds **Runs inside Pro Tools**, and ends with a "Stay with SoundFlow
  if…" line; Macs per account and Team sharing move into the full comparison
  (15 rows). The site test expects 7 rows up top.
- **Where did it go?** (`c1e351e`): a table in the migration guide, linked
  from the Pro Tools guide, mapping SoundFlow's everyday features (command
  search, bouncing, presets, Stream Deck setup, store, Need help, Session
  Assistant) to SonicFlow's.
- **Reset and ask again** (`a2db04d`): if Accessibility still says Needed ten
  seconds after setup opened System Settings, setup offers a reset that runs
  `tccutil reset Accessibility` for SonicFlow's bundle ID only, then asks
  again. Rules and tests in `Engine/PermissionReset.swift`.
- **Comparison (task 5):** a subagent compared onboarding and daily use with
  SoundFlow's (`docs/research/round31-onboarding-utility.md`). Its items 2
  and 5 are done; the rest is below.
- **Design canvas:** no change this round.

### Checks
- `swift build` ok; `swift test` 437 tests, 0 failures.
- Changed App and Actions/Mac files pass `swiftc -parse`.
- Site build and both site tests pass; the new sections checked at 390 and
  1280 px with no sideways scrolling.
- Pack lint, Surfaces, e2e and the other Node tests ran clean earlier today
  (rounds 29 and 30), and nothing they cover changed.

### Next round
1. **Merge `mac-testing`** and act on its handoff. For the Mac agent: build
   the latest `main` (App changes since `866cfe6` haven't been compiled on a
   Mac), launch it, try Reset and ask again on a rebuilt copy, and the list
   from rounds 28 to 30.
2. **Pro Tools answers first in setup (M).** When Pro Tools is picked and the
   SDK answers, the first command solos a track picked from the session, then
   unsolos, instead of opening a Finder folder. Research item 1.
3. **Track bank deck with per-key mute, solo and arm (M).** Which track-list
   fields carry that state is unconfirmed. Research item 3.
4. **Phone certificate warning steps (S)** for iPhone Safari and Android
   Chrome; button names need checking on real phones. Research item 4.
5. **Site: one status box instead of the scattered "not yet" phrases (S).**
6. **Stop Elgato's app reopening at login (S, needs Mac).** Research item 6.
7. **Stream Deck + XL** (M, needs the hardware), as before.

### What going live needs
- **Publish the site: done.** Push `0bede84e`, verified live (production
  `dpl_FgLvkpVpFG3nVR31uNi7aPNHMEat` READY): on the subdomain `/`, `/docs/`,
  the building guide and `/packs/index.json` return 200, a missing page 404,
  and the page shows the Help test it section and the Stay with SoundFlow
  line; `nathanfennel.com/sonicflow/`, `nathanfennel.com/`,
  `/super-kid-maker`, `superkidmaker.` and `weather.` return 200. This
  verification goes into the release record with the next push. The
  migration table and Reset and ask again docs go out with that push too.
- **Repository: done.** **License: done** (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`; then set `downloadURL` and `notarized`.
- **Real-Mac testing:** the Mac agent's job, as above.

## Rounds 29 and 30 — Wednesday 16 December 2026

Round 29 started at 03:41 UTC and stopped at the owner's usage limit before
it published the site or wrote this entry. Round 30 (05:41 UTC) finished both.
`mac-testing` is still at `9f85aff`, so there was nothing to merge.

### Done
- **AI coding agents** (`09e76df`, `65694d9`, `5bdcd45`): a new guide,
  `docs/ai-agents.md`, with setup for Claude Code and a JSON `mcpServers`
  config, the tools, example requests and what stays safe; it's in the docs
  list, the Help screen and the user guide. The MCP server gains
  `list_decks`, `read_deck` and `write_deck` (11 tools); `write_deck` fills in
  `schemaVersion` and `buttons`, saves to the personal layer, names keys whose
  command is missing and lints. The home page has an "Ask your AI coding
  agent" card.
- **Print mix through the SDK and Track Pin** (`1779144`): Pro Tools starter
  1.24.0.
  - **Print mix (SDK)** sends `ExportMix` with enum names (`EM_WAV`,
    `Bit24`, `SR_<session rate>`, `EM_FD_SessionFolder`, `TB_True`), a
    one-hour timeout, and a notification when it's done; it's on the Pro
    Tools SDK deck.
  - **Pin or unpin selected track**, **Pin track by name** and **Pin and
    replace** use the track name's right-click menu (Pro Tools 2026.4).
  - **Fixed:** the generator built the Pro Tools SDK deck before its
    commands, so since 1.22.0 its keys had no commands.
  - `GetExportMixSourceList` (128) joins the SDK command names.
  - Research in `docs/research/round29-exportmix-pin-site.md` (subagent).
    It also corrected round 28: pinning arrived in Pro Tools 2026.4, not
    2025.10; round 28's notes now say so.
- **Site and guide** (`7feace0`, `ff01888`): a **Works with** table after the
  promises strip (app, versions, how SonicFlow drives it); FAQ answers on
  removing the app, SoundFlow store packages and decks, and printing a mix and
  Track Pin; the Pro Tools answer mentions printing through the SDK; a
  **Removing SonicFlow** section in the user guide. Checked at 390 and 1280 px
  with no sideways scrolling.
- **Design canvas:** the Promo board's script card mentions AI agents
  (version `1797392737-9897`).
- **Comparison (task 5):** the round 29 subagent compared the site and Pro
  Tools coverage with SoundFlow's; its site list is items 3 to 6 of the
  research file. Items 3 and 5 are done; the rest is below.

### Checks
- `swift build` ok; `swift test` 434 tests, 0 failures.
- 646 pack files lint clean; `docs/actions.md` and `docs/compatibility.md`
  match.
- Surfaces build and check; surface and OSC e2e; script API, SoundFlow,
  templates and PTSL Node tests; site build and both site tests: all pass.
- Every file under App, Actions/Mac and Triggers/Mac passes `swiftc -parse`.

### Next round
1. **Merge `mac-testing`** and act on its handoff. New for the Mac agent:
   Print mix (SDK) in Pro Tools 2023.3 or later (does the output name
   match, does `EM_FD_SessionFolder` land in Bounced Files, do 2025.6's
   names work), the pin labels in Pro Tools 2026.4, the Pro Tools SDK deck's
   keys, and the MCP deck tools. Round 28's list still stands.
2. **Pro Tools SDK in a real Pro Tools** (Mac), as before.
3. **Site: requirements beside the build button, and a "Help test the first
   build" section (S).** Research items 1 and 2, without email sign-up.
4. **Site: put the five deciding comparison rows first, one sentence per
   cell, with a "Stay with SoundFlow if…" line (S).** Research item 4.
5. **Site: one status box instead of the scattered "not yet" phrases (S).**
   Research item 6; real pictures after the first Mac run.
6. **Print mix: pick the source from `GetExportMixSourceList` on Pro Tools
   2025.6 and later (S),** once the Mac run shows what it returns.
7. **Stream Deck + XL** (M, needs the hardware), as before.

### What going live needs
- **Publish the site: done.** Push `55c7e8f8` at about 06:03 UTC, verified
  live (production `dpl_35vzZ8j9r6dwgvdxBqWpxDDavTqB` READY): on the
  subdomain `/`, `/docs/`, the AI agents guide, the user guide and
  `/packs/index.json` (Pro Tools starter 1.24.0) return 200, a missing page
  404, and the page shows the Works with table and the new FAQ;
  `nathanfennel.com/sonicflow/`, `nathanfennel.com/`, `/super-kid-maker`,
  `superkidmaker.` and `weather.` return 200. Round 28's verification is now
  in the release record; this one goes in with the next push.
- **Repository: done.** **License: done** (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`; then set `downloadURL` and `notarized`.
- **Real-Mac testing:** the Mac agent's job, as above.

## Round 28 — Wednesday 16 December 2026

The 01:41 UTC firing, run from about 01:20 to 02:20 UTC. One push to the website, at about 01:51 UTC.

### Done
- **No new Mac handoff:** `origin/mac-testing` is still `9f85aff` (checked at
  about 01:41 and 01:53 UTC).
- **Every console line knows its script line** (`34bc08d`, round 27's items
  3.2, 3.4 and 3.6): `log()` and uncaught errors carry their line (errors read
  "(line N)"), and the console's **line N** buttons on steps, messages and the
  failure select that line in the editor. **Go to line** is Command-L, with a
  small popover. **Copy for help** puts the script, the last run's steps with
  a Line column, its log and its error into Markdown for an issue or a forum
  post (`RunReport.scriptHelp`).
- **Breakpoints** (`d21efdc`, item 3.1): click a line number to set one; a run
  with breakpoints pauses before that line's step with **Continue**, **Run
  step**, **Skip** and **Stop**, and the paused line shows ▶ and a
  highlight. Breakpoints follow edits and drop off lines that no longer exist.
- **Preview a saved version** (`2892ccf`, item 3.5): History's **Preview**
  shows a −/+ diff of a version against now before Restore, for scripts by
  line and for step commands one line per step (`VersionDiff`).
- **Option names and hover help** (`90fc518`, item 3.3): inside a call's
  `{ }` the editor offers that call's option names (it opens after `{ ` and
  `, `), and hovering a function name shows its signature and help.
  One-line interfaces in the API declarations are now read too.
- **Design canvas:** the Script editor board shows a breakpoint, a paused run
  and console line links (version `1797385819-256d`).
- **Site** (`95dc360`): the script card and the comparison row name
  breakpoints, hover help, option names, linked console lines, find, Go to
  line, Copy for help and version compare; SoundFlow's cell now credits its
  search in code and its version history with preview.
- Checks: 419 Swift tests, the Node tests (prelude, soundflow, templates,
  PTSL), both surface e2e tests, lint of 642 pack files, the docs diffs, and
  the site build and tests: all pass. App, Actions/Mac and Triggers/Mac
  parse-checked.
- **Research** (`docs/research/round28-forum-requests.md`): what SoundFlow
  users asked for in 2026, from the forum's public topic lists (1,025 topics,
  41 ideas) and the issue counts its tracker bot posts. Already in SonicFlow:
  working offline with no login, an icon library, phones with nothing to
  install, Back keys on new decks, and console lines that name the line.

Also done after the entry above (02:05 to 02:20 UTC):
- **Single-key shortcuts type in text fields** (`a55db34`, item 3 above): a
  keyboard trigger on a key that types or moves the cursor, with no Command,
  Control or Fn, lets the key through when a text field, search field, combo
  box or editable web text has focus (`TypingGuard`, checked only for those
  keys, with a 0.1 s Accessibility timeout). **Fire while typing in a text
  field** on the trigger turns it off for that key.
- **Edits from outside show up** (`c517a1f`): the personal folder is watched
  and reloads on a change to a library file, with a note naming it; the
  app's own saves don't count (`FolderWatcher.resync`).
- **`sonicflow-cli mcp`** (`d993b0a`): an MCP server over stdio with
  list_commands, read_command, search_code, write_command, lint_command,
  dry_run, describe_actions and script_api. Writes go to the personal layer
  and keep History; `--read-only` leaves them out. `build-app.sh` now puts
  `sonicflow-cli` in `Contents/MacOS`, signed before the app.
- **Stream Deck +: hold and pages** (`05889ce`): a dial's **Press and hold**
  runs after half a second on the dial or the strip above (Press then runs on
  release); dials past the fourth make pages, turned by swiping the strip,
  with page dots. Long touch and swipe bytes follow python-elgato-streamdeck.
- **Stream Deck Neo keys** (`2726fa5`, 0x009A, driven like the XL). Site copy
  for all of this is committed; it goes live with the next round's push (one
  website push per round, and this round's was at 01:51).
- **Design canvas:** a new **Stream Deck + dials: hold and pages** board
  (version `1797387287-42f4`) at the end of the Settings and support row.
- Checks: 433 Swift tests, lint of 642 pack files, the docs diffs, the site
  build and tests, and the App/Mac parse checks: all pass.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Merge `mac-testing`** and act on its handoff. New things for the Mac
   agent to try:
   - script lines through JavaScriptCore (the gutter, console **line N**,
     "(line N)" on errors), breakpoints and Continue, hover help and option
     names, the find bar, Go to line, Copy for help, History Preview;
   - single-key shortcuts in text fields: do Pro Tools' clip, track and
     marker name fields, and its Clips List search, report a text role?
   - `Contents/MacOS/sonicflow-cli mcp` from a built app: does it start and
     find the resource bundles? Add it to Claude Code and write a command;
   - the personal folder reload (edit a command file in another editor);
   - Stream Deck + hold, long touch, swipe and page dots; the Neo's keys;
   - from round 27: Fix this step, phone tabs, on/off keys, deck
     copy/paste/undo, Make a deck, the Packs screen, RX 8's bundle ID.
2. **Pro Tools SDK in a real Pro Tools** (Mac), as before.
3. **Pin tracks, starter commands** (S): pin or unpin the selected track, pin
   a track by name from a list, for Pro Tools 2026.4 and later (round 29: not 2025.10). Menu labels
   need checking on the Mac first.
4. **Print mix on the SDK's ExportMix** (M): format, the session's rate and a
   file name with Next number. Its request body and first Pro Tools version
   need checking.
5. **Stream Deck + XL** (M, needs the hardware): SoundFlow's most requested
   device (20 tracked requests). Its product ID (0x00C6) is from a forum log;
   key image size and report layout are unconfirmed, so wait for a device or
   a published layout. Then the Neo's touch keys and info bar.
6. **Done:** Settings > Privacy shows the `claude mcp add` line for this
   copy of the app, with Copy, and says that an agent sends what it reads to
   its own service.

### What going live needs
- **Publish the site: done.** Latest push `f0019091` at about 01:51 UTC,
  verified live at about 01:53 UTC (production `dpl_7SyoxJ75cG7JttrbrS4YTShsRUML`
  READY): on the subdomain `/`, `/docs/`, the user guide and
  `/packs/index.json` return 200, a missing page 404, and the page shows the
  breakpoint copy; `nathanfennel.com/sonicflow/`, `nathanfennel.com/`,
  `/super-kid-maker`, `superkidmaker.` and `weather.` end at 200. Round 27's
  verification is now in the release record; this one goes in with the next
  push.
- **Repository: done.** **License: done** (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`; then set `downloadURL` and `notarized`.
- **Real-Mac testing:** the Mac agent's job, as above.

## Round 27 — Tuesday 15 and Wednesday 16 December 2026

The 23:41 UTC firing, run from about 23:10 to 01:20 UTC. One push to the website, at about 01:15 UTC.

### Done
- **Mac handoff `9f85aff` merged** (fast-forward): the Mac build passed with
  384 Swift tests and the five Node test files. Its fixes: missing imports,
  `AXMenu.allPaths`, a notification fallback that is always registered, and
  symlink-safe paths in pack zips and sync. No newer `mac-testing` commits at
  about 01:03 UTC.
- **Any numbered RX** (`884f002`): `com.izotope.RX*` is one app family, and
  "RX 8" or "iZotope RX 8" names it. RX 8's bundle ID is assumed; check on the Mac.
- **Design P7, Fix this step** (`acbdad6`): on a control that isn't found, the
  failure lists the window's closest controls (`StepRepair`, same-role bonus),
  and **Use this one** rewrites the step's target and reruns from that step.
  Pack and team commands are read-only. CLI and Copy report list them too.
- **Phone tabs by app** (`0ce9d5f`): the front app's decks and any-app decks
  are tabs, the rest under **More decks**; **Show on phones** hides a deck and
  its sub-decks; running keys go by command ID (preset keys light now).
  `serve --app`.
- **On/off keys in one step** (`1c33933`): **Shows on/off from…** writes the
  two state rules, then shows only On and Off looks.
- **Coming from SoundFlow and Solo from a list** (`6191f34`): three Get started
  steps for switchers; Pro Tools starter 1.23.0 adds Solo a track from a list
  (SDK); `run --input` answers Ask and Choose; the Pro Tools guide has an SDK
  section.
- **Deck designer copy, paste, duplicate, undo** (`5780668`), and **Make a
  deck from a tag or search** (`73898c8`, `make-deck`). The pack script still
  has its own deck builder; sharing `DeckGenerator` with it is open.
- **Design P9, Packs** (`02a9236`): a Packs screen with updates and browse in
  place, Connections renamed Devices, Team/Branding/Sync behind one Studio
  item until a team exists, Go menu Command-1 to 9.
- **Design P6, script editor** (`60f79bd`): token colours, line numbers, Check
  problems marked in the gutter with a dotted underline, and ✓/✕ per line
  from the last run. Each script call now passes its own line (the prelude
  reads `command.js` frames from the stack), recorded as `StepRecord.line`
  and in `run --json`. Tested in Node (V8); JavaScriptCore's stack format
  needs checking on the Mac: if it differs, lines are simply absent.
- **Design canvas:** new **Packs** and **Script editor** boards (in the
  Settings and support row). Older boards' sidebars still say Connections.
- **Site** (`8c7ea87`): the script editor card and comparison row.
- Checks: 410 Swift tests, the Node tests, both surface e2e tests, lint of 642
  pack files, the site build and tests: all pass.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Merge `mac-testing`** and act on its handoff. New things for the Mac
   agent to try: the script gutter (do lines come through JavaScriptCore?),
   Fix this step on a real dialog, phone tabs with two apps, on/off keys,
   deck copy/paste/undo, Make a deck, the Packs screen, RX 8's bundle ID.
2. **Pro Tools SDK in a real Pro Tools** (Mac), as before.
3. **Script editor, next** (`docs/research/round27-script-editor.md`; no
   SoundFlow release since 6.2.4 in July was found, and its debugging is
   `log()` plus a log file with "Line N"):
   1. Breakpoints in the gutter, and the next step's line highlighted while
      stepping (M); `StepRecord.line` and `stepGate` are in place.
   2. Every console line knows its script line: `log()` and errors carry it,
      and clicking a row selects the line (S).
   3. Hover docs, and option names inside `{ }` (M).
   4. Go to line, Command-L (S). Find and replace is done (`usesFindBar`).
   5. Preview and diff a saved version before Restore (S–M).
   6. "Copy for help": script, inputs, last run with line marks and log, as
      Markdown for an issue or forum post (S).
4. **Not doing:** sharing `DeckGenerator` with the pack script. The packs'
   All commands pages each go Back to All commands, not to the page before,
   on purpose, so the layouts differ; the Python stays.

Also done after the entry above: the canvas sidebars (12 boards: Packs,
Devices, Studio; Connections board titled Devices), clicking a gutter mark
shows it with Show the run (`c5605a7`), and find and replace in scripts.

### What going live needs
- **Publish the site: done.** Latest push `8a42c8d7` at about 01:15 UTC,
  verified live at about 01:18 UTC (production `dpl_9m1mG9moNMUuCvahf7vaMr2mhYuY`
  READY): on the subdomain `/`, `/docs/`, the user guide and
  `/packs/index.json` (Pro Tools starter 1.23.0) return 200, a missing page
  404, and the page shows the new script editor copy;
  `nathanfennel.com/sonicflow/`, `nathanfennel.com/`, `/super-kid-maker`,
  `superkidmaker.` and `weather.` end at 200. Round 26's verification is now
  in the release record; this one goes in with the next push.
- **Repository: done.** **License: done** (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`; then set `downloadURL` and `notarized`.
- **Real-Mac testing:** the Mac agent's job, as above.

## Round 26 — Tuesday 15 December 2026

The 21:41 UTC firing. One push to the website, at about 21:51 UTC.

### Done
- **Pro Tools SDK, batch 1** (`4586dd7`, round 25's item 2):
  - A **Get session info** step and `proTools.session()`: name, file, folder,
    sample rate, bit depth and timecode rate in plain words.
  - Pro Tools starter 1.22.0 adds a **Pro Tools SDK** deck with nine
    commands: export selected clips to the session's Bounced Files, rename
    the selected track, add a marker by name, go to a marker by name, refresh
    markers without opening Memory Locations, session info, loop toggle (its
    key lights at once), unmute all, and show all tracks.
  - Field and value names come from the SDK's request types, read from
    py-ptsl's stubs.
  - The stand-in server now runs session info, the loop toggle and export
    clips. It caught a bug: `duplicate_names` was sent as a list.
  - Print mix is left out: ExportMix's body is large, and its first Pro Tools
    version needs checking on a Mac.
- **Every SDK command needs Pro Tools 2023.3**, when registration arrived.
  The "2022.12" requirements and notes now say 2023.3.
- **The site leads with the SDK** (`bd648c5`, round 25's item 3):
  - Title, meta, hero and the Pro Tools FAQ name the SDK.
  - The Pro Tools card is grouped by job.
  - The hero line reads "Source on GitHub · GPL-3.0 license · signed,
    notarized build: in progress" instead of "Version 0.1.0".
  - The pre-release note links GitHub releases.
  - The guide is retitled "Pro Tools Scripting SDK (PTSL)".
- **Two bugs from the decks comparison** (`9b88c6e`;
  `docs/research/round26-decks-surfaces.md`):
  - Deck key labels now fill `{{state}}` on Stream Decks, phones and the
    Deck window, as surfaces already did.
  - A 15-key Stream Deck started Pro Tools users on the empty Markers deck;
    it now starts on Tracking. A new Stream Deck's default deck follows your
    DAW.
  - The site's comparison now credits SoundFlow's basic Neo support (checked
    in its changelog).
- **Check my DAW asks Pro Tools directly** (`0be9182`): a row with the
  session, its format and track count, or why there's no answer. The design
  canvas's Check my DAW board shows both states.
- **Mac agent:** still no `mac-testing` branch on GitHub at about 21:55 UTC.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Merge `mac-testing`** and act on `docs/handoff/mac-agent.md` when it
   appears: compile errors first, then probe results.
2. **Design P7, "Fix this step"** (M): the failure card lists the controls
   that are in the window, each with Use this one, which rewrites the target
   and re-runs from that step.
3. **Phone tabs by app** (M): send each deck's app in the snapshot, show the
   front app's decks first and the rest behind More decks, add a Show on
   phones toggle, and mark keys running by command ID, not by label.
4. **One-step on/off keys** (S–M; Mac to try): "Shows on/off from…" in the
   key inspector writes the two state rules.
5. **Setup for switchers and an SDK first command** (S; Mac to try):
   "Coming from SoundFlow" (paste scripts, learn old keys, hand over the
   Stream Deck), and Toggle solo with a track picker. The Pro Tools guide
   gets an SDK section.
6. **Deck designer: copy, paste, duplicate and undo for keys** (S; Mac).
7. **Make a deck from a tag or selected commands** (M): one Swift deck
   generator shared with the pack script.
8. **Design P9 (Packs place) and P6 (script editor)**, as in round 25.
9. **Pro Tools SDK in a real Pro Tools** (Mac): header version, enum
   spellings, ExportMix for Print mix, and whether CreateMemoryLocation needs
   a number.

### What going live needs
- **Publish the site: done.** Latest push `1cb889a6` at about 21:51 UTC,
  verified live at about 21:54 UTC (production `dpl_BC1AU7XVxCaiSp7B1A8mtXtSjMiC`
  READY):
  - On the subdomain: `/`, `/docs/`, the SDK guide (titled "Pro Tools
    Scripting SDK (PTSL)") and `/packs/index.json` (Pro Tools starter
    1.22.0) return 200, and a missing page 404.
  - `nathanfennel.com/sonicflow/`, `nathanfennel.com/`, `/super-kid-maker`,
    `superkidmaker.` and `weather.` end at 200.
  - The next push adds this to the release record.
- **Repository: done.** **License: done** (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`. Then set `downloadURL` and
  `notarized`, and the hero shows the download.
- **Real-Mac testing first:** the Mac agent's job. Build, run `sonicflow-cli
  probe all` with each DAW and RX open, and try the SDK commands.

## Round 25 — Tuesday 15 December 2026

The 17:41 and 19:41 UTC firings, run late as one round. One push to the website, at about 20:08 UTC.

### Done
- **Pro Tools' own scripting interface, built in** (`8c9d8ba`). SonicFlow now
  talks to Pro Tools 2023.3 and later on its scripting port, with no add-ons:
  - A small gRPC client of its own (HTTP/2 frames, HPACK with Huffman
    decoding, protobuf), with no dependencies. It is tested against RFC 7541's
    examples and a stand-in server.
  - Steps: Select tracks, Set track state (mute, solo, record arm, hidden,
    inactive, with Toggle), List tracks, and Send a raw command.
  - `sonicflow-cli ptsl` lists and sends commands. Scripts get
    `proTools.sdk`, `tracks`, `mute` and `solo`, and SoundFlow's
    `sf.app.proTools.*` SDK calls map onto it.
  - Starter 1.21.0 adds toggle solo and mute, unsolo all and select tracks.
  - Guide: `docs/pro-tools-sdk.md`. It is not yet tried in a real Pro Tools.
- **Design review against SoundFlow** (`docs/research/round25-design-vs-soundflow.md`)
  and its P1–P5 and P8 items (`a554f49`):
  - Control borders that reach 3:1, and Increase Contrast support.
  - The Library works from the keyboard (arrows, Return runs, Space dry-runs).
  - Trigger chips and a favorite star in the editor header.
  - A Go menu (Cmd-1 to 8), Find Command (Opt-Cmd-F), and the Minimal and
    Touch layouts.
  - The design canvas's Macro editor board shows the chips and star.
- **Public repository.** Main is pushed to `fennelouski/sonicflow`. Sample
  names in tests and comments are neutral (`b7df0be`). Older commits keep the
  PRD's persona names.
- **Site** (`a8e9d4e`): it links the repository, and the building guide
  clones it. Published as website `f9ca4d51`.
- **Trigger editor defaults** (design P10, `6fa41b8`): Add trigger listens
  first, runs the command you were on, in that command's app. Apps are picked
  by name and icon, with the bundle ID under Advanced. The keyboard map has a
  search field.
- **Every SDK command by name** (`3bee18b`). A comparison subagent
  (`docs/research/round25-site-onboarding-sdk.md`) found the import report
  called SoundFlow's `getSessionPath` and `renameTrack` supported when they
  would fail. SonicFlow now knows all of Avid's command names and numbers
  (read from py-ptsl's stubs, BSD-3-Clause; names and numbers only).
  `invalidate()` does nothing, and SoundFlow's own helpers and unknown names
  are listed with advice. The site's wording says "by command name".
- **Mac agent:** handed a prompt and a bundle. No `mac-testing` branch or
  handoff on GitHub yet at about 20:10 UTC.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Merge `mac-testing`** and act on `docs/handoff/mac-agent.md` when it
   appears: compile errors first, then probe results.
2. **SDK starter commands, batch 1** (M; Mac to verify): export selected
   clips to the session folder, rename the selected track, add or go to a
   marker by name, a session info key, a loop toggle that lights, unmute all
   and show all, and print mix.
3. **The site leads with the SDK** (S): hero, title and meta, the Pro Tools
   card and its out-of-date FAQ, a generated SDK command reference, and a
   status strip ("Signed, notarized build: in progress") in place of
   "Version 0.1.0", plus "Watch releases on GitHub".
4. **Design P7, "Fix this step"** (M): the failure card lists the controls
   that are in the window, each with Use this one, which rewrites the target
   and re-runs from that step.
5. **Setup for Pro Tools and switchers** (S; Mac to try): an SDK row in
   Check my DAW, an SDK first command (Toggle solo with a track picker), and
   "Coming from SoundFlow" (paste scripts, learn old keys, hand over the
   Stream Deck). The Pro Tools guide gets an SDK section.
6. **Design P9, Packs** (M): a Packs place in the sidebar with updates and
   browse in place, Studio items folded until a team is joined, Connections
   renamed Devices.
7. **Design P6, script editor** (L): token colours, line numbers, Check's
   errors in the gutter, and the last run's pass or fail per step.
8. **Pro Tools SDK in a real Pro Tools** (Mac): the header version, track
   attribute names, and whether a session ID survives a reconnect.

### What going live needs
- **Publish the site: done.** Latest push `f9ca4d51` at about 20:08 UTC,
  verified live at about 20:12 UTC:
  - On the subdomain: `/`, `/docs`, the Pro Tools SDK guide and
    `/packs/index.json` return 200, a missing page 404, and the page links
    the repository.
  - `nathanfennel.com/sonicflow/`, `nathanfennel.com/`, `/super-kid-maker`,
    `superkidmaker.` and `weather.` end at 200.
  - The next push adds this to the release record.
- **Repository: done** (public, `projectURL` set).
- **License: done** (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`. Then set `downloadURL`.
- **Real-Mac testing first:** the Mac agent's job. Build, run `sonicflow-cli
  probe all` with each DAW and RX open, and fix names.

## Round 24 — Tuesday 15 December 2026

The 15:41 UTC firing. One push to the website, at about 15:52 UTC.

### Done
- **Live starter 1.9.0** (`86ef2b1`), round 23's items 1 and 2:
  - Undo history; Copy time (Command-Shift-C from 12.4, Edit > Copy Time
    before); Paste time; Delete time.
  - Through Live's menus: Consolidate time to new scene, Slice to new MIDI
    track, Convert harmony, melody or drums to new MIDI track, and Chase
    MIDI notes.
  - Link tracks, Unlink tracks and Bounce track in place (12.2) right-click
    the header of the track you name.
  - A `live-track-context` probe, with a test.
- **RX starter 1.1.0** (`de1daca`), item 4: Spectral De-noise, Dialogue
  Isolate, Mouth De-click, Breath Control, De-ess, Normalize and Fade open or
  render through the Modules menu, plus Learn Spectral De-noise. Opening
  tries Modules > Open Module Window > the module, then the module straight
  under Modules.
- **Lint checks keys** (`fdd8ec8`). A `keys.press` step whose key SonicFlow
  has no code for now fails lint. That found a real bug: Pro Tools' **Nudge
  later** pressed `num+`, which parsed as `num` and couldn't be pressed on a
  Mac. The parser now reads a trailing `num+`, and the key names live in the
  engine so Linux can check them. `deploy-site.sh` lints before it builds.
- **Site** (`fdd8ec8`, `de1daca`), item 5:
  - A dated **Checked on every build** line, under the pack cards.
  - The SoundFlow comparison shows 8 rows (price, account, internet, Macs,
    team sharing, commands, release, source), with 14 more in a disclosure.
  - Price says "Free for everyone, forever: no paid tiers, no trial, no
    account".
  - The Live and RX cards name the new commands.
- **Logic starter 1.10.0 and 1.11.0** (`e8e8996`, `c043fa7`), item 3:
  - Show Library (Y before 13, B in 13); Next and Previous patch (] and [).
  - Logic 13 only: Load patch by name (Cmd-F, type, choose **Name
    Contains**, Down, Cmd-Return). Research found that Return there runs
    "Sounds like", a search by description. Save track as patch chooses
    "Save as Patch" on the track header.
  - A `logic-inspector` probe, for the Setting pop-up's name and the track
    header menu (`feab78e`).
  - Recall channel strip setting waits for that probe: no public script
    shows the pop-up's accessibility name.
- **Setup offers iZotope RX** (`28e7e54`), the research's first onboarding
  gap. Picking it installs the RX starter, checks for an English Modules
  menu and links the guide. The user guide lists RX.
- **Design:** Check my DAW shows a row for the track header commands: found
  the header, but its menu is only read when a command runs (canvas version
  `1797349764-cd5f`).

### Checks (about 15:50 UTC)
- `swift build`: no warnings. `swift test`: 362 tests, no failures.
- `sonicflow-cli lint Packs`: 537 files, no problems.
- Surfaces build and check, `e2e.js`, `e2e-osc.js`, and the prelude,
  templates and SoundFlow script tests: passed.
- Site build, `site.test.js` (with new checks for the dated line and the
  folded comparison) and `layout.test.js` (23 pages at 390 px): passed.
- `swiftc -parse` on App, Actions/Mac and Triggers/Mac: no failures.

### Research (subagent comparison with SoundFlow, `docs/research/round24-logic-onboarding-cubase-site.md`)
- **Logic:** Y opens the Library in 11 and 12; its Save button is at the
  lower right. Library rows only select with a real mouse click, according
  to SoundFlow staff. In 13, Return after typing runs "Sounds like". Apple's
  guide says Cmd-Enter loads onto the selected track, the release notes say
  Cmd-Return; this needs a Mac.
- **Onboarding gaps:** RX wasn't offered (built). "Something else" leads
  nowhere. Login Items help covers only Elgato's app, not SoundFlow's.
  Setup doesn't say that one key can trigger both apps. The "Bring my
  SoundFlow scripts" chip assumes scripts.
- **Cubase and Nuendo:** SoundFlow has supported them since 2022. Their
  bundle IDs carry the version (`com.steinberg.cubase12` to `15`). An app
  family by prefix would cover new versions on day one.
- **Site:** name RX in the hero and meta; mention Stream Deck + dials; give
  each pack card an anchor; add structured data saying it's free.

### After the push (on Nathan's "Keep working", about 16:00 to 16:45 UTC)
Not published yet: the 17:41 round publishes it with its own work.
- **Cubase and Nuendo** (`f2658f8`), build items 1 and 3:
  - `AppFamily.versioned`: any `com.steinberg.cubase` or `nuendo` ID
    followed by a version number (or `pro`) is one app, so Cubase 16 or 17
    needs no update. `running()` also scans for versions newer than the list.
  - Names: "Cubase 16" shows for a member, and "Cubase Pro 14" finds it.
  - Connections lists both apps.
  - **Cubase starter and Nuendo starter 1.0.0**: the same 36 commands from
    Steinberg's default keys, an Essentials deck and All commands.
  - `docs/getting-started-cubase.md`. Setup offers both apps.
  - Site: a Cubase and Nuendo card and FAQ; the hero and meta name every app
    with a pack; pack cards have anchors (`#cubase`); free-app JSON-LD.
- **SoundFlow notice** (`cf0adeb`), item 2 in part: Login Items for
  SoundFlow too, and advice to give the two apps different shortcuts.
  "Something else" was left as it is: Cubase and Nuendo are now named
  choices. The SoundFlow chip is unchanged.
- **Voice** (`507cc95`): `docs/voice-control.md`, on macOS Voice Control
  custom commands pressing a shortcut. The comparison's Triggers row links
  it. Not tried on a Mac.
- **Design:** setup's app chips include Cubase, Nuendo and iZotope RX
  (canvas `1797352809-7619`).
- Checks: 363 tests, lint 625 files, surfaces, e2e, scripts, parse, site and
  layout (25 pages): all passed.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Publish** the work above, and record `dpl_DBs28…` in the release
   record.
2. **Cubase and Nuendo, next** (M; Mac for titles): menu-based commands
   (Export Audio Mixdown, Add Track, MixConsole) once Cubase's menus have
   been read, and a `cubase-menus` probe.
3. **Onboarding** (S): "Something else" picks any running app for the first
   macro; reword the "Bring my SoundFlow scripts" chip for SoundFlow Free
   users, who don't write scripts.
4. **Logic 11 and 12 Load patch by name** (M; Mac): Y, set the Library's
   search field, then a real mouse click on the row.
5. **Recall channel strip setting** once `probe logic-inspector` has run.
6. **Mac probes** (Mac only): `probe all`, now with `live-track-context`
   and `logic-inspector`.

### What going live needs
- **Publish the site: done.** Latest push `6a60c59d` at about 15:52 UTC,
  verified live (production `dpl_DBs28tqj1F4q4f2WQHPcmzrd1MyV` READY):
  - On the subdomain: `/`, `/docs`, the Live guide, `/packs/index.json` and
    the Logic 1.10.0 pack return 200, and a missing page 404. The page has
    the dated line, the folded comparison and the new Price cell.
  - `nathanfennel.com/sonicflow/` redirects (308) to `/sonicflow`, which is
    200. `nathanfennel.com/`, `/super-kid-maker` and `superkidmaker.` are
    200, and `weather.` is 307.
  - The next push adds this to the release record.
  - Logic 1.11.0 and setup's RX choice are committed but not yet published.
- **License: done** (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`.
- **Real-Mac testing first:** build and run on a Mac, run `sonicflow-cli
  probe all` with each DAW and RX open, and fix names. Then try rounds 16 to
  24's work.
- **Repository:** a public GitHub repository, then set `projectURL`.

## Round 23 — Tuesday 15 December 2026

Started at 13:31 UTC on Nathan's "Start that round now". The 13:41 UTC
firing arrived during it and ran as part of it. This session's worker
restarted at about 15:05 UTC; no work was lost. Entry written at about
15:20 UTC. Two pushes to the website: one at about 13:33 for Nathan's
round, with the license and the domain record, and one at about 15:15 for
the 13:41 firing.

### Done
- **License: GPL-3.0** (`67bc8c7`, round 22's close). Nathan asked me to
  choose. The site names it and still doesn't say "open source" before the
  repository is public.
- **Domain live** (about 13:28 UTC): `sonicflow.nathanfennel.com` added to
  the `nathanfennel-com` Vercel project after Nathan reconnected the
  connector. Verified at once, Let's Encrypt certificate. The docs index's
  links broke at `/docs` (no trailing slash); fixed (`4e747b9`).
- **Commit and Freeze** (`587fc97`), round 22's item 1. Pro Tools starter
  1.19.0:
  - **Commit up to insert** and **Freeze up to insert** right-click an insert
    and choose "… Up To This Insert".
  - **Commit with settings** fills in Commit Tracks and clicks OK.
  - `ui.rightClick` takes an `item` to choose from the context menu it
    opens, and SoundFlow's `popupMenuSelect({ isRightClick })` runs on it.
- **Step editor fix** (`35d2130`): the menu-path field always saved to
  `path`, so a Right-click step's item would have gone to the wrong key.
- **App families** (`1274751`), research item 2. `com.izotope.RX` means
  RX 10, 11 or 12, whichever is installed or in front. This covers:
  - the frontmost app, app events, actions, version checks and screenshots;
  - Connections and Troubleshooting;
  - SoundFlow's `sf.ui.izotope`.
- **iZotope RX starter 1.0.0** (`5c05093`), research item 1 and a PRD gap:
  - 60 commands, written from the RX 11 manual's default shortcuts: open or
    render 14 modules, Repair Assistant, Learn and Suggest, Find Similar,
    the tools, preview, Module Chain, Batch, Send back, Discard and Export.
  - Repair and Edit and deliver decks, and All commands.
  - `docs/getting-started-rx.md`, and an `rx-menus` probe.
- **Send to RX fixed** (`5c05093`), research item 3. Pro Tools starter
  1.20.0: it finds `RX * Connect` under Noise Reduction or iZotope and
  clicks Repair before Send. New **Render RX Connect**.
- **Site** (`7a574d9`, `5c05093`):
  - the Pro Tools card names the new commands;
  - an RX card with a Needs line, and an RX FAQ answer;
  - the header's Changelog button now opens the changelog (it jumped to the
    hero);
  - the pre-release note links the feed.
- **Design**: the canvas's Connections screen shows apps that may hold the
  Stream Decks, Elgato's and SoundFlow, each with Quit (canvas version
  `1797341695-a2cb`).
- Surface e2e no longer pins the Editing deck's count (`a5f60a4`).

### Checks (about 15:10 UTC)
- `swift build`: no warnings. `swift test`: 362 tests, no failures.
- `sonicflow-cli lint Packs`: 499 files, no problems.
- Surfaces build and check, `e2e.js`, `e2e-osc.js`, and the prelude,
  templates and SoundFlow script tests: passed.
- Site build, `site.test.js` and `layout.test.js` (23 pages at 390 px):
  passed.
- `swiftc -parse` on App, Actions/Mac and Triggers/Mac: no failures.

### Research (subagent comparison with SoundFlow, `docs/research/round23-rx-live-logic-site.md`)
- **RX:**
  - RX 12 is current (April 2026), and iZotope now belongs to Boris FX.
  - The bundle ID changes with each version (RX11, RX12).
  - RX Elements has no Audio Editor.
  - SoundFlow's RX package has over 300 commands and needs Cloud Pro.
- **Live:** Link Tracks is only in the track header's right-click menu. The
  Live starter lacks Undo History, Copy, Paste and Delete Time, Consolidate
  Time to New Scene, Slice to MIDI, and Bounce Track in Place (12.2).
- **Logic:** SoundFlow's "Recall Track Preset" uses the channel strip's
  Setting pop-up. In Logic 13, Cmd-Return loads a Browser patch onto the
  selected track. Before 13 the Library is Y, and the starter lacks it.
- **SoundFlow news:** nothing since 15 December; prices unchanged.
- **Site:** the gaps were the header link, the feed, RX, a proof strip and
  the long comparison. The first three are built.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Live menu and key commands** (S; Linux): Undo History (>=12.1),
   Copy Time (>=12.4), Paste Time, Delete Time, Consolidate Time to New
   Scene, Slice and Convert to New MIDI Track, Chase MIDI Notes.
2. **Live context-menu commands** (M; target needs a Mac): Link Tracks,
   Unlink Track(s), and Bounce Track in Place through `ui.rightClick` on the
   selected track header. Add a `live-track-context` probe.
3. **Logic patches** (M): Show Library (Y, <13), Load patch by name (13:
   Cmd-F, type, Cmd-Return), Save track as patch, and Recall channel strip
   setting by name through the Setting pop-up.
4. **RX through the Modules menu** (S; Mac for titles): Spectral De-noise,
   Dialogue Isolate, Mouth De-click, Normalize and Fade, which have no keys.
5. **Site** (S): a dated "checked on every build" strip, and a short
   comparison with the rest in `<details>`.
6. **Mac probes** (Mac only): run `probe all`, now including `rx-menus`
   and `pt-freeze-commit`.

### What going live needs
- **Publish the site: done.** `sonicflow.nathanfennel.com` serves the site
  with a valid certificate. Latest push `cefca071` at about 15:15 UTC,
  verified live (production `dpl_E7mL3PuHitsmYqR6qjHvmAPALL38` READY): on the
  subdomain, `/`, `/docs`, the RX guide, `/packs/index.json` and the RX pack
  200, a missing page 404, and the header's Changelog button, RX card and
  feed link present; `nathanfennel.com/sonicflow/`, `nathanfennel.com/`,
  `/super-kid-maker` and `superkidmaker.` 200, `weather.` 307. The next push
  adds this to the release record. To update:
  `WEBSITE_REPO=../nathanfennel.com scripts/deploy-site.sh` (with Swift on
  the PATH), then commit there and push `main`.
- **License: done** (GPL-3.0).
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`. Then set `downloadURL` and
  `notarized: true` in `Site/site.json`.
- **Real-Mac testing first:**
  - Build and run on a Mac, including a universal build.
  - Run `sonicflow-cli probe all` with each DAW and RX open, and fix names.
  - Then try rounds 16 to 23's work.
- **Repository:** a public GitHub repository, then set `projectURL`. The
  site then calls SonicFlow open source.
- **AbletonOSC:** linked, not bundled. **SoundFlow comparison:** re-check
  the rows by eye.

### Unverified
- RX 12's bundle ID (one third-party source), and whether 12.1's Boris FX
  rebranding changed it. RX 12's shortcuts are assumed to match RX 11's.
- The RX Connect AudioSuite name and category, the Repair control's type,
  and Repair Assistant's button name.
- Whether context menus show up as the app's own AXMenu children, for
  `@menu` and right-click items.
- Pro Tools' Commit Tracks pop-ups being the first two in the window, and
  the "… Up To This Insert" items on the assignment button or the selector.
- Everything round 22 listed as unverified.

## Round 22 — Tuesday 15 December 2026

Started on Nathan's "Continue", right after round 21's push and ahead of
the 13:41 UTC firing. Entry written at about 13:20 UTC.

### Done
- **SoundFlow holding the Stream Deck** (`7eb9844`, `2d9eac4`), round 21's
  item 1. `StreamDeckSetup.holders` lists every running app that can hold the
  Stream Decks, Elgato's and SoundFlow's (bundle ID `org.soundflow.sfsx`, or a
  name containing SoundFlow), and Connections lists each with a Quit button.
  SoundFlow's note says it drives Stream Decks on its paid plans and trial,
  not on SoundFlow Free, and that it can stay installed.
- **Importer: `selectionGetInfo` and `selectionDoStartAndEndOfSelection`**
  (`6854884`), round 21's item 6. `isEmpty` reads whether Edit > Trim Clip >
  To Selection is enabled; the other fields stop with a clear message. The
  second plays a short pre- and post-roll at the selection's two ends.
- **Copy inserts to selected tracks** (`c6b7006`), round 21's item 3. Pro
  Tools starter 1.18.0 reads inserts A to E on the first selected track and
  puts the same plug-ins, by name, on the others.
- **Freeze or unfreeze tracks** (`646b2d7`), part of round 21's item 4. It
  chooses Track > Freeze or Unfreeze, whichever is there and enabled, and
  says when it's greyed out. No version rule: Freeze dates from Pro Tools 12.4.
- **Pick a design later** (`44e90c8`, canvas Setup updated to match), round
  21's item 7. Setup shows the current look as a line with "Choose another
  look", not four cards.
- **Live's Computer MIDI Keyboard** (`2d9eac4`), round 21's item 5. Live
  starter 1.8.0: each letter-key command reads Options > Computer MIDI
  Keyboard first. While it's on, Live 12 gets Shift with the letter; Live 11
  stops with a message. New **Computer MIDI keyboard on or off** (M). Bounce
  to new track needs Live 12.2. `LiveMIDIKeyboardTests` covers the four cases.
- **Site by job** (`14818ca`). The Logic Pro and Ableton Live cards say what
  each pack does by job, in place of the first 14 names, and all three DAW
  cards have a Needs line linking their getting-started guide. The Live and
  Logic guides were corrected (the MIDI keyboard; 8 Logic decks).
- **Freeze and Commit probe** (`3b686fa`). `probe pt-freeze-commit` lists the
  Track menu, opens Commit... and cancels it, and reads the track-name and
  insert A context menus (`ui.dump` takes `@menu`). Fixed on the way: probe
  reports dropped anything read inside a Try, including the Memory Locations
  table.
- Surface e2e no longer pins the Mixing deck's count (`4d6c09c`).
- Published to nathanfennel.com/sonicflow (`7fb559b9`), see Going live.

### Checks (about 13:15 UTC)
- `swift build`: no warnings. `swift test`: 361 tests, no failures.
- `sonicflow-cli lint Packs`: 425 files, no problems.
- Surfaces build and check, `e2e.js`, `e2e-osc.js`, and the prelude,
  templates and SoundFlow script tests: passed.
- Site build, `site.test.js` (now checks the three Needs lines) and
  `layout.test.js` (22 pages at 390 px): passed.
- `swiftc -parse` on App, Actions/Mac and Triggers/Mac: no failures.

### Research (subagent comparison with SoundFlow, `docs/research/round22-midi-keyboard-freeze-site.md`)
- **SoundFlow's bundle ID** is `org.soundflow.sfsx`; SoundFlow Free (with
  Pro Tools) has no Stream Deck support.
- **Send controls** have the same titles as the inserts (`Send selector A`,
  `Send Assignment A`), from a public SoundFlow error report.
- **Freeze** came in Pro Tools 12.4; **Commit Up To This Insert** and
  **Freeze Up To This Insert** come from an insert's context menu; the
  Commit Tracks window's settings were listed. Titles still need a Mac.
- **soundflow.org's Logic and Live pages** describe their packs by job and
  name their requirements (a paid plan, Logic 10.8+, Live 12.1+). SonicFlow's
  page now does the same without the paid part.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Commit with settings, and Commit or Freeze up to insert N** (M; Linux
   script, Mac to confirm). Inputs for Commit's pop-ups and checkboxes; for
   "up to insert N", right-click insert N and choose the item. Use
   `pt-freeze-commit`'s report for the titles when there is one.
2. **iZotope RX starter pack** (M; Linux), a PRD gap: Connect, Repair
   Assistant, render and send back, by menu.
3. **Live: Link Tracks and hard-to-map commands** (S/M), which soundflow.org
   lists for Live.
4. **Logic: track presets and patches** (M), "Recall Track Presets and
   Channel Strip settings" on soundflow.org; SonicFlow has channel strip
   settings only.
5. **Importer: "Send Assignment X" fallback** (S; only if a Mac shows the
   selector doesn't open the menu).
6. **Mac probes** (S; Mac only): run `probe all`, including
   `pt-freeze-commit` and `live-menus` (the MIDI keyboard's tick).

### What going live needs
Unchanged from round 21, with these updates:
- **Publish the site:** latest push `7fb559b9` at about 13:16 UTC; the
  release record has round 21's verification (`dpl_3KscH5SzPTqY1yU4veGV7Th1tEcK`)
  and this update. Verified after it went live (production
  `dpl_12XgvbJqACdvaHNNeePpnVHPgciw`): `nathanfennel.com/` 200,
  `/super-kid-maker` 200, `superkidmaker.` 200, `weather.` 307, and
  `/sonicflow/` `index.html` (with the Needs lines), `packs/index.json`, the
  Pro Tools 1.18.0 and Live 1.8.0 packs and `changelog.xml` 200. The next
  push adds this to the release record. **Still needed:** add `sonicflow.nathanfennel.com` to the
  `nathanfennel-com` Vercel project (Settings, Domains).
- **License: done.** Nathan asked me to choose: GPL-3.0 (`67bc8c7`), so every
  shared copy stays free. `LICENSE`, the README, `Site/site.json` and the
  Surfaces package name it; the site goes out with it in the next push.
- **Domain: done.** After Nathan reconnected the Vercel connector,
  `sonicflow.nathanfennel.com` was added to `nathanfennel-com` (about 13:28
  UTC) and verified at once (Vercel DNS). Let's Encrypt certificate, valid to
  8 March 2027. Checked: `/` 200 (the home page), `/docs` 200,
  `/packs/index.json` 200 JSON, `/packs.html`, `/docs/user-guide.html` and
  `/changelog.xml` 200, `/no-such-page` 404; `nathanfennel.com/` 200,
  `superkidmaker.` 200, `weather.` 307 as before. One bug found: at `/docs`
  (no trailing slash) the docs index's links went one folder too high; fixed
  in the site build (`../docs/` links) and goes out with the next push, with
  the GPL-3.0 wording. `docs/handoff-add-sonicflow-domain.md` is no longer
  needed.
- **Signing, real-Mac testing, repository, AbletonOSC, the comparison:** as
  in round 21.

### Unverified
- Which SoundFlow bundle (the app or its helper) carries
  `org.soundflow.sfsx`, and whether SoundFlow relaunches after it's quit.
- Pro Tools' Commit titles (Commit... or Commit; Commit Up To This Insert)
  and which insert control takes the right-click.
- Live 11's Options > Computer MIDI Keyboard title, and that Live 12 runs
  Shift with a letter as the shortcut while the keyboard is on.
- That Copy inserts reads a plug-in's name from the selector's value.
- That context menus are the app's own AXMenu children, for `@menu`.
- Everything round 21 listed as unverified.

## Round 21 — Tuesday 15 December 2026

Started at the 09:41 UTC firing. The 11:41 firing arrived at 12:53, after a
restart of this session's worker, while this round was still going, so the two
ran as one round. Entry written at about 13:05 UTC.

### Done
- **Steps for an app version** (`96e98bd`), round 20's item 1. A step can
  carry `appVersions` (`<13`, `>=12, <12.3`); on other versions it's skipped,
  and if the version can't be read the command stops and says so. Lint
  checks the range, and the macro editor has an **Only on app versions**
  field. Logic starter 1.8.0: Smart Controls and Show Flex by version, Show
  Browser on 13 only. Live starter 1.7.0: Follow by version; Metronome,
  Freeze, Clip View and Device View need Live 12.
- **Logic starter 1.9.0** (`e0e79f3`), from this round's research: Track zoom
  in, out and reset and Reset zoom on all tracks switch to Option-Command at
  12.3; Loop regions is L before 13 and Control-L in 13. It never presses
  Control-L on 12.x, where that converts loops to regions. Toggle track zoom
  is offered before 12.3 only, because Apple lists Option-Command-Z for Undo
  History too. The new commands, and 13's Smart Controls, Flex and Browser,
  have deck icons.
- **Reproducible pack zips** (`0e5c4e7`): sorted names, a fixed date, the
  same bytes on every build, so the website repository only changes when a
  pack does.
- **SoundFlow importer** (`fcc4e39`, `62780ae`, `4e31d5b`), round 20's items 2
  to 4:
  - `selectedTracks`, `toolsSelect`, `editModeSet`, `memoryLocationsWindow`;
  - `confirmationDialog` and `confirmationButtonDialog`. On the Mac, an
    untitled window with a button counts as a dialog, and so does a titled
    one whose own buttons include OK or Cancel;
  - on a track: `trackInsertOrSendSelect` (the path's last item through
    `ui.popUpFind`, for every selected track if asked, with
    `skipWhenValueIs`), `trackInsertToggleShow`, `trackInsertToggleBypass`,
    and `insertButtons`, `insertSelectorButtons`, `sendButtons` and
    `sendSelectorButtons`. The send titles are guessed from the insert ones.
- **Pause key moved** (`bbecdd8`): Ctrl-Option-Cmd-P is Logic's Toggle
  Autopunch Mode, which SonicFlow caught first. Pause is now
  Ctrl-Option-Cmd-/. `ConflictChecker.globalKeyWarnings` says when the
  palette, panic or pause key is one macOS or a DAW uses, shown under each
  key in Settings > Shortcuts. Logic's Autopunch and pre-12.3 zoom keys are
  in the known shortcuts.
- **Setup for a first run** (`3ad3905`), from the research:
  - a **Move SonicFlow to Applications first** card when it runs from
    Downloads, a disk image or a translocated copy (`InstallLocation`,
    tested);
  - **Open SonicFlow when I log in** (SMAppService) in setup and Settings >
    Shortcuts, saying it stays in the menu bar;
  - Check my DAW for every picked DAW, also on Troubleshooting, where Get
    started's **Check your DAW** now opens;
  - Join a team behind a link;
  - the shortcut sheet and the palette tour line say when Input Monitoring
    is still off;
  - docs: move to Applications first, Logic 12.3 and 13 keys, SoundFlow
    holding Stream Decks, the menu bar icon's states, "Commands to try".
- **Site** (`03e3e09`): the Logic and Live answer says which keys follow the
  app's version; the Pro Tools answer covers plug-in and plugin menus. New
  answers on keeping SoundFlow installed and on Windows. A comparison row for
  commands and decks made by scripts, quoting SoundFlow's staff with a link.
  The page's script check reads single import rules again, so
  `trackShowByName` and `trackOpenPlugin` are flagged as in the app.
- **Publishing** (`700d4d9`, `967e4a4`): Nathan said to publish through the
  existing nathanfennel.com project. `scripts/deploy-site.sh` copies the
  built site into that repository's `public/sonicflow`.
  `scripts/release-app.sh` signs, notarizes and staples a release on a Mac.
  The pack counts on the page now include script commands.
- **Published twice**: `ef79b726` in the morning, then `fa7c3d9e` at 12:57
  UTC with this round's site, docs and packs. Each time only
  `public/sonicflow` and the release record changed in that repository.
  The production deployment `dpl_3KscH5SzPTqY1yU4veGV7Th1tEcK` went live:
  the new FAQ is served, and `nathanfennel.com/`, `/super-kid-maker`,
  Super Kid Maker's subdomain, the Logic 1.9.0 pack, the user guide and the
  changelog feed answer 200, weather's subdomain its usual 307. The release
  record there gets this verification on the next push (one push a round).
- **Design** (canvas, version `1797339399-e870`): the Permissions step has
  the new lead, the new Pause key and the Move to Applications card. The
  Setup step has a Keep it running card with Open at login.

### Checks (about 12:55 UTC)
- `swift build`: no warnings. `swift test`: 359 tests, no failures.
- `sonicflow-cli lint Packs`: 422 files, no problems.
- Surfaces build and check; `e2e.js`; `e2e-osc.js`; the prelude, templates
  and SoundFlow script tests: all passed, the last run after the insert
  calls.
- Site build, `site.test.js` and `layout.test.js` (22 pages at 390 px):
  passed.
- `swiftc -parse` on every file in App, Actions/Mac and Triggers/Mac: no
  failures.

### Research (subagent comparison with SoundFlow, `docs/research/round21-onboarding-site-logic-keys.md`)
- **Logic keys by version**: Apple's 11.2, 12.0, 12.2, 12.3 and 13.0 tables
  were read. Track zoom moved in 12.3, not 12.0. Loop Regions moved in 13,
  and Control-L means something else before it. Built this round.
- **SoundFlow's forum post -19459**: staff confirm that meta commands, and
  Dynamic Decks and Surfaces, are for their Developer Program. The site
  quotes and links it.
- **Onboarding**: SoundFlow's flow hasn't changed since round 19. SonicFlow
  gaps found: no open at login, Check my DAW unreachable after setup, silent
  shortcuts without Input Monitoring, the Pause key on Logic's Autopunch, no
  install step, and nothing about SoundFlow holding Stream Decks. All but
  the last are built; the last is in the docs and FAQ, and detecting
  SoundFlow is item 1 below.
- **Site**: answers for switchers (keep SoundFlow, versions, Windows) were
  added. Still open: rewriting the Logic and Live sections by job, and a
  requirements line per DAW.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Detect SoundFlow holding the Stream Deck** (S; Mac to confirm). Look
   for a running app named SoundFlow, as for Elgato's, and say so in setup's
   Devices and on Connections. Its bundle ID is unknown; match by name
   until it's read on a Mac.
2. **Site: Logic and Live by job, and a requirements line per DAW** (S/M;
   site tests). Write the `{{DAW_PACKS}}` paragraphs from pack tags, like
   the Pro Tools one, and add "Needs: English menus, default key commands…"
   with a link to each getting-started page.
3. **Copy inserts and sends to selected tracks** (M; Linux script, Mac to
   confirm), round 20's item 5, now on `trackInsertOrSendSelect`.
4. **Freeze and Commit** (S/M), round 20's item 6.
5. **Live: "I play notes with the computer keyboard"** (S; Linux), round 20's
   item 7.
6. **Importer: `selectionGetInfo` and `selectionDoStartAndEndOfSelection`**
   (S; Linux), the last cheap Pro Tools helpers.
7. **Pick a design later** (S; design first). Setup could default the design
   and point to Settings, as the research suggests. Decide on the canvas
   first.
8. **Mac probes** (S; Mac only): this round's insert, send and dialog
   titles, the Logic keys by version, and App Translocation.

### What going live needs
Nathan has said (15 December) that the site can be published at
`sonicflow.nathanfennel.com`, and that there is an Apple Developer account.
No domain purchase, email or spending is needed.
- **Publish the site:** done through the nathanfennel.com repository
  (`public/sonicflow`, host rewrites in `next.config.ts`), recorded in its
  `docs/sonicflow-site-release-2026-12-15.md` as a Vercel-only release under
  that repository's AWS migration policy. Latest push `fa7c3d9e`, about 12:57
  UTC. **Still needed:** add `sonicflow.nathanfennel.com` to the
  `nathanfennel-com` Vercel project (Settings, Domains); the connector gets
  403. Until then the subdomain answers `DEPLOYMENT_NOT_FOUND`, and the host
  rewrites are untested. Then check `/`, `/docs`, `/packs/index.json` and a
  404 on it. To update: `WEBSITE_REPO=../nathanfennel.com
  scripts/deploy-site.sh` (with Swift on the PATH), then commit there and
  push `main`.
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`. Serve the zip with `RELEASE_ZIP`,
  then set `downloadURL` and `notarized: true` in `Site/site.json`.
- **Real-Mac testing first:** don't release a download until the app is
  built and run on a Mac, including a universal build. Run
  `sonicflow-cli probe all` with each DAW open, fix names, then try this
  round's work (version steps, the new Logic keys, the importer calls, Open
  at login, the install card, the Pause key) and everything rounds 16 to 20
  listed.
- **License:** Nathan's choice (GPL-3.0 or MIT was asked). Then add
  `LICENSE` and set `license`.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **The changelog feed** works once the site is at its address.
- **AbletonOSC:** linked, not bundled.
- **SoundFlow comparison:** re-check the rows by eye.

### Unverified
- **Option-Command-Z in Logic 12.3 and later:** Toggle Individual Track Zoom
  or Undo History.
- **Logic 12.2.x point releases** match 12.2's keys.
- **Pro Tools send controls** are titled `Send selector A` and
  `Send Assignment A`, like the inserts.
- **Pro Tools confirmation dialogs** are found by the untitled-window-with-a-button
  and OK/Cancel rules.
- **App Translocation:** that an unzipped, notarized SonicFlow run from
  Downloads shows the translocated path, and whether moving it keeps the
  Accessibility grant.
- **SoundFlow and SonicFlow together:** whether both fire on one shortcut,
  and SoundFlow's bundle ID.
- **Open at login:** SMAppService.mainApp with an unsandboxed,
  Developer ID app.
- Everything round 20 listed as unverified.

## Round 20 — Tuesday 15 December 2026

The 05:41 and 07:41 UTC firings arrived together at 07:41, so they ran as one
round. It also covers the work done after round 19's entry, from about 04:10
UTC. Entry written at about 08:00 UTC.

### Done
- **Pro Tools phone layout with lists** (`a936240`), round 19's item 1.
  Pro Tools starter 1.17.0 adds **Pro Tools markers and tracks (phone)**:
  - a scrolling list of markers and one of tracks, by name;
  - a marker's row goes to it and a track's row selects it, and the
    current one is lit;
  - Refresh keys, Add marker, Nudge earlier and later, and Nudge 1 frame
    or 100 ms.
  Setup still offers the tracking layout on a new phone: layouts with lists
  rank with those with presets, since they're empty until refreshed.
- **Memory locations** (`40f1cae`, `d3bbece`), item 2.
  - `proTools.stepMarker(delta)`, `proTools.addMarker(name, { number })`
    and `goToMarker(n, { extend: true })`.
  - SoundFlow's `memoryLocationsGotoDelta`, `memoryLocationsCreate`,
    `memoryLocationsEnsureWindow`, `memoryLocationsShowWindow` and
    `sf.proTools.memoryLocationsFetch()` now run.
  - `extendSelection` works on Goto and GotoDelta: the selection is read
    in samples, the location recalled, and the selection set from the
    earlier start to the later end.
  - **Next marker** and **Previous marker** are on the Markers deck.
  - The SoundFlow scripts doc's not-yet list no longer names calls that
    run.
- **X-keys lights follow state** (`4b8f349`), item 6. A key whose
  command's deck key a state rule lights, such as Loop on, shows both
  colours. `XKeysLights.lit` works this out from the decks and state, and
  the lights refresh on state changes.
- **Lists in more places** (`14d9181`, `9f422ca`), item 5.
  - Ableton Live over OSC 1.4.0 adds **Live markers and tracks (phone)**,
    built by a `lists_phone` helper shared with the Pro Tools layout. The
    OSC e2e checks its rows, the lit track, and that tapping a row sends
    the jump or the selection.
  - A **Choose** step can take `fromState`: the choices are a state list's
    titles, and the step saves the chosen item, so `{{choice.number}}`
    works. Scripts pass `{ fromState }` to `choose`.
  - The Pro Tools starter uses it in **Go to marker by name**.
- **AbletonOSC step in setup** (`8989acf`), item 4.
  - `AbletonOSCSetup` reads Live's Remote Scripts folder: missing, no
    AbletonOSC, a copy under another name such as `AbletonOSC-master`
    from GitHub's zip, a copy one folder too deep, or in place.
  - Check my Live shows the state, with **Open Remote Scripts folder**
    (made if missing) and **Get AbletonOSC**.
  - `osc-check` prints it when Live doesn't answer.
- **List inspector** (`2210da3`, `e2bb281`).
  - A surface List's inspector sets the command's inputs from the row.
  - The lit-row picker, now one view for surfaces and decks, offers the
    items' own fields, such as a marker's number. Before this, the
    markers lists' `{{number}}` couldn't be shown or chosen there.
  - `sonicflow-cli lint` and the inspector warn when a list's command has
    an input that no row fills, since each tap would stop to ask on the
    Mac.
- **Design** (canvas version `1797320828-5440`).
  - Checked how round 19's two boards look.
    - The keypad board's Connections column was crushed to about 160 px,
      with names overlapping their counts. Its columns are rebalanced,
      Set keys sits under each row's text, and Loop now shows the
      state-lit colours, with a legend line for them.
    - The phone markers board loaded without errors. Its full-size view
      couldn't be opened at the zoom this check uses.
  - New board: **Surface designer: a List**. It shows the Pro Tools
    markers and tracks layout with its Markers list selected, and the
    inspector as it now works: row inputs and "its number".
- **User guide** (`90ba3f1`): how a list's row fills its command's
  inputs.
- **Research** filed as `docs/research/round20-keys-inserts-missing-calls.md`;
  summary below.
- **Ready to publish and release** (after the entry above, at Nathan's
  word):
  - the site is served from the nathanfennel.com website repository:
    `scripts/deploy-site.sh` builds it and copies it into that repo's
    `public/sonicflow`, which host rewrites map to
    `sonicflow.nathanfennel.com` (see "What going live needs");
  - `scripts/release-app.sh` signs, notarizes, staples and zips;
  - `App/SonicFlow.entitlements` adds the Apple Events entitlement. The
    hardened runtime that notarization needs blocks AppleScript steps
    without it;
  - `build-app.sh` uses the entitlements, and a timestamp when signing for
    distribution;
  - the Local Network prompt's text mentions OSC;
  - `docs/building.md` covers releasing and publishing.
  The signing scripts haven't run on a Mac.
- **Site** (`70eda4b`, and this entry's commit).
  - A third phone picture, the Live markers and tracks lists, from the OSC
    e2e at 2x. The test now takes `SCALE` and saves a `site-lists` shot.
  - The phone paragraph, the Pro Tools pack paragraph, the X-keys row and
    the SoundFlow FAQ mention this round's work.
  - The permissions answer, and the known-issues table, now say Local
    Network is also needed for OSC to another device on the network.

### Checks (about 07:55 UTC)
- `swift build`: 0 warnings. `swift test`: 352 tests, 0 failures.
- `sonicflow-cli lint Packs`: 412 files, no problems.
- Surfaces build and check pass.
- `e2e.js` passes, with the Pro Tools lists layout and Editing at 54
  commands on 5 pages.
- `e2e-osc.js` passes, with the Live lists layout.
- The prelude, SoundFlow and template script tests pass.
- Site tests pass, and the layout check fits 22 pages at 390 px.
- All 31 app and Mac files parse. None of the new Mac code has been built:
  the AbletonOSC row, the inspector's inputs and warnings, the shared
  lit-row picker, and the keypad state lights.

### Research (subagent comparison with SoundFlow, `docs/research/round20-keys-inserts-missing-calls.md`)
- **Keys differ by app version, and the packs press one set.**
  - Logic 13 moved Browser to B, Smart Controls to Y and Flex to F;
    Command-K is now the Play Surface.
  - Live 11 has no Metronome key, Freeze, Clip View or Device View
    commands, and Follow is Command-Shift-F there (Option-Shift-F in 12).
  - `LabelFixer` rewrites menu titles by version but not `keys.press`.
- **Live's Shift+letter keys** apply when the Computer MIDI Keyboard is
  on; they aren't separate view keys. Shift+U is Collapse/Unfold All.
- **Importer gaps, ranked by forum use.** The track insert and send calls
  (`trackInsertOrSendSelect`, `trackInsertToggleShow`,
  `trackInsertToggleBypass`, `insertButtons`, `sendButtons`) are common,
  unsupported, and missing from the importer's missing-calls list.
  `trackOpenPlugin` isn't a SoundFlow call. `selectedTracks`,
  `toolsSelect`, `editModeSet` and `confirmationDialog` are cheap to add.
- **Pro Tools routes found:** copy inserts and sends through Duplicate
  Tracks or track presets (Recall Inserts and Recall Sends), and Freeze or
  Commit up to an insert from the insert's right-click menu.
- **SoundFlow:** a forum post of 11 December limits meta commands, dynamic
  decks and surfaces to its Developer Program. Recheck before the site
  says so; SonicFlow has all of these in its one free version.
- **Site fix, done this round:** the FAQ and known issues said Local
  Network is only for a paired phone. A Send OSC step to another computer
  or device on the network needs it too; OSC to `127.0.0.1` doesn't.
- **Not found:** Logic 12.0 and 12.2 key tables (rate-limited), the Save
  Track Preset dialog's control titles, Color Palette swatches, AudioSuite
  mode pop-ups. AbletonOSC has had no commits since 19 November 2025.

### Next round: prioritized build list
Everything below goes in the one free version; nothing is a paid tier.

1. **Key fixes by app version** (M; Linux, fully testable). Let a pack's
   `fixes.json` rewrite a `keys.press` key for a version range. Ship the
   Logic 13 and pre-13 keys and Live 11's Follow key; commands that don't
   exist in Live 11 stop with "needs Live 12". Then add the Logic Browser,
   Smart Controls and Flex commands that were left out.
2. **Importer: track insert and send calls** (M; Linux with a simulated
   Edit window). `trackInsertOrSendSelect` through `ui.popUpFind`,
   `trackInsertToggleShow`, `trackInsertToggleBypass`, `insertButtons`,
   `sendButtons`, and `selectForAllSelectedTracks`. List them in the
   report until they run; report `trackOpenPlugin` as not a SoundFlow call.
3. **Importer: cheap missing calls** (S; Linux). `selectedTracks`,
   `toolsSelect`, `editModeSet`, `memoryLocationsWindow`,
   `selectionGetInfo().isEmpty`.
4. **Dialogs** (S; Linux logic, Mac to confirm). `confirmationDialog` and
   `confirmationButtonDialog`; let `AXFinder.openDialog` take a titled
   window with OK and Cancel, for Pro Tools dialogs without `AXDialog`.
5. **Copy inserts and sends to selected tracks** (M; Linux script, Mac to
   confirm). By name through the insert pop-ups, and with settings through
   a track preset and Recall Inserts and Sends.
6. **Freeze and Commit** (S/M). Track > Freeze, and Freeze or Commit up to
   insert N from the insert's menu, with Commit's source-track choices.
7. **Live: "I play notes with the computer keyboard"** (S; Linux). A pack
   setting that makes the letter commands press Shift+letter; off by
   default.
8. **Site and comparison** (S; site tests). Logic 13 and Live 11 notes in
   the FAQ, a Pro Tools 2026.11 note, and SoundFlow's Developer Program
   limit once rechecked.
9. **Mac probes** (S; Mac only). Add this round's unseen titles to
   `pt-edit-window`: transport buttons, Smart tool, Color Palette,
   AudioSuite pop-ups, Save Track Preset, Duplicate Tracks.
10. **Real-Mac pass** (Mac only). Build the app and run the probes; none
    of rounds 17 to 20's Mac code has been compiled.

### What going live needs
Nathan has said (15 December) that the site can be published at
`sonicflow.nathanfennel.com`, and that there is an Apple Developer account.
No domain purchase, email or spending is needed.
- **Publish the site:** the site is committed to the nathanfennel.com
  repository (`public/sonicflow`, plus host rewrites in `next.config.ts`),
  as Super Kid Maker is. It's recorded there in
  `docs/sonicflow-site-release-2026-12-15.md`. That is a Vercel-only
  release under the site's AWS migration policy: cutover hasn't happened.
  Pushed to its `main` as `ef79b726` on 15 December. The production build
  serves the files under `nathanfennel.com/sonicflow/`.
  **Still needed:** add `sonicflow.nathanfennel.com` to the
  `nathanfennel-com` Vercel project (Settings, Domains). The Vercel
  connector got 403 adding it. Until then the subdomain answers
  `DEPLOYMENT_NOT_FOUND`, and the host rewrites are untested. Once it's
  added, check `/`, `/docs`, `/packs/index.json` and a 404 on the
  subdomain.
  **Follow-up:** pack files are rebuilt as new zips each time, so every
  deploy changes them in the website repo even when the packs haven't
  changed. Make the zips reproducible.
  To update it later: `WEBSITE_REPO=../nathanfennel.com
  scripts/deploy-site.sh`, then commit and push there.
- **Signing and notarizing:** `scripts/release-app.sh` on a Mac, after the
  one-time setup in `docs/building.md`: a Developer ID Application
  certificate and a `notarytool` keychain profile. It leaves
  `build/SonicFlow-<version>.zip`, stapled. Running `deploy-site.sh`
  with `RELEASE_ZIP` set serves it at `/download/`; then set
  `downloadURL` and `notarized: true` in `Site/site.json`.
- **Real-Mac testing first:** don't release a download until the app is
  built and run on a Mac, including a universal build. Run
  `sonicflow-cli probe all` with each DAW open, fix names from what it
  records, then try:
  - round 20's work: the lists layouts on a phone, memory locations
    (create, step, extend), Choose from state, the AbletonOSC row in
    setup, X-keys state lights and the List inspector;
  - everything rounds 16 to 19 listed.
  Until then the site says it's a pre-release, which is accurate.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **The changelog feed** works once the site is at its address. Its entry
  dates come from git, so publish from the repository.
- **AbletonOSC:** linked, not bundled.
- **SoundFlow comparison:** re-check the rows by eye. SonicFlow is free
  forever, with no tiers.

### Unverified
- **New Memory Location dialog:** that its first text field is the number
  and its second the name (from one forum script), and that keypad Enter
  opens it with the default preference.
- **Extend selection:** that recalling a marker moves the Edit Selection
  Start and End fields to it, which the extension reads back.
- **Memory Locations' current row:** that the window marks the last
  recalled location as selected, which Next and Previous step from.
- **AbletonOSC folder:** that Live lists the folder by its name and needs
  `__init__.py` at its top.
- **Keypad state lights:** that both backlights on at once read as one
  colour on the keypad.
- Every round 19 item still listed as unverified.

## Round 19 — Tuesday 15 December 2026

Started at 03:41 UTC from the scheduled firing. Entry written at about
04:10 UTC.

### Done
- **Native Pro Tools selection helpers** (`e56e0ba`), round 18's item 1.
  SonicFlow's own script API gets a `proTools` object:
  - `selection()` and `setSelection({ start, end, length })`, as the
    counter shows them;
  - `selectionInSamples()` and `setSelectionInSamples(...)`, which switch
    to Samples and back;
  - `counterMode()`, `setCounterMode(...)` and `withCounter(mode, fn)`,
    which puts the old mode back even when `fn` throws;
  - `forEachSelectedClip(fn, { minimumLength })`.
  The SoundFlow compat helpers now share this code. Editor completion
  follows named interface types and generic methods. A new script template,
  **Do something to each selected clip**, is tested against a simulated
  Edit window.
- **Clips on several tracks** (`af88746`), item 2.
  - `proTools.forEachSelectedTrack(fn)` selects each selected track on its
    own, with the same time selection, then selects them all again, so
    `forEachSelectedClip` inside it covers several tracks.
  - `forEachClipInTrack`, `selectedTrackNames()` and `selectTracks(names)`
    come with it.
  - SoundFlow's `clipDoForEachClipInTrack` and
    `clipDoForEachClip({ scope })` now run, and `onError: "Continue"` logs
    a failed clip and goes on.
- **X-keys lights and Connections** (`6a43d00`), item 3.
  - Keys with a trigger light blue.
  - A key's red flashes while its command runs, and stays on for a few
    seconds after a failure.
  - Only changed lights are sent (`XKeysLights`, with tests).
  - Keypads are listed under Connections > Hardware, with how many keys
    are set.
  - Keypads are a device kind for **A device connects** and **disconnects**
    triggers. Keypads plugged in at launch don't count as connecting.
  - A test covers 32-byte reports whose time stamp alone changes.
    SoundFlow's own log shows macOS drops the report ID.
- **Nudge, grid and timecode** (`51cfc5b`), item 6.
  - Scripts get `proTools.setNudge(value)`, `nudge()`, `setGrid(name)` and
    `setSelectionInTimecode(...)`, through the Edit window's Grid/Nudge
    cluster. The nudge's time scale follows how the value is written.
  - SoundFlow's `nudgeSet`, `gridSet` and `selectionSetTimecode` now run.
  - Pro Tools starter 1.15.0 adds **Set nudge**, with presets for 1 frame,
    1 second, 100 ms and 10 ms.
- **Pro Tools Markers deck** (`067054f`), item 4.
  - A new action, **Read table** (`ui.table`), reads an app's table as
    columns and rows of cell text. It handles a header table followed by a
    table of rows, and Pro Tools' "Selected. " prefix (`UITable`, with
    tests).
  - Scripts get `window.table(name).read()`, `proTools.markers()` and
    `proTools.goToMarker(n)`. `markers()` reads Window > Memory Locations
    by column title, so the layouts before and after 2023.12 both work,
    and it closes the window again if it was closed.
  - SoundFlow's `memoryLocationsGoto` now runs.
  - Pro Tools starter 1.16.0 adds **Refresh markers** and a **Markers**
    deck: a key per location, by name, with the selected one lit. It's a
    phone tab too.
  - A new `pt-memory-locations` probe, and `pt-edit-window` now asks about
    the Grid/Nudge cluster (`bb3cde1`).
- **Lists on surfaces** (`ce20681`), research item 4. A **List** item shows
  rows from a list in live state, and they scroll. Tapping a row runs a
  command with that row as a list deck's key does, and the selected row is
  lit. It comes with:
  - the designer inspector and preview, and lint problems;
  - snapshot rows and a `row` message;
  - e2e and Workspace tests.
  This covers for everyone what SoundFlow's Table does only for its
  Developer Program.
- **Site** (`31144de`, `eed79c3`):
  - the comparison now says, with sources, that SoundFlow's tables and
    dynamic decks need its Developer Program, per its staff, and that
    SoundFlow shows no X-keys key lights;
  - SonicFlow's rows mention keypad lights, nudge, the clip loops and
    surface lists.
- **Design canvas:** two new boards, published at version
  1797307676-0078:
  - **Keypad triggers and lights**: the keypad trigger editor, an XK-24's
    lights (blue, flashing red, red), a connect event, and Connections >
    Hardware with keypads;
  - **Mobile Pro Tools markers**: the Markers list on a phone.
  I haven't checked how they render.
- **SoundFlow comparison:** a subagent wrote
  `docs/research/round19-markers-nudge-onboarding.md` (`1c3f11c`). It
  covers:
  - Memory Locations' Accessibility tree across Pro Tools versions;
  - the Grid/Nudge titles;
  - SoundFlow's onboarding;
  - X-keys LEDs, which SoundFlow doesn't have;
  - surface tables, which need its Developer Program;
  - SoundFlow's site, which is unchanged since 15 December (latest
    release 6.2.4).

### Checks (run at about 04:08 UTC)
- `swift build` has no warnings.
- `swift test` runs 347 tests with 0 failures.
- `lint` finds no problems in 406 pack files.
- The Surfaces build and check pass.
- `e2e.js` passes, now with the Markers tab and a surface list.
- `e2e-osc.js` passes.
- The prelude, SoundFlow and template script tests pass.
- Site tests pass, and the layout check fits 22 pages at 390 px.
- All 31 app and Mac files parse. None of the new Mac code has been built
  or run: `ui.table`, the X-keys lights, the Connections rows and the
  designer's List inspector.

### Next round: prioritized build list
1. **A Pro Tools phone surface with lists (S, Linux):** a Pro Tools
   Session surface with a Markers list, a Tracks list and Set nudge, so
   one phone page covers moving round a session.
2. **Memory location calls in the importer (S/M, Linux):**
   - `memoryLocationsCreate({ name })` through the New Memory Location
     dialog (Marker radio, name field, OK);
   - `memoryLocationsFetch()`-like reading through `proTools.markers()`;
   - `extendSelection` on go-to.
3. **Live buffer size (S):** still waiting for the `live-audio-settings`
   probe.
4. **AbletonOSC step in setup (S, Mac UI):** an Open Remote Scripts folder
   button and a check that AbletonOSC answers, from research item 7.
5. **Lists in more places (S):**
   - a Live Markers list on the Live phone surface;
   - a Pick from list step that shows a state list as choices.
6. **Keypad lights from state (S):** let a key follow a state rule, as a
   Stream Deck key does, such as Loop Playback, not only "has a trigger".
7. **Design boards (S):** check how this round's two boards render, and
   add the surface designer with a List selected.
8. **This round's work on a real Mac (S):**
   - the probes first, including `pt-memory-locations`;
   - then Read table on Memory Locations;
   - Set nudge;
   - the clip loops on several tracks;
   - X-keys lights on hardware.
9. **Carried (L):**
   - the Live 12 Shift+letter keys;
   - the Live view check;
   - Logic keys by version;
   - copying inserts and sends, and Freeze;
   - the real-Mac pass and universal build.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`, `changelog.xml`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build. Run `sonicflow-cli probe all` with each DAW open, fix
  names from what it records, then try:
  - this round's work: Read table and the Markers deck, Set nudge, the
    multi-track clip loops, X-keys lights, keypad connect events and
    surface lists in the designer;
  - everything rounds 16 to 18 listed.
- **The changelog feed** needs the site at its real address. Its entry
  dates come from git, so publish from the repository.
- **AbletonOSC:** linked, not bundled.
- **SoundFlow comparison:** re-check the rows by eye, including this
  round's corrections. SonicFlow is free forever, with no tiers.

### Unverified
- **Memory Locations:**
  - whether Read table finds both tables by the title "Memory Locations";
  - whether the cell text is in the title (2023.6) or the value (2023.12),
    though both are read;
  - whether closing the window with `window.close` works on a floating
    window.
- **Grid/Nudge:**
  - the "Grid/Nudge Cluster" group and its "Nudge value" and "Grid Value"
    pop-ups, from users' scripts;
  - whether typing a value into the nudge field sets it;
  - whether the pop-up takes the time scale by name.
- **Track selection:**
  - whether selecting one track keeps the time selection, which
    `forEachSelectedTrack` sets again anyway;
  - whether a Command-click on a name adds a track.
- **Control-Tab from inside a clip:** whether it selects that clip or the
  next one. The simulated timeline goes to the next clip, so a selection
  starting part-way into a clip skips it.
- **X-keys:**
  - whether the backlight report (0, 181, index, state) lights keys on
    each model;
  - whether bank 2 is red on the XK-24 and XK-80;
  - whether the connect baseline after one second catches keypads plugged
    in at launch.
- **App UI:** the Connections keypad rows, the `shoeprints.fill` symbol,
  and the designer's List inspector and preview parse but haven't been
  built.
- Every earlier item still listed as unverified.

## Round 18 — Monday 14 to Tuesday 15 December 2026

Started at 21:41 UTC on 14 December, from the scheduled firing. The session
then stopped on a usage limit and its worker restarted, so the 23:41 and
01:41 firings were read together at 01:41 UTC on 15 December and the round
went on as one. Entry written at about 01:57 UTC.

### Done
- **Probes** (`db7789f`), round 17's item 1. `sonicflow-cli probe` records
  what each DAW shows, in Markdown and JSON, for the first real-Mac run:
  - every menu item in Pro Tools, Logic Pro and Live;
  - Pro Tools Search, Playback Engine, and the Edit and Mix windows;
  - Logic's and Live's audio settings.
  Two new actions do the reading, **List menu items** (`menu.list`) and
  **Dump controls** (`ui.dump`). docs/building.md has a "first run on a
  real Mac" section.
- **AudioSuite in imported SoundFlow scripts** (`d09a53f`), item 5.
  `audioSuiteOpenPlugin` goes through the AudioSuite menu when given a
  category, and through Pro Tools Search when not. `getAudioSuiteWindow`,
  `firstAudioSuiteWindow` and `audioSuiteRender` come with it; Render waits
  for the progress dialog to close.
- **Pro Tools Tracks deck** (`55f1202`), item 7. Pro Tools starter 1.14.0
  adds:
  - **Refresh track names**, which reads the Edit window's track names and
    the selected track into state;
  - **Select track**, which clicks a track's name, so it works in any
    version;
  - a Tracks deck with a key per track that lights while that track is
    selected, and More for long sessions. It's a phone tab too.
  The compat tests run both scripts.
- **Selection and counter helpers** (`88d3abc`), research item 1. These
  SoundFlow calls now run in imported scripts, with SoundFlow's names and
  result fields:
  - `selectionGet` and `selectionSet`;
  - `selectionGetInSamples` and `selectionSetInSamples`, which switch View
    > Main Counter to Samples and back unless `skipCounter` is set;
  - `mainCounterSetValue`, which returns `{ oldValue }`;
  - `mainCounterDoWithValue`, which restores the mode even when the action
    throws;
  - `getCurrentTimecode`.
  Setting a field clicks it, types and presses Return, and only the fields
  given change.
- **Live markers over OSC** (`76a6e17`), research item 3.
  - OSC feedback rules take `"fields": ["name", "time"]`, which groups a
    reply's flat arguments into items.
  - Ableton Live over OSC 1.3.0 has a **Markers** deck: a key per cue point
    that jumps to it by index, plus Previous, Next, Add or delete (which
    asks for the list again) and Refresh.
  - The OSC e2e checks the Markers deck: the stand-in Live sends three
    markers, Chorus jumps to index 2, and Add asks again.
  - Phones without the Mac's icons now show stand-ins for the refresh,
    track list and search symbols.
- **Logic buffer size** (`6b8ba82`), research item 4. Logic Pro starter
  1.7.0 adds **Buffer size**, with Recording (64) and Mixing (1024)
  presets. It goes to Settings > Audio, opens the Devices tab, sets I/O
  Buffer Size, and clicks Apply when it's offered. Live still has no
  buffer command: its Settings window may not be reachable through
  Accessibility, and the `live-audio-settings` probe will show whether it
  is.
- **X-keys** (`89feb4a`), research item 2. The XK-24, XK-60, XK-80 and the
  X-keys foot pedal work as triggers.
  - The model table, report parsing, press tracking and backlight reports
    are in `Triggers/XKeysProtocol.swift`, from P.I. Engineering's SDK
    pages, with 5 tests.
  - The new trigger kind is `TriggerInput.keypad`.
  - The Mac side is `XKeysManager`. It matches usage page 0x0C, usage 1,
    asks for the current state on connect, and reports keypads in Hardware
    Mode.
  - Learn catches presses.
- **`sf.surfaces` and `event.surface`** (`363ec62`), research item 4.
  - `sf.surfaces.get(id)` names a SonicFlow surface by the last part of
    SoundFlow's ID.
  - `setState` writes `surface.<id>.<key>`.
  - `show` and `open` call Show deck, and `sf.devices.mobile.getByName`
    picks a phone.
  - Commands run from a surface now get `{{triggerSurface}}`, so
    `event.surface` works.
  - The import report says to change the surface IDs and phone names.
- **For each selected clip** (`f4ca5fd`), research item 5.
  - `clipDoForEachSelectedClip` saves the selection, puts the cursor at its
    start, and presses Control-Tab to select each next clip until one
    starts past the end or the selection stops moving.
  - It runs the action with `{ index, start, end }`, selects each clip
    again after its action, and restores the selection.
  - `minimumLength` skips short clips such as fades.
  - It's tested against a simulated timeline.
  - It works on one track at a time.
- **Site** (`116e5eb`, `a378c8c`):
  - the comparison mentions the Pro Tools Tracks deck, AudioSuite, the
    selection and counter helpers, the clip loop, surface state and X-keys;
  - the FAQ mentions probes;
  - the comparison is marked as checked on 15 December, after the research
    found SoundFlow's site, changelog and prices unchanged.
- **Design canvas:** a new board, **Keys from a list**. It shows the
  Pro Tools Tracks deck in the deck designer with the Fill from a list
  popover, dimmed list keys, the selected track lit and More. I checked
  how it renders before publishing. The canvas is at version
  1797299164-76ed.
- **SoundFlow comparison:** a subagent wrote
  `docs/research/round18-helpers-hid-surfaces-site.md`. It covers the
  selection and counter API, X-keys IDs and report layouts, `sf.surfaces`,
  Logic's Apply button, AbletonOSC's ports, track and marker addresses,
  and SoundFlow's site, which is unchanged. It stopped once on the usage
  limit and was resumed.

### Checks (run at about 01:55 UTC)
- `swift build` has no warnings.
- `swift test` runs 338 tests with 0 failures.
- `lint` finds no problems in 403 pack files.
- The Surfaces build and check pass.
- `e2e.js` and `e2e-osc.js` pass.
- The prelude, SoundFlow and template script tests pass.
- Site tests pass, and the layout check fits 22 pages at 390 px.
- All 31 app and Mac files parse. None of the new Mac code has been built
  or run.

### Next round: prioritized build list
1. **Native selection helpers (M, Linux):** SonicFlow's own script API
   gets `proTools.selection()`, `proTools.setSelection({...})` and
   `proTools.withCounter("Samples", fn)`, sharing the compat code. Add a
   script template that loops over the selected clips.
2. **Clips on several tracks (S, Linux):** `clipDoForEachClipInTrack`,
   and a loop over `selectedTrackNames` with `trackSelectByName`, so post
   scripts can cover several tracks.
3. **X-keys lights and Connections (S/M):**
   - backlights follow the triggered command, lit while it runs;
   - keypads listed on Connections;
   - a device-connected event for keypads;
   - a design board for the keypad trigger editor.
4. **Pro Tools markers on a deck (M):** a script that reads the Memory
   Locations window into state, for a Markers deck like Live's. Needs the
   probe to name the window's controls.
5. **Live buffer size (S, after the probe):** only if
   `live-audio-settings` shows a Buffer Size control.
6. **`selectionSetTimecode` and `nudgeSet` (S, Linux):** the counter code
   already covers most of both.
7. **Design boards (S):** the Live Markers deck on a phone, and the X-keys
   trigger in the trigger editor.
8. **This round's work on a real Mac (S):**
   - the probes first;
   - then X-keys on hardware;
   - Logic Buffer size;
   - the Pro Tools Tracks deck;
   - the counter helpers and the clip loop;
   - AudioSuite windows.
9. **Carried (L):**
   - tables on surfaces;
   - the Live 12 Shift+letter keys;
   - the Live view check;
   - Logic keys by version;
   - copying inserts and sends, and Freeze;
   - the real-Mac pass and universal build.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`, `changelog.xml`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build. Run `sonicflow-cli probe all` with each DAW open, fix
  names from what it records, then try:
  - this round's work: X-keys, Logic Buffer size, the Pro Tools Tracks
    deck, the counter helpers and the clip loop, AudioSuite, and the Live
    Markers deck;
  - everything rounds 16 and 17 listed.
- **The changelog feed** needs the site at its real address. Its entry
  dates come from git, so publish from the repository.
- **AbletonOSC:** linked, not bundled.
- **SoundFlow comparison:** re-check the rows by eye. SonicFlow is free
  forever, with no tiers.

### Unverified
- **Counter fields:** the titles "Edit Selection Start" and "Edit Selection
  End" come from SoundFlow's typed API, not a script. Also unchecked:
  - whether typing into a field replaces its value;
  - the View > Main Counter item titles;
  - whether Samples strings have separators.
- **Control-Tab:**
  - whether, with the cursor at a clip's start, it selects that clip or
    the next one;
  - what it does next to fades and crossfades.
- **AudioSuite:** the window title pattern `Audio*Suite: <name>*`, and
  whether Render shows a dialog that `wait.noDialog` sees.
- **Logic:**
  - whether Devices is a tab, a button or a segment;
  - whether the I/O Buffer Size items are plain numbers;
  - whether Apply turns on after a change.
- **X-keys:**
  - whether macOS hands over reports with or without the report ID;
  - whether matching usage page 0x0C, usage 1 opens the data interface
    alone;
  - whether Generate Data replies with program switch 2 or 3.
- **AbletonOSC markers:** `cue_points` as flat name and time pairs, and
  jump by index, are from its code and haven't been tried with Live.
- **App UI:** the X-keys manager, the Hardware Mode toast and the Learn
  text parse but haven't been built.
- Every earlier item still listed as unverified.

## Round 17 — Monday 14 December 2026

Started at 20:41 UTC, when the owner asked for the next round, an hour
before the 21:41 firing. Entry written at about 21:07 UTC.

### Done
- **Script tour** (`a1191ce`): round 16's item 8. The editor tour has a
  script version with six stops: the code editor, Insert, Check, the Test
  menu, the console and the Script API reference. It waits while you add a
  line, check it and do a dry run. It's offered once on a new script.
- **Docs and site** (`2d35578`, `f55b341`): the user guide covers
  editor tabs, both tours, pins, the icon picker and All commands, and
  shortcuts.md lists Option-Command-D and Shift-Command-] and [. The site's
  feature cards mention them.
- **Surface presets** (`0fcc5c9`): this does the "surface variables and
  presets" part of carried item 10.
  - One phone layout serves several inserts, tracks or sends. Phones
    choose a preset from buttons above the layout, and every phone shows
    the same choice.
  - `{{key}}` in labels follows the chosen preset, and commands run from
    the layout get its values as inputs, wherever they run from: buttons,
    faders, spring-back faders, release, text fields and XY pads.
  - The Surface Designer's **Presets** popover edits a table of names and
    keys. It warns about blank or repeated names and about keys some
    presets leave out, and `lint` reports the same.
  - Setup still offers a layout without presets as a DAW's first phone
    surface.
  - Pro Tools starter 1.12.0 adds **Pro Tools inserts (phone)**, where
    Insert A to E drive Bypass and six Insert plug-in keys.
  - The e2e chooses Insert C, checks "Bypass C" and presses it.
- **Keys from a list** (`f2d802c`): carried item 10's "data-driven decks",
  and the research's gap 3 (picking a track or marker by name).
  - A deck's free keys show a list kept in live state, one key per item,
    each running one command with `{{item}}`, `{{itemTitle}}`,
    `{{itemIndex}}` and an object's fields. `list.inputs` maps them onto
    the command's own inputs.
  - When there are more items than free keys, the last free key is More,
    which pages on and wraps round. A sub-deck keeps its Back key.
  - Phones, Stream Decks on the Mac, the deck designer (**Fill from a
    list…**, list keys dimmed in the grid) and `lint` all handle it.
  - An OSC feedback rule with `"list": true` keeps all of a reply's
    arguments.
  - Ableton Live over OSC 1.2.0 adds a **Tracks** deck, filled from
    AbletonOSC's `track_names`, that selects the track you press. The OSC
    e2e has the stand-in Live send names, presses Bass (index 1), then
    sends 16 names and pages with More.
- **Script templates** (`6b52a93`): research item 8. New > Start from >
  Scripts has seven short scripts, set for your first DAW:
  - a first script;
  - ask, then type the answer;
  - choose, then run a command;
  - open a window and press its button;
  - keep a list for a deck's keys;
  - count up and show it on a key;
  - rename every file in a folder.
  A Swift test checks each with the script checker, and
  `Tests/ScriptAPI/templates.test.js` runs each through the prelude.
- **Pro Tools Search** (`4253126`), research item 1. Pro Tools starter
  1.13.0 adds three commands that go through Window > Pro Tools Search,
  falling back to Control-Shift-S, type the name and press Return:
  - Pro Tools Search, with AudioSuite presets for Reverse, Normalize,
    Gain, Time Shift and Pitch Shift;
  - Select track by name;
  - Go to marker by name.
  They need Pro Tools 2022.4 or later.
- **Window configurations by name** (`d62b321`), research item 2:
  - Window layout by name chooses Window > Configurations > `*: {{name}}`,
    so no numeric keypad is needed;
  - Window configuration list (Cmd+Opt+J), New window configuration and
    Update window configuration go with it.
- **Site** (`2a07a73`, `1d1edd4`):
  - the comparison table's surface row has presets and the Mac's Deck
    window ("not on the Mac screen" was out of date);
  - the Stream Deck row has keys from a list, beside SoundFlow's dynamic
    decks.
- **Design canvas:** two new boards, Surface presets editor and Mobile
  surface presets. The canvas is at version 1797281607-9467.
- **SoundFlow comparison:** a subagent wrote
  `docs/research/round17-search-clips-onboarding-site.md`.
  - Pro Tools Search came in 2022.4.
  - `clipDoForEachSelectedClip` is undocumented and fragile; SoundFlow
    rebuilt it in 6.0.9.
  - Window configurations are titled "N: Name".
  - Logic's control is I/O Buffer Size, under Settings > Audio > Devices.
  - SoundFlow's new scripts start blank.
  - SoundFlow's site and prices haven't changed since November.

- **After the entry, selected item on list decks** (`bd5d355`), build item
  6 below:
  - A list deck can name a state key that holds the selected item, by name
    or by place from 1 or 0. That item's key lights on phones and Stream
    Decks.
  - Live's Tracks deck lights the selected track, from AbletonOSC's
    `selected_track` listener. The OSC e2e checks that only that key
    lights.
  - Checks after this: 331 tests pass, lint is clean, and `e2e-osc.js`
    passes.

### Checks (run at about 21:06 UTC)
- `swift build` has no warnings.
- `swift test` runs 330 tests with 0 failures.
- `lint` finds no problems in 393 pack files.
- The Surfaces build and check pass.
- `e2e.js` and `e2e-osc.js` pass.
- The prelude, SoundFlow and template script tests pass.
- Site tests pass, and the layout check fits 22 pages at 390 px.
- All 29 app and Mac action files parse. None of the new Mac UI has been
  built or run.

### Next round: prioritized build list
1. **Probe recipes for the Mac pass (M, Linux):** research item 3.
   `sonicflow-cli probe <recipe>` dumps the UI trees that the open
   questions depend on:
   - the Pro Tools Search pop-up;
   - Playback Engine;
   - an insert selector;
   - Window > Configurations;
   - the counters;
   - Logic's Settings > Audio > Devices;
   - Live's Settings > Audio.
   Build it on the UI inspector code, and test the runner with a stand-in
   tree.
2. **Selection and counter helpers (M):** research item 4. The counter in
   Samples, then save and restore the selection. These are the base for
   item 3.
3. **For each selected clip (L):** research item 5. Control+Tab to the
   next clip, comparing positions; one track only at first. Needs a Mac.
4. **Buffer size for Logic and Live (S):** research item 6. Logic's I/O
   Buffer Size pop-up, and whether it needs Apply. Live's control name is
   only from a third-party page.
5. **AudioSuite by name for imported SoundFlow scripts (S/M):** research
   item 7. Map `audioSuiteOpenPlugin` to the menu path, or to Pro Tools
   Search when there's no category. Add `audioSuiteRender`, plus Gain,
   Time Shift and Vari-Fi commands.
6. **Selected item on list decks:** done after the entry (`bd5d355`).
7. **Track list on the phone (M):** research item 9. Keys from a list
   covers Live; Pro Tools needs a script that reads the Track List into
   state.
8. **X-keys and other HID keypads (M):** research item 10. The vendor ID
   in the report is from memory.
9. **This round's UI on a real Mac (S):**
   - the Surface Designer's Presets popover;
   - the deck designer's Fill from a list popover and dimmed list keys;
   - Start from > Scripts;
   - the script tour.
10. **Carried (L):**
    - `sf.surfaces`;
    - tables on surfaces;
    - the Live 12 Shift+letter keys;
    - the Live view check;
    - Logic keys by version;
    - copying inserts and sends, and Freeze;
    - the real-Mac pass and universal build.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`, `changelog.xml`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build. Also try:
  - this round's Pro Tools Search and window-configuration commands;
  - the inserts surface's presets with real inserts;
  - the Live Tracks deck with AbletonOSC;
  - everything round 16 listed: Find in pop-up menu, the deck window,
    Buffer size, Insert plug-in in Logic, Load device in Live, Save as
    next version, and the Stream Deck Modules.
- **The changelog feed** needs the site at its real address. Its entry
  dates come from git, so publish from the repository.
- **AbletonOSC:** linked, not bundled.
- **SoundFlow comparison:** re-check the rows by eye. SonicFlow is free
  forever, with no tiers.

### Unverified
- **Pro Tools Search:**
  - whether the menu item is titled exactly "Pro Tools Search";
  - whether the first result is highlighted without pressing Down;
  - what Return does on an AudioSuite result;
  - how long the results take to list (the commands wait 400 ms).
- **Window configurations:**
  - the "N: Name" titles on 2025.x and 2026.x;
  - whether the active one has a mark in its title;
  - whether "New Configuration" ends in "...".
- **AbletonOSC:**
  - `/live/song/get/track_names` and `/live/view/set/selected_track` come
    from its README and haven't been tried with Live;
  - track names aren't asked for again when tracks change: press Refresh,
    or Listen to Live;
  - `/live/view/start_listen/selected_track`, and whether its reply is
    `/live/view/get/selected_track` with the index from 0.
- **App UI added this round:** it parses but hasn't been built or run:
  - the Presets popover;
  - DeckListEditor;
  - script templates in the New menu;
  - the script tour's anchors;
  - Stream Deck keys from a list on the Mac.
- Every earlier item still listed as unverified.

## Round 16 — Monday 14 December 2026

Fired at 19:41 UTC. Entry written at about 20:05 UTC, and updated at about 20:15 UTC after the deck window and at about 20:30 UTC after the work below "After the entry".

### Done
- **Try:** a failure that Try caught, with its other steps working, no
  longer makes the run "passed with errors". Check my DAW no longer counts
  such a command as missing. The caught step shows as skipped, with what
  went wrong.
- **Save as next version, harder:**
  - it reads the name back after setting it, and types it if it didn't
    take;
  - a third fallback, the first text field of whatever dialog or sheet is
    open, via a new target window name, `@dialog`;
  - tests run the real pack commands against a stand-in Save window:
    labelled, Pro Tools' Save window, a Logic or Live sheet, a field that
    only takes typing, and no field at all.
- **Targets match a control's value** (`"value": "* Samples"`). This finds
  a control with no label and checks its state before acting. SoundFlow
  scripts' `whoseValue` filters now work through it.
- **Find in pop-up menu** (`ui.popUpFind`, and `find()` in scripts):
  - chooses an item by name however the menu nests;
  - reads one submenu at a time, preferred levels first, within a budget;
  - prefers the width asked for;
  - says "Did you mean" when nothing matches;
  - answers Pro Tools' Change dialog only with Replace on.

  The search (`Engine/MenuSearch.swift`) is portable and tested. The Mac
  side is parse-checked only.
- **Pro Tools starter 1.10.0:**
  - **Insert plug-in**, with six presets and a Plug-ins deck;
  - Insert EQ3 and Insert Dyn3 now use the finder, so they work with any
    Organize Plugin Menus setting;
  - **Buffer size**, with Tracking (64) and Mixing (1024) presets;
  - **Select unused clips**;
  - **Clear clip gain**, marked destructive.
- **Logic Pro starter 1.5.0:** Insert plug-in through Mix > Search and Add
  Plug-in, for Logic 11.1 and later, with a Plug-ins deck.
- **Ableton Live starter 1.5.0:** Load device through the browser's search,
  with a Devices deck.
- **Stream Deck Modules:**
  - 15- and 32-key, as an MK.2 and an XL;
  - 6-key and the Mini Discord edition, as a Mini: keys work, no images
    yet;
  - from Elgato's HID docs and python-elgato-streamdeck.
- **Setup:**
  - the Permissions step shows the Stop everything and Pause shortcuts
    keys, and how to stop a command until Input Monitoring is on;
  - Pro Tools' Setup > Playback Engine is a first-command choice, offered
    only when Pro Tools' own menu bar shows it.
- **Deck window** (Run > Deck Window, Option-Command-D, or the menu bar)
  shows decks and surfaces in a Mac window:
  - it's the phone page, served to this Mac only by a new loopback
    plain-HTTP listener on the same surface server, so no self-signed
    certificate needs trusting;
  - it pairs itself as "This Mac" with `PairingStore.pairLocal`, which
    leaves a phone's pending code alone;
  - in the window the page has no Macs tab and never asks for a pairing
    code (e2e-tested);
  - pairing and the listener are tested; the window itself is
    parse-checked only.
- **`sonicflow-cli run --json`** prints status, steps, log, failure and the
  command's variables. Variables are returned only when asked for, and are
  never kept in the run log.
- **Website:**
  - the Stream Deck table and FAQ list the Modules;
  - the FAQ says which models don't show key images yet;
  - the Pro Tools card lists the new commands;
  - the Logic and Live FAQ says how each adds a plug-in.
- **Design canvas:**
  - Onboarding permissions now matches the app: Input Monitoring, no
    Microphone, the new privacy line, and the Stop and Pause card;
  - a new board, **Insert plug-in**, next to the Macro editor. It shows the
    inputs and presets, the Plug-ins deck, the Find in pop-up menu step's
    settings, and its passed, not-found and insert-in-use results.
  - Canvas version 1797278606-7b46.
- **Research:** `docs/research/round16-modules-buffer-plugins.md`.

### After the entry (from 20:08 UTC)
- **Pinned presets** (`ac4001a`): a pin button on each saved preset's card.
  - Pinned presets rank 5 higher in search and the palette, and show under
    Pinned presets in the menu bar.
  - Pins are kept in `personal/pinned-presets.json`, so presets on pack
    and team commands can be pinned. A pin whose preset is gone stays on
    disk but isn't listed.
- **Icon picker** (`e52ee8c`) for deck keys and surface buttons:
  - symbols by group, or searched by name;
  - emoji;
  - a picture pasted, taken from an app's icon, or chosen from a file. It
    is drawn 144 px square and kept in `personal/icons`, named by content,
    up to the 512 KB phones are sent (`Library.addIcon`).
- **All commands decks** (`c2a6bff`) for the Pro Tools, Logic and Live
  starters (1.11.0, 1.6.0, 1.6.0). This settles item 10's question:
  - one All commands tab;
  - a key per kind of command opens 5 x 3 pages of every command of that
    kind, with More to the next page and Back to All commands;
  - pages are sub-decks, so they aren't phone tabs. The app's default deck
    is unchanged.
  - The Decks screen lists sub-decks at any depth (`Deck.outline`). Before,
    a sub-deck of a sub-deck wasn't listed.
  - The e2e walks All commands, Editing, More and Back. Its designed-surface
    measurements now go through `steadyBox`, with each try capped at 200 ms.
    This fixes a fader step that failed about two runs in three when the
    phone redrew mid-measure.
- **Editor tabs** (`2244b12`):
  - open commands stay as tabs, up to 8, and come back next launch;
  - unsaved changes are kept per tab and marked with a dot. Before,
    switching commands lost them.
  - Closing a tab with changes asks first. Shift-Command-] and [ switch tabs.
- **Editor tour** (`1b94d3d`): six stops over Add step, the inspector, the
  step list, the Test menu and Save.
  - It waits while you add a Notify step and do a dry run.
  - Help > Editor Tour opens it, and the editor offers it once on a new
    macro.
- **Design canvas**, three new boards:
  - Editor tabs and tour;
  - Key icon picker;
  - Mobile all commands.
  - Canvas version 1797279903-2f8f.
- **Checks after this work:**
  - `swift build` has no warnings;
  - `swift test` runs 315 tests with 0 failures;
  - lint finds no problems in 382 pack files;
  - `e2e.js` passes three runs in a row after the last e2e fix, and `e2e-osc.js` passes;
  - site tests and layout pass;
  - all 29 app and Mac action files parse.

### Checks (run at about 20:04 UTC)
- `swift build`: no warnings.
- `swift test`: 305 tests, 0 failures (after the deck window).
- Lint: 349 pack files, no problems.
- Surfaces: build and check pass. `e2e.js` (with the new Plug-ins tab) and
  `e2e-osc.js` pass.
- Script prelude and SoundFlow compatibility tests pass, including Insert
  plug-in run through the compatibility layer.
- Site: tests pass. Layout passes on 22 pages at 390px.
- Docs regenerated and the pack index rebuilt.
- All 26 app and Mac action files parse. The app itself can't be built
  here.
- No GitHub repository in repo access, so nothing was pushed.

### Next round: prioritized build list
1. **Deck window on a real Mac (S):** check it remembers its deck between
   launches. Done this round: the page opened with `#mac` has no Macs
   tab, and signed out it says to reopen the window rather than asking
   for a code (e2e-tested). The loopback listener tries the surface port
   + 1 first, so the page's origin, and its last deck, stay the same
   between launches.
2. **Pro Tools Search and AudioSuite by name (S):** Window > Pro Tools
   Search (Ctrl+Shift+S) can open AudioSuite plug-ins by name. Check what
   Return picks before wiring it.
3. **Buffer size for Logic and Live (S):** wait until the Settings item and
   control names are checked; the research left them unverified.
4. **Window configurations fallback through Window > Configurations (S):**
   wait until the item titles are checked.
5. **For each selected clip (L):** SoundFlow scripts'
   `clipDoForEachSelectedClip`. The mechanism isn't known yet.
6. **This round's app UI on a real Mac (S):** pin buttons, the icon picker
   (paste, app icon, file), editor tabs with drafts, and the tour's card
   placement on a small window.
7. **Own icons for All commands keys:** done after the entry. The 13 keys
   left on their kind's icon are ones it fits, such as split commands on
   scissors.
8. **The tour for scripts (S):** it only covers macros now. Scripts need
   stops for the code editor, the API reference and Run.
9. Done this round (pinned presets, the icon picker, home decks with
   sub-decks, editor tabs, the editor tour): see "After the entry".
10. **Carried (L):**
    - data-driven decks;
    - surface variables and presets;
    - `sf.surfaces`;
    - the Live 12 Shift+letter keys;
    - the Live view check;
    - Logic keys by version;
    - copying inserts and sends, and Freeze;
    - the real-Mac pass and universal build.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`, `changelog.xml`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build. Also try:
  - Find in pop-up menu on Pro Tools' insert menus, in each Organize
    Plugin Menus setting;
  - the deck window (WKWebView, loopback HTTP, App Transport Security's
    local networking exception);
  - Buffer size, Insert plug-in in Logic and Load device in Live;
  - Save as next version in each DAW;
  - Live over OSC with AbletonOSC;
  - the Stream Deck Modules and a scissor-key MK.2, if one is at hand.
- **The changelog feed** needs the site at its real address. Its entry
  dates come from git, so publish from the repository.
- **AbletonOSC:** linked, not bundled.
- **SoundFlow comparison:** re-check the rows by eye. SonicFlow is free
  forever, with no tiers.

### Unverified
- **Pro Tools:**
  - the width-level menu titles (`plugin`, `multichannel plugin`,
    `multi-mono plugin`), which come from forum scripts;
  - whether Accessibility shows a submenu before it's opened;
  - the Change dialog's button titles;
  - "1024 Samples" and the other buffer item titles on current versions,
    and the HDX layout.
- **Logic:**
  - whether Return in Search and Add Plug-in adds the first result;
  - the menu title on versions after 11.1.
- **Live:**
  - whether Down then Return in the browser loads onto the selected track
    in every view.
- **Stream Deck Modules:**
  - not tried on hardware;
  - whether some MK.2 units also report 0x00B9;
  - the 32-key Module's image size, 96 px from Elgato's docs.
- **Save sheets:** whether `@dialog` finds a Save sheet's field in each
  DAW.
- **App UI added after the entry:** it parses but hasn't been built or run:
  - pin buttons;
  - the icon picker, including drawing a picture to PNG;
  - editor tabs and drafts;
  - the tour's anchors and card placement.
- **All commands decks:** the pages haven't been tried on a Stream Deck.
- Every earlier item still listed as unverified.

## Round 15 — Monday 14 December 2026

Fired at 17:41 UTC. The 15:41 firing was delivered at the same time, because
the usage limit had paused work, so this is one round. Entry written at about
18:10 UTC.

### Done
- **Calculate:**
  - Fixed: `{{tempo}} + 1` gave 1 when `tempo` wasn't set. Calculate now
    reads names in braces itself. An unset name stops the step with "tempo
    has no number", and `{{tempo ?? 120}}` gives a default.
  - **Pad to digits:** 7 becomes `07`.
  - The editor's unset-variable warning and lint now check the names
    Calculate reads without braces too, with "Did you mean".
- **For each:** fixed `iteration` (1, 2, 3), which the variable list
  promised but only Repeat set.
- **Next number** (`text.nextNumber`) adds one to the last number in a name
  and keeps its zeros and any extension: Mix v12 becomes Mix v13.
  - **Save as next version** in all three starters. It reads the name the
    Save window suggests, from the field labelled Save As:, or else the
    first text field of a window titled Save, which is how Pro Tools shows
    it.
  - Fixed: dry runs no longer count a Next number or Calculate step as
    broken when its input comes from a window that was only previewed.
    Check my DAW says that part isn't checked.
- **Pro Tools starter 1.9.0:** a Session deck, from Avid's 2025.10 guides:
  - Hide floating windows, which is a toggle in Pro Tools, so the command
    only chooses it when the windows are showing;
  - Move to new folder, Scroll to track, Commit track and Rename clips;
  - window layouts 1–4, from Window layout with presets 1–5.

  The pack test now checks preset references such as
  `pt-window-config#1`, and covers the Live OSC pack too.
- **Logic Pro starter 1.4.0:** Screenset 1–9 by number key, and a
  Screensets deck.
- **Ableton Live starter 1.4.0:** Save as next version.
- **Phones follow the app in front**, as Stream Decks do: a phone showing a
  deck switches to the app's deck. A phone on a designed surface, Search or
  Mixer stays put.
- **Stream Deck MK.2 with scissor keys** (product ID 0x00A5) is recognised
  as an MK.2.
- **Setup:**
  - **Run setup again** on the Help screen.
  - Check my DAW links the DAW's getting-started page, and Help lists all
    three pages.
  - Fixed: help links during setup did nothing until setup ended. They now
    open over setup.
- **Website:**
  - Round 14's edits E1–E6: a shorter hero; the hero deck is labelled a
    drawing; Calculate in the macro card; fairer credit for SoundFlow's
    macro editor; a sourced "Counting and sums" row; and "Has anyone used it
    yet?" in the FAQ.
  - Round 15's F1, F3, F4 and F5: the Pro Tools card lists the new
    commands, the comparison credits the number steps, and the Stream Deck
    models are named in the table and FAQ. F2 wasn't needed, since phones
    now follow the app.
  - A **changelog Atom feed** (`changelog.xml`), linked from every page and
    from the pre-release call to action: "There's no mailing list".
- **Design canvas:** a new board, **Check my DAW (Ableton Live)**, in
  Getting started. It shows the dry-run counts, AbletonOSC answering and
  not answering, and the first-command card offering only Live's own menu
  items.
- **Research:** round 14's report is in
  `docs/research/round14-calculate-onboarding-site.md`, and round 15's
  verification and surfaces report in
  `docs/research/round15-verify-surfaces-site.md`.

### Checks (run at about 18:00 UTC)
- `swift build`: no warnings.
- `swift test`: 284 tests, 0 failures.
- Lint: 340 pack files, no problems.
- Surfaces: build and check pass. `e2e.js` and `e2e-osc.js` pass.
- Script prelude and SoundFlow compatibility tests pass.
- Site: tests pass, including the feed's entries and anchors. Layout passes
  on 22 pages at 390px.
- Docs regenerated and the pack index rebuilt.
- All 26 app and Mac action files parse. The app itself can't be built
  here.
- No GitHub repository in repo access, so nothing was pushed.

### Next round: prioritized build list
1. **Save as next version, harder (S):**
   - read the name back after setting it, and type it if it didn't take;
   - for Live, fall back to the window title;
   - try the first text field of a sheet as well as a window.
2. **Stream Deck Modules (S):** 6, 15 and 32 keys (0x00B8, 0x00B9,
   0x00BA), only after checking their rotation and image format against
   python-elgato-streamdeck.
3. **Pro Tools clean-up (S):**
   - Select Unused Clips (Cmd+Shift+U) and Clear Clip Gain (Ctrl+Shift+B),
     marked destructive;
   - a Window > Configurations fallback for window layouts.
4. **Plug-in menus with `ui.popUpFind` (M):** carried.
5. **Insert-any-plug-in commands and a Plugins deck per DAW (M):** carried.
6. **Buffer size, Tracking 64 and Mixing 1024 (S):** confirm-only first
   run; the titles aren't verified.
7. **What's left of setup (S):**
   - Playback Engine as a Pro Tools first command;
   - Stop and Pause keys on the Permissions step.
8. **Decks and surfaces in a Mac window (M):** a panel on the local phone
   page.
9. **Icon from the clipboard or an app, and the icon picker (S/M).**
10. **Home decks with sub-decks (M):** decide first how sub-decks show as
    phone tabs and which deck is the app's default.
11. **Carried (L):**
    - data-driven decks;
    - surface variables and presets;
    - `sf.surfaces`;
    - the Live 12 Shift+letter keys;
    - the Live view check;
    - Logic keys by version;
    - copying inserts and sends, AudioSuite by name, and Freeze;
    - the real-Mac pass and universal build.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`, `changelog.xml`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build. Also try:
  - the Save as next version commands in each DAW;
  - Live over OSC with AbletonOSC;
  - a scissor-key MK.2 if one is at hand.
- **The changelog feed** needs the site at its real address. Its entry
  dates come from git, so publish from the repository.
- **AbletonOSC:** linked, not bundled.
- **SoundFlow comparison:** re-check the rows by eye. SonicFlow is free
  forever, with no tiers.

### Unverified
- The Save panel's "Save As:" label in each DAW and on macOS 26. The
  fallback covers Pro Tools' "Save" window; Live's Save window may not be
  reachable through Accessibility at all.
- Logic 11's screenset keys: main number keys, from older pages.
- Phones following the app: the Mac side is parse-checked only. The phone
  side type-checks; no e2e test reaches it, because the CLI server doesn't
  track the front app.
- The scissor-key MK.2's product ID, from python-elgato-streamdeck as the
  research read it.
- Every earlier item still listed as unverified.

## Round 14 — Monday 14 December 2026

Fired at 13:41 UTC. Work stopped at about 13:51, when the usage limit was
reached, and resumed at 17:41. The 15:41 firing arrived late, at 17:41, so it
didn't run as a round of its own. This entry was written at about 17:55 UTC
and covers the work up to commit `bfda97e`. Round 15 picks up from there.

### Done
- **Check my DAW asks apps over OSC whether they're answering.** The Live
  over OSC pack sends `/live/test` and waits for the reply. If nothing
  answers, the check shows the fix: AbletonOSC in Live's Remote Scripts
  folder, chosen as a Control Surface. Packs describe their check with
  `oscFeedback.test`. `sonicflow-cli osc-check [app]` does the same check
  and exits 1 on failure. The CLI now writes "1 deck", not "1 decks".
- **Calculate step** (`system.calculate`):
  - takes + − × ÷ %, brackets, min, max, round (to N places), floor,
    ceil, abs and clamp, and dotted names;
  - plain messages for empty input, unmatched brackets, division by zero
    and unknown names.
- **Ableton Live over OSC 1.1.0:**
  - track and scene inputs count from 1;
  - Tempo up and Tempo down, clamped to 20–999;
  - Track pan, mapping a fader's 0–1 to Live's −1 to 1.
- **Setup's first command** offers Ableton Live: View > Mixer, Help > Pack
  Overview and Help > Help View. An item is offered only if Live's own menu
  bar, read when the card appears, has it. Once a DAW's menus have been
  read, its other items are checked against them too.
- **End-to-end OSC test** (`Tests/Surface/e2e-osc.js`, also in CI and the
  README). A stand-in for Live, answering as AbletonOSC describes, talks to
  the real server and a phone in a browser. It checks:
  - the subscriptions are sent, with track numbers as integers;
  - Track 1's fader moves to 85% when Live reports 0.85;
  - Play lights when Live reports playing, and goes dark when it stops;
  - moving Track 2 on the phone sends index 1 as a float;
  - the server subscribes again after `/live/startup`.
- **Surface keys shrink a long word to fit**, measured in the page's own
  font, down to 11 points, so "Metronome" no longer breaks across lines on
  a narrow phone key. The OSC e2e test checks this.
- **Work log:** every round is now newest first, as the header says.
  Rounds 1–9 had been oldest first. The text itself is unchanged.

### Checks (run at 17:42 UTC)
- `swift build`: no warnings.
- `swift test`: 278 tests, 0 failures.
- Lint: 328 pack files, no problems.
- Surfaces: build and check pass. `e2e.js` and `e2e-osc.js` pass.
- Script prelude and SoundFlow compatibility tests pass.
- The Onboarding changes (the OSC rows in Check my DAW, the menu bar read
  for Live) only parse-check on Linux.

### Not done this round
- Design iteration: a Check my DAW board was started and not published.
  Round 15 carries it.
- The research agent stopped at the usage limit. It finished at 17:45, and
  its report is used in round 15.

### Unverified
- AbletonOSC: whether `/live/test` really replies on `/live/test`, and
  the e2e stand-in follows its README, not a real Live.
- That Live's tempo range is 20–999.
- Live's menu titles for the first-command items. They're only offered
  when found, so a wrong guess means fewer items, not a broken command.

## Round 13 — Monday 14 December 2026

Fired at 11:41 UTC. Entry written at about 12:12 UTC.

### Done
- **Honest Check my DAW:** commands that only press keys, or do nothing a
  check can look for, are counted as "not checked", not as found. Logic
  and Live get notes on their default keys. Logic's notes follow its
  version: Logic 12 has every feature, Logic 11 needs Enable Complete
  Features (a Simplified Mode button means it's off), and older versions
  need Show Advanced Tools. The key commands note now names Key Commands >
  Edit Assignments (Option-K).
- **Building commands:**
  - Action help in the picker: settings, what a dry run does, and an
    example for every action, with arrow keys and Return. `docs/actions.md`
    prints the same.
  - **New > Start from:** six templates (menu item, shortcut, ask then
    type, fill in a window, a toggle that lights its key, rename files).
  - A `{{name}}` that nothing sets is shown above the steps, with "Did you
    mean" for near misses. Lint reports it too.
  - **If this fails, say** (`failMessage`) leads a failed run's message.
  - **Run from here:** right-click a step, or `sonicflow-cli run --from N`.
    Earlier steps show as skipped. This also fixed step results lining up
    with the wrong step when a step above is turned off.
  - Library search **in steps and code**, and `sonicflow-cli grep`.
- **Menu matching:** a menu path that doesn't match exactly finds a title
  that differs only in hyphens or spaces, so `plugin` finds `plug-in`.
  Pro Tools starter 1.8.2: Insert EQ3 and Insert Dyn3 look under
  "multichannel plugin" on stereo tracks.
- **Ableton Live over OSC:**
  - Packs can map OSC replies to state keys (`oscFeedback`), with `$1`
    for per-track keys. They can also send subscribe messages when
    listening starts and again on a reply such as `/live/startup`. The app
    and `sonicflow-cli serve` listen on this Mac only.
  - **Read button state** (`state.get`) for toggles. **Send OSC** takes
    argument `types`, so faders always send floats.
  - New pack **Ableton Live over OSC**: 18 commands through AbletonOSC,
    a 5 × 3 deck lit from Live's state, and a phone surface with four
    track faders that follow Live's own. The deck isn't Live's default
    deck, and setup still offers the starter's surface.
- **Phone surfaces for every DAW:** Logic Pro starter 1.3.0 (Tracking) and
  Ableton Live starter 1.3.0 (Arrangement). A test checks that setup
  offers each starter's surface and deck.
- **Docs:** getting-started pages for Pro Tools, Logic Pro and Live (with
  AbletonOSC setup), linked from the FAQ and user guide. `docs/packs.md`
  describes `oscFeedback`.
- **Website:** site edits E1–E7 from round 12's report (hero line, How it
  works, editor cards, two sourced comparison rows, the Logic and Live FAQ,
  "Do I need to know how to code?"). The settings FAQ links the
  getting-started pages; the Logic and Live answer mentions the OSC pack.
- **Design canvas:** two new boards.
  - **Macro editor:** search in steps and code, the Start from menu, a
    variable warning, a step's failure message, and the action picker with
    its help pane.
  - **Mobile Live over OSC:** the phone surface with faders that follow
    Live.
- **Comparison:** this round's research covered plug-in menus, Logic 11
  and 12, Live 12's browser and AbletonOSC. It is kept in
  `docs/research/round13-plugins-live-osc.md`.

### Checks
- `swift build`: no warnings.
- `swift test`: 271 tests, 0 failures.
- Lint: 325 pack files, no problems.
- Surfaces: build and check pass. e2e passes.
- Script prelude and SoundFlow compatibility tests pass. The SoundFlow test
  now expects the new stereo insert path.
- Site: tests pass, including the getting-started pages and FAQ links.
  Layout passes on 22 pages at 390px.
- Docs regenerated and the pack index rebuilt (5 packs).
- The app's new views only parse-check on Linux: the picker help pane,
  Start from, the variable warnings, Run from here, and OSC keys in Add app
  state.
- No GitHub repository in repo access, so nothing was pushed.

### Next round: prioritized build list
From this round's research, with what's left from round 12:
1. **Plug-in menus (M):**
   - add `ui.popUpFind`: try a few exact paths first, then read the menu
     tree, then type into a "search..." item;
   - handle Pro Tools' "change the existing insert?" dialog;
   - use it in a `popupMenuSelect` mapping that takes several paths.
2. **Insert-any-plug-in commands (M):**
   - Pro Tools: first free slot, after the last used, or slots A–J;
   - Logic 11.1+: Mix > Search and Add Plug-in (Control-Command-P);
   - Live: Cmd+F, then load;
   - a Plugins deck for each DAW.
3. **Check AbletonOSC in setup (S):** send `/live/test`, wait for the reply
   on 11001, and say whether AbletonOSC is answering. Add an e2e run with a
   stand-in for Live that checks a fader follows `live.track.N.volume`.
4. **Arithmetic in steps (S/M):** a small expression step, so the OSC pack
   can have tempo up/down and pan, and so track inputs can count from 1.
5. **Live first-command items (S):** offer View > Mixer and Help > Pack
   Overview, only if Live's real menu bar has them.
6. **Live 12 Shift+letter keys (S):** only after checking every key for
   clashes.
7. **Home decks with sub-decks (M).**
8. **Carried:**
   - a surface on the Mac screen;
   - surface variables and presets;
   - `sf.surfaces` compatibility;
   - numbered-key presets and the icon picker;
   - the Live view check;
   - Logic keys by version;
   - Pro Tools copy inserts, sends, AudioSuite, and Commit and Freeze;
   - the real-Mac pass and universal build.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`; the page then shows the
  version number.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build. Also try the Live over OSC pack with AbletonOSC
  installed.
- **AbletonOSC:** the pack links to AbletonOSC (MIT) and doesn't bundle it.
  Bundling it would need its license notice.
- **SoundFlow comparison:** re-check the rows by eye. SonicFlow is free
  forever, with no tiers, so no pricing work is needed.

### Unverified
- **Ableton Live over OSC** hasn't been run against AbletonOSC. Not known:
  - whether `start_listen` with `"*"` and repeated subscribes behave as
    the source reads;
  - whether 1 and 0 work for `record_mode`, `metronome` and `arm`;
  - how Live's 0–1 volume relates to dB;
  - the name of Live 12.4's Tempo & MIDI settings page.
- Pro Tools' plug-in menu spelling for each version. Loose matching now
  covers both spellings, so it matters less.
- "Show Advanced Tools" for Logic 10, from memory of Logic 10.
- The Logic and Live phone surfaces haven't been tried on a phone.
- The app's new views are parse-checked only (above).
- From the research: whether Return chooses a result in Pro Tools' and
  Logic's plug-in search, Live's exact menu titles, and that Live's Tab
  setting is off by default.
- Every round 12 item still listed as unverified.

## Round 12 — Monday 14 December 2026

Fired at 09:41 UTC. The session's worker restarted partway through, which
cost about two hours, so this entry was written at 11:45 UTC and the 11:41
firing starts round 13.

### Done
- **Fader release command and value key:**
  - **When let go, runs** (`releaseCommandID`) runs a second command once
    when the finger lifts, after the last move. It gets the final
    `{{surfaceValue}}`, or for spring-back faders how far the whole drag
    moved.
  - **Value key** (`valueKey`) names the state key that holds a fader's
    position, so a script or a State set step that changes it moves the
    fader on every phone. Values outside 0 to 1 are clamped.
  - Lint flags a missing release command and a value key with spaces.
- **Spring-back faders:**
  - they never run twice at once: moves made while the command runs add
    up for its next run, so a slow command doesn't fall behind;
  - `{{surfaceSteps}}` gives whole steps, with **Steps across the whole
    fader** (`stepsPerTravel`, 24 unless set).
- **Setup on a phone:** surfaces can say which app they're for (`app`).
  Setup offers your DAW's designed phone surface on a paired phone, as well
  as its deck. Pro Tools starter 1.8.1 marks its tracking surface.
- **Live starter 1.2.1:** the 3 × 4 "Arrange" deck is now "Essentials", so
  it isn't mistaken for the 5 × 3 "Arrangement" deck. Its ID is unchanged.
- **Text fields on surfaces:**
  - Go runs the field's command with `{{surfaceText}}` (trimmed, at most
    200 characters) and keeps the last text for a label to show;
  - number and timecode keyboards, with colons put in for you;
  - phones keep the typed text and the caret when the page redraws.
- **Website:** the surface row lists text fields and faders that move
  from where they are. "No text fields" is gone.
- **Comparison:** the report focused on the command editor, onboarding,
  the site and missing utilities. It is kept in
  `docs/research/round12-soundflow-comparison.md`; its site edits E1–E8
  are there, not yet made.

### Checks
- `swift build`: no warnings.
- `swift test`: 251 tests, 0 failures.
- Lint: 302 pack files, no problems.
- Surfaces: build and check pass.
- e2e: passes. It covers a release command's drag total and a text field.
- Script prelude and SoundFlow compatibility tests pass.
- Site: tests pass; layout passes on 19 pages at 390px.
- Docs regenerated and the pack index rebuilt (4 packs).
- The designer, setup and Help views only parse-check on Linux.
- No GitHub repository in repo access, so nothing was pushed.

### Next round: prioritized build list
From the round 12 comparison report, with what's left from round 11:
1. **Honest Check my DAW (S):** count key-press-only commands as "can't
   be checked without running", not "found". Add notes for Logic
   (Complete Features in Logic 11; the commands press default key
   commands) and for Live. This is where most Logic and Live commands sit.
2. **Action help in the picker (S):** settings, default timeout, what a
   dry run does and an example for each action, also printed in
   `docs/actions.md`.
3. **Plug-in loader (M):** a portable menu search, a `ui.popUpFind` Mac
   action, and insert-any-plug-in commands for Pro Tools, Logic and Live.
4. **Variables where you type them (M):** list what's in scope after
   `{{`, and lint a `{{name}}` that nothing sets.
5. **Search inside commands, and Used by (S),** plus `sonicflow-cli grep`.
6. **Start from a template (M):** about 8 starting points for New command.
7. **Step failure message, and Run from here (S).**
8. **Per-DAW getting started docs (S),** linked from the FAQ.
9. **Site edits E1–E8 (S)** from the report: editor and no-code copy,
   two sourced comparison rows, the Logic and Live FAQ, "Do I need to know
   how to code?".
10. **Home decks and Logic and Live phone surfaces (M).**
11. **Ableton Live over AbletonOSC (L):** clip and scene launch, arm, mute
    and solo, faders, and keys that light from Live's state.
12. **Carried:**
    - a surface on the Mac screen;
    - surface variables and presets;
    - `sf.surfaces` compatibility;
    - numbered-key presets and the icon picker;
    - the Live view check;
    - Logic keys by version;
    - Pro Tools copy inserts and sends, AudioSuite, and Commit and Freeze;
    - the real-Mac pass and universal build.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`; the page then shows the
  version number.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build.
- **SoundFlow comparison:** re-check the rows by eye. SonicFlow has no
  tiers and is free forever, so no pricing work is needed.

### Unverified
- The setup surface card, the new designer controls (release command,
  value key, steps, keyboard) and the text field preview only parse-check
  on Linux.
- Text fields and release commands were checked only in Chromium. Not
  checked:
  - how the number and timecode keyboards look on a real iPhone;
  - that Go on the iOS keyboard sends;
  - how the text field looks (the screenshot attempt failed).
- 24 steps across the whole fader is a guess, to tune against a real
  Stream Deck + dial.
- From the comparison report:
  - Live's first-command menu titles;
  - the Live Browser key flow;
  - whether Logic's and Pro Tools' plug-in menus can be searched;
  - Logic 12 and Complete Features;
  - AbletonOSC's listener names;
  - forum-only claims.
- Every round 11 item still listed as unverified.

## Round 11 — Monday 14 December 2026

Fired at 07:41 UTC.

### Done
- **Setup ends on a device:**
  - Setup pairs a phone in place, with the pairing card from Connections.
  - Setup ends by offering your DAW's main deck on the Stream Deck or phone
    you connected. It picks a deck of the device's size (5 × 3 on phones),
    and among those the app's default first, then the one sharing the most
    commands with the app's main deck. Simulated picks: Logic → Transport
    and markers, Live → Arrangement, Pro Tools → Tracking.
  - Help has a **Get started** checklist that ticks itself: SonicFlow
    running, DAW checked, a device connected, a first command, a shortcut
    and a surface. Engine logic is in `Engine/GetStarted.swift`, with tests.
- **Fixed:** the app never learned which phones were connected (the
  server's hook was never wired), so Troubleshooting always said none.
- **First-command card:** a **Give it a shortcut** button opens the add
  shortcut sheet, limited to that app if you like, and warns about a key
  already in use.
- **Relative faders** (**Springs back to the middle**, `relative`):
  - they rest in the middle, spring back on release and pass
    `{{surfaceDelta}}` and `{{surfaceDelta127}}`;
  - moves within one gate window add up;
  - part steps carry over, so a slow drag gives the same steps as a quick
    one;
  - arrow keys nudge them;
  - they show a centre line in place of a fill.
- **Faders that move from where they are** (`touch: "drag"`, **Moves from
  where it is**): a touch no longer makes the level jump. The default is
  unchanged (jump to the finger). Covered by a unit test and an e2e drag.
- **Image items:** a library picture or SF Symbol, drawn behind buttons and
  faders, sent through the snapshot's icons map, so no internet is needed.
- **XY pads:** one finger sets two values, passed as `{{surfaceX}}`,
  `{{surfaceY}}`, `{{surfaceX127}}` and `{{surfaceY127}}`. The Mac keeps
  the point, so every phone shows it. Arrow keys move it. They have a
  designer preview and an e2e drag check.
- **e2e fix:** phones redraw on every state snapshot, so the test now
  measures an item again until it holds still. That was the cause of the
  intermittent XY pad failure. It passed 6 runs out of 6 after the fix.
- **Free forever:** acting on the owner's message, the README, the site's
  FAQ and badge, this log's standing decision and the round prompt all say
  SonicFlow has no tiers. A site test checks it.
- **Website:**
  - the surface row lists XY pads, images, spring-back faders and faders
    that move from where they are;
  - SoundFlow's Stream Deck models are complete;
  - the Stream Deck + card says it hasn't been tried on hardware;
  - the privacy answer mentions other pack indexes;
  - How it works starts with setup putting your deck on a device.
- **Design canvas:** the Help screen's Get started card and Setup's
  in-place pairing card.

### Checks
- `swift build`: no warnings.
- `swift test`: 246 tests, 0 failures.
- Lint: 302 pack files, no problems.
- Surfaces: build and check pass.
- e2e: passes, stable over 10 runs after the measuring fix.
- Script prelude and SoundFlow compatibility tests pass.
- Site: tests pass; layout passes on 19 pages at 390px.
- Compatibility and actions docs regenerated (no changes).
- Pack index rebuilt with 4 packs.
- The designer, setup and Help views only parse-check on Linux.
- No GitHub repository in repo access, so nothing was pushed.

### Next round: prioritized build list
From the round 11 comparison report, less what this round built:
1. **Relative fader follow-ups (S):**
   - a steps-per-travel setting with `{{surfaceSteps}}`;
   - only one run in flight at a time;
   - a release command that gets the total moved.
2. **Fader release command and a script-settable value key (S):**
   `releaseCommandID`, which gets the final `{{surfaceValue}}`, and
   `valueKey` in place of `surface.<sid>.<iid>`.
3. **Setup deck (S):**
   - prefer a pack surface on phones (add `app` to pack surfaces);
   - show it on the first device automatically, with Undo;
   - settle Live's "Arrange" against "Arrangement".
4. **Surface on the Mac screen (S/M):** an always-on-top WKWebView window
   on the local phone page.
5. **Text field (M):** `{{surfaceText}}`, a number or timecode keyboard,
   and a Pro Tools "Go to bar" example.
6. **Surface variables and presets (M):** a preset menu on the phone, and
   one channel-strip layout for tracks 1–8 in the Pro Tools pack.
7. **`sf.surfaces` compatibility and onShow / onHide (S)** in
   `ScriptAPI/SoundFlowCompat.swift`, with prelude tests.
8. **Carried:**
   - numbered-key presets;
   - the icon picker and paste;
   - the Live view check;
   - Logic keys by version;
   - Pro Tools Commit and Freeze, and automation mode;
   - the real-Mac pass and universal build (needs a Mac).

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`; the page then shows the
  version number.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build.
- **SoundFlow comparison:** re-check the rows by eye. SonicFlow has no
  tiers and is free forever, so no pricing work is needed.

### Unverified
- The Get started checklist, setup's pairing card and deck offer, the
  shortcut button and every new designer control only parse-check on
  Linux.
- XY pads, images and both new fader modes were checked only in Chromium,
  not on a real phone's touch screen.
- The System Settings links for Local Network and Login Items.
- From the comparison report:
  - SoundFlow's plan tiers were read from icon colours;
  - SoundFlow's current fader default, and its surface property names,
    come from old changelogs and forum summaries;
  - whether SoundFlow button images still need a hosted URL;
  - a steps-per-travel default of 24 is a guess;
  - iPhone Safari likely has no `navigator.vibrate`, so a per-step tick
    may work only on Android;
  - a WKWebView window on localhost with the Mac's own certificate is
    untested.
- Every round 10 item still listed as unverified, Live 12's defaults
  included.

## Round 10 — Monday 14 December 2026

Fired at 05:41 UTC. The 03:41 firing was missed while the session's worker
was down, so round 9 was finished and logged at the start of this round.

### Done
- **Show deck opens surfaces:** a Show deck step, and `showDeck()` in
  scripts, can name a designed surface. Phones switch to it and Stream
  Decks keep their deck. `sonicflow-cli serve` runs Show deck for phones.
- **Fader drag fix:** phones no longer redraw under a finger mid-drag, so
  a fader drag can't stop partway when its command finishes.
- **Live labels:** `{{key}}` in a surface label's or button's text shows a
  state key's value, with `{{key ?? fallback}}`. Labels take state rules.
  The designer previews them and has a hint. Covered by unit tests and an
  e2e check: the booth title reads "level 127" after the fader moves.
- **Fader readings:** each fader can read as percent, 0 to 127, decibels
  (0 dB at three quarters, +6 dB at the top) or pan (L100–C–R100). The
  designer has **Value reads as**. Phones show the reading and give it to
  screen readers. The command still gets the same values.
- **Ableton Live starter 1.2.0:** 77 commands, up from 22. They come from
  the Live 12 manual's keyboard shortcuts:
  - transport;
  - locators and loop;
  - views;
  - zoom and grid;
  - launch quantization;
  - Session clips and scenes;
  - Arrangement time edits;
  - arm and solo;
  - Track on or off, with presets for tracks 1–8.

  It has three new 5 × 3 decks: Arrangement, Session, and Mix and views.

  Show mixer is now Mixer on or off. Keys the manual gives to two actions
  are left out or name their view.

  The table and sources are in `docs/research/live-key-commands.md`. The
  daw-shortcuts note that Freeze was gone was wrong and is corrected.
- **Check my DAW, for Live:** two notes. Tab switches views only while
  Use Tab to Move Focus is off. Letter keys need the Computer MIDI
  Keyboard off.
- **Lint:** `sonicflow-cli lint` flags commands in a pack that press the
  same key in the same app, unless each names its view or mode.
- **Menu bar:** the icon shows a warning while Accessibility is missing or
  a key light can't read its menu. Its window says why and has a
  Troubleshoot button.
- **Setup's tour:** lists the pause-shortcuts key.
- **Troubleshooting:** a **Local Network** button shows while the phone
  server is on and no phone has connected.
- **Elgato notice:** a **Login Items** button.
- **Website accuracy pass, from the comparison report:**
  - The dry-run, key-light and Logic/Live answers say what hasn't run on a
    Mac.
  - New Macs per account row.
  - SoundFlow's exact macOS versions.
  - SoundFlow's Logic and Live sets need Pro.
  - Before release, "See what's built" and "Not released yet · will need
    macOS 14 or later" replace the changelog button and version number.
- **Design canvas:** version 1797227559-34e4.
  - Mobile surface: a live title ("Take 4 · 120 BPM"), a dB reading and a
    pan fader.
  - Surface designer: **Value reads as**.

### Checks
- `swift build`: no warnings.
- 238 tests, 0 failures.
- Lint: 302 files, no problems.
- Surfaces: build and check pass.
- e2e: passes.
- Script prelude and SoundFlow compatibility tests pass.
- Site: tests pass; layout passes on 19 pages at 390px.
- Compatibility and actions docs regenerated.
- Pack index rebuilt with 4 packs.
- No GitHub repository in repo access, so nothing was pushed.

### Next round: prioritized build list
From the round 10 comparison report and round 9's list:
1. **Setup ends on a device (S):** pair a phone inside setup, end with
   your DAW's deck on it (Live's 5 × 3 Arrangement deck for Live), and a
   Get started checklist that stays after setup.
2. **Record a shortcut in the first-command card (S),** limited to that
   app.
3. **One command with presets for numbered key sets (S):** Live's grid,
   then any others the packs repeat.
4. **Fader relative mode (S):** springs back to the middle and passes how
   far it moved.
5. **More surface items (M):** image, XY pad, layer order.
6. **Icon picker and paste (S)** for keys and surface items.
7. **A "which Live view" check (M)** before view-only keys. Needs a Mac to
   find a readable signal.
8. **Logic keys that changed between versions (S),** once the version
   boundary is known.
9. **Pro Tools, carried:**
   - one open-insert command with presets;
   - Commit and Freeze;
   - automation mode, after a Mac check.
10. **Real-Mac pass and universal build (L, needs a Mac).** Include Live
    12's app ID, its Tab default, `=` versus `shift+=`, and whether
    synthetic letter keys reach Live.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- **Publish the site:** point `sonicflow.nathanfennel.com` at a static
  host and publish `Site/dist`, with `/packs/index.json`,
  `phone-deck.png` and `phone-surface.png`. Rebuild `.build/pack-index`
  first.
- **Repository:** a public GitHub repository, then set `projectURL`.
- **License:** choose one, add `LICENSE` and set `license`.
- **Signing:** an Apple Developer ID ($99 a year) to sign and notarize.
  Then set `downloadURL` and `notarized: true`; the page then shows the
  version number.
- **Real-Mac testing:** build and test on a real Mac first, including a
  universal build.
- **SoundFlow comparison:** re-check the rows by eye. SoundFlow's plan
  tiers aren't needed: the page says SonicFlow has none and is free forever.

### Unverified
- The System Settings links for Local Network and Login Items.
- Live 12:
  - whether Use Tab to Move Focus is on by default;
  - whether "+" is `=` or `shift+=`;
  - whether synthetic letter keys reach Live;
  - that `com.ableton.live` is its app ID.
- The menu bar warning and popover row, which only parse-check on Linux.
  The same goes for the designer's live text and Value reads as.
- The decibel taper only roughly matches any real console. The reading is
  for display only.
- Every round 9 item still listed as unverified.

## Round 9 — Monday 14 December 2026

Fired at 01:41 UTC. The session's worker restarted partway through, so the
entry was written at 05:41.

### Done
- **Keys show app state** (round 8 list, item 2):
  - Packs declare `stateWatches`, such as `protools.loop` for
    Options > Loop Playback. While that app is in front, `StateWatcher`
    reads each ticked menu item about once a second, through a new
    read-only `Engine.query`, and sets the state key. `Engine.query`
    refuses actions that change anything.
  - A watch that fails three times in a row pauses. Troubleshooting lists
    it under **Key lights**.
  - Pro Tools starter 1.8.0 lights **Loop on** and **Click off**.
  - The state rules editor has **Add app state**, and a **Now true** tag on
    each rule that currently matches. Lint checks watches.
- **Packs carry surfaces** (item 6):
  - Export takes surfaces and the commands they use
    (`pack-export --surface`). The pack review counts them and warns about
    a missing command.
  - Pro Tools starter ships a phone tracking surface.
- **Surface buttons can open a deck or another surface** (`opens`), set
  under **When pressed** in the designer. Lint and the designer flag a
  missing target.
- **Stream Deck Pedal** (0x0086, three keys, no screens; layout from
  python-elgato-streamdeck), plus a Pro Tools Pedal deck.
- **Fixed: deck keys landed in the wrong place on Stream Decks.** Found by
  the comparison subagent reading the code. Key N showed deck slot N, so a
  4-wide deck on a 5-wide Stream Deck shifted rows. Keys now keep their
  row and column, and the deck designer names the keys a smaller device
  leaves off.
- **Fixed: phone faders shared one send timer**, so moving two at once
  lost the first one's last value. The e2e test reproduces this: it fails
  without the fix and passes with it.
- **Fixed: a flaky e2e check.** Phones now scale a designed surface as
  soon as it's on the page instead of a frame later.
- **Logic Pro starter 1.2.0** (item 1):
  - About 90 more commands, each Apple's U.S.-preset key, from the key
    command tables in Apple's Logic Pro guide. Sources are in
    `docs/research/logic-key-commands.md`.
  - Go to marker, automation mode for all tracks and nudge value are
    script commands with presets.
  - Three 5 × 3 decks.
  - Left out: keys that differ between Apple's 11.2 and 13.0 tables, and
    one key Apple assigns to two commands.
- **Design canvas** (version 1797212892-5771):
  - Surfaces is in every sidebar.
  - Troubleshooting has a Key lights check.
  - New **Key state rules** artboard: the Loop key lit, and the Add app
    state menu.
- **Website:**
  - The hero deck mock draws each key's icon.
  - A second phone picture shows the Pro Tools tracking surface, captured
    by the e2e test before any run.
  - The surface designer comparison row says what SoundFlow's has that
    ours lacks.
  - Pedal FAQ.
  - The research doc's stale rows are fixed.
  - The site build warns when the local pack index is stale; the stale
    index had been serving Pro Tools 1.2.0 for download.
  - SoundFlow plan-tier prices were left off: the subagent read them from
    pricing-page icons and asked for a check by eye first.

### Checks
- `swift build`: 0 warnings. 230 tests, 0 failures.
- `lint Packs`: 244 files clean. The compatibility and actions docs match.
- Surfaces build and check, e2e (10 runs, including 6 with screenshots),
  prelude, soundflow, site and layout tests (19 pages) all pass.
- No repository is available, so nothing was pushed.

### Next round: prioritized build list
From the round 9 comparison report (Surfaces, Logic, onboarding):
1. **Logic keys that changed between versions (S):** a step that picks a
   key by Logic's version, for Browser, Smart Controls, track zoom, region
   loop and Show Flex.
2. **Open a surface from a command (S/M):** `deck.show` takes a surface.
   Later, surfaces on the Mac screen.
3. **More surface items (M):**
   - A label whose text follows a state key.
   - An image.
   - An XY pad.
   - Layer order.
4. **Faders (S):** value display formats (dB, %, 0–127) and a relative
   mode.
5. **Setup (S):** pair a phone without leaving setup, end with your DAW's
   deck on it, and a Get started checklist.
6. **Icon picker and paste (S)** for keys and surface items.
7. **Two-way MIDI fader bank surface (S/M).**
8. **Ableton Live starter 1.2 (M)** from Ableton's manual.
9. **Pro Tools, carried:**
   - One open-insert command with presets.
   - Commit and Freeze.
   - Automation mode, after a Mac check.
10. **Universal build and real-Mac pass (needs a Mac).**

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- Point `sonicflow.nathanfennel.com` at a static host and publish
  `Site/dist`: `/packs/index.json`, `phone-deck.png` and
  `phone-surface.png`. Rebuild `.build/pack-index` first; the site build
  now warns if it is stale.
- A public GitHub repository, then set `projectURL`.
- Choose a license, add `LICENSE` and set `license`.
- An Apple Developer ID ($99 a year) to sign and notarize; then set
  `downloadURL` and `notarized: true`.
- Build and test on a real Mac first, including a universal build.
- Re-check the SoundFlow comparison rows by eye. Also check the plan
  tiers before using them: Pro at $12 a month for Stream Deck, phones and
  your own macros.

### Unverified
- Whether Accessibility reads a menu item's checkmark without opening the
  menu (state watches), and how often Pro Tools tolerates the reads.
- The Pedal on real hardware: its report offset and serial read.
- The row/column mapping on a real Stream Deck MK.2 and Stream Deck +.
- Logic 1.2's keys in Logic 11 and 12. Only Apple's 11.2 and 13.0 tables
  were compared.
- Whether keypad keys (`num1`, `ctrl+num0`) reach Logic from a Mac with
  no keypad.
- Every round 8 item still listed as unverified.

## Round 8 — Monday 14 December 2026

The 21:41 firing was lost when the worker restarted. This round started
at 23:41 UTC on 13 December.

### Done
- **First command in setup (round 7 item 1, comparison item 1):** the
  tour's last screen has a "Make your own" card.
  - Pick an app (Finder, or a DAW from setup) and a menu item that only
    opens a window or folder. **Save and run** saves a two-step macro and
    runs it (`Engine/FirstCommand.swift`).
  - **Put it on a deck** puts it on a free key of the app's deck, or a
    My commands deck, and shows that deck on every connected Stream Deck
    and phone.
- **MIDI Learn picks the mode (round 7 item 3):** after Learn it listens
  to the same CC for 0.8 s. Small repeated steps set Endless encoder and
  its encoding; a sweep sets Value (`MIDIInput.guessMode`).
- **Stream Deck triggers by serial (round 7 item 4):** a Wake or device
  trigger's name pattern also matches the serial number. When two decks
  of one model are connected, the Triggers screen shows their serials.
  The command gets `{{triggerDeviceSerial}}`.
- **Surface designer (PRD V2):**
  - Surfaces have a screen size (phone or tablet, upright or landscape)
    and free-layout buttons, faders, labels and groups on an 8-point grid
    (`Engine/SurfaceLayout.swift`).
  - The layout rules: new items go in a free spot, moves snap and stay on
    screen, moving a group moves what's inside it, and buttons and faders
    can't shrink below 44 points. Changing the screen size rescales the
    layout. A layout can start from a deck.
  - The designer and lint report problems: a missing command, a target
    smaller than 44 points, overlaps and items off the screen.
  - Phones show each designed surface as a tab and scale it to fit.
    Buttons follow state rules and flash on finish.
  - Faders run their command with `{{surfaceValue}}` and
    `{{surfaceValue127}}` and are throttled at both ends. The Mac keeps
    each fader's position for every phone.
  - The Mac app has a new **Surfaces** screen with a canvas, a palette of
    item types, an inspector, drag to move and resize, arrow-key nudges,
    and **Open on a device**, a QR code for `#surface=ID` that pairs the
    phone too while a code is showing.
  - The e2e test covers layout fit, a button press with state rules, a
    fader drag and the keyboard, the fader position surviving a reload,
    and the link.
- **Starter deck icons (comparison item 3):** every key on the 10 starter
  decks has an SF Symbol. Lint checks `sf:` names in pack decks against
  `Engine/SFSymbols.swift` and suggests the closest name. Pro Tools
  starter is now 1.7.1; the Logic and Live starters are 1.1.1.
- **Microphone permission removed (comparison item 8):** it was listed in
  Settings and Info.plist for voice commands, which don't exist. Add it
  back with them.
- **Phones:** an active key with its own colour now keeps its text
  colour; the green outline shows it's active.
- **Site (all 12 comparison fixes except the Help text, which the new
  tour made true):**
  - Logic and Live pack cards, generated from the packs, and a Logic and
    Live FAQ.
  - A Platforms row; current SoundFlow facts in the Stream Deck, Internet,
    Team sharing, Ready-made commands, Runs inside Pro Tools and AI rows,
    with source links.
  - The surface designer row, "no plan to buy", and Stream Deck + XL.
  - Anchors on the packs page.
  - The released call to action now says "on your Stream Deck or phone".
- **Design:** two new artboards on the Screens canvas, **Surface
  designer** in the Studio and team row and **Mobile surface** in the
  mobile row. The other artboards' sidebars don't list Surfaces yet.
- **Evaluation and comparison:** a subagent re-read about 30 SoundFlow
  pages (report:
  `/tmp/claude-0/s/008875650499/scratchpad/round8-compare.md`).
  - Done from its list: items 1 and 3, item 8's fallback, and the site
    fixes.
  - Corrected in `docs/research/soundflow-comparison.md`: the "Free tier"
    line, which came from the old Avid Edition.

### Checks at the end of the round
- `swift build` ok, no warnings.
- `swift test`: 216 tests, 0 failures.
- 151 pack files lint clean.
- `docs/actions.md` and `docs/compatibility.md` match.
- Node: the prelude, SoundFlow compatibility, site, layout (19 pages at
  390px) and phone surface e2e tests all pass; Surfaces type-checks.
- Every file under App, Actions/Mac, Triggers/Mac and
  ScriptAPI/JSRunner.swift passes `swiftc -parse`.
- No GitHub repository in repo access yet, so nothing was pushed.

### Next round: prioritized build list
1. **Logic Pro starter 1.2 (M):** about 80 commands, each shortcut from
   Apple's key-command pages, and a home deck with sub-decks.
2. **Live DAW state on keys (M):** `Engine/StateWatch.swift` reads ticked
   menu items such as Loop and Click into state keys that rules can
   light. The engine and tests can be built here; reading the menus
   needs a Mac.
3. **Pro Tools starter 1.8 (M), carried from round 7:**
   - One open-insert command with presets in place of the 10 scripts.
   - Commit and Freeze.
   - Colour by palette.
   - Automation mode and show only selected tracks, after a Mac check.
4. **Ableton Live starter 1.2 (M).**
5. **Stream Deck + dials as two-way MIDI knobs, and the Stream Deck Pedal
   (S/M).** The Pedal's USB ID needs checking.
6. **Surfaces, next (S):**
   - "Surfaces" in the other artboards' sidebars.
   - Surfaces in pack files (`surfaces/` in a pack) and in the pack
     preview.
   - A surface key that opens a deck.
7. **Voice commands on this Mac (M)**, with the microphone permission
   back; or leave them out.
8. **Universal build and real-Mac pass (needs a Mac).**

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- Point `sonicflow.nathanfennel.com` at a static host and publish
  `Site/dist`, including `/packs/index.json` and `phone-deck.png`.
- A public GitHub repository, then set `projectURL`.
- Choose a license, add `LICENSE` and set `license`. Only then does the
  site say "open source".
- An Apple Developer ID ($99 a year) to sign and notarize; then set
  `downloadURL` and `notarized: true`.
- Build and test on a real Mac first, including a universal build.
  Everything under `App/`, `*/Mac/` and `ScriptAPI/JSRunner.swift` has only
  been syntax-checked.
- Before publishing, re-check the SoundFlow comparison rows by eye. This
  round changed the Platforms, Stream Deck, Internet, Team sharing,
  Ready-made commands, Runs inside Pro Tools and AI rows.

### Unverified
- The Surfaces screen in the Mac app: drag, resize, drop a command,
  arrow keys, the QR popover. Only `swiftc -parse` has checked it.
- Fader dragging on a real iPhone and iPad (Safari pointer capture,
  `touch-action: none`).
- That every starter SF Symbol name draws on macOS 14.
- Setup's first-command card: the menu paths, and Put it on a deck
  showing on real hardware.
- MIDI Learn's mode guess with real encoders and faders.
- Stream Deck serial matching on two real decks of one model.
- SoundFlow: which plan includes Stream Deck and your own macros; what
  Free includes.
- Every round 7 item still listed as unverified.

## Round 7 — Sunday 13 December 2026

### Done
- **Script autocomplete (round 6 item 1):** a tested completion index read
  from `ScriptAPI/types/automation.d.ts` (`Engine/ScriptCompletion.swift`).
  The editor (an NSTextView wrapper) suggests after a dot or on Esc, lists
  the command's inputs after `input.`, and shows the signature and
  description under the script.
- **Script call check (comparison item 7):** `Engine/ScriptCheck.swift`
  finds methods the API doesn't have (with "Did you mean"), unknown
  `action("…")` names, and near misses of the command's inputs. Other
  `input` names are left alone, since per-Mac variables live there too.
  `sonicflow-cli lint` and the editor's **Check** run it.
- **Pro Tools starter 1.6.0 and 1.7.0 (round 6 item 2 partly, comparison
  item 8):**
  - Bypass insert 1–10 and Go to memory location, each one command with
    presets; Invert through AudioSuite.
  - Edit modes, edit tools, track taller and shorter, and next and
    previous track view, with a Tools deck. Every shortcut is from Avid's
    Pro Tools Shortcuts guide 2025.10, with page numbers in
    `docs/research/daw-shortcuts.md`. The guide has no shortcut for
    automation modes or showing only the selected tracks, so those weren't
    built.
- **Show deck on phones and choices on the Stream Deck (round 6 item 3):**
  `deck.show` also switches connected phones. `choose(…, { onStreamDeck:
  true })` and the Choose step's option put choices on a Stream Deck's
  keys, with page keys and Cancel (`Engine/HardwareChooser.swift`); with
  no Stream Deck it asks on screen.
- **Copy as script (round 6 item 4)** from a step's context menu.
- **Keyboard map (round 6 item 5):** marks keys from pack shortcut sets,
  and outlines an app or window shortcut that takes over a wider one
  differently from a real clash.
- **Pack tags (comparison item 3):** `tags` in pack.json and indexes, tag
  filters and tag search in Browse packs, lint checks, and tags on the
  site's packs page. The starter packs are tagged.
- **Wake and device triggers (comparison item 6):** a **Wake or device**
  trigger for this Mac waking, or a Stream Deck, MIDI device or phone
  connecting or disconnecting, by name pattern. It passes
  `{{triggerDevice}}`. Devices already there at launch don't count.
- **MIDI modes (comparison item 2):** Press, Release (for hold-to-talk),
  Value (`{{midiValue}}`, `{{midiValue01}}`) and Endless encoder, which
  decodes three encodings into `{{dialSteps}}`/`{{dialDelta}}` and can
  run a separate command for left turns. Within the debounce window, fader
  moves and encoder turns are combined (last value, summed turns) instead
  of dropped. Not done: Learn guessing the encoder mode from a burst.
- **Pack update preview (comparison item 1):** `Engine/PackDiff.swift`
  compares the installed pack with the new one: commands and decks added,
  changed, renamed and removed; new permissions and label fixes; the
  pack's `changes` notes since your version. It also lists your triggers,
  deck keys, dials and presets that point at a removed command. The pack
  review shows it, Browse packs shows the new version's notes next to
  Update, the site shows them, and `sonicflow-cli pack-diff` prints it.
  Lint wants a `changes` entry for the current version once a pack has
  any.
- **Phone keys (comparison item 5):** SF Symbol icons (drawn on the Mac
  and used as a mask in the key's text colour) and image icons from inside
  the library are sent with the snapshot as data URLs. Paths outside the
  library are refused. A failed command's key gets a red outline. Icons
  sit above the label. The e2e test covers an image icon, the symbol
  fallback glyph, refused paths and the failed outline.
- **Check my DAW:** reminds you to turn on Pro Tools' tool tips and warns
  when "Displays have separate Spaces" is on with more than one display.
  Known issues covers these, plus automatic time and Stream Deck power,
  hubs and KVMs.
- **Site:** "button decks" wording, a how-it-works strip, a DAW settings
  FAQ, and "shortcuts and MIDI stay on each Mac". The comparison table
  gains a Triggers row, plus SoundFlow's paid store and Pro-only tablet
  app. Pro Tools pack copy and the Triggers row are updated for this
  round.
- **Fixed:**
  - Lint treated deck files as commands, so it never checked them. It now
    reads each deck and checks that keys fit the grid and don't share a
    position.
  - Hand-written decks that left out `stateRules` failed to load and were
    dropped without a message; now they load.
- **Evaluation and comparison:** a comparison subagent re-read SoundFlow's
  pages and produced an 8-item build list and site fixes. Every build item
  and site fix is done above, except the automation-mode and
  show-selected parts of item 8.

### Checks at the end of the round
- `swift build` ok, no warnings.
- `swift test`: 199 tests, 0 failures.
- 151 pack files lint clean.
- `docs/actions.md` and `docs/compatibility.md` match.
- Node: the prelude, SoundFlow compatibility, site, layout (19 pages at
  390px) and phone surface e2e tests all pass; Surfaces type-checks.
- Every file under App, Actions/Mac, Triggers/Mac and
  ScriptAPI/JSRunner.swift passes `swiftc -parse`.
- No GitHub repository in repo access yet, so nothing was pushed.

### Next round: prioritized build list
1. **A first-command walkthrough in the tour (S).** Build and run a
   two-step macro during setup.
2. **Pro Tools pack, the rest (M):**
   - Fold the 10 open-insert scripts into one command with an `insert`
     input. The new update preview will list affected triggers and keys;
     keep the old IDs as presets if commands can be aliased.
   - Commit and Freeze; colour selected tracks by palette index.
   - Automation mode and show-only-selected, through the Edit window's
     controls. Check them on a Mac first.
3. **MIDI Learn picks the mode (S):** guess Endless encoder from 1/127 or
   63/65 bursts and Value from a sweep; show the incoming values while
   learning.
4. **Stream Deck triggers by serial (S)** as well as model name, so two
   identical decks can be told apart.
5. **Run a fresh SoundFlow comparison (subagent)** against this round's
   features, and re-check the comparison rows.
6. **Universal build and real-Mac pass (needs a Mac):** the NSTextView
   completion, the Stream Deck chooser, symbol PNGs, wake notifications.
7. **More Stream Deck models (needs hardware)**, live DAW state on keys,
   surface designer, macro recorder.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- Point `sonicflow.nathanfennel.com` at a static host and publish
  `Site/dist`, including `/packs/index.json` and `phone-deck.png`.
- A public GitHub repository, then set `projectURL`.
- Choose a license, add `LICENSE` and set `license`. Only then does the
  site say "open source".
- An Apple Developer ID ($99 a year) to sign and notarize; then set
  `downloadURL` and `notarized: true`.
- Build and test on a real Mac first, including a universal build.
  Everything under `App/`, `*/Mac/` and `ScriptAPI/JSRunner.swift` has only
  been syntax-checked.
- Before publishing, re-check the SoundFlow comparison rows by eye (store,
  tablet app, triggers and Stream Deck plan rows especially).

### Unverified
- Pro Tools: insert bypass by Cmd-clicking "Insert Assignment X"; the
  memory-location keypad sequence; AudioSuite Invert under "Other"; the
  Option+number and Command+number keys from Avid's guide working through
  synthetic key events; Control-Up/Down after Mission Control's keys are
  turned off.
- The NSTextView completion popup and hint line.
- The Stream Deck chooser and wake and device events on real hardware.
- Show deck on phones from a real Mac.
- SF Symbol PNGs drawn by `ButtonRenderer.symbolPNG` and the CSS mask on
  iOS Safari.
- The meaning of the `com.apple.spaces` `spans-displays` default.
- Every round 6 item still listed as unverified.

## Round 6 — Sunday 13 December 2026

### Done
- **UI inspector (round 5 item 1):**
  - Opens from Run > UI Inspector (Option-Cmd-I), the menu bar, Library >
    New and a failed run.
  - Lists the controls around the one under the pointer. Holding Option
    freezes it; pointing at SonicFlow pauses it.
  - Copies a step or a script line from a tested snippet generator
    (`Engine/InspectorSnippet.swift`).
  - Pick on screen and the inspector scope a control in a Pro Tools track
    header to that track, and save Edit and Mix windows as `Edit: *` and
    `Mix: *`.
  - Troubleshooting's **Open the step** opens the command with the failed
    step selected.
- **Check my DAW (round 5 item 2):** setup's last step checks:
  - whether the DAW is open, and its version;
  - whether its menus are English;
  - a dry run of its commands, summed up as found, partly checked and
    missing.
  - The logic is in a tested `Engine/SetupCheck.swift`. Nothing is clicked.
- **Add to deck and shortcuts from the library (round 5 item 3):**
  - A command's Test menu puts it on a deck's first free key, or gives it
    a shortcut, warning about clashes.
  - Shortcuts show under the name and in the palette.
- **Copy report (round 5 item 4):** a run as Markdown for a bug report, the
  command's steps only if chosen. `sonicflow-cli report` prints the last
  failed run.
- **Compatibility table (round 5 item 6):** generated from the packs into
  Help and the site. `sonicflow-cli compatibility` prints it, and CI checks
  it's current.
- **Stream Deck (comparison items 1 and 2):**
  - Sub-decks get a **Back** key: one you labelled Back, else the first
    free key, else the last key.
  - Key icons (SF Symbols, emoji, images) are drawn on the hardware.
- **Your own presets on pack and team commands (comparison item 3):**
  - Kept in `personal/my-presets.json`, merged on load, so pack updates
    and team syncs leave them alone.
  - Locked commands' Inputs tab shows the command's presets read-only and
    **My presets** to edit.
- **Show deck (comparison item 6, partly):**
  - A `deck.show` step and `showDeck()` in scripts put a deck on every
    Stream Deck or the one named.
  - The step editor picks decks and connected Stream Decks from lists.
  - Not done: phones, a chooser of options on the Stream Deck, and
    SoundFlow's `sf.decks…show`.
- **Keyboard map and Pause shortcuts (comparison item 7):**
  - Triggers > **Keyboard map** draws shortcuts on a Mac keyboard by
    modifier set, for every app or one. Keys used twice are outlined in
    red; clicking a key opens its trigger. The logic is in a tested
    `Engine/KeyboardMap.swift`.
  - Ctrl-Option-Cmd-P (or Run > Pause Keyboard Shortcuts) lets keys reach
    the DAW. MIDI, OSC, Stream Deck, panic and palette keep working. The
    menu bar icon and menu show it; quitting turns shortcuts back on.
- **Macro to script (comparison item 8):** **Make a script copy** in a
  macro's Test menu, and `sonicflow-cli to-script`. Common steps become
  readable lines; others become `action("name", {...})` with every setting
  kept.
- **Script editor (round 5 item 5, partly):** an **Insert** menu of common
  lines and a line that clicks the control under the pointer; a console
  with the last run's steps, `log()` lines and error; **Stop** while it
  runs. Not done: autocomplete.
- **Pro Tools starter 1.4.0 and 1.5.0 (round 5 items 7 and 8, comparison
  item 5, partly):**
  - Insert EQ3 and Insert Dyn3 put the plug-in on the first free insert,
    A to E, mono then stereo.
  - A `fixes.json` spells the plug-in menus "plug-in" before 2024.10.
  - Clip gain up and down, also a Stream Deck + dial in place of Undo.
  - Reverse clip and Normalize clip through AudioSuite.
  - Pop-up paths work on plain buttons that open a menu.
- **SoundFlow layer:** `trackScrollToView` uses Track > Scroll to Track
  and types the track's name.
- **Site (comparison site fixes 1–10, 12, 13):**
  - The hero shows the Pro Tools pack's real Mixing deck with a caption,
    and a second button to check a SoundFlow script.
  - Packs is in the header nav, and a Pro Tools pack strip says what's in
    it.
  - The phone section uses a real screenshot from the e2e test
    (`SCALE=2 SCREENSHOTS=dir node Tests/Surface/e2e.js`).
  - There's an overnight-jobs card.
  - The comparison has presets and touch-surface rows, and names the
    SoundFlow pages it was checked against.
- **Evaluation and comparison:** a comparison subagent re-read SoundFlow's
  pages and produced an 8-item build list and 13 site fixes. Its build
  items 1–4 and 6–8 are done or partly done above.
- **Fixed:**
  - Two duplicate cases in the step describer.
  - An unused-result warning in a test.

### Checks at the end of the round
- `swift build` ok, no warnings.
- `swift test`: 169 tests, 0 failures.
- 132 pack files lint clean.
- `docs/actions.md` and `docs/compatibility.md` match.
- Node: the prelude, SoundFlow compatibility, site, layout (19 pages at
  390px) and phone surface e2e tests all pass.
- Every file under App, Actions/Mac, Triggers/Mac and ScriptAPI passes
  `swiftc -parse`.

### Next round: prioritized build list
1. **Script autocomplete (M).** A tested completion index from
   `ScriptAPI/types/automation.d.ts`, offered as you type, plus the
   command's inputs.
2. **Pro Tools pack, rest of comparison item 5 (L):**
   - Memory locations 1–9 as one command with presets.
   - Insert bypass by number. Fold the 10 open-insert scripts into one
     command with an `insert` input, keeping the old IDs as presets.
   - Commit and Freeze.
   - Colour selected tracks by palette index.
   - More AudioSuite presets.
3. **Show deck on phones, and choices on the Stream Deck (M).** `deck.show`
   on surfaces. `input.choose` can show its options on a Stream Deck with
   paging. Map SoundFlow's `sf.decks…show`.
4. **Copy a step as script (S)** from the step list, using
   `MacroToScript`.
5. **Keyboard map: mark pack-set keys (S),** and say which trigger wins
   when an app trigger overrides a global one.
6. **A first-command walkthrough in the tour (S).**
   Build and run a two-step macro during setup.
7. **Universal build (S, needs a Mac)**, then the Apple silicon and Intel
   claim.
8. **More Stream Deck models (S, needs hardware)**, live DAW state on keys,
   surface designer, macro recorder.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- Point `sonicflow.nathanfennel.com` at a static host and publish
  `Site/dist`, including `/packs/index.json` and `phone-deck.png`.
- A public GitHub repository, then set `projectURL`.
- Choose a license, add `LICENSE` and set `license`. Only then does the
  site say "open source".
- An Apple Developer ID ($99 a year) to sign and notarize; then set
  `downloadURL` and `notarized: true`.
- Build and test on a real Mac first, including a universal build.
  Everything under `App/`, `*/Mac/` and `ScriptAPI/JSRunner.swift` has only
  been syntax-checked.
- Before publishing, re-check the SoundFlow comparison rows by eye. The
  table now lists the pages and date it was checked against. Which plan
  includes Stream Deck is still unconfirmed, and the table says to see
  their plans.

### Unverified
- The inspector's Option-freeze, and pausing on SonicFlow's own windows by
  process ID.
- The DAW check's English menu titles (Pro Tools: Track, Clip, Event;
  Logic: Track, Navigate, Mix; Live: Create, Options).
- Pro Tools plug-in menu paths and names ("plugin" / "plug-in", "EQ3
  7-Band (mono)"), and the mono-then-stereo fallback.
- Setting a value through a plain button that opens a menu.
- Ctrl-Shift-Up and Down for clip gain; the AudioSuite menu categories
  ("Other" for Reverse and Normalize) and the **Render** button label.
- Track > Scroll to Track accepting a typed name, and the 250 ms wait
  before typing.
- Icon drawing on Stream Deck keys, and Back key placement on hardware.
- That Elgato's app bundle ID is `com.elgato.StreamDeck`.
- That the keyboard tap sees Ctrl-Option-Cmd-P while shortcuts are paused,
  and passes other keys through.
- Show deck from a command while the same Stream Deck is mid-press.
- As before: every Pro Tools, Logic and Live title and shortcut.

## Round 5 — Sunday 13 December 2026

### Done
- **An app's default deck (round 4 item 2):** tick **App's default deck**
  on one of an app's decks with no window name, and it's the one shown
  when the app comes forward. Each starter pack marks its first deck.
- **Pro Tools helpers (round 4 item 5, partly):**
  - New **Wait > No dialogs** step (`wait.noDialog`). It waits until the
    app has no modal window, dialog or sheet open.
  - SoundFlow scripts' `waitForNoModals` and `trackDeselectAll` now run.
    `trackDeselectAll` Option-clicks the first selected track's name.
  - `trackScrollToView` is still missing: Pro Tools' Scroll to Track
    dialog wants a track number, and hidden tracks make that unreliable.
- **"Will my SoundFlow script run?" page (round 4 item 7):**
  - `check.html` on the site checks a pasted script in the browser.
  - It reads its rules from `Engine/SoundFlowScript.swift` at build time,
    so it can't drift from the app's import check.
  - A site test runs the page's checker, and its answers matched the CLI's
    `import-soundflow` on a sample.
  - Linked from the home page's Switching section and the footer.
- **Stream Deck setup (round 4 item 3, audit item 5):**
  - SonicFlow notices when Elgato's app is open and offers to quit it,
    with a note on Login Items. This shows on Connections, Settings and
    during setup.
  - Each device gets:
    - a name (numbered by model when unnamed);
    - **Identify**, which flashes it;
    - its own brightness;
    - a deck it **Starts on**.
  - All four are kept per Mac by serial number. Before, brightness reset at
    launch, applied to every device at once, and the chosen deck was lost
    on restart.
- **Failures show where you're looking (audit item 2):**
  - After a real run fails, the floating indicator stays up for 8 seconds
    over the DAW, with **Run again** and **Show log**.
  - The command's keys turn red on Stream Deck and phones for the same 8
    seconds. The engine sets `command.<id>.failed`, which overrides a key's
    own rules, and the next run clears it.
- **Docs:** new **Requirements and known issues** article:
  - macOS 14 and English DAW menus;
  - each permission;
  - a stale Accessibility permission after a rebuild, with the `tccutil`
    fix;
  - Elgato's app holding the Stream Deck;
  - renamed menu items.
  - Pro Tools tool tips and Spaces are listed as not known yet.
  - It appears in Help and the site's docs, and Troubleshooting links to it.
- **Site wording (from the audit; SoundFlow's pages re-read this round):**
  - The Internet and Price rows match SoundFlow's current pages: online
    when opened, read-only offline mode, the Facility edition offline;
    the free plan's 1,700+ Pro Tools commands in Pro Tools 2025.10+;
    $10–$20 a month plus VAT; 30-day trial.
  - "Follow progress" is now "Read the changelog".
  - The track-helper claim now names what's covered.
  - Screenshots are said to need Screen Recording.
- **Evaluation and comparison:**
  - An audit subagent checked the PRD and Screens design against the code
    and compared SoundFlow's first-week experience. Its report is in
    `docs/research/round5-audit.md`; its build list is folded in below.
  - The largest PRD gaps it found are still open:
    - The UI inspector window is never opened.
    - The script editor has no autocomplete, console or Run/Stop.
- **Fixed:** a pack-index test assumed the Logic pack was at 1.0.0.

### Checks at the end of the round
- `swift build` ok, no warnings.
- `swift test`: 151 tests, 0 failures.
- 125 pack files lint clean; `docs/actions.md` matches the catalog.
- Node: the prelude, SoundFlow compatibility, site, layout (18 pages at
  390px) and phone surface e2e tests all pass.
- Every file under App, Actions/Mac, Triggers/Mac and ScriptAPI passes
  `swiftc -parse`.

### Next round: prioritized build list
1. **Wire up the UI inspector (M).** Open it from Library, the menu bar
   and the palette. Freeze on a hotkey and ignore SonicFlow's own windows.
   Show the ancestor path, and infer `within` from a track header. Add
   "Copy as script" through a tested snippet generator. "Open in
   inspector" should select the failed step.
2. **"Check my Pro Tools" step and a real tour (M).** Detect Pro Tools and
   its version, check that the menu bar is English, dry-run the pack and
   sum up what was found, then build and run a two-step macro. Logic goes
   in a tested `Engine/SetupCheck.swift`.
3. **Add to deck and shortcuts from the library (S).**
   `Deck.firstFreePosition` and `Library.triggers(for:)` with tests. Add
   "Add to deck…" and "Add shortcut…" in the command detail, and shortcuts
   in the palette.
4. **"Get help with this run" (S).** A tested `RunReport.markdown` with
   steps, timings, failure, label fixes and versions; the script source is
   opt-in. Copy it from a failed run, or with a CLI `report`.
5. **Script editor V1 (M).** Console with the last run's log, Run/Stop,
   and autocomplete from `ScriptAPI/types/automation.d.ts` through a
   tested completion index.
6. **Compatibility table (S).** Generate it from the packs' app,
   `requires`, fixes ranges and "run on a real DAW: not yet". Link it from
   Help and the site.
7. **Pro Tools 2024.10 label fixes (S).** The Plug-in/Plugin rename and
   the input monitor title, as a `fixes.json`.
8. **Bigger Pro Tools library (L).** Memory locations 1–9, playlists,
   named track presets, clip gain.
9. **Universal build (S, needs a Mac)**, then the Apple silicon and Intel
   claim.
10. **More Stream Deck models (S, needs hardware)**, live DAW state on
    keys, surface designer, macro recorder.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- Point `sonicflow.nathanfennel.com` at a static host and publish
  `Site/dist`, including `/packs/index.json`.
- A public GitHub repository, then set `projectURL`.
- Choose a license, add `LICENSE` and set `license`. Only then does the
  site say "open source".
- An Apple Developer ID ($99 a year) to sign and notarize; then set
  `downloadURL` and `notarized: true`.
- Build and test on a real Mac first, including a universal build.
  Everything under `App/`, `*/Mac/` and `ScriptAPI/JSRunner.swift` has only
  been syntax-checked.
- Before publishing, re-check the SoundFlow comparison rows by eye. This
  round checked prices and offline mode against SoundFlow's pages. Which
  plan includes Stream Deck and your own scripts is still unconfirmed, and
  the table says to see their plans.

### Unverified
- `wait.noDialog` relies on Pro Tools marking its dialogs `AXModal`, the
  dialog subroles, or sheets.
- That Option-clicking a selected track name deselects all tracks.
- That Elgato's app bundle ID is `com.elgato.StreamDeck`, and that quitting
  it frees the devices without unplugging.
- **Identify** changes brightness quickly; untested on hardware.
- **Show log** brings SonicFlow forward, but if the main window was closed
  it may not reopen it.
- The `tccutil` fix and the stale-permission diagnosis are standard macOS
  behaviour, not tried with this app.
- As before: every Pro Tools, Logic and Live title and shortcut.

## Round 4 — Sunday 13 December 2026

Started at 13:56 UTC, from the 13:41 scheduled start; round 3 was still
finishing. No GitHub repository showed up in repo access, so everything is
committed locally.

### Done
- **Pro Tools track helpers (build list item 1):**
  - Targets gain `within`, which searches only inside a control whose label
    matches, such as `Lead Vox - * Track`. The search rule sits in a portable
    `TreeSearch` with tests; the Mac finder uses it.
  - `ui.click` can click with the pointer while holding keys (`modifiers`),
    at a point measured from the top-left corner (`offsetX`/`offsetY`).
    The research notes say Pro Tools ignores held keys on a plain press, and
    that pressing a track name opens Rename.
  - In SoundFlow scripts:
    - Track helpers: `visibleTrackNames`, `trackNames` (visible tracks only),
      `selectedTrackNames`, `selectedTrack`, `selectedTrackHeaders`,
      `selectedTrackCount`, `trackGetByName`, `trackSelectByName`,
      `trackSetMuteByName`, `trackSetSoloByName`.
    - On a track: `trackSelect`, `titleButton`, `muteButton`, `soloButton`,
      `isMuted`, `isSoloed`.
    - Names come from the Edit window's track headers. Selection comes from
      Track List rows titled "Selected. …".
    - `mouseClickElement` now passes `isShift`/`isCommand`/… and
      `relativePosition`.
  - **The comparison's most urgent finding is fixed.** A control's own
    collections now search inside it. Before, `track.buttons…Solo` could
    press Solo on the wrong track. Looking inside a control found without a
    title, or inside the second or later item of `allItems`, now stops with
    advice instead of searching the whole window, and the import flags those
    lines.
- **Pro Tools starter 1.2.0:**
  - Open insert 1 to 10 opens a plug-in on the selected track, with an
    Inserts deck. These are the pack's first script commands; the generator
    now writes `.js` commands.
- **Shortcut sets in packs (comparison item 3):**
  - `pack.json` gains `shortcuts`. Triggers > Shortcuts from packs turns a
    set on as ordinary triggers, skipping keys already used there, and off
    again.
  - The Pro Tools set maps 1 to 0 to Open insert 1 to 10 in the Edit
    window, like SoundFlow's defaults.
  - Lint checks that each shortcut parses and names a command in its pack.
    Lint also says "1 problem" now, not "1 problems".
- **Design iteration:**
  - Decks can follow the focused window, so Pro Tools' Edit and Mix windows
    can have different decks. Dialogs don't flip the deck, and the rule is
    tested (`Deck.forContext`).
  - Commands can now be dragged from a list onto deck keys. The migration
    guide already said you could; before this, a drop only swapped keys.
- **Marketing page:**
  - Dropped "Apple silicon and Intel": `scripts/build-app.sh` makes a
    single-architecture build.
  - Source row: "To be published at release; license not chosen yet".
  - The Stream Deck FAQ says it's untested on hardware and that there's no
    Pedal, Neo or Studio support.
  - Script claims say "built to run unchanged; not yet tried on a Mac", and
    the track-helper wording is updated.
  - SoundFlow's per-plan rows point at its plans instead of guessing.
  - The packs page says what will ship and lists every command in each
    pack.
  - The shortcuts doc gets a real description.
  - New site tests cover each of these.
- **Comparison (task 5):** a subagent compared the build with soundflow.org
  (home, pricing, docs, Stream Deck setup, system requirements, store,
  keyboard triggers, pinning). Its build list is folded in below.
- **Checks at the end of the round:**
  - `swift build` ok; `swift test` 148 tests, 0 failures. The test host's
    lock warnings are fixed, so test builds are warning-free.
  - 125 pack files lint clean, and `docs/actions.md` matches the catalog.
  - Node: the script prelude and SoundFlow compatibility tests pass. They
    include the track helpers, scoped lookups and the pack's own insert
    script.
  - The site, site layout (16 pages at 390px) and surface e2e tests pass.
    The e2e now expects the Inserts deck tab.
  - Every file under App, Actions/Mac, Triggers/Mac and ScriptAPI passes
    `swiftc -parse`.

### Next round: prioritized build list
1. **"Check my Pro Tools" setup step (M).** Replace the Finder test.
   Detect Pro Tools and its version, warn if its menus aren't English (as
   SoundFlow also requires), dry-run the pack and show what was and wasn't
   found, then run one harmless command.
2. **Plain-deck choice per app (S).** When an app has several decks with
   no window name, the one shown follows name order (Pro Tools: Delivery).
   Let one deck be marked as the app's default, and make Tracking the
   default in the Pro Tools pack.
3. **Stream Deck setup like SoundFlow's (S).** Offer to quit Elgato's app,
   with a note on login items. Name each device so you can tell them apart,
   and set brightness.
4. **Pro Tools 2024.10 label fixes (S).** The Plug-in/Plugin rename and the
   input monitor title. Inserts by plug-in name now have a way in through
   `within`.
5. **More Pro Tools helpers (M).** `trackDeselectAll`, `trackScrollToView`,
   `waitForNoModals` (27 forum topics), memory locations.
6. **Bigger Pro Tools library (L).** It's 57 commands against SoundFlow's
   1,700+. Next: memory locations 1–9, named track-creation presets, clip
   gain, AudioSuite, playlists.
7. **"Will my SoundFlow script run?" checker on the site (S/M).** Export
   the import report's rules as JSON at build time and check pasted scripts
   in the browser, with nothing uploaded.
8. **Universal build (S, needs a Mac).** Build for both architectures in
   `scripts/build-app.sh`, then put the Apple silicon and Intel claim back.
9. **More Stream Deck models (S, needs hardware).** Pedal, Mini mk2, Neo.
   Use USB IDs from a reliable source, not guesses.
10. **Live DAW state on keys (L)**, surface designer, macro recorder.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- Point `sonicflow.nathanfennel.com` at a static host and publish
  `Site/dist`, which includes `/packs/index.json` when CI builds it.
- A public GitHub repository; then set `projectURL`.
- Choose a license and add `LICENSE`; set `license`. Only then does the
  site say "open source".
- An Apple Developer ID ($99/year) to sign and notarize; then set
  `downloadURL` and `notarized: true`.
- Build and test on a real Mac first, including a universal build.
  Everything under `App/`, `*/Mac/` and `ScriptAPI/JSRunner.swift` has only
  been syntax-checked.
- Before publishing, re-check the SoundFlow comparison rows on soundflow.org
  by eye. Which plan includes Stream Deck and own scripts couldn't be
  confirmed from page text.

### Unverified
- All the new Pro Tools titles are untested in Pro Tools. They come from
  forum scripts (`docs/research/pro-tools-ax.md`):
  - track headers `<name> - <Type> Track `;
  - the Track List rows "Selected. …";
  - "Insert Assignment A"–"J";
  - "on state" for Mute and Solo.
- Whether a pointer click with held keys reaches Pro Tools as the research
  says.
- The one-second focused-window poll's cost on the main thread. It uses a
  0.25 s Accessibility timeout.
- As before: round 3's Bounce and New Tracks fields, the Ableton bundle ID,
  Logic's menu titles, and every Pro Tools shortcut.

## Round 3 — Sunday 13 December 2026

Started 11:41 UTC. A usage limit paused the round around 12:30 UTC; it resumed
after the limit reset. No GitHub repository showed up in repo access, so
everything is committed locally.

### Done
- **Pop-up submenu paths and `ui.list` (build list item 1, part):**
  - `ui.setValue` on a pop-up takes a list of names and walks submenus, so
    Pro Tools send, output and plug-in menus can be reached.
  - `ui.list` returns every matching control.
  - In SoundFlow scripts, `allItems` on controls and `popupMenuSelect` with
    a multi-level `menuPath` now work.
  - Label fixes apply to each name in a pop-up path, but never to typed text.
- **Community pack indexes (item 5):**
  - Library > New > Browse packs reads an `index.json` from any HTTPS
    address (or a local file), searches it, downloads a pack, checks its
    SHA-256 and opens the usual pack review. Get becomes Update for newer
    versions.
  - `sonicflow-cli pack-index` writes an index and the pack files;
    `packs` and `pack-get` search and install from the command line.
  - CI builds the index of the starter packs into the website at
    `/packs/index.json`, and the packs page links each download.
  - Fixed: adding a preference field no longer reset everyone's saved
    preferences (saved JSON is now merged over the defaults).
- **Evaluation and design iteration.** A reviewer subagent compared the build
  with the PRD, the Screens design and SoundFlow. Its top findings were fixed
  this round:
  - **The website's claims now match the build.**
    - Pre-release pages say "pre-release" and link progress rather than
      a build guide.
    - No "open source" claim appears until a repository and license exist;
      a test checks every page for it.
    - The comparison table gained Release and Pro Tools SDK rows, and
      corrected the SoundFlow offline, Stream Deck and library-size rows.
      Those rows were checked against soundflow.org by a fetch agent.
    - Pack counts come from the packs.
    - Doc summaries skip tables.
    - The privacy page mentions Browse packs.
  - **Dry runs are truthful.** A dry run doesn't click, so a dialog a step
    would open never opens. Waits after a previewed change are skipped and
    "not on screen" failures become **Not checked**, with the reason shown
    in the editor and the CLI. The library update check no longer reports 11
    Pro Tools commands as broken for this reason. Mac-only conditions that
    can't be checked on the machine are taken as true in a dry run.
  - **Pro Tools starter 1.1.0: commands do what their names say.**
    - Loop on and Click off read the menu tick first.
    - New vocal track names the track in the dialog.
    - Print stems bounces each stem bus and waits for each bounce.
    - Alt versions walks you through each version.
    - Route to bus and Add send use the bus submenu, and say they act on the
      first track shown.
    - Send to RX explains that the menu path depends on the RX version.
    - "Stop all" (it pressed Space) is now Play or stop, and "Color tracks"
      (it clicked a button that doesn't exist) is now Color palette.
  - **Setup screens.**
    - The DAW question comes before the design question.
    - No pack is preselected except studio utilities.
    - A DAW note covers English menus and untested commands.
    - The Batch bounce chip, which only installed the Pro Tools pack, became
      "Bring my SoundFlow scripts".
    - The name is optional.
    - A warning appears before continuing without Accessibility.
    - An Elgato-app hint appears when no Stream Deck is found.
    - Fixed: the AppleScript import picked during setup never opened.
  - **Migration guide** for SoundFlow users: Convert to Script, runCommand
    IDs (the import now flags them), templates to presets, and what doesn't
    come across.
- **Marketing page:**
  - The honesty pass above.
  - Five docs pages were 536–784px wide on a 390px phone; fixed.
  - Pack rows wrap.
  - A new Playwright layout test in CI checks that all 16 pages fit 390px.
- **Research:** a subagent collected how Pro Tools' Edit window looks to the
  Accessibility API from public SoundFlow forum scripts and docs. This covers
  track headers, the track list, the mute/solo/record buttons, inserts, the
  2024.10 renames ("Plug-in" became "Plugin") and the 2024.10 selection
  break. Notes are in `docs/research/pro-tools-ax.md`. Nothing in them is
  checked against a running Pro Tools yet.
- **Checks at the end of the round:**
  - `swift build` ok; `swift test` 141 tests, 0 failures.
  - 110 pack files lint clean.
  - Node: the script prelude and SoundFlow compatibility tests pass.
  - The site, site layout (16 pages at 390px) and surface e2e tests pass.
  - The CLI dry runs of Print stems and Loop on read as expected.
  - `pack-index`/`packs`/`pack-get` were run end to end.
  - Every changed App, ScriptAPI and Mac file passes `swiftc -parse`.

### Next round: prioritized build list
1. **Pro Tools track helpers (M).**
   - Use `docs/research/pro-tools-ax.md`.
   - Add a `within` target field (search inside the group whose title
     matches), so steps can act on a named track's header.
   - Add a mouse-click option for ui.click (Pro Tools ignores modifiers on
     AXPress, and AXPress on the name opens Rename).
   - Read track names and selection from the Track List rows.
   - Then back the SoundFlow calls `selectedTrackNames`, `trackNames`,
     `trackSelectByName` and `trackGetByName`.
   - Then make Route to bus and Add send act on the selected track rather
     than the first one shown.
2. **Pro Tools 2024.10 label fixes (S).** Add a fixes.json to the Pro Tools
   pack for the Plug-in/Plugin rename and the input monitor title, once a
   command uses them. Inserts need item 1.
3. **Notarized download (M, needs money and a Mac).** See going live.
4. **Live DAW state on keys (L).** Loop, click and record lit from the menu
   tick, polled while a deck is showing.
5. **Real app screenshots for the site and docs (S, needs a Mac).** Also
   add a known-issues page.
6. **Bigger Pro Tools library (L).** Memory locations, playlists,
   AudioSuite, and Bounce dialog presets.
7. **iZotope RX 11 pack (M).** Needs the RX 11 manual read first.
8. **Pro Tools PTSL design (L).** Back `sf.app.proTools`.
9. **Surface designer and macro recorder (L).** The recorder needs a Mac.

### What going live needs (nothing done: no domain, DNS, publishing, email or spending)
- Point `sonicflow.nathanfennel.com` at a static host and publish
  `Site/dist`. CI already builds the site and the pack index into it;
  publishing `Site/dist` as it is also serves `/packs/index.json`, the
  default address in Browse packs.
- A public GitHub repository; then set `projectURL` in `Site/site.json`.
  The site then switches to the "Build it for your Mac" stage.
- Choose the license and add `LICENSE`; set `license`. Only then does the
  site say "open source".
- An Apple Developer ID ($99/year) to sign and notarize; then set
  `downloadURL` and `notarized: true`. The site then shows Download for Mac.
- Build and test the Mac app on a real Mac first. Everything under `App/`,
  `*/Mac/` and `ScriptAPI/JSRunner.swift` has only been syntax-checked.
- Before publishing, re-check the SoundFlow comparison rows on
  soundflow.org by eye. Per-plan checkmarks (Stream Deck, own macros and
  scripts) couldn't be confirmed from page text.

### Unverified
- The new Pro Tools labels and dialog fields have not been tried in Pro Tools:
  - the Bounce Source pop-up and File Name field;
  - New Tracks' name as the second text field;
  - `bus` as a submenu name.
- Submenu walking, `ui.list` and Browse packs have only been syntax-checked
  for macOS.
- As before: the Ableton bundle ID, Logic's exact menu titles, and every
  Pro Tools shortcut.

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
V1 (a SoundFlow user can switch): all rows are built — UI automation, smart waits,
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
