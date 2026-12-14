# Round 13 research: plug-in loader, per-DAW getting started, Live over AbletonOSC

Research done on 14 December 2026 from primary sources: Ableton's Live 12 manual and release notes, Apple's Logic Pro User Guide and release notes, AbletonOSC's README and source, SoundFlow's store pages, and SoundFlow forum threads. The forum threads were read in full this time: `curl` returns the posts in the page HTML, even though browsers show "No internet connection".

Nothing was installed, signed up for or downloaded except text pages and AbletonOSC's source files, which were read and not run. Nothing in `/home/user/sonicflow` was changed. SonicFlow is free for everyone, forever, so nothing here proposes tiers, plans or paid features.

**Before you build:** the tree already has `Engine/CommandTemplates.swift`, `Engine/VariableScope.swift`, `Tests/EngineTests/ActionExamplesTests.swift` and new Logic and Live notes in `Engine/SetupCheck.swift`. So round 12's list items 1, 2, 4 and 6 are at least partly built. Check `WORKLOG.md` before starting the list in section 3.

Labels used below:
- **[read]**: I read it directly at the cited URL.
- **[forum]**: read directly in a SoundFlow forum thread. That is first-hand user or staff testimony, not vendor documentation.
- **[inferred]**: reasoned from sources but not stated in them.
- **[unverified]**: not read anywhere. It needs a Mac.

---

## 1. Answers, with sources

### 1.1 Pro Tools (2023–2025): insert menu search, menu levels, how SoundFlow loads plug-ins

**Is there a search field in the insert menu?** Yes, and it has been there since Pro Tools 2018.7.
- Click an insert slot and start typing: "a search field will automatically populate with up to 20 results from plug-ins or Track Presets". [read] https://www.soundonsound.com/techniques/recent-updates-pro-tools (SOS, Nov 2018)
- Search also works in the Sends, Inputs and Outputs menus. [read] https://www.production-expert.com/home-page/2018/7/28/avid-release-pro-tools-20187
- "just click on a plug-in slot and start typing!" [read] https://www.soundonsound.com/techniques/pro-tools-multi-select-menus (June 2019)
- No source says whether this changed in 2023–2025. Avid's own user guide pages return 403 to scripts. [unverified]

**Legacy menus when an app controls Pro Tools.** SoundFlow staff wrote this up. [forum] https://forum.soundflow.org/-3798/pro-tools-menus-issue-workarounds
- Pro Tools "detects when any third-party app tries to control it… SoundFlow or an Apple Script… it will change to the bright menus until Pro Tools is restarted".
- In those bright legacy menus you can't type to search straight away. A **"search..."** menu item at the top of the popup turns search back on.
- The post is headed "From Pro Tools 2022.5 and SoundFlow 5.1.5, this menu issue has now been fixed".
- A 2021 script chooses that item directly: `insertButtons[i].popupMenuSelect({ menuPath: ['search...'] })`. [forum] https://forum.soundflow.org/-5363/insert-plugin-to-next-free-insert-different-approach
- A related tip: in legacy menus, pressing Tab while the menu is open (with a script bound to Tab) clicks "search...". With a track selected and no menu open, Tab is Tab to Transient. [forum] https://forum.soundflow.org/-7111
- **For SonicFlow:** SonicFlow drives Pro Tools through Accessibility, so on some Pro Tools versions the insert menus may be the legacy kind, with a "search..." item. Treat both menu kinds as possible. [inferred]

**Menu levels.** These were read from working scripts posted by SoundFlow staff and users:

| Track | First level | Example path | Source |
|---|---|---|---|
| Mono | `plug-in` | `["plug-in", "EQ", "Scheps Omni Channel (mono)"]` | [forum] https://forum.soundflow.org/-1674 (Andrew Scheps and Christian Scheuer, 2020) |
| Mono | `plug-in` | `["plug-in", "EQ", "EQ3 1-Band (mono)"]` | [forum] https://forum.soundflow.org/-8832 (Kitch, SoundFlow team, 2022) |
| Stereo, multichannel | `multichannel plug-in` | `["multichannel plug-in", "EQ", "Scheps Omni Channel (stereo)"]` | [forum] -1674 |
| Stereo, multi-mono | `multi-mono plug-in` | `["multi-mono plug-in", "EQ", "EQ3 7-Band (mono)"]` | [forum] https://forum.soundflow.org/-11663 (2024) |
| Any | `no insert` | `["no insert"]` clears the slot | [forum] -11663 |
| HDX | possibly `multichannel Native plug-in` / `… DSP …` | — | search-result summary only, [unverified] |

- Kitch's code also tests `menuPath[0] === "plugin"` (no hyphen). SoundFlow may match loosely. SonicFlow's `AXFinder.labelMatches` (`Actions/Mac/AX.swift:148`) is exact apart from case and "…".
  - **Likely bug:** `Packs/pro-tools-starter/commands/pt-insert-eq3.js` (and probably `pt-insert-dyn3.js`) uses `["plugin", "EQ", …]`, which won't match a menu titled `plug-in`. [inferred]
- The middle level depends on **Settings > Display > Organize Plug-In Menus By**. The options are Flat List, Category, Manufacturer, and Category and Manufacturer. That list comes from a search-engine summary of SOS and ProRec pages, so it is [unverified] in Pro Tools itself.
  - Teezio's Plugin Loader requires "Organize Plugin Menus By" set to **Category & Manufacturer**. [read] https://soundflow.org/store/pkg/teezios-plugin-loader
  - With Flat List, the path is two levels: `[width level, plug-in name]`. [inferred]
- Plug-in names carry their width, such as "(mono)", "(stereo)" and "(mono/stereo)". The mono/stereo kind turns a mono track stereo. [read] https://online.berklee.edu/help/en_US/pro-tools/1982107-how-to-instantiate-a-plugin-in-pro-tools
- Choosing a plug-in for a used slot asks **"Do you really want to change the existing insert?"** with a **Change** button. [forum] -11663
- Finding a free slot: the inserts are A–J (0–9 in `insertButtons`). A free slot's value reads `"unassigned"`. [forum] -1674

**Speed.** Reading the whole insert menu is slow on big systems.
- Scheps: fetching all items "takes more than double the time" with thousands of plug-ins. [forum] -1674
- A Teezio's user: 5–10 s per load. Kitch: "the inserts menu needs to be read every time", and a cache is an idea not yet done. [forum] https://forum.soundflow.org/-8185
- SoundFlow's recommended fast path is to try a short list of exact paths in order (`menuClickPopupMenu` with `onError: 'Continue'`) and only then fall back. [forum] -1674

**How SoundFlow's loaders work**
- **Insert Plugin On Next Free Slot (Intelligent)**, by Chris Shaw. [read] https://soundflow.org/store/insert-plugin-on-next-free-slot-intelligent
  - You type the name without its width ("Channel Strip", not "Channel Strip (mono)").
  - It falls back to multi-mono if there's no multichannel version.
  - It skips tracks with no free slot, and won't do plug-ins that change width.
  - v1.6.0 adds "a searchable menu".
  - In May 2025 Chris Shaw said it is old and pointed users to Teezio's. [forum] https://forum.soundflow.org/-15057
- **Teezio's Plugin Loader**, by Kitch. [read] https://soundflow.org/store/pkg/teezios-plugin-loader
  - Preset fields: Plugin Name and Plugin Category ("exactly as it appears in the Pro Tools insert menu"), Preset Name, Plugin Type (multi-mono), Plugin Width (including mono to stereo), HDX Mode (Native or DSP).
  - Plugin Slot: a fixed slot 1–10, the first free slot, or the slot after the last used one.
  - "SFX functionality requires SoundFlow 6.0+ with Pro Tools 2025.10+", and then it selects plug-ins "without opening Pro Tools insert popup menus".
- **SoundFlow's built-in "Select Plugin for Insert"** reads the menu, shows its own searchable list (several words, such as vendor plus name), and Return inserts. Its default shortcut is Ctrl+Shift+F1. [forum] -3798
- **SFX** is "a cross-platform C++ SDK… built directly into Pro Tools". "With the release of Pro Tools 2025.10, SoundFlow is now co-installed with every version of Pro Tools." It can select pop-up menu items without opening them and trigger DAW commands directly. [read] https://soundflow.org/developers/sfx
  - It is closed to SonicFlow: developer access is by application. Useful only as a comparison fact.
- **PTSL**, Avid's Pro Tools Scripting SDK, has **no plug-in insert command**. The 159 `CId_` command IDs in py-ptsl's stubs include `SetTrackMuteState`, `SetTrackSoloState`, `SetTrackRecordEnableState`, `TogglePlayState`, `GetTransportState` and `SubscribeToEvents`, but nothing for inserts. [read] https://raw.githubusercontent.com/iluvcapra/py-ptsl/master/ptsl/PTSL_pb2.pyi
  - PTSL versions run through 2025.10. [read] https://py-ptsl.readthedocs.io/en/latest/ptsl_versions.html
  - So the insert menu is the only route for SonicFlow.

### 1.2 Logic Pro 11/12 (and 13): inserting a plug-in, searchable menu, Complete Features

**A current Logic version note:** Apple's guide now lists **Logic Pro for Mac 13.0**, plus 12.0, 12.2 and 12.3. [read] https://support.apple.com/guide/logicpro/whats-new-in-logic-pro-13-lgcp4a62a494/mac
- 13.0 brings a Liquid Glass redesign, a unified Browser and a streamlined inspector. These may move controls SonicFlow's Logic commands look for. [inferred]

**Inserting a plug-in.** Apple: https://support.apple.com/guide/logicpro/add-remove-move-and-copy-plug-ins-lgcp7989b5cd/mac [read]
- Click an Audio Effect, Instrument or MIDI Effect slot, then choose from the pop-up menu. Option-click also works. There is a Legacy folder.
- "The last visible empty Audio Effect slot… is shown at half its height."
- To replace, use the arrows that appear on hover. To remove, choose **No Plug-in**, or Command-click the slot (new in 11.1).
- Choosing a plug-in name without opening its format submenu uses the first format. Format choices: Mono, Stereo, Mono->Stereo, Dual Mono / Multi Mono, surround. [read] https://support.apple.com/guide/logicpro/plug-in-formats-overview-lgcpf6d40f1d/mac
- Mixer pointer shortcuts [read] https://support.apple.com/guide/logicpro/lgcpce71eefd/mac:
  - click the empty EQ display to add Channel EQ; Option-click puts it in the top slot; Shift-click adds Linear Phase EQ;
  - click the empty gain reduction meter to add Compressor;
  - Option-click the audio effect menu to open it with the Legacy submenu.

**A searchable plug-in menu, and a key command (Logic 11.1 and later).** Apple: https://support.apple.com/guide/logicpro/search-for-plug-ins-in-the-mixer-lgcp5a8ef872/mac [read]
- "click an empty plug-in slot on a channel strip, then click the search field at the top of the plug-in menu. Enter the plug-in name… select the plug-in in the results list."
- **"choose 'Search and Add Plug-in' from the Mix menu in the control bar (or press Control-Command-P). Enter the plug-in name… select the plug-in in the results list"**. This adds it to "the first free Audio Effect slot on the focused channel strip in the Mixer".
- On a software instrument channel strip with no instrument loaded, the results show instruments, and the choice goes into the Instrument slot.
- Versions:
  - 11.1 release notes: "Plug-ins can now be searched for and added with a Key Command." [read] https://support.apple.com/en-us/126835
  - What's new in 11.1 lists "Search for plug-ins in the Mixer". [read] https://support.apple.com/guide/logicpro/whats-new-in-logic-pro-111-lgcpeef65e53/11.2/mac/14.4
  - The same page exists, with Control-Command-P, in the 11.1, 11.2 and 12.0 guides. The 11.0 and 10.8 URLs return no body. So assume **11.1 or later**. [read, versioned URLs]
  - 11.2 made search tolerate missing dashes ("search string omits special characters"). [read] release notes above
- SoundFlow's Logic package has Plugin, Instrument, MIDI FX and Send loaders and needs Logic 10.8 or later. On 10.7.9 it fails with "Failed waiting for the popup menu". It is slow with many plug-ins, and a user found "the Search menu item" faster. [forum] https://forum.soundflow.org/-5163, https://forum.soundflow.org/-15114, https://forum.soundflow.org/-8185

**Enable Complete Features (Logic 11.x)**
- Logic Pro > Settings > Advanced > **Enable Complete Features**.
- With it off, Logic is in Simplified mode, and "The Simplified Mode button appears in the upper-right edge of the control bar". Clicking that button opens Settings > Advanced.
- "Complete mode is active by default if older versions of Logic Pro have previously been installed on your Mac."
- Source: [read] https://support.apple.com/guide/logicpro/use-the-complete-set-of-logic-pro-features-lgcp5cbf192f/11.2/mac/14.4 and https://support.apple.com/guide/logicpro/advanced-settings-lgcpb6dcc6fa/11.2/mac/14.4

What Simplified mode hides, from that page:
- **Customize key commands in the Key Commands window.**
- Event, Marker, Tempo and Signature Lists; Step Editor; screensets; extra track header controls (On/Off, Hide, numbers).
- Multiple projects, alternatives and backups.
- **Quick Punch-In, Autopunch**, advanced recording commands, **automatic coloring of takes**, **Quick Swipe Comping**, step input.
- Hide tracks; Snap menu; drag modes; folders; track and region inspector extras.
- Audio File Editor, Project Audio Browser, crossfades.
- MIDI Transform, Step Editor, drum replacement, Varispeed, second and third Tool menus, Undo History.
- Mixer filtering, Sends on Faders, **track stacks**, groups, plug-in latency compensation, the Compare/Copy/Paste/Link/Side Chain controls in plug-in windows, the Plug-in Manager.
- Smart Control editing, Score Editor extras, surround, the Environment, control surfaces.

**Logic 12 removed it.** "Advanced features: In Logic Pro 12, the complete set of features are now always available. The Advanced pane is no longer available in Logic Pro Settings." [read] https://support.apple.com/guide/logicpro/whats-new-in-logic-pro-12-lgcp022a8b80/mac
- 11.1 and 11.2 still have the checkbox (the 11.2 guide pages above).

**Key Commands.**
- Open the window with Logic Pro > Key Commands > **Edit Assignments** (Option-K), or hold Control while choosing a menu command. [read] https://support.apple.com/guide/logicpro/key-commands-overview-lgcp32e85cd9/mac
- **Where saved key command sets go:** "The default location is ~/Music/Audio Music Apps/Key Commands/". [read] https://support.apple.com/guide/logicpro/browse-import-and-save-key-commands-lgcp68d9ced1/mac
  - That settles the old Unverified item, except for the file extension, which isn't stated.
  - SonicFlow's note in `Engine/SetupCheck.swift:25` and `docs/known-issues.md:61` says "Key Commands > Edit". It should say "Key Commands > Edit Assignments".

### 1.3 Ableton Live 12

**Browser search and loading from the keyboard**
- "press CtrlF (Win) / CmdF (Mac) to automatically switch to the All label", with the cursor in the search field.
- "Down arrow key to jump to the search results", and up and down arrows scroll the results.
- Esc clears the search.
- Source (§4.2): [read] https://www.ableton.com/en/live-manual/12/working-with-the-browser/
- The shortcuts table (§42.22) [read] https://www.ableton.com/en/live-manual/12/live-keyboard-shortcuts/:
  - Search in Browser: **Cmd F**
  - Jump to Search Results: **down arrow key or Enter**
  - Load Selected Item from Browser: **Enter**
  - Preview: Shift Enter or right arrow
  - Hide/Show Browser: **Cmd Option B** or Cmd Option 5
  - Move Focus to the Browser: **Option 5**
  - Hot-Swap Selected Device: **Q**
  - Similarity search: Cmd Shift F
- Where a device lands (§4.10): in Session View, "pressing Enter on a device in the browser will load it into the currently selected track". In Arrangement View, Enter "will load the item onto whatever track is currently selected".
- Cmd F reaches the search bar "from anywhere in Live". [read] https://www.ableton.com/en/live-manual/12/accessibility-and-keyboard-navigation/
- Whether Cmd F also *shows* a hidden browser isn't stated. [unverified]

**Use Tab to Move Focus**
- It sits in the **Navigate** menu and in Settings > **Display & Input**. When it's off, Tab switches Session and Arrangement "as in previous versions of Live". [read] Live 12 release notes (12.0) https://www.ableton.com/en/release-notes/live-12/ and the a11y chapter above
- Ableton spells it two ways:
  - "Use Tab to Move Focus": shortcuts page and 12.0 release notes;
  - "Use Tab Key to Move Focus": a11y chapter and another line of the 12.0 notes, "the Navigate menu's Use Tab Key to Move Focus command".
  - The exact menu title is [unverified]. Match `Use Tab*to Move Focus`.
- **Default:** no Ableton text states it. The 12.0 notes present it as a new option and describe "off" as the old behaviour, so it is very likely **off by default**. [inferred]
- Ableton's own troubleshooting page lists turning it off as a fix (search-result summary of https://help.ableton.com/hc/en-us/articles/360000093570). help.ableton.com returns 403 to scripts.

**Other Live 12 keyboard facts worth acting on.** All [read] in the 12.0 release notes.
- "Shortcuts that contain a single letter key, such as [S] to solo a track, can now be used even when the Computer MIDI Keyboard is enabled by adding [Shift], e.g., [Shift][S]."
- **Momentary latching:** holding A, B, S, Z, F1–F8 or Tab for about 500 ms acts as a momentary toggle. You can turn it off with the Options.txt entry `-DisableHotKeyLatching`. SonicFlow's key presses must stay short.
- Live 12.1 embeds Python 3.11.6, which matters for remote scripts. [read] same page

**Views and menu titles (for a first command)**
- **Live 12.4 (5 May 2026) replaced the Help View with the Learn View.** The Learn View opens by default, is reopened "via the Help menu" or Cmd Option 7, and "Pack Overview… you can open from the Help menu". [read] 12.4 release notes and the first-steps chapter https://www.ableton.com/en/live-manual/12/first-steps/
  - Older 12.x Help menus differ. In 12.0 the focus key was "[ALT][7] - focus Help View".
- View menu items named in the manual (§3, §17, §20, §30 text) [read]:
  - "the **Mixer** command in the View menu or the shortcut Ctrl Alt M (Win) / Cmd Option M (Mac)";
  - "the **Full-Height Browser** option from the View menu";
  - the "Mixer Controls" and "Arrangement Track Controls" submenus;
  - "Zoom to Arrangement Time Selection".
- Info View: Shift ? toggles it. [read] shortcuts page
- Harmless first-command candidates: **Help > Pack Overview** (12.4+) and **View > Mixer** (shows or hides a view). Both titles come from manual prose, not a menu screenshot. [unverified]
- Live 12.4.17 is the current version. [read] release notes; Homebrew cask (below)

**Settings pages (12.4+):** Display & Input, Theme & Colors, Audio, **Link**, **Tempo & MIDI**, File & Folder, Library, Plug-Ins, Record Warp & Launch, Licenses & Updates. [read] first-steps chapter TOC
- 12.4 added "A dedicated Link page". So the Control Surface chooser is under **Tempo & MIDI** from 12.4, and under **Link, Tempo & MIDI** before that. [inferred from 12.4 notes plus TOC]
- The MIDI remote chapter still says "Link, Tempo & MIDI". [read]

**Bundle ID: `com.ableton.live`.** Homebrew's casks for Live 12.4.17 Suite, Standard and Intro all use `uninstall quit: "com.ableton.live"` and zap `~/Library/Preferences/com.ableton.live.plist*`. [read] https://raw.githubusercontent.com/Homebrew/homebrew-cask/master/Casks/a/ableton-live-suite.rb (also `-standard.rb`, `-intro.rb`)
- This is strong secondary evidence. The app's Info.plist itself was not read.

**Remote MIDI input:** "The MIDI Ports table lists all available MIDI input and output ports. To use an input port for remote control of Live, make sure the corresponding switch in its Remote column is" on. [read] https://www.ableton.com/en/live-manual/12/midi-and-key-remote-control/
- So SonicFlow's virtual CoreMIDI source should be listed there and can drive MIDI Map once Remote is on. [inferred, not tested]

### 1.4 AbletonOSC (github.com/ideoforms/AbletonOSC)

All [read] from https://raw.githubusercontent.com/ideoforms/AbletonOSC/master/README.md and the source files `abletonosc/{song,track,handler,osc_server,constants,scene,clip_slot,view}.py` and `manager.py`.

**Basics**
- MIT licence ("Copyright (c) Daniel John Jones and contributors"). Marked beta. "Requires Ableton Live 11 or above."
- **Ports:** it listens on UDP **11000** and replies on **11001** (`constants.py`).
- **Where replies go:**
  - query replies go to the *sender's IP* at port 11001;
  - listener (`start_listen`) updates go to the last sender's IP at 11001 (`osc_server.py`: `self._remote_addr = (remote_addr[0], OSC_RESPONSE_PORT)`);
  - the default before any message is `127.0.0.1:11001`;
  - the reply port is fixed. The client can't choose it.
- **It binds 0.0.0.0**, so any machine on the LAN can send it commands, including `delete_track`. Say so in the setup doc.
- **Install (Live 12):**
  1. Download the zip from https://github.com/ideoforms/AbletonOSC/archive/refs/heads/master.zip.
  2. Unzip and rename `AbletonOSC-master` to `AbletonOSC`.
  3. Copy it to `~/Music/Ableton/User Library/Remote Scripts/`.
  4. Restart Live.
  5. In Settings (README: "Preferences > Link / Tempo / MIDI"; Live 12.4+: **Tempo & MIDI**), set a **Control Surface** slot to **AbletonOSC**.
  6. Live shows "AbletonOSC: Listening for OSC on port 11000".
  - Logs go to a `logs` subfolder.
- **Checking the link:** send `/live/test`. Live shows "Received OSC OK" and AbletonOSC replies `/live/test 'ok'`. When the script starts, it sends `/live/startup`. Errors come as `/live/error <msg>`.

**Value types**
- Python `True`/`False` go out as OSC **T/F type tags**, with no payload. `OSCMessage.decode` already handles T/F (`Engine/OSC.swift`).
- Volume and pan are floats. Indices are ints.

**Indexing**
- **Indices are zero-based**: "first track = 0", and the same for scenes and clips.
- Track indices refer to `song.tracks`, which excludes returns and the Main track.
- A track index of `"*"` applies to every track (`track.py`).

**Addresses (send to 127.0.0.1:11000)**

| What | Address | Args |
|---|---|---|
| Play | `/live/song/start_playing` | — |
| Stop | `/live/song/stop_playing` | — |
| Continue | `/live/song/continue_playing` | — |
| Stop all clips | `/live/song/stop_all_clips` | — |
| Tap tempo | `/live/song/tap_tempo` | — |
| Undo / redo | `/live/song/undo`, `/live/song/redo` | — |
| Arrangement record | `/live/song/set/record_mode` | 1 or 0 (ideoforms: "To trigger arrangement record, use `/live/song/set/record_mode 1`", https://github.com/ideoforms/abletonosc/issues/127) |
| Session record | `/live/song/trigger_session_record` or `/live/song/set/session_record` | — / 1 or 0 |
| Tempo | `/live/song/set/tempo` | bpm (float) |
| Metronome | `/live/song/set/metronome` | 1 or 0 |
| Loop | `/live/song/set/loop` | 1 or 0 |
| Jump to cue | `/live/song/cue_point/jump` | name or index |
| Next / previous cue | `/live/song/jump_to_next_cue`, `/live/song/jump_to_prev_cue` | — |
| Add or delete cue | `/live/song/cue_point/add_or_delete` | — |
| Launch scene | `/live/scene/fire` | scene index |
| Launch selected scene, then select the next | `/live/scene/fire_selected` | — |
| Launch clip | `/live/clip_slot/fire` (play/pause the slot), or `/live/clip/fire` | track, clip index |
| Stop clip | `/live/clip/stop` | track, clip |
| Stop a track's clips | `/live/track/stop_all_clips` | track |
| Arm | `/live/track/set/arm` | track, 1 or 0 (sending it without params gives "list index out of range": issue #127) |
| Mute | `/live/track/set/mute` | track, 1 or 0 |
| Solo | `/live/track/set/solo` | track, 1 or 0 |
| Volume | `/live/track/set/volume` | track, float |
| Pan | `/live/track/set/panning` | track, float |
| Select track / scene | `/live/view/set/selected_track`, `/live/view/set/selected_scene` | index |
| Device parameter | `/live/device/set/parameter/value` | track, device, param, value |
| Query | `/live/song/get/<prop>`, `/live/track/get/<prop> <track>` | reply on the same address |

**Listeners.** These were read in the source, not inferred.
- **Song properties.** `song.py` registers `/live/song/start_listen/<prop>` and `stop_listen` for every read and read-write property:
  - read-write: `arrangement_overdub`, `back_to_arranger`, `clip_trigger_quantization`, `current_song_time`, `groove_amount`, `is_ableton_link_enabled`, `loop`, `loop_length`, `loop_start`, `metronome`, `midi_recording_quantization`, `nudge_down`, `nudge_up`, `punch_in`, `punch_out`, `record_mode`, `root_note`, `scale_name`, `session_record`, `signature_denominator`, `signature_numerator`, `tempo`;
  - read only: `can_redo`, `can_undo`, `is_playing`, `song_length`, `session_record_status`.
  - So `/live/song/start_listen/is_playing`, `/live/song/start_listen/metronome` and `/live/song/start_listen/record_mode` all exist.
  - Updates arrive at `/live/song/get/<prop> <value>`.
  - **Each start_listen immediately sends the current value** (`handler.py`: "Immediately send the current value").
- **Track properties:** `/live/track/start_listen/<prop> <track>` for arm, color, mute, solo, name, `playing_slot_index`, `fired_slot_index`, `output_meter_level` and others. Updates arrive at `/live/track/get/<prop> <track> <value>`.
  - Volume and panning use a mixer listener (`/live/track/start_listen/volume <track>`), which also sends its first value at once.
  - With `"*"`, one message registers every track that exists now.
- **Beats:** `/live/song/start_listen/beat` sends `/live/song/get/beat <int>` each beat.
- **View:** `/live/view/start_listen/selected_track` and `selected_scene`.
- **Bulk query:** `/live/song/get/track_data 0 12 track.name clip.name …` (README §"Querying track/clip data in bulk").

**Not available**
- **No device loading.** There is no `browser` module (`abletonosc/__init__.py` imports only application, song, clip, clip_slot, track, device, scene, view and midimap).
- No tempo increment: read `tempo` from the listener and send `set/tempo` with the new value.
- **Live 12:** issue #127 (April 2024) used Live 12. Volume and mute worked, and the arm error was the user's missing params (maintainer reply, 2 Feb 2025). There is no other Live 12 note. [read]

### 1.5 Other items from the round 12 Unverified list

| Item | Now |
|---|---|
| Logic 12 Complete Features claim | **Settled.** Apple: always on in 12, Advanced pane gone. |
| What the toggle hides | **Settled.** Apple's 11.2 page (list in 1.2). Note "Customize key commands" is hidden in Simplified mode. |
| Logic key command file location | **Settled** for the folder (`~/Music/Audio Music Apps/Key Commands/`). The `.logikcs` extension is still [unverified]. |
| Logic plug-in menus searchable | **Settled:** yes from 11.1, with Mix > Search and Add Plug-in (Control-Command-P). How the slot appears to Accessibility is still [unverified]. |
| Pro Tools insert menu search | **Settled:** yes since 2018.7, typing after the click, up to 20 results; legacy menus have "search...". 2023–2025 changes [unverified]. |
| Live Browser key flow | **Settled** from the manual: Cmd F, type, Down (or Enter), Enter loads onto the selected track. Timing and the hidden-browser case [unverified]. |
| Live first-command titles | **Partly:** manual prose gives View > Mixer and Help > Pack Overview (12.4+). The Help View is gone from 12.4. |
| AbletonOSC listener names | **Settled** from source (`metronome`, `record_mode`, `is_playing` exist; the first value is sent at once). |
| AbletonOSC device loading | **Settled:** not supported. |
| Forum-only claims | **Read first-hand now:** the "search..." legacy-menu behaviour and its 2022.5 fix (-3798); loader slowness with many plug-ins (-1674, -8185); Logic 10.7.9 too old for the Logic loader (-15114). |
| Live 12 bundle ID | `com.ableton.live` (Homebrew casks, 12.4.17). |
| Live virtual MIDI as Remote input | **Partly:** the manual says the MIDI Ports table lists all available ports, so it should appear. Not tested. |
| SoundFlow on every Pro Tools install | New comparison fact: co-installed with Pro Tools 2025.10+ (SFX page). |

---

## 2. Build notes (ready to code from)

### 2.1 Portable menu search: `Engine/MenuSearch.swift` (with tests)

```swift
public struct MenuNode: Codable, Hashable, Sendable { public var title: String; public var children: [MenuNode] }
public enum MenuSearch {
  /// "Plug-In", "plugin", "plug in" → "plugin"; "…" → "..."; case and spaces folded.
  public static func key(_ s: String) -> String
  /// Strips a trailing width: "EQ3 7-Band (mono)" → ("EQ3 7-Band", "mono").
  public static func splitWidth(_ s: String) -> (name: String, width: String?)
  /// Best path to `name` (with or without width), preferring `width` ("mono", "stereo", "mono/stereo"),
  /// then a first level in `prefer` (["plug-in", "multichannel plug-in", "multi-mono plug-in"]).
  public static func find(_ name: String, in tree: [MenuNode], width: String?, prefer: [String]) -> [String]?
  /// Candidate exact paths to try in order without reading the whole tree (SoundFlow's fast path).
  public static func candidates(name: String, category: String?, maker: String?, trackWidth: String) -> [[String]]
}
```

**Pro Tools candidates, in order:**
- **Mono track:**
  - `["plug-in", category, "\(name) (mono)"]`
  - `["plug-in", maker, "\(name) (mono)"]`
  - `["plug-in", "\(name) (mono)"]` (Flat List)
  - then the `(mono/stereo)` variants, only when asked for
- **Stereo track:**
  - `["multichannel plug-in", category, "\(name) (stereo)"]`, then maker, then flat;
  - then `["multi-mono plug-in", category, "\(name) (mono)"]`.
- **Matching:** compare with `key()` on both sides, so `"plugin"` matches `"plug-in"`.
  - Either make `AXFinder.labelMatches` use `MenuSearch.key` for menu items only, or have `ui.popUpFind` do its own matching.

**Tests:**
- hyphen folding;
- width preference;
- Category and Manufacturer: the same plug-in under both category and maker, so pick the category path first;
- Flat List;
- no match gives nil, with a "Did you mean" from `FuzzyMatch`.

### 2.2 Mac action `ui.popUpFind` (`Actions/Mac/MacActions.swift` plus `Engine/ActionCatalog.swift`)

**Settings:**
- `target`: the popup or button;
- `name`;
- `category`, `maker` (optional);
- `width` (`auto` reads the track; else mono or stereo);
- `paths` (optional, explicit);
- `mode`: `fast` (try candidates), `read` (walk the tree) or `type` (type into search);
- `saveAs`.

**Order:**
1. Press the target.
2. For each candidate path, walk it with the existing `setValue` walker, but with a short per-level poll (about 300 ms). At the first missing level, press Escape and reopen.
3. If none match and `mode != fast`: read the tree **lazily**, one submenu at a time, only for first levels that fit the width. Cache it in memory keyed by `(bundleID, first-level titles, item count)`, because SoundFlow users report 5–10 s full reads.
4. Last resort, `type`:
   - if a menu item whose key is `"search..."` exists (Pro Tools legacy menus), press it;
   - then type the name, wait about 300 ms and press Return. [unverified keys]
5. Return the chosen path as a string array, for logs and `saveAs`.

**Dry run:** open nothing. Report the candidate list and whether the target exists.

**Pro Tools "Change" dialog:**
- after a choice on a used slot, wait up to 500 ms for a dialog with a **Change** button and press it if `replace: true`;
- else press Cancel and fail with "Insert \(slot) is in use."

### 2.3 Pack commands

**`Packs/pro-tools-starter/commands/pt-insert-plugin.js`:** inputs `plugin` (text), `category` (text, optional), `slot` (choice: First free / After last used / A–J).
- First free: `["A".."J"].find(s => button("Insert Assignment " + s).value === "unassigned")`, as in the existing script.
- After last used: the slot after the last non-`unassigned`.
- Then `ui.popUpFind` on `Insert selector <slot>`.
- Presets: EQ3 7-Band (category EQ), Dyn3 Compressor/Limiter (Dynamics), Channel Strip (EQ), D-Verb (Reverb), Mod Delay III (Delay), Trim (Other).
  - The categories come from Pro Tools' default categories as SoundFlow scripts show them (EQ, Dynamics). The rest are [unverified].
- Replaces `pt-insert-eq3` and `pt-insert-dyn3`, keeping their IDs as presets (as `fixes.json` does for renames).
- **Fix now even if the loader slips:** change `"plugin"` to `"plug-in"` and add the `"multichannel plug-in"` / `(stereo)` fallback in both existing scripts.

**`Packs/logic-pro-starter/commands/logic-insert-plugin.json`** (Logic 11.1 and later), steps:
1. `app.activate com.apple.logic10`
2. `keys.press ctrl+cmd+p`, or `menu.click ["Mix", "Search and Add Plug-in"]`. The title may end in "…"; `AXFinder.normalize` maps "…" to "...". [unverified title]
3. `wait` 250 ms
4. `keys.type {{plugin}}`
5. `wait` 400 ms
6. `keys.press return` [unverified: Apple says "select the plug-in in the results list"; Down then Return may be needed]

Notes:
- Needs a focused channel strip. Whether the Mixer must be open is [unverified]; add an optional `menu.click ["Window", "Open Mixer"]` step, which the pack already uses.
- `logic-load-instrument.json` is the same command run on an instrument track with no instrument (Apple's note).
- 10.8–11.0 fallback: `ui.popUpFind` on the slot. How slots appear to Accessibility is [unverified].
- Add `"requires": ">=11.1"` if the command format has a version gate. Otherwise say so in the description.

**`Packs/ableton-live-starter/commands/live-load-device.json`**, steps:
1. `app.activate com.ableton.live`
2. `keys.press cmd+f`
3. `wait` 150 ms
4. `keys.type {{device}}`
5. `wait` 500 ms (results fill as you type)
6. `keys.press down` (Jump to Search Results; the first result is presumably selected, [unverified])
7. `keys.press return` (Load Selected Item: onto the selected track)

Notes:
- Description: "Select a track first. Shows the browser if it's hidden" only if a Mac check confirms it. Otherwise add `cmd+opt+b` guarded by an `if` on a browser-visible check. [unverified]
- Presets: Reverb, EQ Eight, Compressor, Glue Compressor, Utility, Auto Filter, Drift, Simpler. These are Live device names.
- Lint: keep `keys.type` text plain. Letters typed into the search field don't reach the Computer MIDI Keyboard while the field has focus. [inferred]

### 2.4 AbletonOSC pack: `Packs/ableton-live-osc` (Live 11+, AbletonOSC installed)

**Commands** (all `osc.send` to host `127.0.0.1`, port `11000`):

| ID | Address | Args |
|---|---|---|
| `aosc-play` | `/live/song/start_playing` | — |
| `aosc-stop` | `/live/song/stop_playing` | — |
| `aosc-continue` | `/live/song/continue_playing` | — |
| `aosc-stop-clips` | `/live/song/stop_all_clips` | — |
| `aosc-record` (toggle) | `/live/song/set/record_mode` | `{{live.record_mode ? 0 : 1}}`, via an `if` on state |
| `aosc-metronome` (toggle) | `/live/song/set/metronome` | as above, on `live.metronome` |
| `aosc-tempo-up` / `-down` | `/live/song/set/tempo` | `{{live.tempo + 1}}` (needs arithmetic in templates or a script step; else a 3-line script) |
| `aosc-tap` | `/live/song/tap_tempo` | — |
| `aosc-scene` (presets 1–8) | `/live/scene/fire` | `[n-1]` |
| `aosc-clip` (presets track 1–8 × slot 1–8, or inputs) | `/live/clip_slot/fire` | `[t-1, s-1]` |
| `aosc-arm` / `-mute` / `-solo` (presets 1–8, toggles) | `/live/track/set/arm` etc. | `[n-1, 1 or 0]` from state |
| `aosc-volume` (fader) | `/live/track/set/volume` | `[n-1, {{surfaceValue}}]` |
| `aosc-pan` (fader) | `/live/track/set/panning` | `[n-1, {{surfaceValue}} * 2 - 1]` |
| `aosc-test` | `/live/test` | — (for setup) |

Faders:
- `{{surfaceValue}}` alone keeps its number type (`Template.render`, `Engine/CommandFile.swift:123`).
- But `OSCMessage.arguments(from:)` (`Engine/OSC.swift:89`) sends whole numbers as `i`. So fader 0 and 1 go out as ints. Python accepts them, but add an `"argTypes": "if"` or `.float` coercion option to `osc.send` so floats stay floats. **S, do it.**
- Live's volume parameter range is 0.0–1.0, with 0 dB at about 0.85, which is commonly cited. [unverified]

**State from Live (Core):**
- **Second listener:** `Workspace.startOSC` binds the user's port (default 8000, `App/AppModel.swift:37`). AbletonOSC always replies to **11001**. Add a pack-driven listener: `PackManifest.oscReplies: { port: 11001, bind: "127.0.0.1", subscribe: [...], state: [...] }` in `Engine/Models.swift` (next to `stateWatches`, line 544).
- **Subscribe on load and every 30 s** (AbletonOSC drops listeners when Live reloads the script or opens a Set):
  - `/live/song/start_listen/is_playing`
  - `/live/song/start_listen/metronome`
  - `/live/song/start_listen/record_mode`
  - `/live/song/start_listen/tempo`
  - `/live/song/start_listen/session_record`
  - `/live/track/start_listen/arm "*"`, `/live/track/start_listen/mute "*"`, `/live/track/start_listen/solo "*"`
  - `/live/track/start_listen/volume <n>` for n in 0..7 (volume needs a per-track index)
  - `/live/view/start_listen/selected_track`
- **Resubscribe** when `/live/startup` arrives.
- **State mapping:**
  - `/live/song/get/<p> v` → `live.<p>` = v (T/F to bool);
  - `/live/track/get/<p> i v` → `live.track.<i+1>.<p>` = v.
  - Feed it into the same state store as `StateWatch` (`Core/Workspace.swift:72`) so deck keys light with the existing state rules.
- **Tests** (`Tests/CoreTests`): a fake peer that sends T/F and float replies to the listener and checks the state keys. Plus `OSCListener.messages` with a bundle.

**Setup check:**
- Send `/live/test` and wait 1 s for `/live/test` on 11001: "AbletonOSC is answering".
- Else: "Install AbletonOSC and choose it as a Control Surface in Live's Settings > Tempo & MIDI (Link, Tempo & MIDI before Live 12.4)".
- Add a note that AbletonOSC accepts commands from any machine on your network.

**Decks and surface:**
- a 5 × 3 "Live OSC" deck: play, stop, record, metronome, 8 scenes, tap;
- `live-osc-phone.json`: 8 volume faders with `valueKey: "live.track.N.volume"` (so faders follow Live), arm/mute/solo rows lit from state, and scene buttons. Set `app: "com.ableton.live"`.

### 2.5 Per-DAW getting-started docs (`docs/getting-started-pro-tools.md`, `-logic.md`, `-live.md`)

Add them to `docs` in `scripts/build-site.mjs:35`, link them from the FAQ (E6), and add a site test that they build and are linked.

**Pro Tools**
- Settings > Display: Function and Details tool tips on.
- Organize Plug-In Menus By: **Category and Manufacturer** works best for the plug-in loader (Flat List also works).
- Inserts A–E (or F–J) shown in the Edit or Mix window for insert commands (Berklee: View > Edit/Mix Window Views > Inserts A-E).
- Menus may look brighter after SonicFlow first controls Pro Tools. In that case use the "search..." item, or SonicFlow's loader.

**Logic**
- On 11.x, check Settings > Advanced > Enable Complete Features. The Simplified Mode button in the control bar means it's off. Without it, Logic hides Autopunch, Quick Swipe Comping, take colours, track stacks, hiding tracks and **key command customizing**.
- Logic 12 and later have no such setting; everything is on.
- The commands press default key commands. To check yours, open Logic Pro > Key Commands > Edit Assignments (Option-K). Saved sets live in `~/Music/Audio Music Apps/Key Commands/`.
- Insert any plug-in (11.1+): Mix > Search and Add Plug-in (Control-Command-P).

**Live**
- Navigate > Use Tab to Move Focus off, so Tab switches Session and Arrangement.
- Computer MIDI Keyboard: from Live 12, Shift plus the letter works even while it's on. Consider making the pack's letter commands press `shift+s` etc. This is a pack change: check that `shift+letter` doesn't clash with other Live shortcuts first.
- Live 12.4 renamed Help View to Learn View.
- The optional AbletonOSC setup (2.4).
- Bundle ID `com.ableton.live`.

Each doc also gets your first ten minutes, five commands to try, and what isn't checked yet.

### 2.6 Text fixes found while reading

- `Engine/SetupCheck.swift:25` and `docs/known-issues.md:61`: "Key Commands > Edit" should be "Key Commands > Edit Assignments (Option-K)".
- `Engine/SetupCheck.swift:26`: make it "on Logic 11, … Settings > Advanced > Enable Complete Features; Logic 12 has everything on". If SonicFlow can read the app version (`CFBundleShortVersionString`), show the note only for 11.x.
- `Engine/SetupCheck.swift:30`: Ableton also calls it "Use Tab Key to Move Focus". Say "Navigate > Use Tab (Key) to Move Focus" or match both.
- `Engine/FirstCommand.swift:18`: add `"com.ableton.live": [["View", "Mixer"], ["Help", "Pack Overview"]]`, but **offer an item only if the running app's menu bar has it**. That needs a cheap AX menu read at setup; Logic and Pro Tools would benefit too.
- `docs/research/round12-soundflow-comparison.md:279` mentions Help > Help View. That view is gone from Live 12.4.

---

## 3. Prioritized build list for the next round

Sizes: S is under 2 hours, M is half a day, L is more. Portable code goes in `Engine`/`Core` with tests. `App` and `Actions/Mac` only parse-check on Linux.

1. **Fix the Pro Tools insert paths now (S).**
   - `Packs/pro-tools-starter/commands/pt-insert-eq3.js` and `pt-insert-dyn3.js`: `"plugin"` → `"plug-in"`, add `multichannel plug-in` and `multi-mono plug-in` fallbacks, and cover slots A–J.
   - Lint. A SoundFlow-compat test that the paths parse.
2. **`Engine/MenuSearch.swift` (S/M):**
   - title folding (hyphen, case, ellipsis), width split and preference, candidate paths per DAW, and tree search with "Did you mean";
   - tests in `Tests/EngineTests/MenuSearchTests.swift`.
3. **`ui.popUpFind` Mac action (M):**
   - fast candidates, then a lazy, cached tree read, then a typed search via a "search..." item;
   - Pro Tools Change-dialog handling;
   - in `Actions/Mac/MacActions.swift`, `Engine/ActionCatalog.swift` (with an example for the round 12 action-help test), and the `docs/actions.md` regen;
   - a prelude and compat mapping for SoundFlow `popupMenuSelect` with several paths.
4. **Plug-in loader commands (M):**
   - `pt-insert-plugin.js` (first free / after last / fixed slot, presets);
   - `logic-insert-plugin.json` and `logic-load-instrument.json` (Control-Command-P flow, 11.1+);
   - `live-load-device.json` (Cmd F flow);
   - a "Plugins" deck per DAW;
   - lint all packs; site edit E8.
5. **`osc.send` float args and a reply listener in Core (M):**
   - `argTypes` or float coercion in `Actions/PortableActions.swift:129` and `Engine/OSC.swift:85`;
   - `PackManifest.oscReplies` (`Engine/Models.swift`);
   - a 127.0.0.1:11001 listener with subscribe and resubscribe on `/live/startup`, mapped to state keys (`Core/Workspace.swift`);
   - fake-peer tests in `Tests/CoreTests` and `Tests/TriggersTests`.
6. **`Packs/ableton-live-osc` (M, after 5):**
   - the commands in 2.4, a 5 × 3 deck lit from state, and an 8-fader phone surface with `valueKey`s;
   - a setup check via `/live/test` in `Engine/SetupCheck.swift` (a portable "expect reply" helper plus a Mac/CLI runner);
   - `sonicflow-cli serve` can exercise it with a fake peer in e2e.
7. **Per-DAW getting-started docs (S):** the three docs per 2.5, `scripts/build-site.mjs:35`, FAQ links (E6), and site test and layout at 390px.
8. **Setup text and version-aware notes (S):**
   - the 2.6 fixes;
   - read the DAW version (`Bundle(url:)?.infoDictionary["CFBundleShortVersionString"]`, Mac only) and pass it to `SetupCheck.settingNotes(app:version:…)`;
   - Logic 11.x gets the Complete Features note; Logic ≥ 12 doesn't; Logic < 11.1 hides `logic-insert-plugin`;
   - tests in `SetupCheckTests.swift`.
9. **Live first-command items, checked against the real menu (S):**
   - `FirstCommand.choices(app:menuBar:)` filters `safe` items by a menu snapshot;
   - Live gets View > Mixer and Help > Pack Overview;
   - tests in `FirstCommandTests.swift`.
10. **Live letter keys with Shift (S):**
    - for Live 12, make pack commands that press a bare letter (arm C, solo S, …) press `shift+<letter>`, keeping the bare key as a Live 11 preset;
    - lint for key clashes (`Engine/KeyClash.swift`);
    - first check the 12.0 notes' full list for clashes. [the Shift rule is read; per-key clashes unverified]
11. **Home decks with sub-decks, and Logic and Live phone surfaces (M)**, carried from round 12 item 10. The OSC surface from item 6 can be Live's phone surface.
12. **Carried:**
    - a surface on the Mac screen;
    - surface variables and presets;
    - `sf.surfaces` compatibility;
    - Pro Tools copy inserts (now easy with item 4: read A–J names, then `pt-insert-plugin`), sends, AudioSuite, Commit and Freeze;
    - the real-Mac pass and universal build.

Out of scope, noted for later: PTSL (Avid's gRPC Scripting SDK) has mute, solo, record-enable, transport and event subscription, which would give Pro Tools keys real state without reading menus. It has no insert command. That would be an L item with protobuf/gRPC on the Mac.

---

## 4. Still unverified (needs a Mac, or no source found)

**Pro Tools**
- Changes to the insert menu or its search in 2023–2025. Avid's guide pages return 403 to scripts.
- Whether SonicFlow's AX use switches Pro Tools to legacy menus on current versions. SoundFlow says it was fixed in 2022.5.
- The keys inside the search field: does Return choose the first result?
- HDX first-level titles.
- Default categories beyond EQ and Dynamics.
- The AX titles `Insert selector A` and `Insert Assignment A`, which come from the existing pack, not a source.

**Logic**
- The exact menu title "Search and Add Plug-in" (with or without "…").
- Whether it needs the Mixer open.
- How a result is chosen from the keyboard.
- How channel strip slots and the plug-in menu appear to Accessibility.
- The menu category names (Amps & Pedals is in the 11.1 release notes).
- The `.logikcs` file extension.
- Whether Logic 13's redesign moved controls the pack uses.

**Live**
- That Use Tab to Move Focus is off by default (inferred), and its exact menu spelling.
- Whether Cmd F shows a hidden browser, and whether the first result is selected after Down.
- How long search results take to appear.
- The exact View and Help menu titles: "Mixer" and "Pack Overview" come from prose.
- Whether synthetic letter keys reach Live.
- Whether `=` or `shift+=` is "+".
- The Info.plist bundle ID (Homebrew only).
- Whether the virtual MIDI source shows in MIDI Ports (inferred from "lists all available").

**AbletonOSC**
- Behaviour in Live 12.4 specifically.
- Whether listeners survive opening a new Set (assume not, and resubscribe).
- The volume 0.85 = 0 dB mapping.

**SoundFlow**
- Teezio's Plugin Loader's SFX internals (closed).
- What "Select Plugin for Insert" does on Pro Tools 2025.10 with SFX.
- Earlier carried items: SoundFlow surface property names, button image hosting, iPhone `navigator.vibrate`, and the WKWebView localhost certificate.

## Sources read directly

- Ableton:
  - https://www.ableton.com/en/live-manual/12/live-keyboard-shortcuts/
  - https://www.ableton.com/en/live-manual/12/working-with-the-browser/
  - https://www.ableton.com/en/live-manual/12/accessibility-and-keyboard-navigation/
  - https://www.ableton.com/en/live-manual/12/first-steps/
  - https://www.ableton.com/en/live-manual/12/midi-and-key-remote-control/
  - https://www.ableton.com/en/live-manual/12/arrangement-view/ (and session-view, mixing, live-concepts chapters)
  - https://www.ableton.com/en/release-notes/live-12/
- Apple:
  - https://support.apple.com/guide/logicpro/add-remove-move-and-copy-plug-ins-lgcp7989b5cd/mac
  - https://support.apple.com/guide/logicpro/search-for-plug-ins-in-the-mixer-lgcp5a8ef872/mac (and its /11.1, /11.2, /12.0 versions)
  - https://support.apple.com/guide/logicpro/plug-in-formats-overview-lgcpf6d40f1d/mac
  - https://support.apple.com/guide/logicpro/lgcpce71eefd/mac
  - https://support.apple.com/guide/logicpro/use-the-complete-set-of-logic-pro-features-lgcp5cbf192f/11.2/mac/14.4
  - https://support.apple.com/guide/logicpro/advanced-settings-lgcpb6dcc6fa/11.2/mac/14.4
  - https://support.apple.com/guide/logicpro/whats-new-in-logic-pro-12-lgcp022a8b80/mac
  - https://support.apple.com/guide/logicpro/whats-new-in-logic-pro-13-lgcp4a62a494/mac
  - https://support.apple.com/guide/logicpro/whats-new-in-logic-pro-111-lgcpeef65e53/11.2/mac/14.4
  - https://support.apple.com/guide/logicpro/key-commands-overview-lgcp32e85cd9/mac
  - https://support.apple.com/guide/logicpro/browse-import-and-save-key-commands-lgcp68d9ced1/mac
  - https://support.apple.com/en-us/126835 (Logic Pro 11 release notes)
- AbletonOSC:
  - https://raw.githubusercontent.com/ideoforms/AbletonOSC/master/README.md
  - `abletonosc/song.py`, `track.py`, `handler.py`, `osc_server.py`, `constants.py`, `scene.py`, `clip_slot.py`, `view.py`, `__init__.py`, `manager.py`, `LICENSE.md`
  - https://github.com/ideoforms/abletonosc/issues/127
- SoundFlow:
  - https://soundflow.org/store/insert-plugin-on-next-free-slot-intelligent
  - https://soundflow.org/store/pkg/teezios-plugin-loader
  - https://soundflow.org/developers/sfx
  - forum threads -3798, -5363, -7111, -1674, -8832, -11663, -15057, -6251, -8185, -5163, -4149, -11985 and -15114 at https://forum.soundflow.org/
- Other:
  - https://www.soundonsound.com/techniques/recent-updates-pro-tools
  - https://www.soundonsound.com/techniques/pro-tools-multi-select-menus
  - https://www.production-expert.com/home-page/2018/7/28/avid-release-pro-tools-20187
  - https://online.berklee.edu/help/en_US/pro-tools/1982107-how-to-instantiate-a-plugin-in-pro-tools
  - https://py-ptsl.readthedocs.io/en/latest/ptsl_versions.html
  - https://raw.githubusercontent.com/iluvcapra/py-ptsl/master/ptsl/PTSL_pb2.pyi
  - Homebrew casks `ableton-live-suite.rb`, `-standard.rb` and `-intro.rb`
- Blocked (403 to scripts): avid.com user guide pages and help.ableton.com articles. Claims from their search summaries are marked above.
