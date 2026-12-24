# Logic Pro default key commands

Where the Logic Pro starter's keys come from (1.2.0, 14 December 2026). Each key is Apple's U.S. preset, copied from the Logic Pro User Guide's key command tables, read as the 13.0 pages and compared with the 11.2 tables. Compared on 24 December 2026 with the key list of Logic Pro 13.0.1 on a Mac that had used Logic Pro X.

**Keys survive updates.** That Mac still had older keys for some commands, though Logic showed the U.S. set. These 13 defaults were missing or belonged to another command: Go to Left and Right Locator, Create Group, New Track With Duplicate Settings and Content, Search and Select Track (Control-Command-T was Split at Locators), Clear Solo (Option-S was Solo Lock), Loop Regions (Control-L was Convert Loops to Regions), Individual Track Zoom (Option-Command-arrows), Create Folder Stack (Shift-Command-F) and time signature (Control-Option-Shift-T was Toggle Activation of All Tracks). The pack uses menus for these in Logic 13, or `logicKey`, which reads the saved key from `KeyCommands` in Logic's settings (`com.apple.logic10`). The other keys in the pack matched.

Version differences, and what is still left out:

- Keys that differ between versions are now version-aware steps (`appVersions`), from Apple's 11.2, 12.0, 12.2, 12.3 and 13.0 tables: Smart Controls and Show Flex split at 13; Individual Track Zoom in, out and reset split at 12.3 (Control-Option-Command before, Option-Command from 12.3; 12.0 and 12.2 still use Control-Option-Command); Loop Regions splits at 13 (L before, Control-L in 13; on 12.x Control-L is Convert Loops to Regions, so it's never pressed there). Show Browser is offered on 13 only.
- Toggle Individual Track Zoom from 12.3: Apple's 12.3 and 13.0 pages give Option-Command-Z to both it and Undo History. It's offered before 12.3 only (Control-Option-Command-Z).
- Delete Unused Tracks, which two Apple pages give different keys.
- Commands whose only path is a dialog (Go to Position, Go to Marker Number, Save As, Export Track, Repeat) and destructive global edits (Discard Recording, Delete All Automation, Insert Silence, Cut Section, Repeat Section).
- Pages that couldn't be read on 14 December (rate-limited): Various Windows (zoom), Tool Menu, Mixer and Views Showing Automation.

**Sources** (each read as the 13.0 page; `og:url` is the `/13.0/mac` form of these):
- **G** = https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac
- **T** = https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac
- **TE** = https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac
- **U** = https://support.apple.com/guide/logicpro/undo-and-redo-edits-lgcp1dbd67ab/mac
- **D** = https://support.apple.com/guide/logicpro/delete-tracks-lgcp82a7a786/mac

**Notes on the keys:**
- Apple's note on G: "𝍖 indicates that the key shown is available twice on an extended keyboard, and that you must press the one on the numeric keypad."
- Keys are copied as Apple writes them. The SonicFlow column uses the pack's notation (`Actions/Mac/Input.swift` names: `num1`, `return`, `delete`, `pageup`, …).
- "11.2" marks a key that differs in Apple's 11.2 table.

| # | Command (Apple's name) | Apple key | SonicFlow keys | Menu / note | Source |
|---|---|---|---|---|---|
| 1 | Play from Selection | Shift-Space bar | `shift+space` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 2 | Rewind | Comma (,) | `,` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 3 | Forward | Period (.) | `.` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 4 | Go to Beginning | Return (↩) | `return` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 5 | Go to Left Locator | Control-Shift-Comma (,) | `ctrl+shift+,` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 6 | Go to Right Locator | Control-Shift-Period (.) | `ctrl+shift+.` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 7 | Go to Position | Slash (/) | `/` | Opens a dialog | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 8 | Set Rounded Locators/Loop by Regions/Events/Marquee and Enable Cycle/Loop | U | `u` | Sets the cycle to the selection | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 9 | Toggle Autopunch Mode | Control-Option-Command-P | `ctrl+opt+cmd+p` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 10 | Discard Recording and Return to Last Play Position | Command-Period (.) | `cmd+.` | Destructive | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 11 | Flashback Capture as Recording | Shift-R | `shift+r` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 12 | Go to Previous Marker and Set Locators | Option-Comma (,) | `opt+,` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 13 | Go to Next Marker and Set Locators | Option-Period (.) | `opt+.` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 14 | Go to Marker Number | Option-Slash (/) | `opt+/` | Opens a dialog | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 15 | Go to Marker Number 1 … 9 | 𝍖 1 … 𝍖 9 | `num1` … `num9` | One command, 9 presets; keypad | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 16 | Go to Marker Number 10 … 19 | 𝍖 Control-0 … 𝍖 Control-9 | `ctrl+num0` … `ctrl+num9` | Presets of 15 | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 17 | Create Marker for Region/Marquee Selection | Option-Shift-Apostrophe (’) | `opt+shift+'` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 18 | Delete Marker | Option-Delete (⌫) | `opt+delete` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 19 | Rename Marker | Shift-Apostrophe (’) | `shift+'` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 20 | Mute Off for All | Control-Shift-M | `ctrl+shift+m` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 21 | Clear/Recall Solo | Option-S | `opt+s` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 22 | Toggle Channel Strip Input Monitoring | Control-I | `ctrl+i` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 23 | Show/Hide Piano Roll | P | `p` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 24 | Show/Hide Browser | B | `b` | **11.2: B is Show/Hide Smart Controls** | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 25 | Show/Hide Smart Controls | Y | `y` | **11.2: B** (Y was Show/Hide Library) | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 26 | Show/Hide All Plug-in Windows | V | `v` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 27 | Show/Hide Audio File Editor | W | `w` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 28 | Show/Hide Score Editor | N | `n` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 29 | Show/Hide Colors | Option-C | `opt+c` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 30 | Open Settings | Command-Comma (,) | `cmd+,` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 31 | Project Settings | Option-P | `opt+p` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 32 | Open Key Command Assignments | Option-K | `opt+k` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 33 | Open Tempo List | Option-Shift-T | `opt+shift+t` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 34 | Show/Hide Automation | A | `a` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 35 | Toggle Selected Tracks or Channel Strips Automation Off/Read | Control-Command-O | `ctrl+cmd+o` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 36 | Toggle Selected Tracks or Channel Strips Automation Latch/Read | Control-Command-A | `ctrl+cmd+a` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 37 | Set All Tracks to Automation Off / Read / Touch / Latch | Control-Shift-Command-O / R / T / L | `ctrl+shift+cmd+o` / `r` / `t` / `l` | One command, 4 presets | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 38 | Delete All Automation on Selected Track | Control-Shift-Command-Delete (⌫) | `ctrl+shift+cmd+delete` | Destructive | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 39 | Create Group for Selected Channel Strips/Tracks | Control-Command-G | `ctrl+cmd+g` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 40 | Enable/Disable Groups | Shift-G | `shift+g` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 41 | Redo | Shift-Command-Z | `shift+cmd+z` | Edit > Redo | [U](https://support.apple.com/guide/logicpro/undo-and-redo-edits-lgcp1dbd67ab/mac) |
| 42 | Undo History | Option-Command-Z | `opt+cmd+z` | Edit > Undo History | [U](https://support.apple.com/guide/logicpro/undo-and-redo-edits-lgcp1dbd67ab/mac) |
| 43 | Save Project as | Shift-Command-S | `shift+cmd+s` | Opens a dialog | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 44 | Export Track as Audio File | Command-E | `cmd+e` | Opens a dialog | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 45 | Copy / Paste Channel Strip Setting | Option-Command-C / Option-Command-V | `opt+cmd+c` / `opt+cmd+v` | Two commands | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 46 | Next / Previous Channel Strip Setting of Focused Track | Shift-Right Bracket (]) / Shift-Left Bracket ([) | `shift+]` / `shift+[` | | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 47 | Set Nudge Value to Bar / Beat / Division / Tick / SMPTE Frame / Sample / 1 ms / 10 ms | Control-Option-M / B / D / T / F / S / 1 / 0 | `ctrl+opt+m` … `ctrl+opt+0` | One command, 8 presets | [G](https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac) |
| 48 | New External MIDI Track | Option-Command-X | `opt+cmd+x` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 49 | New Track with Duplicate Settings and Content | Option-Shift-Command-D | `opt+shift+cmd+d` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 50 | Delete Track | Command-Delete (⌫) | `cmd+delete` | Also Control-click track header > Delete Track ([D](https://support.apple.com/guide/logicpro/delete-tracks-lgcp82a7a786/mac)) | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 51 | Search and Select Track | Control-Command-T | `ctrl+cmd+t` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 52 | Rename Track | Shift-Return (↩) | `shift+return` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 53 | Hide/Show Selected Tracks; Toggle Hide View; Unhide All Tracks | Control-H; H; Control-Shift-H | `ctrl+h`; `h`; `ctrl+shift+h` | Three commands | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 54 | Toggle Track On | Option-M | `opt+m` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 55 | Create Folder Stack / Create Summing Stack / Flatten Stack | Shift-Command-F / Shift-Command-G / Shift-Command-U | `shift+cmd+f` / `shift+cmd+g` / `shift+cmd+u` | Three commands | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 56 | Open / Close Track Stack | Control-Command-Right Arrow / Left Arrow | `ctrl+cmd+right` / `ctrl+cmd+left` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 57 | Individual Track Zoom In / Out | Option-Command-Down Arrow / Up Arrow | `opt+cmd+down` / `opt+cmd+up` | **11.2: Control-Option-Command-Down/Up** | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 58 | Toggle Individual Track Zoom | Option-Command-Z | `opt+cmd+z` | **11.2: Control-Option-Command-Z.** In 13.0, Option-Command-Z is also Undo History (U); check on a Mac | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 59 | Waveform Vertical Zoom In / Out | Command-Equal Sign (=) / Command-Hyphen (-) | `cmd+=` / `cmd+-` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 60 | Select All Following | Shift-F | `shift+f` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 61 | Select All Inside Locators | Shift-L | `shift+l` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 62 | Join Regions/Notes | Command-J | `cmd+j` | Alternative to the pack's menu step | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 63 | Split Regions/Events at Locators or Marquee Selection | Option-Command-T | `opt+cmd+t` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 64 | Repeat Regions/Cells/Events | Command-R | `cmd+r` | Opens a dialog | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 65 | Mute Notes/Regions/Cells/Folders On/Off | Control-M | `ctrl+m` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 66 | Loop Regions/Cells/Folder On/Off | Control-L | `ctrl+l` | **11.2: L.** Wrong in the 13.0 table: 13.0.1 itself uses L, and Control-L is Convert Loops to Regions | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 67 | Reverse On/Off | Control-Shift-R | `ctrl+shift+r` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 68 | Dequantize | Option-Command-Q | `opt+cmd+q` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 69 | Nudge Region/Event/Marquee Position Right / Left by Nudge Value | Option-Right Arrow / Option-Left Arrow | `opt+right` / `opt+left` | Good Stream Deck + dial | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 70 | Set Region/Event/Marquee Start / End to Playhead Position | Command-Left Bracket ([) / Command-Right Bracket (]) | `cmd+[` / `cmd+]` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 71 | Move Region/Event to Playhead Position (Pickup Clock) | Semicolon (;) | `;` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 72 | Toggle Snap to Grid | Command-G | `cmd+g` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 73 | Lock / Unlock SMPTE Position | Command-Page Down (⇟) / Command-Page Up (⇞) | `cmd+pagedown` / `cmd+pageup` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 74 | Shuffle Left / Right | Option-Left Bracket ([) / Option-Right Bracket (]) | `opt+[` / `opt+]` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 75 | Remove Overlaps | Backslash (\) | `\` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 76 | Crop Regions/Cells outside Locators/Playable Range or Marquee Selection | Command-Backslash (\) | `cmd+\` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 77 | Apply Default Crossfade | Control-Option-X | `ctrl+opt+x` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 78 | Color Regions/Cells by Track Color | Option-Shift-C | `opt+shift+c` | SoundFlow advertises colours | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 79 | Rename Regions/Cells/Scenes; Name Regions/Cells by Track Name | Shift-N; Option-Shift-N | `shift+n`; `opt+shift+n` | Two commands | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 80 | Show/Hide Flex Pitch/Time | F | `f` | **11.2: Command-F** | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 81 | Flex On/Off | Control-F | `ctrl+f` | 11.2 name: "Flex/Follow Tempo On/Off", same key | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |
| 82 | Convert Regions to New Audio Files | Option-Command-F | `opt+cmd+f` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 83 | Un/disclose Take Folder | Option-F | `opt+f` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 84 | Flatten Take Folder/Cell; Flatten and Merge Take Folder/Cell | Option-Shift-U; Option-U | `opt+shift+u`; `opt+u` | Two commands | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 85 | Toggle Take Folder Quick Swipe Comping Mode | Option-Q | `opt+q` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 86 | Select Previous / Next Take or Comp | Shift-Command-Up Arrow / Down Arrow | `shift+cmd+up` / `shift+cmd+down` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 87 | New Track Alternative; Duplicate Track Alternative | Control-Option-Command-N; Control-Option-Command-D | `ctrl+opt+cmd+n`; `ctrl+opt+cmd+d` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 88 | Activate Next / Previous Track Alternative | Control-Option-Up Arrow / Down Arrow | `ctrl+opt+up` / `ctrl+opt+down` | | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 89 | Insert Silence / Cut Section / Repeat Section Between Locators (Global) | Control-Command-I / X / R | `ctrl+cmd+i` / `x` / `r` | Three commands; destructive | [T](https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac) |
| 90 | Create Time Signature Change | Control-Option-Shift-T | `ctrl+opt+shift+t` | | [TE](https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac) |

