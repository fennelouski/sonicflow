# Round 31: onboarding, the first ten minutes and daily use, compared with SoundFlow

Checked 16 December 2026 from public pages only. Nothing was installed or signed up for. forum.soundflow.org pages render client-side, so forum points come from search snippets and are marked **unconfirmed**. soundflow.org/docs/getting-started returns 404 and help.soundflow.org returned 502. SonicFlow is free for everyone, forever; SoundFlow's plans appear only as facts. This file doesn't repeat round 25 (`round25-site-onboarding-sdk.md`) or round 28 (`round28-forum-requests.md`).

## 1. Onboarding steps

| Step | SoundFlow | SonicFlow |
|---|---|---|
| Get the app | Installer from the account page, or installed with Pro Tools 2025.10+ ([install](https://soundflow.org/docs/getting-started/install-soundflow), [Pro Tools](https://soundflow.org/docs/getting-started/pro-tools)) | Build from source: Xcode 15.3+, Node 18+, `scripts/build-app.sh`. No signed download yet (`docs/building.md`; `Site/site.json` has an empty `downloadURL`) |
| Account | Sign in with Avid or SoundFlow, with a one-time email code the first time ([Pro Tools](https://soundflow.org/docs/getting-started/pro-tools)) | None. Optional name; joining a team is one click away (`App/Onboarding/Onboarding.swift`, `WelcomeStep`) |
| Pro Tools settings | English, Function and Details tool tips on, separate Spaces off, automatic date and time ([known issues](https://soundflow.org/docs/getting-started/install-soundflow/known-issues)) | English, tool tips, Inserts view shown, separate Spaces off (`docs/getting-started-pro-tools.md`). Check my DAW tests English menus and Spaces; it says tool tips "can't be checked" (`Engine/SetupCheck.swift`) |
| Permissions | Accessibility in the startup window; Local Network on Sequoia. A stuck check needs `tccutil reset` and a reinstall ([known issues](https://soundflow.org/docs/getting-started/install-soundflow/known-issues); forum -13898, **unconfirmed**) | Step 2: five rows with live status; only Accessibility needed now. No in-app fix when a rebuild makes the permission stale (`PermissionsStep`; `docs/known-issues.md`) |
| Safety | Not found | Stop and pause keys shown before anything runs (`StopKeysCard`) |
| Commands to start with | "Over 1,700" commands and Command Search in the Pro Tools side panel ([Pro Tools page](https://soundflow.org/integrations/pro-tools)) | Pick DAWs; that picks starter packs. Chips to import SoundFlow scripts or AppleScripts (`SetupStep`). Pro Tools starter: 130 commands, 14 decks, 3 phone surfaces (`Packs/pro-tools-starter/`) |
| Stream Deck | Menu bar > Set up Stream Deck > direct. It quits Elgato's app, stops it opening at boot (admin password), restarts, then names each device and sets brightness ([Stream Deck](https://soundflow.org/docs/how-to/stream-deck/setting-up)). Custom decks are for Pro subscribers ([Pro Tools page](https://soundflow.org/integrations/pro-tools)) | Devices found card in setup, with a button that quits Elgato's app or SoundFlow. Login Items removal is left to the user. Name, brightness and Identify on Devices (`SetupStep`; `docs/user-guide.md`) |
| Phone or tablet | Install the app from the App Store or Google Play, pick the Mac from a Bonjour list, tap a deck. No decks come by default ([mobile](https://soundflow.org/docs/decks/mobile-devices)) | Pair one inside setup: a QR code opens a browser page, with nothing to install. The browser warns about the Mac's own certificate the first time (`SetupStep`; `App/Studio/ConnectionsScreen.swift`) |
| Check it's ready | Not found | Check my DAW dry-runs every Pro Tools command, clicking nothing, and asks the SDK for the open session (`DAWCheckCard`) |
| First command | Tutorial: New > Macro in a package, Click Menu Item `Setup > Playback Engine...`, Keyboard Trigger with RECORD, Run Macro ([first macro](https://soundflow.org/docs/macros/create-your-first-macro)) | Tour runs Finder's "Open my home folder". Then **Make your own**: pick Pro Tools and Memory Locations, Color Palette or Playback Engine, Save and run, add a shortcut, put it on a deck (`TourStep`, `MakeFirstCommandCard`, `Engine/FirstCommand.swift`) |
| Learning | Learn panel tutorials inside Pro Tools (four named), Flows, a YouTube playlist ([Pro Tools page](https://soundflow.org/integrations/pro-tools), [docs](https://soundflow.org/docs)) | Get started checklist: six items, plus three for SoundFlow switchers. Editor Tour. One guide per DAW (`Engine/GetStarted.swift`, `docs/user-guide.md`) |
| AI help | Session Assistant in Pro Tools; after trial credits it needs an AI subscription ([Session Assistant](https://soundflow.org/docs/getting-started/session-assistant)) | MCP server for AI coding agents, free (`docs/ai-agents.md`) |

## 2. Gaps that matter most to a switching Pro Tools engineer

SonicFlow is already ahead on: no account, working offline, Stream Deck and phones in the one free version, no phone app to install, the Check my DAW dry run, and the safety keys shown up front.

1. **There's no app to download.** A Pro Tools engineer won't install Xcode and Node. This blocks the first ten minutes completely. It's already tracked under "What going live needs" in `WORKLOG.md`. It needs a Mac.
2. **Nothing has run against a real Pro Tools yet.** The guide says so. Daily use depends on robust UI clicks. Already tracked (Next round items 1 and 2). It needs a Mac.
3. **The first run proves Finder works, not Pro Tools.** The SDK needs no Accessibility and no window, so Pro Tools could answer before any permission is granted. Round 25 suggested this. `TourStep.firstCommand` is still `util-finder-test`.
4. **A source build breaks Accessibility on every rebuild.** System Settings shows it on while setup says "Needed". The fix exists only in `docs/known-issues.md`. Every early tester builds from source, so most will hit it.
5. **Track state on keys.** Engineers want a bank of track keys that each show mute, solo and arm. List keys light only the selected item today (round 28: forum -18147 and -18943).
6. **Breadth.** 130 Pro Tools commands against "over 1,700". Not a ten-minute problem, but felt within a week.
7. **Old shortcuts and decks don't come across.** They're re-learned by hand (`docs/migration.md`). Whether SoundFlow keeps triggers or decks in a local file SonicFlow could read is **unconfirmed**.
8. **The phone's certificate warning.** The pairing card says the browser will warn, and gives a fingerprint. It doesn't say which taps get past the warning on iPhone or Android.
9. **Stream Deck at login.** SoundFlow's wizard stops Elgato's app from reopening. SonicFlow quits it but leaves Login Items to the user.

## 3. Ranked build list

Linux checks below mean `swift test`, the Node tests, the surface e2e tests, pack lint and `swiftc -parse` on App files. A real Pro Tools run always needs the Mac agent.

1. **Pro Tools answers first (M).** In the tour, when Pro Tools is picked and its SDK answers, open with "Pro Tools answered: session *name*, *N* tracks". Make the first run **Solo track…** on a track picked from `GetTrackList`, then **Unsolo all**, and offer to put it on a key. Finder stays as the fallback. Put the choice logic in `Engine/FirstCommand.swift`, test it on Linux with a fake SDK client, and parse-check `Onboarding.swift`. Real run: needs Mac.
2. **"It's on but still Needed" fix in setup (S).** If Accessibility stays Needed for 10 seconds after Open System Settings, say why and offer **Reset and ask again**, which runs `tccutil reset Accessibility <bundle id>` and asks again. Put the timing rule and the command line in Engine with Linux tests. The button's real effect: needs Mac.
3. **Track bank with per-key state (M).** Add a deck filled from the session's tracks, eight at a time, with Next and Previous bank keys. Each key shows its own mute, solo and arm state from the SDK track list. Which `GetTrackList` fields carry that state is **unconfirmed**. Engine state, deck rendering, pack lint and surface e2e all run on Linux. Real run: needs Mac.
4. **Get past the phone warning (S).** Add two short lines to the pairing card, the setup PairingCard and the user guide: the taps for iPhone Safari and Android Chrome. The exact button names are **unconfirmed**; check them on real phones. Copy, docs and e2e text checks run on Linux.
5. **"Where did it go?" for Pro Tools switchers (S).** Add a table to `docs/migration.md` and the Pro Tools guide that maps SoundFlow's daily Pro Tools jobs to SonicFlow. Command Search becomes the palette. Bounce Factory becomes Print stems and Print mix (SDK). Learn panel becomes the Editor Tour and Get started. The Stream Deck Setup flow becomes Devices. Session Assistant becomes "not built in; AI agents via MCP". Docs only, on Linux.
6. **Stop Elgato's app reopening at login (S, needs Mac).** Add it to the quit button on Devices and in setup. How Elgato's app registers at login is **unconfirmed**, so check it on a Mac before building.

Not ranked, already tracked: a signed, notarized download (needs Mac) outranks everything above. Real Pro Tools runs and Stream Deck + XL are in `WORKLOG.md`'s Next round.
