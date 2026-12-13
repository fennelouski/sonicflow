# Round 5 audit: PRD/design gaps and SoundFlow first-week comparison

Sources: PRD doc (BXwoLTHu5vRMBEqxLm5hwy), Screens canvas (NNjoNh4Km8by46Vx2Wu9K8), the code as of commit 64867b5. Excluded as done or in progress: default deck per app, waitForNoModals/trackDeselectAll, the site "Will my script run?" page (uncommitted in scripts/build-site.mjs).

## Key gaps found

- **The UI inspector is dead code.** `InspectorWindow` (App/Library/CommandParts.swift:316) is never opened anywhere. It also follows the pointer every 0.25 s, so moving to its own "Copy as step" button would capture that button. The PRD's V1 elements are missing: crosshair, element tree, copy as script. Troubleshooting's "Open in inspector" only opens the command in Library, and doesn't select the failed step.
- **Failures are invisible while the DAW is in front.** The running indicator closes as soon as a run ends, failed or not (App/SonicFlowApp.swift:105). The failure toast only shows inside the main window (AppModel.swift:287). The runner sets `command.<id>.lastStatus`, but nothing reads it, so a Stream Deck key never shows a failure. Only the phone flashes red.
- **The script editor (PRD V1) is a plain TextEditor with a Check button.** It has no autocomplete, no syntax highlighting, no console, and no run or stop in the editor.
- **Stream Deck devices have no saved settings.** Each device's deck choice (`deckOnStreamDeck`) is kept in memory only. Brightness is an `@State` that resets and applies to every device at once. Devices can't be named. Yet the PRD says which device shows a deck is a per-Mac choice.
- **The guided tour runs the Finder test.** It doesn't build and run a macro, as the PRD's first-run list asks.
- **There is no compatibility table.** The PRD's testing section asks for one, and the Help design and HelpScreen copy refer to it, but nothing exists.
- **The editor can't open in tabs or separate windows** (PRD layout rule). The app has a single `Window("main")`. This is lower priority.

## SoundFlow first-week comparison

- **Onboarding.** In Pro Tools 2025.10+, SoundFlow lives in a panel and gives Free users 1,700+ commands and their own keyboard, MIDI and OSC triggers (https://soundflow.org/docs/getting-started/pro-tools). Its known-issues page requires an English Pro Tools, Tool Tips on (Function and Details), "Displays have separate Spaces" turned off, Local Network access on Sequoia, and a `tccutil reset` after macOS updates (https://soundflow.org/docs/getting-started/install-soundflow/known-issues). SonicFlow has no Pro Tools check, no known-issues doc, and no advice for an ad-hoc-signed build. On such a build, a stale Accessibility grant is likely after each rebuild (inferred, untested).
- **Finding commands.** SoundFlow has "Add to Deck": select a command, pick a deck, and it goes on the first free button (https://soundflow.org/docs/decks/add-to-deck). SonicFlow only offers drag-to-key on the Decks screen, and the palette doesn't show a command's shortcut.
- **Stream Deck.** SoundFlow's setup wizard quits Elgato's app, removes it from login items, names each device and sets brightness (https://soundflow.org/docs/how-to/stream-deck/setting-up). SonicFlow only shows a hint.
- **Error recovery.** SoundFlow's "Need help" button (F1) opens a forum thread with the script attached, and it runs a weekly Zoom hangout (https://soundflow.org/docs/help). SonicFlow's diagnostic report leaves out the command and its step log, and there is no channel to post it to.
- **Website.** SoundFlow publishes macOS and DAW version requirements (https://soundflow.org/docs/getting-started/install-soundflow/system-requirements), a getting-started page per DAW, and tutorial videos. SonicFlow's site has none of these, and "Follow progress" only links the changelog.
- **Unconfirmed:** whether SonicFlow needs Pro Tools Tool Tips on, or Spaces turned off. That needs a Mac.

## Build list

1. **Getting started, known issues and requirements docs (S).** Write a Pro Tools first-week guide covering:
   - English menus, and Tool Tips and Spaces (both marked unverified);
   - Gatekeeper on first launch;
   - a stale Accessibility grant: remove the app and add it back, or `tccutil reset Accessibility <bundle id>`;
   - Input Monitoring, and Local Network on Sequoia;
   - quitting Elgato's app;
   - macOS and DAW versions.

   Link the guide from Help and from the health-check "Fix" rows. Files: docs/getting-started.md, docs/known-issues.md, scripts/build-site.mjs (docs list), Tests/Site, App/AppScreens/HelpScreen.swift.
2. **Show failures where the user is looking (M).**
   - On failure, keep the running indicator open for about 8 s with the headline and "Show in run log", "Step through" and "Run again".
   - Give Stream Deck keys a failed look from `lastStatus`, through a built-in default state rule in Engine.
   - Files: App/SonicFlowApp.swift, App/Compact/CompactViews.swift, Engine/Models.swift (deck look), App/AppModel.swift, Tests/EngineTests.
3. **"Check my Pro Tools" step plus a real tour (M).** This carries over from round 4.
   - Detect Pro Tools and its version.
   - Use the menu-bar titles (Track, Clip, Event) as a test for English.
   - Dry-run the pack and summarize what was found, not found, and not checked.
   - Then build a two-step macro and run it.
   - Put the summary logic in a portable `SetupCheck` with tests. Files: Engine/SetupCheck.swift (new), App/Onboarding/Onboarding.swift.
4. **Wire up the UI inspector (M).**
   - Open it from Library, the menu bar and the palette.
   - Freeze on a hotkey and ignore SonicFlow's own windows.
   - Show the ancestor tree.
   - "Copy as step": infer `within` from a track header.
   - "Copy as script": add a portable snippet generator with tests.
   - Make "Open in inspector" in Troubleshooting select the failed step.
   - Files: App/Library/CommandParts.swift, App/SonicFlowApp.swift, App/AppScreens/TroubleshootingScreen.swift, Engine (new ScriptSnippet.swift).
5. **Stream Deck setup like SoundFlow's (S/M).**
   - Save each device's name, brightness and pinned deck by serial number in prefs (with a merge test), and apply them when the device connects.
   - Add a "Quit Elgato Stream Deck" button and a note on login items.
   - Files: Engine/Models.swift, App/AppModel.swift, App/Studio/ConnectionsScreen.swift, App/AppScreens/SettingsScreen.swift, App/Onboarding/Onboarding.swift.
6. **Add to deck and shortcuts from the library (S).**
   - Add `Deck.firstFreePosition` and `Library.triggers(for:)` in Engine, with tests.
   - Add "Add to deck…" and "Add shortcut…" (Learn) to the command detail.
   - Show each command's shortcut in palette rows.
   - Files: Engine/Models.swift, Engine/Library.swift, App/Library/LibraryScreen.swift, App/Compact/CompactViews.swift.
7. **"Get help with this run" (S).**
   - Add a portable `RunReport.markdown` that includes the steps, timings, failure, label fixes and versions, with the command source opt-in.
   - Add a Copy button for each failed run, plus a CLI `report`.
   - Prefill "Report a bug" once `projectURL` is set.
   - Files: Engine/Runner.swift (or a new RunReport.swift), App/AppScreens/TroubleshootingScreen.swift, App/AppScreens/HelpScreen.swift, CLI.
8. **Compatibility table (S).** Generate it from packs (app, `requires`, fixes.json ranges, and "run on a real DAW: not yet"), publish it under docs, and link it from Help. Files: scripts/build-site.mjs, docs/compatibility.md, App/AppScreens/HelpScreen.swift.
9. **Script editor V1 (M).**
   - Add a console with the last run's log lines and Run/Stop buttons.
   - Add autocomplete from ScriptAPI/types/automation.d.ts, through a portable completion index with tests.
   - Highlighting can come later.
   - Files: App/Library/CommandParts.swift, Engine/ScriptCompletions.swift (new).
10. **Pro Tools library growth (L).** Add memory locations 1–9 and playlists, and the 2024.10 Plug-in to Plugin fixes.json. These carry over.

## Site wording fixes

1. **Comparison, Internet row.**
   - Current: "Online to sign in; offline mode is read-only, a backup they don't recommend for daily use"
   - Proposed: "Must be online when opened; offline mode is read-only. Their Facility edition runs without internet."
   - Source: https://soundflow.org/docs/getting-started/install-soundflow/system-requirements
2. **Comparison, Price row.**
   - Current: "Free plan; Pro from $12 a month"
   - Proposed: "Free plan (in Pro Tools 2025.10+: 1,700+ commands with your own keyboard, MIDI and OSC triggers); paid plans $10–$20 a month; 30-day Pro trial"
   - Sources: https://soundflow.org/docs/getting-started/pro-tools and https://soundflow.org/pricing/personal
3. **Hero and closing button.**
   - Current: "Follow progress", which only links changelog.html.
   - Proposed: "Read the changelog", or add a changelog feed and say "Follow progress (RSS)".
4. **Switching section.**
   - Current: "most Pro Tools track helpers are covered too"
   - Proposed: "the common Pro Tools track helpers (track names, selection, mute and solo) are covered too"
5. **Know why it failed.**
   - Current: "with a plain message and a screenshot when something breaks"
   - Proposed: "with a plain message, and a screenshot if you allow Screen Recording"
