# Round 25: site, switcher onboarding and the Pro Tools SDK, compared with SoundFlow

Checked 15 December 2026, public pages only. soundflow.org's `/learn` and `/stream-deck` return 404, so that content comes from its home page and docs. The design review isn't repeated.

## 1. Marketing site

| | SoundFlow | SonicFlow (built `Site/dist`) |
|---|---|---|
| Message | "Create more. Click less." with the title "Workflow platform for creatives: Automate Pro Tools, Logic and other Mac apps" [read: https://soundflow.org] | "Studio automation you own." with the title "SonicFlow: studio automation you own", which names no DAW, no Stream Deck and not "free" [read: Site/dist/index.html] |
| Proof | Ten studio and media logos, named testimonials, command counts [read: https://soundflow.org] | No users yet, and an FAQ says so. A dated **Checked on every build** line, e2e phone screenshots [read: Site/dist/index.html] |
| Media | Screenshots and a GIF, no video [read: https://soundflow.org/integrations/pro-tools] | Three phone screenshots and a drawn deck; nothing from the Mac app |
| Calls to action | "Get 30 days for free", "Download now", "Sign in" | "Build it for your Mac", "Check a SoundFlow script", "View on GitHub", the feed. The nav says "Get it", the hero "Version 0.1.0" |
| Pro Tools SDK | Not named on the home, Pro Tools or pricing pages; the pitch is "SoundFlow 6 in Pro Tools", co-installed with 2025.10 on its own extension layer [read: https://soundflow.org/integrations/pro-tools]. `sf.app.proTools` appears only in a scripting page [read: https://soundflow.org/docs/reference/architecture] | Only in the folded comparison and one switching line. The FAQ "Does it work with Pro Tools?" still says "through its menus, buttons and keys" [read: Site/dist/index.html] |
| SEO | Product-led title | Canonicals, sitemap (25 URLs), feed, free-app JSON-LD. One `social.png` for every page. The SDK page's title, "Pro Tools' scripting interface", misses "Pro Tools Scripting SDK" and "PTSL" [read: Site/dist/docs/pro-tools-sdk.html] |
| Trust | Trial terms, policies, company address | GPL-3.0, GitHub in the nav, no account or telemetry. Nothing says the build isn't signed or notarized yet [read: Site/dist/docs/building.html] |

**Add**
- **Pro Tools SDK, up front.** SoundFlow sells "inside Pro Tools". SonicFlow's honest counterpart is "talks to Pro Tools directly through Avid's SDK, with no clicks, whatever window is in front". Say it in the hero subline, `<title>` and meta, on the Pro Tools card (naming *Toggle solo by name* and *Unsolo all*), and in the Pro Tools FAQ, which is out of date. SoundFlow publishes no list of its `sf.app.proTools` methods. Users asked for one; staff point to code completion [read: https://forum.soundflow.org/-13285/js-bindings-for-pt-sdk-in-soundflow]. A generated **SDK command reference** (each command, the Pro Tools version that added it, and the SonicFlow step or script call for it) would be useful and would rank for those searches [inferred].
- **A status strip in place of "Version 0.1.0"**, which beside "Get it" suggests a download [inferred]: "Source on GitHub · GPL-3.0 · Signed, notarized build: in progress · tests and pack lint on every build".
- **"Watch releases on GitHub"** beside the feed, and a `<title>` naming Pro Tools, Stream Deck, free and open source.

**Cut**
- The Pro Tools card's single 116-command sentence. Group it by job, as the Logic and Live cards already are.
- "Runs inside Pro Tools: No" as a bare row. Pair it with the SDK row so it reads as a different approach, not a missing feature.

## 2. Onboarding and the first command for a SoundFlow switcher

**SoundFlow** [read: https://soundflow.org/docs/getting-started/pro-tools; https://soundflow.org/docs]:
- Co-installed with Pro Tools 2025.10: sign in with Avid or SoundFlow (browser, email code), then panels in Pro Tools' sidebar and a Learn panel of tutorials. No first command is named.
- No migration guide; a YouTube playlist.

**SonicFlow** [read: App/Onboarding/Onboarding.swift, docs/migration.md, docs/getting-started-pro-tools.md]:
- Four steps, no account; Check my DAW dry-runs the pack.
- The first command is **Open my home folder**, a Finder click. It proves Accessibility works but means nothing to a Pro Tools user.
- Check my DAW has an AbletonOSC row for Live but **no SDK row for Pro Tools**. The SoundFlow chip only opens the paste sheet later.
- `getting-started-pro-tools.md` never mentions the SDK; `migration.md` gives it one line.

**Gaps and fixes:**
1. **The SDK can be the first Pro Tools command.** It needs no Accessibility and no window [read: docs/pro-tools-sdk.md], so a Pro Tools first run can say "Pro Tools answered: session *Mix v12*, 48 tracks" before any permission is granted. Then offer *Toggle solo by name* with a track picked from `GetTrackList` instead of typed, and put it on a deck key [inferred].
2. **An SDK row in Check my DAW:** HostReadyCheck, GetPTSLVersion and GetSessionName, with the errors from `pro-tools-sdk.md`'s table.
3. **A switcher path.** SoundFlow Free users (the Pro Tools-bundled tier) have triggers on built-in commands, not scripts [read: https://soundflow.org/docs/getting-started/pro-tools]. "I'm coming from SoundFlow" should offer: paste scripts; learn your old keys on Triggers; hand over the Stream Deck. (Round 24 queued rewording this chip.)

## 3. Pro Tools SDK features

**What SoundFlow users call.** SoundFlow calls `sf.app.proTools` the first choice ("Use these when available"), runs it without the UI, and gives `renameTrack` as its example [read: https://soundflow.org/docs/reference/architecture]. Its staff say the functions "are entirely implemented by Avid" [read: https://forum.soundflow.org/-11868/access-to-session-information]. The calls that appear most in forum scripts:
- `exportClipsAsFiles`, `getSessionPath` and `selectAllClipsOnTrack` [read: https://forum.soundflow.org/-13797/exporting-clips-as-mp3-to-a-new-folder]
- `getTimelineSelection`, `setTimelineSelection`, `getSelectedClipInfo`, `getFileLocation`, `createMemoryLocation`, `memoryLocations.allItems`, `getSessionSampleRate`, `invalidate()` [read: https://forum.soundflow.org/-17280/pro-tools-import-bwf-cues]
- `getSessionBitDepth` [read: -11868]
- `setTrackMuteState`, `selectTracksByName`, `importAudio` and `createSessionFromTemplate` [read: search summaries of -16235, -17832, -6753, -15281]
- `ExportMix` was requested in January 2025 and logged as SF-1551 [read: -13285].

**SonicFlow today.** Four steps (`ptsl.selectTracks`, `ptsl.trackState`, `ptsl.tracks`, `ptsl.send`) and four starter commands (`pt-sdk-*`). Commands resolve by name only when they're in a 38-entry table in `Engine/PTSL.swift` [read]. Avid's SDK has about 160 commands (py-ptsl's stubs list `ExportClipsAsFiles`, `ExportMix`, `GetSessionPath`, `RenameTargetTrack` and more) [read: https://raw.githubusercontent.com/iluvcapra/py-ptsl/master/ptsl/PTSL_pb2.pyi].

**A finding: most of these common calls would fail.**
- `sonicflow-cli ptsl GetSessionPath` answers "has no command called GetSessionPath" [read: run locally].
- Yet `sonicflow-cli import-soundflow` on a script using `invalidate()`, `getSessionPath`, `selectAllClipsOnTrack`, `exportClipsAsFiles`, `memoryLocations.allItems` and `renameTrack` reports "Every call it uses is supported" [read: run locally]. The site's "scripts that call Avid's Pro Tools SDK run too" overclaims.
- `renameTrack`, `importAudio`, `memoryLocations` and `invalidate` are SoundFlow wrappers, not SDK names, so each needs a mapping or an honest "not yet" [inferred].

**Starter commands to ship next, by how often the forum asks for them:**
1. **Export selected clips to the session folder:** GetSessionPath, then ExportClipsAsFiles, with WAV or AIFF and the session's rate.
2. **Rename selected track** (RenameTargetTrack). It doesn't add an undo step [read: architecture page].
3. **Add a named marker at the selection** (CreateMemoryLocation), and **Go to marker by name** through GetMemoryLocations and SelectMemoryLocation, so the phone marker list fills without opening the Memory Locations window.
4. **Session info key** (GetSessionSampleRate, GetSessionBitDepth, GetSessionTimeCodeRate) for a key label or the clipboard.
5. **Loop playback toggle** (Get and SetPlaybackMode), whose key lights from the SDK rather than a menu read.
6. **Unmute all**, **Show all tracks**, **Input monitoring on selected** (SetTrackInputMonitorState).
7. **Print mix** through ExportMix, which SoundFlow users asked for [read: -13285]; its first Pro Tools version needs checking.

An early user builds Stream Deck macros on the SDK [read: user memory]; items 1 to 5 fit that use.

## Build list

Free for everyone. Nothing here is a paid tier.

1. **Name every SDK command, map SoundFlow's wrappers and make the import report honest (M, Linux).** Add Avid's full command table to `Engine/PTSL.swift`. Map `invalidate` (no-op), `renameTrack` and `importAudio` in `ScriptAPI/SoundFlowCompat.swift`. Flag unknown `sf.app.proTools.*` calls in `Engine/SoundFlowScript.swift`. Tests in `Tests/EngineTests/PTSLTests.swift`, `SoundFlowScriptTests.swift`.
2. **SDK starter commands, batch 1 (M; Mac to verify).** Ship the seven commands above. Files: `scripts/make-starter-packs.py`, `Packs/pro-tools-starter/` (commands, `pack.json` changes, a Stream Deck "SDK" deck).
3. **SDK row in Check my DAW and an SDK first command (S; Mac to try).** `App/Onboarding/Onboarding.swift` (`DAWCheckCard`, `TourStep`): session name and track count, then *Toggle solo by name* with a track picker, onto a key.
4. **The site leads with the SDK (S, Linux).** Update the hero subline, `<title>` and meta, the Pro Tools card and the FAQ in `Site/index.html`. Retitle `docs/pro-tools-sdk.md` "Pro Tools Scripting SDK (PTSL)". Generate a command reference with versions from `PTSL.commands` (`scripts/build-site.mjs`, `CLI/main.swift`).
5. **Status strip and honest calls to action (S, Linux).** "Signed, notarized build: in progress", source, license and checks in place of "Version 0.1.0". Add "Watch releases on GitHub". Group the Pro Tools card by job. Files: `Site/index.html`, `scripts/build-site.mjs`, `Site/site.json`, site tests.
6. **A switcher path in setup (S; Mac to try).** Replace the "Bring my SoundFlow scripts" chip with "Coming from SoundFlow": paste scripts, learn old keys, hand over the Stream Deck. Files: `App/Onboarding/Onboarding.swift`, `docs/migration.md` (a "From SoundFlow Free" section and an `sf.app.proTools` table).
7. **The Pro Tools guide covers the SDK (S, Linux).** Add a section and a first SDK command to `docs/getting-started-pro-tools.md`. Correct the "menus, buttons and keys only" lines there and in the site FAQ.
