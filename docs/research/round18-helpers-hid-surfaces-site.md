# Round 18 research: selection and counter helpers, X-keys, sf.surfaces, buffer size, AbletonOSC, SoundFlow's site

Written 14 to 15 December 2026. Nothing in `/home/user/sonicflow` was changed except this file.

Every fact is marked **[read: source]** (seen on that page or file) or **[inferred]**. "[read: repo]" means SonicFlow's own source. SonicFlow is free for everyone, forever: nothing here proposes a tier, plan or trial. SoundFlow's prices appear only as comparison facts.

Round 17's report (`round17-search-clips-onboarding-site.md`) is not repeated here. This report adds to it.

**Repo state when this was written** [read: repo, `git log`, `git status`]:
- Round 17's item 1, the probe recipes, is committed (`db7789f`). `sonicflow-cli probe` has nine recipes, among them `pt-edit-window`, which covers "The counters and the selection Start, End and Length fields" [read: repo, `Engine/Probes.swift:61-62`].
- AudioSuite in the compat layer is being built (uncommitted changes to `Engine/SoundFlowScript.swift` and `ScriptAPI/SoundFlowCompat.swift`).
- SoundFlow's selection and counter calls are still on the importer's "missing" list [read: repo, `Engine/SoundFlowScript.swift:12-15`].

---

## 1. SoundFlow's selection and counter helpers for Pro Tools

### The methods, from SoundFlow's API reference
All of these are on `sf.ui.proTools` (interface `AxProTools`). Each has four overloads: no arguments, `(args)`, `(args, errorMessage)` and `(args, errorCallback)` [read: https://soundflow.org/docs/api/interfaces/axprotools].

| Method | Args type | Returns |
|---|---|---|
| `selectionGet` | `GetSelectionActionArgs` | `GetSelectionResult` |
| `selectionGetInSamples` | `GetSelectionInSamplesActionArgs` | `GetSelectionInSamplesResult` |
| `selectionSet` | `SetSelectionActionArgs` | `SetSelectionResult` |
| `selectionSetInSamples` | `SetSelectionInSamplesActionArgs` | `SetSelectionSamplesResult` |
| `selectionSetTimecode` | `SetSelectionInTimecodeActionArgs` | `SetSelectionInTimecodeResult` |
| `selectionGetInfo` | `GetSelectionInfoActionArgs` | `GetSelectionInfoResult` |
| `selectionDoStartAndEndOfSelection` | `DoStartAndEndOfSelectionActionArgs` | `DoStartAndEndOfSelectionResult` |
| `mainCounterSetValue` | `MainCounterActionArgs` | `MainCounterResult` |
| `mainCounterDoWithValue` | `DoMainCounterActionArgs` | `DoMainCounterResult` |
| `getCurrentTimecode` | `GetCurrentTimecodeActionArgs` | `GetCurrentTimecodeResult` |
| `nudgeSet` | `SetNudgeValueActionArgs` | `SetNudgeValueResult` |

There is no `getMainCounterValue`. Scripts read the counter with `getCurrentTimecode().stringValue` or the `counterDisplay.mainCounter` element (below) [read: axprotools index; forum threads below].

**Every args type** has the optional `executionMode: "Foreground" | "Background"`, `onCancel: "ThrowError" | "Abort" | "Continue"` and `onError: "ThrowError" | "Continue"` [read: each interface page under https://soundflow.org/docs/api/interfaces/]. **Every result** has `success`, `error` and `userCancelled`. The rest, per type [read: the interface pages named]:

- **`GetSelectionResult`**: `selectionStart`, `selectionEnd`, `selectionLength`, `mainCounter`, all `string | null`. Args: none beyond the common three [read: …/getselectionresult, …/getselectionactionargs].
- **`GetSelectionInSamplesResult`**: `selectionStart`, `selectionEnd`, `selectionLength`, all `Int64 | null`. Args add `skipCounter?: boolean` [read: …/getselectioninsamplesresult, …/getselectioninsamplesactionargs].
- **`SetSelectionActionArgs`**: `selectionStart?`, `selectionEnd?`, `selectionLength?`, `mainCounter?`, all `string` [read: …/setselectionactionargs].
- **`SetSelectionInSamplesActionArgs`**: the same four as `Int64 | null`, plus `skipCounter?: boolean` [read: …/setselectioninsamplesactionargs].
- **`SetSelectionInTimecodeActionArgs`**: the same four as `string`, plus `skipCounter?` [read: …/setselectionintimecodeactionargs].
- **`MainCounterActionArgs`**: `targetValue?: string`. **`MainCounterResult`** adds `oldValue: string | null`, the mode it was in [read: …/maincounteractionargs, …/maincounterresult].
- **`DoMainCounterActionArgs`**: `targetValue?: string`, `action?: () => void`, `skipCounter?: boolean`. The result has only the common three [read: …/domaincounteractionargs, …/domaincounterresult].
- **`GetCurrentTimecodeResult`**: `stringValue: string | null` and `source: "MainCounter" | "MTC" | null` [read: …/getcurrenttimecoderesult].
- **`GetSelectionInfoResult`**: booleans `hasCrossFade`, `hasEndFade`, `hasStartFade`, `hasFades`, `hasFullClip`, `hasPartialClip`, `isClipMuted`, `isEmpty`, `isPureEmptySpace` [read: …/getselectioninforesult].
- **`DoStartAndEndOfSelectionActionArgs`**: `doStartAction`, `doEndAction` (functions), `markLength?: Int64`, `skipCounter?` [read: …/dostartandendofselectionactionargs].
- **`SetNudgeValueActionArgs`**: `value?: string` [read: …/setnudgevalueactionargs].

`skipCounter` most likely means "the counter is already in Samples, don't switch it" [inferred from its presence only on the sample and timecode calls and on `mainCounterDoWithValue`].

### How scripts use them
- **Get in the counter's format.** `selectionGet()` returns strings in whatever mode the main counter shows. A staff script wraps it in `mainCounterDoWithValue({ targetValue: "Min:Secs", action: () => { len = sf.ui.proTools.selectionGet().selectionLength.trim(); } })`, then splits `"M:SS.mmm"` [read: https://forum.soundflow.org/-10426]. The `.trim()` suggests the strings carry padding spaces [inferred].
- **Get in samples.** `selectionGetInSamples().selectionStart` used as a number [read: https://forum.soundflow.org/-2839]. Scripts wrap the values in `Number(...)` before adding to them [read: https://forum.soundflow.org/-2536].
- **Set in samples.** `selectionSetInSamples({ selectionStart: Number(s.selectionStart) - oneSec, selectionEnd: Number(s.selectionEnd) + oneSec })` [read: -2536].
- **Set only the length.** `selectionSetInSamples({ selectionLength: 57 })` then Edit > Cut. Staff: "it's the 0 values in the other fields that are tripping the command up … provide the value to the Selection Length property and leave everything else blank" (January 2024) [read: https://forum.soundflow.org/-11701]. So fields left out are not touched [inferred].
- **Set in the counter's format.** `selectionSet({ selectionLength: "0:03.500" })` (Min:Secs) and `selectionSet({ selectionLength: '00:00:03:00' })` (Timecode) [read: https://forum.soundflow.org/-8141; https://forum.soundflow.org/-927].
- **Save and restore.** `const { selectionStart, selectionEnd } = sf.ui.proTools.selectionGet();` … `sf.ui.proTools.selectionSet({ selectionStart, selectionEnd });` [read: -8141].
- **Switch the counter.** `mainCounterSetValue({ targetValue: value })` toggling between `"Min:Secs"` and `"Bars|Beats"` by testing `getCurrentTimecode().stringValue` for a `|` [read: https://forum.soundflow.org/-3123].

### The steps they perform in Pro Tools
SoundFlow never documents the steps. From the pieces:
1. **Counter mode** comes from the View menu: a staff script does `sf.ui.proTools.getMenuItem('View', 'Main Counter', mode).elementClick()` with modes `"Min:Secs"` and `"Bars|Beats"` [read: https://forum.soundflow.org/-8199]. "Samples" is a mode name scripts pass [read: round 17, -2464]. "Timecode" and "Feet+Frames" are [inferred] from Pro Tools' counter modes. The menu click is most likely what `mainCounterSetValue` does [inferred].
2. **`mainCounterDoWithValue`** switches to `targetValue`, runs `action`, and switches back to the old mode [inferred from its args, `MainCounterResult.oldValue`, and the staff use in -10426].
3. **`selectionGetInSamples`** switches to Samples, reads the three Edit Selection fields, and switches back unless `skipCounter` [inferred; staff said in 2022 that SoundFlow "needs to be in Samples mode to keep track of the current selection", round 17 -6880].
4. **Setting a field** is a click and typing. The Main Counter field "is not settable" through Accessibility, so scripts `elementClick()` it, then type and press Return [read: https://forum.soundflow.org/-6766]. Another staff script clicks Edit Selection Length, presses `numpad equals` to clear it, then `elementSetTextFieldWithAreaValue({ value: "00:00:01:00", useMouseKeyboard: true })` and Return [read: https://forum.soundflow.org/-10986]. A staff Min:Secs setter clicks the field and types each part from the right, pressing Left before each [read: -6766].
5. Avid's own way: click Edit Selection Start, type, press Slash to move to End [read: search summary of https://apps.avid.com/proToolsFirstHelp/version12.0/enu/Pro%20Tools%20First%20Help/ed3.selections.25.12.html, not opened].

### The Edit window's counter elements in Accessibility
Paths quoted from SoundFlow scripts and API:
- `sf.ui.proTools.mainWindow.counterDisplay` is an `AxPtCounterDisplay` [read: https://soundflow.org/docs/api/interfaces/axptmainwindow].
- **`AxPtCounterDisplay` has typed properties `mainCounter`, `editSelectionStart`, `editSelectionEnd` and `editSelectionLength`** [read: https://soundflow.org/docs/api/interfaces/axptcounterdisplay]. So SoundFlow models exactly these four fields.
- The raw AX group is titled **"Counter Display Cluster"**: `sf.ui.proTools.mainWindow.groups.whoseTitle.is("Counter Display Cluster").first.textFields.whoseTitle.is("Main Counter")` [read: -6766].
- Text field titles seen in scripts: **"Main Counter"** [read: -6766, -7098] and **"Edit Selection Length"** [read: -10986]. **"Edit Selection Start"** and **"Edit Selection End"** are still [inferred], now from the typed property names above. No script found uses them.
- Reading the main counter: `sf.ui.proTools.mainWindow.counterDisplay.mainCounter.value.invalidate().value` [read: -2536].
- Buttons in the same cluster: **"Main Counter selector"** (a pop-up with "Show Sub Counter") and **"Sub Counter selector"** (a pop-up of modes) [read: -8199].
- The Sub Counter's label is a static text whose value is "Sub" [read: -8199].
- Nearby groups: `mainWindow.gridNudgeCluster.popupButtons.whoseTitle.is("Grid Value")` [read: -8199]; **"Cursor Tool Cluster"** holds the **"Link Timeline and Edit Selection"** button, whose value reads `'Selected'` when on [read: -2536].

### Newer route (not for SonicFlow)
SoundFlow also reads the selection through Avid's scripting SDK: `sf.app.proTools.getTimelineSelection({ timeScale: "Samples" })` returns `inTime`, `outTime`, `playStartMarkerTime`, pre- and post-roll fields. Staff asked in December 2024 for a playhead property, so the SDK has no counter value [read: https://forum.soundflow.org/-14063]. SonicFlow doesn't connect to Avid's SDK [read: repo, `Engine/SoundFlowScript.swift:23`].

---

## 2. X-keys and HID keypads

### What SoundFlow supports
- **A "HID" trigger type.** "To use Xkeys as triggers, use the "HID" trigger type." Staff (March 2020): "SoundFlow has support for a few Xkeys products, XK-60, XK-80 are tested by us" [read: https://forum.soundflow.org/-1710/how-can-i-use-xkeys-with-sf].
- **Setup:** create an HID trigger and "record a keypress" [read: -1710]. There is no docs page: `soundflow.org/docs/triggers/hid` is 404, and the only trigger doc is Keyboard [read: fetch, 15 December 2026].
- **History** [read: https://soundflow.org/changelog]:
  - 3.1.0 (18 October 2019): "Implement Aimos HID controller support";
  - 3.6.0 (17 April 2020): "Generic HID implementation";
  - 3.7.0 (11 May 2020): "Add support for Xkeys Xk-24" and "Complete support for Xkeys Xk-24. Now works";
  - 4.1.3 (2020): "Various bugfixes around HID devices and add back XK-60/80 support";
  - 4.1.5 (20 October 2020): reverted 4.1.3's HID changes "as it regressed Xkeys Xk-24 for some users".
- **XK-16 Stick:** "preliminary support". The user saw keys numbered 1, 5, 9, 13, 2, 6, … across the top row, the side switch unmapped and no LEDs. Staff: "Xkeys documentation is super confusing" and "Xkeys reports different devices with the same device identifiers" (March 2020) [read: -1710]. That numbering is the report's column order shown as rows [inferred from §2 report layout below].
- **No key up actions** from keyboard triggers; staff thought HID might allow it (2021) [read: https://forum.soundflow.org/-5339].
- No changelog entry after 2020 mentions X-keys [read: changelog, searched "Xkeys", "X-keys", "HID"].

### P.I. Engineering's IDs (primary sources)
- **Vendor ID 0x05F3**, "PI Engineering, Inc." [read: http://www.linux-usb.org/usb.ids, version 2026.11.25]. P.I. Engineering's own docs: "VID 05f3h or 1523" [read: XK-24 report, below] and udev rules `ATTRS{idVendor}=="05f3"` [read: https://raw.githubusercontent.com/piengineering/X-keys_Linux/master/udev-Rules/61-xkeys.rules.txt]. **The value round 17 gave from memory is right.**
- usb.ids lists only a few X-keys products (the switch interface 0x0232, 0x0261, 0x0264) [read: usb.ids]. So use P.I. Engineering's SDK docs for product IDs.

Product IDs from P.I. Engineering's SDK documentation, `PI-Engineering-SDK/Documentation/pages/*Data Report.htm` [read: https://raw.githubusercontent.com/piengineering/PI-Engineering-SDK/main/Documentation/index.htm and the pages below]. Each model has up to four PIDs, one per USB mode:

| Model | PID #1 | PID #2 | PID #3 | PID #4 | Factory default |
|---|---|---|---|---|---|
| XK-24 | 0x0403 | 0x0404 | 0x0405 | 0x04E1 | #3 (0x0405) |
| XK-80 | 0x0441 | 0x0442 | 0x0443 | 0x04E2 | #1 (0x0441) |
| XK-60 | 0x0461 | 0x0462 | 0x0463 | 0x04E6 | #1 (0x0461) |
| XK-3 foot pedal | 0x0438 | 0x0439 | 0x043A | 0x04E8 | #1 (0x0438) |
| XK-3 (discontinued) | 0x042C | 0x042D | 0x042E | — | — |

[read: "X-keys XK-24 Data Report.htm", "X-keys XK-80 XK-60 Data Report.htm", "X-keys XK-3 Foot Pedal Data Report.htm"]. The Linux udev file names XK-24 0x0405, XK-80 0x0441 and XK-128 0x04CE [read: 61-xkeys.rules.txt].

- **Input reports only come from PID #1 and PID #3.** "This report is available only in PID #1 and PID #3." PIDs #2 and #4 are "Hardware Mode", where macros stored on the device type keys by themselves [read: XK-24 and XK-80 pages]. So SonicFlow should match #1 and #3 and, for #2 and #4, say "this keypad is in Hardware Mode" [inferred].
- The data endpoint is "Consumer Usage Page Input and Output (Hid Usage Page 12, Hid Usage 1)", that is usage page 0x000C, usage 1 [read: XK-24 page]. The same device also shows keyboard, mouse or joystick interfaces [read]. Matching usage page 0x0C, usage 1 opens only the data interface [inferred].
- "The XK-80 and XK-60 are identical products from a developer's point of view. The XK-60 just has key blockers added." [read: XK-80/60 page]

### Report layout
All bytes counted from 1, as P.I. Engineering numbers them. "The first byte of the report is reserved for the Report ID (note some non PC operating systems may omit the Report ID)" [read: "Data Report Description Overview.htm"]. On macOS the callback most likely gets the report without byte 1, so a parser should take 32 or 33 bytes [inferred].

**Input, "General Incoming Data"** [read: each page]:
- **XK-24** (33 bytes): byte 1 = 0; byte 2 = Unit ID; byte 3 = PS (program switch, 0 or 1); bytes 4-7 = columns 1-4; bytes 8-11 = time stamp; rest reserved. In byte 4, bits 1-6 are Keys 0-5, so each column byte holds six keys top to bottom. The keys are numbered 0-5, 8-13, 16-21, 24-29 (column × 8 + row). The descriptor report gives "Max Columns 4, Max Rows 6".
- **XK-80/60** (33 bytes): bytes 4-13 = ten columns. "Bits 1 to 8 correspond to the keys from top to bottom respectively of each column. For example a value of 3 in Byte 4 indicates that keys 0 and 1 are pressed." PS is 0 or 1, or 2 or 3 when the report was asked for with Generate Data. Time stamp bytes 14-17.
- **XK-3 foot pedal** (33 bytes): byte 4, "Bit 1=0, bit 2=left pedal, bit 3=middle pedal, bit 4= right pedal". Time stamp bytes 20-23.
- In all of them, bit 1 is the lowest bit: the overview's example is "00010001 is converted into a decimal value of 17" [read: overview]. So the left pedal is 0x02, middle 0x04 and right 0x08 [inferred].
- A report holds the whole key state, not a single event. Key down and up come from comparing with the last report [inferred].
- Byte 3 also identifies other replies. Descriptor data has 214 there, custom data 224 and a dongle check 193 [read: XK-24 page]. So treat byte 3 values 0 to 3 as key data and ignore others [inferred].

**Output** (36 bytes, first byte 0 = report ID) [read: XK-24 and XK-80 pages]:
- **Generate Data**: `0, 177`. It makes the device send its current state. That is useful right after connecting.
- **Backlight per key**: `0, 181, index, state`, where state 0 = off, 1 = on, 2 = flash.
  - XK-24: index as numbered above, plus 32 for bank 2 (the second colour).
  - XK-80: index 0-79 ("0-7 is 1st column"), plus 80 for bank 2.
- **Bank intensity**: `0, 187, bank1, bank2` (0-255).
- **Green and red LEDs**: `0, 179, 6 or 7, state`.
- **Flash speed**: `0, 180, freq` (1 fast to 255 slow).
- Commands marked as EEPROM writes (Set Unit ID, Save Backlight State, Change PID) are limited to "50,000 writes". Never send them in a loop.

### Other sources
- P.I. Engineering publishes a Swift macOS sample (`piengineering/XkeysOSX`), "a console app written in Swift that demonstrates reading from and writing to an X-keys XK-24" [read: https://raw.githubusercontent.com/piengineering/XkeysOSX/master/README.md]. It is worth reading before writing the Mac side.
- Linux needs the udev file "to address descriptor conflicts for the XK-24, XK-80, and XK-128" [read: X-keys_Linux README]. That doesn't affect the Mac.

---

## 3. SoundFlow's `sf.surfaces` scripting API

### From the API reference
- `sf.surfaces` is an `AxSurfaces`. The root also has `sf.decks: AxDecks` and `sf.devices: AxDevices` [read: https://soundflow.org/docs/api/interfaces/automationrootapi].
- **`AxSurfaces`**: `get(path: string): AxSurface` [read: https://soundflow.org/docs/api/interfaces/axsurfaces].
- **`AxSurface`** [read: https://soundflow.org/docs/api/interfaces/axsurface]:
  - properties `surfaceId` and `defaultInstance: AxSurfaceInstance`;
  - `getInstance(instanceKey: string): AxSurfaceInstance`;
  - `getAllLoadedInstances(): AxSurfaceInstance[]`;
  - `setStateForAll(stateChangeObj: any): void`.
- **`AxSurfaceInstance`** [read: https://soundflow.org/docs/api/interfaces/axsurfaceinstance]:
  - properties `instanceKey`, `fullInstanceId`, `state: any`, `surface: AxSurface`;
  - `setState(stateChangeObj: any)`, `setDefaultState(stateChangeObj: any)`, `setFormStateIn(propertyName: string, propertyValue: any)`;
  - `show(args?)` and `hide(args?)`, whose args have only the common three fields [read: …/surfaceinstanceshowactionargs, …/surfaceinstancehideactionargs].
- `AxDevices` lists only `streamDeck` [read: https://soundflow.org/docs/api/interfaces/axdevices].

### Used in scripts but not in the typed reference
- `sf.surfaces.get('user:…:…').open({ device: sf.devices.mobile.getByDeviceId(id) })` opens a surface on a given phone [read: https://forum.soundflow.org/-5045].
- In a surface's script, `event.surface` is the `AxSurfaceInstance` that ran it. It has `.device` and `.surface`, and `event.fullInstanceId` encodes the device id [read: -5045].
- The staff "withSurface" pattern: remember `currentInstance.device` and `currentInstance.surface`, open another surface on that device, run the callback, then reopen the original in `finally` [read: -5045].
- Surface ids look like `user:<user id>:<surface id>` [read: -5045].

### From the changelog [read: https://soundflow.org/changelog]
- 4.2.0 (24 February 2021):
  - "Surface Templates & Presets";
  - "Select surface presets from mobile devices";
  - ""Open Surface" macro, and support for mobile device names";
  - "Add isVisible property on an AxSurfaceInstance";
  - "Control Mobile Devices from scripts, set them to show Surfaces, control Surface Lifecycles";
  - "Programmatically control surface instances on macOS and mobile devices with .hide() and .close()".
- 5.9.0 (23 October 2024): "Surfaces had stopped being able to pick lifecycle scripts. This is now fixed".
- A later entry: "Optimize the speed of large surfaces state-setting".

### Limits, in staff words
- Passing values between scripts: use `globalState.myVariable = "My Value"` (2021) [read: https://forum.soundflow.org/-5890].
- "SoundFlow Developers (users having gone through our Developer Program) have access to creating custom surfaces with dynamic logic". The program "is for developers interested in developing apps on our platform intended for sale through the SoundFlow Store" (2023) [read: https://forum.soundflow.org/-11116].
- No public example of `setState` was found [read: two searches, no hits]. What keys `stateChangeObj` takes is [unverified]. It is most likely the names surface elements bind to [inferred].

### SonicFlow compared
- SonicFlow scripts have `showDeck(deck, device)` and `state.set(key, value)` [read: repo, `ScriptAPI/Prelude.swift:109,119`].
- The compat layer has `globalState` [read: repo, `ScriptAPI/SoundFlowCompat.swift:456`]. It has no `sf.surfaces` and no `event.surface` [read: repo, grep].
- Surface presets already exist, and every phone sees the same choice [read: WORKLOG round 17].
- So `sf.surfaces.get(id).open({device})` and `instance.setState({...})` map onto `showDeck` and `state.set` [inferred]. That needs a rule for how a SoundFlow surface id maps to a SonicFlow surface.

---

## 4. Buffer size in Logic Pro and Ableton Live

### Logic Pro: does I/O Buffer Size need Apply?
- **Apple doesn't say.** The current Devices page describes the "I/O Buffer Size pop-up menu" with no mention of Apply. Separately, it lists an "Apply button: Reloads the audio driver with any adjustments made to settings in this window." [read: https://support.apple.com/guide/logicpro/audio-devices-settings-lgcpbb81aca5/mac, fetched 15 December 2026].
- Apple's how-to ends at "Choose the buffer size from the I/O Buffer Size pop-up menu. Logic Pro shows the resulting latency under the I/O Buffer Size menu." It has no Apply step [read: https://support.apple.com/en-us/105040].
- The Logic 9.1.6 and 10.1 guides don't mention Apply on this pane [read: https://help.apple.com/logicpro/mac/9.1.6/help/English.lproj/en/logicpro/usermanual/chapter_44_section_4.html; https://help.apple.com/logicpro/mac/10.1/en.lproj/lgcpbb81aca5.html].
- A Packt book on Logic 10.6 is quoted as saying "if you make any changes in this tab, you need to click the Apply button" [search summary only; the page returned 403].
- **For the command:** choose the size, then click Apply if it exists and is enabled, then read the latency text back [inferred]. The `logic-audio-settings` probe will show whether Apply turns on after a change [read: repo, `Engine/Probes.swift:77`].

### Ableton Live 12: the control names
- Ableton's manual names **"the In/Out Sample Rate chooser in the Audio Settings"** [read: https://www.ableton.com/en/live-manual/12/managing-files-and-sets/].
- It says "Audio buffer controls are found in the Audio tab of Live's Settings, and vary depending on the type of hardware you're using." [read: https://www.ableton.com/en/live-manual/12/midi-fact-sheet/]. **No Live 12 manual page uses "Buffer Size"** [read: every chapter listed at https://www.ableton.com/en/live-manual/12/, searched for "Buffer Size" and "buffer size"].
- Ableton's help articles return 403 to fetches. Search summaries of them say:
  - "On Windows, the Buffer Size or Sample Rate in the Audio tab of Ableton Live's Preferences may appear greyed out";
  - a macOS article (as of Live 11.3.25) puts buffer size under "Preferences → Audio → Latency".

  [search summaries of https://help.ableton.com/hc/en-us/articles/209072289 and https://help.ableton.com/hc/en-us/articles/5266527910812, not read]
- The manual's Audio section mentions the "Driver Type" drop-down and "sample rate and latency settings" [read: https://www.ableton.com/en/live-manual/12/first-steps/].
- **For the command:** look for a control titled "Buffer Size" under a "Latency" heading on the Audio tab, and fall back to stopping with a message. Run the `live-audio-settings` probe before trusting either [inferred].

---

## 5. AbletonOSC

Read from the README and the source on the `master` branch [read: https://raw.githubusercontent.com/ideoforms/AbletonOSC/master/README.md, …/abletonosc/song.py, …/view.py, …/handler.py, …/osc_server.py, …/constants.py].

### Ports and replies
- It listens on **11000** and replies on **11001**, to the sender's IP [read: README; `constants.py`: `OSC_LISTEN_PORT = 11000`, `OSC_RESPONSE_PORT = 11001`].
- **A reply goes to the same address as the query.** `process_message` sends the return value to `message.address` [read: `osc_server.py:87-98`].
- Errors go to `/live/error` [read: README].

### The four addresses
- **`/live/song/get/track_names`**
  - Query args: none, or **`index_min, index_max`**. "Query track names (optionally, over a given range)" [read: README].
  - The code uses `range(index_min, index_max)`, so **the max is exclusive**. `-1` as max means "to the end" [read: `song.py:101-108`].
  - The reply is one argument per name, all on `/live/song/get/track_names`. The README's example is `('1-MIDI', '2-MIDI', '3-Audio', '4-Audio')` [read].
  - It covers `song.tracks` only: no return tracks or main track [read: code].
- **`/live/view/set/selected_track`**: one argument, `track_index`, "first track = 0". It sets `song.view.selected_track = song.tracks[index]` and sends no reply [read: README; `view.py`].
- **`/live/view/get/selected_track`**: no args. It replies `track_index` (from 0) on the same address [read: README; `view.py`].
  - It uses `list(song.tracks).index(selected_track)`. When a return or the main track is selected, that raises an error, so no index is sent and most likely `/live/error` is sent instead [inferred from the code].
- **`/live/view/start_listen/selected_track`**
  - Replies are sent to `/live/view/get/selected_track` with the index [read: `handler.py:69-70`, `osc_address = "/live/%s/get/%s"`].
  - **The current value is sent at once** when listening starts ("Immediately send the current value") [read: `handler.py`].
  - `/live/view/stop_listen/selected_track` stops it [read: README].
- **Round 17's open question is answered:** the listener replies on `/live/view/get/selected_track` with one int from 0 [read].

### Cue points (markers)
| Address | Args | Reply | Source |
|---|---|---|---|
| `/live/song/get/cue_points` | none | **flat pairs**: `name, time, name, time, …` | [read: README; `song.py:241-245`] |
| `/live/song/cue_point/jump` | `cue_point`: an int index, or a string name | none | [read: README; `song.py:247-256`] |
| `/live/song/cue_point/add_or_delete` | none | none: adds a cue point at the cursor, or deletes the one there | [read: README; calls `set_or_delete_cue`] |
| `/live/song/cue_point/set/name` | `index, new_name` | none | [read: README; `song.py:259-264`] |
| `/live/song/jump_to_next_cue` | none | none | [read: README] |
| `/live/song/jump_to_prev_cue` | none | none | [read: README] |

- **`time` is in beats** [inferred: Live's `CuePoint.time` is song time in beats; the README doesn't say].
- **Jump by name** loops over every cue point and jumps on each exact match, so with repeated names the last one wins [read: code]. Jump by index is the safer route [inferred].
- **No listener for cue points** is listed or registered [read: README and `song.py`]. A Markers list needs a Refresh, or a re-query after add or rename [inferred].
- `/live/song/get/current_song_time` and its `start_listen` give the playhead [read: `song.py:57`, `properties_rw`].

### What SonicFlow has
- Ableton Live over OSC 1.2.0 has Tracks, Select track and Refresh track names, and lights the selected track [read: CHANGELOG].
- **It has no cue point commands** [read: repo, `grep cue_point Packs` finds none].
- An OSC feedback rule with `"list": true` keeps all of a reply's arguments as one flat list [read: CHANGELOG]. Cue points need the flat list cut into name-and-time pairs.

---

## 6. SoundFlow's site and onboarding today

Fetched 15 December 2026.
- **Nothing new since round 17.**
  - The home page is again 161,628 bytes and opens with the same text: nav, "The future of automation is here", the 6.1 and 6.0 news cards, "Create more. Click less." [read: https://soundflow.org/].
  - The newest changelog entry is still **6.2.4, 7 July 2026** (Nuendo 15, universal `sfcli`, `sfeucon` and `sfpace`, CPU fixes) [read: https://soundflow.org/changelog].
  - The news page's newest card is "SoundFlow 6.0 Released" [read: https://soundflow.org/news].
- **No new product names** on those pages [read].
- **Prices, comparison facts only**, all unchanged [read: https://soundflow.org/pricing/personal, …/business]:
  - SoundFlow Free; SoundFlow AI $10 / month; SoundFlow Pro $12 / month; SoundFlow Pro AI $20 / month; the first 30 days free;
  - Business $249 / user / year; Business AI "Coming soon"; Enterprise "Ask for a quote".
- SonicFlow's site needs no change for SoundFlow's sake [inferred].

---

## 7. Gaps and build list for round 19

### What SonicFlow has now
From CHANGELOG Unreleased and README:
- Probes (new);
- Pro Tools Search commands;
- window configurations by name;
- script templates;
- keys from a list, with the selected item lit;
- surface presets;
- the script and editor tours;
- Stream Decks (including Modules) over HID;
- phone surfaces;
- OSC with feedback;
- a SoundFlow importer with `globalState` and track helpers.

### Still missing, from this research
- Selection and counter calls (§1).
- Any HID keypad but Stream Deck (§2).
- `sf.surfaces` and `event.surface` in imported scripts (§3).
- Live markers (§5).
- Logic and Live buffer size commands (§4).
- Clip loops (round 17).

### Ranked build list
"Linux" means it can be built and tested here. "Mac" means a real Mac must confirm it.

**1. Selection and counter helpers (M). Linux, with the Mac to confirm.**
- **Why:** imported scripts that save and restore the selection, or switch the counter, fail today. It is also the base for item 5.
- **Build:**
  - Compat calls with SoundFlow's exact names and result fields from §1:
    - `selectionGet` → strings and `mainCounter`;
    - `selectionGetInSamples` → numbers;
    - `selectionSet` and `selectionSetInSamples` → touch only the fields given, as staff describe for length-only;
    - `selectionSetTimecode`;
    - `mainCounterSetValue` → `{ oldValue }`;
    - `mainCounterDoWithValue({ targetValue, action })` → restore in `finally`;
    - `getCurrentTimecode` → `{ stringValue, source: "MainCounter" }`.
  - Steps:
    - read the mode from `Counter Display Cluster` > "Main Counter";
    - switch with View > Main Counter > `<mode>`;
    - read fields by title "Edit Selection Start", "End" and "Length", and fall back to the cluster's text fields in order;
    - set a field by clicking it, typing and pressing Return.
  - Native script helpers too, such as `proTools.selection()` and `proTools.withCounter("Samples", fn)`.
  - Take them off `SoundFlowScript.missing`.
- **Files:**
  - `ScriptAPI/SoundFlowCompat.swift`, `Engine/SoundFlowScript.swift`;
  - a portable `Engine/ProToolsCounter.swift` for parsing (Samples, Min:Secs, Timecode, Bars|Beats strings, padding);
  - Tests in `Tests/ScriptAPI/` and `Tests/CoreTests`, against a stand-in Counter Display Cluster tree.
- **Check on a Mac:** run the `pt-edit-window` probe first.
  - the Start and End field titles;
  - whether typing replaces a field's value;
  - the View > Main Counter item titles ("Feet+Frames"?);
  - whether the counter strings have padding.

**2. X-keys keypads as triggers (M). Linux protocol; hardware to confirm.**
- **Why:** post editors use X-keys, SoundFlow supports them, and the IDs and report layout are now from P.I. Engineering's own docs (§2).
- **Build:**
  - `Triggers/XKeysProtocol.swift`, beside `StreamDeckProtocol.swift`:
    - vendor 0x05F3;
    - a model table with the PIDs, rows, columns and key stride from §2 (XK-24 4×6 stride 8, XK-60/80 10×8, XK-3 three pedals);
    - parse a 32- or 33-byte report into pressed keys;
    - diff it with the last report to get down and up;
    - map column-major indices to row-major grid positions;
    - build output reports for Generate Data and per-key backlight on, off and flash.
  - A trigger input such as `keypad(model, unitID, key)` in `Engine/Models.swift` and `Triggers/TriggerResolver.swift`, with down and up.
  - Mac side in `Triggers/Mac/MacInputs.swift`:
    - an `IOHIDManager` matching vendor 0x05F3 and usage page 0x0C, usage 1;
    - send Generate Data on connect;
    - for PIDs #2 and #4, report "Hardware Mode, no key data".
  - Key lights follow state rules as Stream Deck keys do, through the backlight report.
- **Tests:** byte-level parsing for each model, the diff, the index mapping, output bytes, and the trigger resolution.
- **Site:** drop "HID keypads" from "not yet" once tried.
- **Check on a Mac:**
  - whether the report arrives with or without the leading 0;
  - whether Input Monitoring is asked for;
  - the backlight with a real XK-24.

**3. Live markers over OSC (S). Linux, e2e.**
- **Why:** markers are the other half of "pick by name" for Live, and AbletonOSC already has every call (§5).
- **Build:**
  - Ableton Live over OSC 1.3.0:
    - a **Markers** deck filled from `/live/song/get/cue_points`, each key jumping by index (`/live/song/cue_point/jump` with an int);
    - Next marker, Previous marker, Add or delete marker;
    - Refresh markers.
  - An OSC feedback option to turn a flat reply into objects, e.g. `"list": { "fields": ["name", "time"] }`, so list keys get `{{item.name}}`.
- **Files:**
  - `Engine/OSCFeedback.swift`;
  - `Packs/ableton-live-osc/` (commands, deck, `pack.json`);
  - `scripts/make-starter-packs.py` if that pack is generated;
  - `Tests/Surface/e2e-osc.js`: the stand-in Live sends three cue points, press the second, check `/live/song/cue_point/jump 1`.
- **Check on a Mac:** cue point order and the time unit with real Live.

**4. `sf.surfaces` and `event.surface` in imported scripts (S/M). Linux.**
- **Why:** surface scripts are a common SoundFlow pattern, such as opening a surface on the phone that pressed, or setting a surface's state (§3). SonicFlow already has the pieces: `showDeck`, `state.set` and presets.
- **Build:**
  - In compat:
    - `sf.surfaces.get(id)` returns an object with `open({ device })`, `setStateForAll(obj)`, `defaultInstance` and `getInstance(key)`;
    - an instance has `setState(obj)`, which writes each key with `state.set`, and `show()` and `hide()`.
  - Map SoundFlow surface ids through an import table the user fills, as `runCommand` ids are handled now.
  - Give surface-run scripts an `event.surface` with `.device` and `.surface`.
  - `report` lines for anything else, such as `setFormStateIn`.
  - A native `surfaces.setState(surface, obj)` helper in `Prelude.swift`.
- **Files:** `ScriptAPI/SoundFlowCompat.swift`, `ScriptAPI/Prelude.swift`, `Engine/SoundFlowScript.swift`, `Tests/ScriptAPI/soundflow*.test.js`.
- **Check on a Mac:** none beyond the phone e2e. `sonicflow-cli serve` can run it.

**5. For each selected clip (L). Linux model tests; Mac to confirm.**
- Unchanged from round 17's item 3, but now on top of item 1.
- **Build:**
  - `clipDoForEachSelectedClip` with SoundFlow's args (`action`, `onError`);
  - steps: Samples on; save the selection; Control+Tab; read the selection; stop when the start reaches the saved end or stops moving; restore the selection and the counter.
  - Use `GetSelectionInfoResult`-style checks (fades) only if the Edit window exposes them [unverified].
  - A simulated timeline test with fades, crossfades and gaps.
- **Files:** `ScriptAPI/SoundFlowCompat.swift`, a portable loop in `Engine/`, and tests.
- **Check on a Mac:** what Control+Tab selects next to fades; speed on 50 clips.

**6. Buffer size for Logic and Live (S). Linux packs; Mac to confirm.**
- **Build:**
  - **Logic** starter: Settings > Audio > Devices, "I/O Buffer Size" item "64" or starting "64 ", then Apply if present and enabled, then read the latency text.
  - **Live** starter: Command+Comma, the Audio tab, a "Buffer Size" control (under Latency). If it isn't found, stop with "Set Buffer Size on Live's Audio tab".
  - Both with Tracking and Mixing presets, like Pro Tools' (64 and 1024).
- **Files:** `scripts/make-starter-packs.py`, `Packs/logic-pro-starter/`, `Packs/ableton-live-starter/`, lint.
- **Check on a Mac:** the `logic-audio-settings` and `live-audio-settings` probes first; whether Apply is needed.

**7. AudioSuite in the compat layer:** being built this round. Not repeated here.

**8. Pro Tools track list on the phone (M). Linux; Mac to confirm.**
- **Why:** Live has a Tracks deck. Pro Tools needs one fed by a script.
- **Build:**
  - A Pro Tools starter command that reads track names into a list state key, using the importer's `selectedTrackNames`-style track header reading over all visible tracks;
  - a Tracks deck that runs Select track by name (Pro Tools Search);
  - the selected key lit from a state key the command also writes.
- **Files:** `scripts/make-starter-packs.py`, `Packs/pro-tools-starter/`, a stand-in tree test.
- **Check on a Mac:** time to read names on a 100-track session.

**9. Site and docs (S). Linux.**
- Comparison rows:
  - probes (shipped);
  - Live markers and the X-keys row once built.
- "Checked on" can move to 15 December 2026: SoundFlow's site, changelog and prices are unchanged (§6).
- `docs/script-api.md` and the importer guide should list the selection, counter and surface calls as they land.

**Which need a Mac before shipping as "works":** 1, 2 (hardware), 5, 6 and 8. Items 3 and 4 are fully testable here, except the real Live and phone check.

---

## 8. Unverified after this pass
- **Counter fields:** "Edit Selection Start" and "Edit Selection End" as AX titles. Only the typed properties `editSelectionStart` and `editSelectionEnd` were read.
- **Counter modes:** the View > Main Counter titles besides "Min:Secs", "Bars|Beats" and "Samples".
- What `skipCounter` does exactly.
- What `setState`'s object keys bind to on a SoundFlow surface.
- Whether Logic's buffer change needs Apply.
- Live's buffer control title: "Buffer Size" comes only from search summaries of Ableton help.
- **X-keys:** whether macOS strips the report ID byte, and whether opening the data interface needs Input Monitoring.
- **AbletonOSC cue points:** the unit of `time` (beats, by Live's API) and the list order.
- Avid's Edit Selection help page was seen only as a search summary.
