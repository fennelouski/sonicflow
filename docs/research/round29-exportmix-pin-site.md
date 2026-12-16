# Round 29 research: ExportMix, track pinning, and the site next to SoundFlow's

Checked 2026-12-16 from public pages only: GitHub, PyPI, Avid's public PDFs and knowledge base, SoundFlow's public site, docs and forum. Nothing was logged into. **Unconfirmed** marks anything not seen in a source. Repository paths are relative to the root.

## 1. ExportMix in Avid's scripting SDK

### Where the shape comes from

Avid's `PTSL.proto` isn't public: the SDK is a download that needs a sign-up ([developer.avid.com/scripting](https://developer.avid.com/scripting)). Third-party clients ship the stubs generated from it and ask users to bring their own `.proto` ([protools_mcp README](https://github.com/TheConflux-Core/protools_mcp)). Every field and enum name below comes from py-ptsl's generated stubs ([PTSL_pb2.pyi](https://raw.githubusercontent.com/iluvcapra/py-ptsl/master/ptsl/PTSL_pb2.pyi)). The numbers come from the descriptor embedded in `PTSL_pb2.py`, parsed as data, for nine py-ptsl wheels from 100.3.0 to 602.0.1 ([PyPI release history](https://pypi.org/project/py-ptsl/#history)).

JSON keys are the proto field names in snake_case: py-ptsl serialises requests with `preserving_proto_field_name=True` and writes enums by name ([client.py](https://github.com/iluvcapra/py-ptsl/blob/master/ptsl/client.py)). That matches `Engine/PTSLNames.swift`.

### `ExportMixRequestBody` (command 28)

| Field | Type | Notes |
|---|---|---|
| `preset_path` | string | A Bounce Mix preset. Whether it overrides the other fields is **unconfirmed** |
| `file_name` | string | The base name. Pro Tools adds the mix source as a suffix when there is more than one source ([SOS, "Pro Tools: New Bounce Options"](https://soundonsound.com/node/4923597)) |
| `file_type` | `EM_FileType` | See enums below |
| `files_list` | repeated `EM_SourceInfo` | Older field. py-ptsl's own `export_mix` sends `mix_source_list` instead ([engine.py](https://github.com/iluvcapra/py-ptsl/blob/master/ptsl/engine.py)), so `files_list` is probably legacy (**unconfirmed**) |
| `audio_info` | `EM_AudioInfo` | `compression_type`, `export_format`, `bit_depth`, `sample_rate`, `pad_to_frame_boundary`, `delivery_format`, `sample_rate_custom` (int, first in py-ptsl 401.0.0) |
| `video_info` | `EM_VideoInfo` | `include_video`, `export_option`, `replace_timecode_track`, `codec_info {codec_name, property_list}` |
| `location_info` | `EM_LocationInfo` | `import_after_bounce`, `import_options`, `file_destination`, `directory` (string) |
| `dolby_atmos_info` | `EM_DolbyAtmosInfo` | `add_first_frame_of_action`, `timecode_value`, `frame_rate`, `property_list` |
| `offline_bounce` | `TripleBool` | |
| `mix_source_list` | repeated `EM_SourceInfo` | `{source_type, name}` |
| `audio_encoding_options` | `AudioEncodingOptions` | `encoding_options_mp3 {bit_rate, quality}`. First in py-ptsl 600.0.0 (PTSL 2025.6) |
| `start_time`, `end_time` | `TimelineLocation` | `{location: string, time_type: TLType_Samples, TLType_TimeCode, TLType_BarsBeats, TLType_MinSecs, TLType_FeetFrames, TLType_Ticks, TLType_Frames or TLType_Seconds}`. First in 600.0.0. Without them, the timeline selection is probably used, as in the Bounce window (**unconfirmed**) |

Sources: the `ExportMixRequestBody`, `EM_*` and `TimelineLocation` classes in [PTSL_pb2.pyi](https://raw.githubusercontent.com/iluvcapra/py-ptsl/master/ptsl/PTSL_pb2.pyi), and the wheels on [PyPI](https://pypi.org/project/py-ptsl/#history).

### Enum spellings (both are aliases of the same value)

PTSL 2025.6 added prefixed names. The original names are still in the enums as aliases ([py-ptsl types: "Renamed in PTSL 2025.6.0 from …"](https://github.com/iluvcapra/py-ptsl/blob/master/docs/source/types.rst); compare the 500.1.1 and 600.0.0 wheels).

| Enum | Original name (all versions) | Name since 2025.6 |
|---|---|---|
| `EM_FileType` | `EM_WAV`, `EM_AIFF`, `EM_MP3`, `EM_MOV`, `EM_MXFOPAtom`, `EM_WAVADM` | `EMFType_WAV`, `EMFType_AIFF`, `EMFType_MP3`, `EMFType_MOV`, `EMFType_MXFOPAtom`, `EMFType_WAVADM`, plus the new `EMFType_M4A` and `EMFType_Null` |
| `EM_SourceType` | `PhysicalOut`, `Bus`, `Output` | `EMSType_PhysicalOut`, `EMSType_Bus`, `EMSType_Output`, plus the new `EMSType_Renderer` |
| `CompressionType` | `CT_None`, `CT_PCM` | `CType_None`, `CType_PCM` |
| `ExportFormat` | `EF_Mono`, `EF_MultipleMono`, `EF_Interleaved` | `EFormat_Mono`, `EFormat_MultipleMono`, `EFormat_Interleaved` |
| `BitDepth` | `Bit16`, `Bit24`, `Bit32Float` | `BDepth_16`, `BDepth_24`, `BDepth_32Float` |
| `SampleRate` | `SR_44100`, `SR_48000`, `SR_88200`, `SR_96000`, `SR_176400`, `SR_192000` | `SRate_44100` … `SRate_192000` |
| `EM_DeliveryFormat` | `EM_DF_FilePerMixSource`, `EM_DF_SingleFile` | `EMDFormat_FilePerMixSource`, `EMDFormat_SingleFile` |
| `EM_FileDestination` | `EM_FD_SessionFolder`, `EM_FD_Directory` | `EMFDestination_SessionFolder`, `EMFDestination_Directory` |
| `TripleBool` | `TB_None`, `TB_False`, `TB_True` | `TBool_None`, `TBool_False`, `TBool_True` |
| `EM_VideoExportOptions` | `VE_None`, `VE_SameAsSource`, `VE_Transcode` | `EMVEOptions_*` |
| `MP3EncodingOptionsConstantBitRate` | n/a | `MP3EOCBRate_320kbps` … `MP3EOCBRate_16kbps` |
| `MP3EncodingOptionsQuality` | n/a | `MP3EOQuality_Low`, `MP3EOQuality_Highest` |

**Send names, never numbers.** The numbers changed in 2025.6. In 500.1.1, `SR_48000` = 2, `Bit24` = 2, `EF_Interleaved` = 3, `TB_True` = 2 and `EM_FD_SessionFolder` = 1. In 600.0.0 and later, `SR_48000` = 48000, `Bit24` = 3, `EF_Interleaved` = 4, `TB_True` = 3 and `EM_FD_SessionFolder` = 2, because an `…_Unknown = 0` was put in front.

Avid's own notes now use the new spelling: "ExportMix with EMFType_WAVADM no longer returns a 'There are no objects or beds' error" ([Pro Tools 2026.11 release notes](https://kb.avid.com/pkb/articles/Knowledge/Pro-Tools-2026-11-Release-Notes)). SonicFlow sends header version 5 (`Engine/PTSL.swift`), as py-ptsl does (`PTSL_VERSION = 5` in [client.py](https://github.com/iluvcapra/py-ptsl/blob/master/ptsl/client.py)). For a version-5 header the original names are the safe choice. Whether a version-5 request may also use the new names is **unconfirmed**.

### Minimal example

Bounce the main output to a 48 kHz, 24-bit interleaved WAV called X in the session's bounce folder, offline:

```json
{
  "file_name": "X",
  "file_type": "EM_WAV",
  "mix_source_list": [{ "source_type": "Output", "name": "Out 1-2" }],
  "audio_info": {
    "compression_type": "CT_PCM",
    "export_format": "EF_Interleaved",
    "bit_depth": "Bit24",
    "sample_rate": "SR_48000",
    "delivery_format": "EM_DF_FilePerMixSource"
  },
  "location_info": {
    "file_destination": "EM_FD_SessionFolder",
    "import_after_bounce": "TB_False"
  },
  "offline_bounce": "TB_True"
}
```

Here is the same request with the names used since 2025.6: `EMFType_WAV`, `EMSType_Output`, `CType_PCM`, `EFormat_Interleaved`, `BDepth_24`, `SRate_48000`, `EMDFormat_FilePerMixSource`, `EMFDestination_SessionFolder`, `TBool_False`, `TBool_True`.

Caveats:
- **The source name depends on the session's I/O setup.** "Out 1-2" is only a placeholder. Read the real names with `GetExportMixSourceList` (command 128) and `{"type": "Output"}`. It answers `{"source_list": ["…"]}` and first appears in py-ptsl 600.0.0 (PTSL 2025.6). On older versions, the name has to come from the user (**unconfirmed**). SonicFlow's ID table (`Engine/PTSLCommandIDs.swift`) has no entry for 128.
- **`EM_FD_SessionFolder` is assumed to mean the Bounce window's Session Folder option.** That option defaults to a "Bounced Files" sub-folder, which the user can change ([SOS, "Pro Tools: New Bounce Options"](https://soundonsound.com/node/4923597)). That the SDK value follows the same setting is **unconfirmed**. For a fixed path, use `"file_destination": "EM_FD_Directory", "directory": "/path"`.
- py-ptsl's only ExportMix test, against a mock server, uses `source_type: PhysicalOut, name: "Output 1"`, `EF_MultipleMono`, `Bit24`, `SR_96000`, `EM_DF_FilePerMixSource`, `EM_WAV` and `TB_True` ([test_engine.py](https://github.com/iluvcapra/py-ptsl/blob/master/tests/test_engine.py)). No public example run against a real Pro Tools was found (**unconfirmed** which fields Pro Tools requires).
- Don't copy the `export_mix` body in the third-party MCP server ([ptsl_mcp_server.py](https://github.com/TheConflux-Core/protools_mcp/blob/main/ptsl_mcp_server.py)). It sends `output_path` and `FT_WAVE`, which aren't in the schema.

### Response and timing

- **No body.** The stubs have no `ExportMixResponseBody`, and py-ptsl's `export_mix` returns `None` ([engine.py](https://github.com/iluvcapra/py-ptsl/blob/master/ptsl/engine.py)). Success shows only in the response header: `status` is a `TaskStatus` (`Queued`, `Pending`, `InProgress`, `Completed`, `Failed`, `WaitingForUserInput`…) and `progress` is an int ([PTSL_pb2.pyi](https://raw.githubusercontent.com/iluvcapra/py-ptsl/master/ptsl/PTSL_pb2.pyi)). Errors come in `response_error_json`. The written file's path isn't returned (**unconfirmed**), so a step has to build it from `GetSessionPath` + "Bounced Files" + name, or watch the folder.
- **Long calls.** py-ptsl says the call "runs synchronously and will not return until the bounce has completed" ([engine.py docstring](https://github.com/iluvcapra/py-ptsl/blob/master/ptsl/engine.py)). SonicFlow's `PTSLClient.send` times out after 5 s by default (`Actions/PTSLClient.swift`), so a Print mix step needs a much longer timeout, or else polling with `GetTaskStatus` (12), which is **unconfirmed**.
- Avid fixed "Pro Tools no longer hangs at Finalizing Bounced Files following an Offline Bounce" and an Offline Bounce that rendered only the left channel to MON L-R in 2026.4 ([2026.4 release notes](https://kb.avid.com/pkb/articles/Knowledge/Pro-Tools-2026-4-Release-Notes)).

### First version

- ExportMix (ID 28) is listed as ">=2022.12" in py-ptsl's command table ([implementation.rst](https://github.com/iluvcapra/py-ptsl/blob/master/docs/source/implementation.rst)) and is in the earliest stubs on PyPI (100.3.0, July 2023, PTSL 1 = Pro Tools 2022.12 to 2023.9 per [ptsl_versions.rst](https://github.com/iluvcapra/py-ptsl/blob/master/docs/source/ptsl_versions.rst)).
- In practice SonicFlow needs 2023.3, when `RegisterConnection` arrived (">=2023.3" in the same table).
- Fields and enum values by version:
  - `sample_rate_custom`: from 2024.6 (401.0.0).
  - `audio_encoding_options`, `start_time`, `end_time`, M4A, the Renderer source and `GetExportMixSourceList`: from 2025.6 (600.0.0).
  - The 2026.x stubs aren't public, so later additions are **unconfirmed**.

## 2. Track pinning

**Version correction.** Round 28 said pinning is a 2025.10 feature. Avid's PDFs say otherwise:
- Track Pin is listed in [What's New in Pro Tools 2026.4](https://resources.avid.com/SupportFiles/PT/Whats_New_in_Pro_Tools_2026.4.pdf), chapter 2 "Track Pinning", and in the [2026.4 release notes](https://kb.avid.com/pkb/articles/Knowledge/Pro-Tools-2026-4-Release-Notes), which say "Track Pin lets you lock the position of one or more tracks in the Edit window".
- The [2025.10](https://resources.avid.com/SupportFiles/PT/Whats_New_in_Pro_Tools_2025.10.pdf) and [2025.12](https://resources.avid.com/SupportFiles/PT/Whats_New_in_Pro_Tools_2025.12.pdf) guides don't mention pinning.
- The first SoundFlow thread about it asks about "PT 2026.4" ([-18550](https://forum.soundflow.org/-18550), May 2026).
- The "2025.10+" in [-18994](https://forum.soundflow.org/-18994) refers to SoundFlow's DAW-command support, not to when pinning appeared (**unconfirmed**).

**What it is.** Pinned tracks are aliases shown in a "Pinned Tracks pane" at the top of the Edit window. They share data and show/hide state with their source track, but keep their own view, automation lanes and height. Pinned Folder tracks show as one flat track. It exists in the Edit window only. Sources: [2026.4 What's New](https://resources.avid.com/SupportFiles/PT/Whats_New_in_Pro_Tools_2026.4.pdf), pp. 5–12, and [SOS, "Pro Tools: Track Pinning"](https://www.soundonsound.com/techniques/pro-tools-track-pinning), which adds "recalled with Window Configurations, though not with Memory Locations".

**Exact English labels (Avid's guide, 2026.4):**

| Where | Label | What it does |
|---|---|---|
| Right-click a track name (Edit window) | **Pin** | Adds the track to the Pinned Tracks pane |
| Same menu | **Pin and Replace** | Replaces every pinned track with this one |
| Right-click a pinned track's name | **Unpin** | |
| Same menu | **Scroll into View** | Scrolls the source track to the top, under its alias |
| Same menu | **Tracks** submenu | Adds another track to the pane |
| Same menu | **Search** | Opens a search panel: type a name to pin it, or click X on a tag to remove it |
| Right-click a group in the Groups list | **Pin** / **Unpin** | Pins or unpins the group's tracks |
| Groups list modifiers | Command-Option-Shift-click a group: adds its members to the pinned area. Command-Option-click any group but <all>: pins and replaces | |
| Setup > Preferences > Display | **Auto-Adjust Pinned Area for Tracks**, **Adjusting Pinned Area Resizes Tracks**, **While Pinned, Set Original Tracks Height To** (No Change, Micro, Mini, Small) | 2026.11 renamed "none" to "no change" ([2026.11 notes](https://kb.avid.com/pkb/articles/Knowledge/Pro-Tools-2026-11-Release-Notes)) |
| Keyboard (2026.11) | **Command+– (minus)** | Moves keyboard focus between the Pinned Tracks pane and the other tracks ([What's New 2026.11](https://resources.avid.com/SupportFiles/PT/Whats_New_in_Pro_Tools_2026.11.pdf), p. 27) |

[Production Expert](https://www.production-expert.com/production-expert-1/track-pin-in-pro-tools-for-audio-post) uses the same labels: Pin, Pin and Replace, Unpin, Scroll Into View, Tracks. SOS calls the item "Pin Track", but Avid's guide says "Pin". Check this on a Mac.

**Not found:**
- No main-menu path and no default shortcut for pinning a single track.
- SoundFlow uses internal DAW commands named `PinOrUnpinTracks`, `PinTracksAndReplace` and `ShowPinnedTracksInEditWindow` ("Edit Window: Pinned Tracks") ([-18994](https://forum.soundflow.org/-18994)). The last suggests a show/hide toggle for the pinned area, but its menu location is **unconfirmed**.
- Pin state can't be read from the track. Forum answers read the right-click menu ("Pin" vs "Unpin"), or count track names that appear twice in the Edit window. Both are slow, and the menu method fails inside closed folders ([-19314](https://forum.soundflow.org/-19314), Nov 2026).

**No SDK command for pinning.** None is listed in the 2026.4 or 2026.11 SDK fixes ([2026.4](https://kb.avid.com/pkb/articles/Knowledge/Pro-Tools-2026-4-Release-Notes), [2026.11](https://kb.avid.com/pkb/articles/Knowledge/Pro-Tools-2026-11-Release-Notes)). There is no "Pin" in any py-ptsl CommandId up to 602.0.1, whose stubs stop at PTSL 2025.10, before pinning existed. A 2026.4+ SDK command is **unconfirmed** and probably absent. So pin commands have to use the right-click menu: `rightClick()` on the track name, then the menu item.

## 3. The site next to SoundFlow's

**What soundflow.org does** ([home page](https://soundflow.org/)):
- The hero says "Create more. Click less." with two buttons, "Get 30 days for free" and "Download now (macOS)".
- Then 10 client logos, four feature blocks (Stream Deck, touch surfaces, macros, knobs), integration tiles (Pro Tools, Logic Pro, Sibelius, Media Composer, Ableton Live, Frame.io, iZotope RX, Samply), artists, a social feed, an 8-item features grid, 4 testimonials, a final trial call to action and news cards.
- It has no FAQ, no comparison table and no setup steps.

**SoundFlow's onboarding:**
- For Pro Tools 2025.10+ it installs with Pro Tools. You sign in with an Avid or SoundFlow account and verify your email with a one-time code. A panel then appears next to the Clips List with 1,700+ commands on the Free tier ([Getting Started with Pro Tools](https://soundflow.org/docs/getting-started/pro-tools)).
- Otherwise: download from your account, check the system requirements, set the DAW to English, grant Accessibility and (on Sequoia) Local Network ([Installing SoundFlow](https://soundflow.org/docs/getting-started/install-soundflow)). Stream Deck setup is a separate page ([Setting up](https://soundflow.org/docs/how-to/stream-deck/setting-up)).

**What SonicFlow has** (`Site/index.html`, built as `Site/dist/index.html`):
- The hero, a drawn Mixing deck, five promises, three setup steps, eight feature cards, the Pro Tools pack by job, phones, "Coming from SoundFlow?" with a 7-row comparison and 14 more rows, teams, and a 15-question FAQ.
- It already answers more switcher questions than SoundFlow's home page: account, offline use, permissions, Stream Deck models, keeping SoundFlow installed, Windows and privacy. Its weak points are elsewhere, as below.

**Improvements, ranked:**

1. **Make the main button match what a switcher can do today.** "Build it for your Mac" (hero and final call to action) leads to a build that needs Xcode 15.3+ and Node 18+ (`docs/building.md`), which most engineers don't have. The "hear when it's out" links are small text inside the status line. Put the requirements beside the build button ("needs Xcode 15.3 and Node 18, about N minutes"). Give "Get told when the signed build is out" (the changelog feed and GitHub releases) equal weight as a second button. SoundFlow's whole page points at one action ([soundflow.org](https://soundflow.org/)). SonicFlow's should be honest about which action fits whom.
2. **Turn "no reviews yet" into an invitation to test.** SoundFlow relies on logos and testimonials ([soundflow.org](https://soundflow.org/)). SonicFlow rightly has none, and says so in an FAQ answer near the bottom. Add a short "Help test the first build" section after the features. Say who's needed (a Mac on macOS 14+, Pro Tools, Logic or Live, a Stream Deck if you have one) and what it takes (build, run `sonicflow-cli probe`, open an issue) (`docs/building.md`, "The first run on a real Mac"). Then the most common doubt becomes something the reader can act on.
3. **Add a scannable "Works with" grid.** SoundFlow shows integrations as tiles. SonicFlow's version support is spread over five FAQ paragraphs. Make one compact table with these columns: app, versions, how it drives it (SDK, menus and keys, OSC) and status. For example: Pro Tools 2023.3+ through the SDK and menus; Logic Pro 11–13; Live 11–12 plus AbletonOSC; Cubase and Nuendo; RX 10–12. Put it right after the hero.
4. **Put the decisive comparison rows first and keep each cell to one sentence.** The first table mixes price, account and pack counts with long qualifiers. Lead with the five rows a switcher decides on: price, account, offline use, Stream Deck and phone, and runs inside Pro Tools. Add an honest "Stay with SoundFlow if…" line: you need Windows, the in-Pro Tools panel, Session Assistant, a store and forum, or a shipped, supported product. The table already holds these facts, but they're hard to find in long cells.
5. **Answer the switcher questions that are still missing.**
   - "What happens to my store packages and Stream Deck layouts?" Decks are rebuilt by hand, and store packages don't come across (`docs/migration.md`). The FAQ answers this only for scripts.
   - "How do I remove it?" No uninstall steps were found in `docs/user-guide.md`.
   - "Which Pro Tools features are covered?" Add Track Pin (2026.4) and Print mix once the commands below ship. Both are top SoundFlow requests (round 28).
6. **Replace the drawn deck with real pictures after the first Mac run.** SoundFlow's page is mostly screenshots. SonicFlow's hero figure says it's drawn because the app hasn't run. Once it has, show setup, a dry-run result and the editor, and keep the captions plain. Until then, keep the hero light: the page has 14 "not yet", "hasn't" or "haven't" phrases. One clear status box plus short per-claim notes would read more confidently while staying honest.

## Build list (ranked; all free)

1. **Print mix step on ExportMix (M).**
   - Fields: file name (with Next number), type (WAV, AIFF, MP3), interleaved or multiple mono, bit depth, rate ("session's rate" read from `GetSessionSampleRate`), source (a list from `GetExportMixSourceList` on 2025.6+, typed by hand before that), destination (session bounce folder or a path), offline on or off.
   - Send original enum names (`EM_WAV`, `Output`, `SR_48000`, `Bit24`, `EF_Interleaved`, `CT_PCM`, `EM_FD_SessionFolder`, `TB_True`), never numbers.
   - Give it a long timeout (minutes, not 5 s).
   - Add `GetExportMixSourceList: 128` to `Engine/PTSLCommandIDs.swift`.
   - Test on a Mac: the source name, whether `EM_FD_SessionFolder` lands in Bounced Files, and whether a version-5 header takes the new names.
2. **Pin tracks starter commands (S), for Pro Tools 2026.4+ (not 2025.10).**
   - Commands: Pin, Pin and Replace, Unpin and Scroll into View on the selected track (right-click the track name), and Pin track by name from a list.
   - Show "needs Pro Tools 2026.4" on these commands.
   - Read pin state from whether the right-click menu shows "Pin" or "Unpin".
   - There is no SDK route.
3. **Site: requirements beside the build button, a "notify me" second button, and a "Help test it" section (S).** Improvements 1 and 2.
4. **Site: a "Works with" grid and a shorter first comparison table with "Stay with SoundFlow if…" (S).** Improvements 3 and 4.
5. **Docs and FAQ: removing SonicFlow, what happens to store packages and decks, and Track Pin and Print mix once shipped (S).** Improvement 5.
6. **Correct round 28.** `docs/research/round28-forum-requests.md` and `WORKLOG.md` say pinning is "2025.10+". It is 2026.4 (left for the main session to edit).
