# Ableton Live 12 default shortcuts (Live starter 1.2)

Checked 14 December 2026 against Ableton's Live 12 Reference Manual, chapter 42, Live Keyboard Shortcuts: https://www.ableton.com/en/live-manual/12/live-keyboard-shortcuts/ . Section numbers below are that chapter's.

What went into the pack: most rows below, as commands named for what they do. Left out for now: the Shift Tab form of row 3, 6 and 53 (Cmd Option V means two things), 13 (Cmd Shift E means four), 16 Delete, 23 and 24 (zoom, + versus = unchecked), 31 (Cmd J is already Consolidate), 41, 51 (0 means five things) and 62 (Home). Row 40 is in as Insert scene, saying it's for Session View. Row 65 is one command, Track on or off, with presets for 1 to 8.

**Already in `Packs/ableton-live-starter/commands` (22), so left out:** cmd+t, cmd+shift+t, cmd+opt+t, cmd+d, cmd+g, cmd+j, cmd+e, f9, tab, o, cmd+l, cmd+opt+shift+f, cmd+b, cmd+opt+f, cmd+u, cmd+i, cmd+opt+m, cmd+shift+r, cmd+s, cmd+z, plus the menu items Create > Add Locator and File > Collect All and Save. All 20 keys match the manual (42.1–42.20).

**How to read the table**
- "Mac key" is the manual's Mac column. Each `<kbd>` key is separated by a space; words outside `<kbd>` are copied as written.
- "Ableton Enter" is mapped to `return`. In SonicFlow, `enter` means keypad Enter.
- "+" is mapped to `=`. The manual writes "+" (Cmd +, Option +, +). On a US keyboard that is the `=` key, and Shift gives "+". Which one Live expects needs checking on a Mac.
- Single-letter keys (a, b, c, s, u, z, x, w, h, q, r, 0) reach Live only when no text field has focus. While the Computer MIDI Keyboard (M, 42.24) is on, Z/X/C/V change its octave and velocity (42.24). That letters then play notes is not stated in ch. 42 (unverified).
- **DUP** means the manual lists the same Mac key for a different action somewhere else in ch. 42. "Listed twice, same" means it is repeated with the same meaning.

| # | Ableton name | Mac key (manual) | SonicFlow | Section | Note |
|---|---|---|---|---|---|
| 1 | Toggle Full Screen Mode | Ctrl Cmd F | `ctrl+cmd+f` | 42.1 | |
| 2 | Toggle Second Window | Cmd Shift W | `cmd+shift+w` | 42.1 | |
| 3 | Toggle Between Device/Clip View | Shift Tab or F12 | `f12` | 42.1 | Use F12. **DUP:** Shift Tab is also "Move to Previous Focusable Control" (42.2) |
| 4 | Toggle Hot-Swap Mode | Q | `q` | 42.1, 42.4 | Listed twice, same ("Hot-Swap Selected Device"). Needs a selected device |
| 5 | Hide/Show Info View | Shift ? | `shift+/` | 42.1 | Assumes a US layout, where ? is Shift / |
| 6 | Hide/Show Video Window | Cmd Option V | `cmd+opt+v` | 42.1 | **DUP:** Paste Bounced Audio (42.18) |
| 7 | Hide/Show Browser | Cmd Option B or Cmd Option 5 | `cmd+opt+b` | 42.1, 42.22 | Listed twice, same |
| 8 | Hide/Show Sends | Cmd Option S | `cmd+opt+s` | 42.1 | |
| 9 | Hide/Show Clip View | Cmd Option 3 | `cmd+opt+3` | 42.1 | |
| 10 | Hide/Show Device View | Cmd Option 4 | `cmd+opt+4` | 42.1 | |
| 11 | Open the Settings | Cmd , | `cmd+,` | 42.1 | Opens a window |
| 12 | Save Live Set As… | Cmd Shift S | `cmd+shift+s` | 42.3 | Dialog |
| 13 | Export MIDI File | Cmd Shift E | `cmd+shift+e` | 42.3 | Dialog; needs a MIDI clip selected. **DUP ×3:** Split Arrangement Clip Based on Time Selection and Chop Notes by 2 (42.12), Hide/Show Tag Editor (42.22) |
| 14 | Hide/Show Open Plug-In Windows | Cmd Option P | `cmd+opt+p` | 42.4 | |
| 15 | Redo | Cmd Shift Z | `cmd+shift+z` | 42.5 | |
| 16 | Delete | Delete | `delete` | 42.5 | Destructive (undoable). **DUP:** Reset Parameter Value (42.4), Return to Default (42.6), Delete Warp Marker (42.11), Delete Track from Track Title Bar (42.19). What it does depends on focus |
| 17 | Toggle Automation Mode | A | `a` | 42.7 | Arrangement. Momentary latching when held (42.25) |
| 18 | Set Start Marker | Cmd F9 | `cmd+f9` | 42.8 | |
| 19 | Set Loop Brace Start | Cmd F10 | `cmd+f10` | 42.8 | |
| 20 | Set Loop Brace End | Cmd F11 | `cmd+f11` | 42.8 | |
| 21 | Set End Marker | Cmd F12 | `cmd+f12` | 42.8 | |
| 22 | Select Material in Loop | Cmd Shift L | `cmd+shift+l` | 42.8, 42.16 | Listed twice, same ("Select Loop Brace Contents") |
| 23 | Zoom In Time Ruler | + | `=` (check) | 42.9 | **DUP:** Show Grouped Tracks (42.19); also Zoom In Horizontally in the note editor (42.12) |
| 24 | Zoom Out Time Ruler | - | `-` | 42.9 | **DUP:** Hide Grouped Tracks (42.19) |
| 25 | Scroll Display to Follow Playback | Option Shift F | `opt+shift+f` | 42.9, 42.11, 42.12, 42.16 | Listed 4×, same Mac key. The Windows key differs between sections (Alt Shift F vs Ctrl Shift F) |
| 26 | Quantize Settings… | Cmd Shift U | `cmd+shift+u` | 42.11, 42.12 | Dialog. Listed twice, same |
| 27 | Zoom to Clip/Arrangement Time Selection | Z | `z` | 42.11, 42.12, 42.16 | Listed 3×, same. Latching (42.25). **DUP:** MIDI keyboard octave (42.24) |
| 28 | Zoom Back from Selection | X | `x` | 42.11, 42.12, 42.16 | **DUP:** MIDI keyboard octave (42.24) |
| 29 | Optimize Arrangement Width / Fit Content to View Width | W | `w` | 42.11, 42.12, 42.16 | Listed 3× |
| 30 | Optimize Arrangement Height / Fit Content to View Height | H | `h` | 42.11, 42.12, 42.16 | Listed 3× |
| 31 | Join Notes | Cmd J | `cmd+j` | 42.12 | Clip View (MIDI). **DUP:** Consolidate (42.16), which is the existing `live-consolidate` |
| 32 | Toggle Draw Mode (Pitch Lock Off) | B | `b` | 42.13 | Latching (42.25) |
| 33 | Narrow Grid | Cmd 1 | `cmd+1` | 42.13 | |
| 34 | Widen Grid | Cmd 2 | `cmd+2` | 42.13 | |
| 35 | Triplet Grid | Cmd 3 | `cmd+3` | 42.13 | |
| 36 | Snap to Grid | Cmd 4 | `cmd+4` | 42.13 | |
| 37 | Sixteenth-Note Quantization | Cmd 6 | `cmd+6` | 42.14 | Global (launch) quantization. Candidate for one command with presets: cmd+6/7/8/9/0 |
| 38 | 1-Bar Quantization | Cmd 9 | `cmd+9` | 42.14 | |
| 39 | Quantization Off | Cmd 0 | `cmd+0` | 42.14 | |
| 40 | Insert Scene | Cmd I | `cmd+i` | 42.15 | Session View only. **DUP:** Insert Silence (existing `live-insert-silence`), Insert Warp Marker (42.11) |
| 41 | Insert Captured Scene | Cmd Shift I | `cmd+shift+i` | 42.15 | Session. **DUP:** Insert Transient (42.11) |
| 42 | Insert MIDI clip | Cmd Shift M | `cmd+shift+m` | 42.15 | Session; needs an empty slot on a MIDI track |
| 43 | Record to Session View | Cmd Shift F9 | `cmd+shift+f9` | 42.15, 42.20 | Listed twice, same |
| 44 | Stop Clips in Track with Slot Selection | Cmd Enter | `cmd+return` | 42.15 | Session. **DUP:** Apply Current MIDI Tool Settings (42.12) |
| 45 | Crop Selected Clips | Cmd Shift J | `cmd+shift+j` | 42.16 | Arrangement; destructive (undoable) |
| 46 | Delete Fades/Crossfades in Selected Clip(s) | Cmd Option Delete | `cmd+opt+delete` | 42.16 | Arrangement; destructive |
| 47 | Cut Time | Cmd Shift X | `cmd+shift+x` | 42.16 | Arrangement; removes time; destructive |
| 48 | Duplicate Time | Cmd Shift D | `cmd+shift+d` | 42.16 | Arrangement |
| 49 | Delete Time | Cmd Shift Delete | `cmd+shift+delete` | 42.16 | Arrangement; destructive. **DUP:** Delete Transient (42.11) |
| 50 | Reverse Audio Clip Selection | R | `r` | 42.16 | Arrangement; changes the audio |
| 51 | Deactivate Selection | 0 | `0` | 42.16 | **DUP ×4:** Deactivate Selected Clip (42.15), Deactivate Selected Track (42.19), reset browser color (42.22), typing a value (42.6) |
| 52 | Show Take Lanes | Cmd Option U | `cmd+opt+u` | 42.17 | Arrangement |
| 53 | Paste Bounced Audio | Cmd Option V | `cmd+opt+v` | 42.18 | **DUP:** Hide/Show Video Window (42.1) |
| 54 | Ungroup Tracks | Cmd Shift G | `cmd+shift+g` | 42.19 | **DUP:** Ungroup Devices (42.4), Ungroup Notes (42.12) |
| 55 | Hide/Show Return Tracks | Cmd Option R | `cmd+opt+r` | 42.19 | |
| 56 | Arm Selected Tracks | C | `c` | 42.19 | **DUP:** MIDI keyboard velocity (42.24) |
| 57 | Solo Selected Tracks | S | `s` | 42.19 | Latching (42.25). **DUP:** Solo Selected Chain (42.15) |
| 58 | Collapse/Expand Grouped Tracks | U | `u` | 42.19, 42.16 | 42.16 calls it Fold/Unfold Selected Tracks |
| 59 | Play from Start Marker/Stop | Space | `space` | 42.20 | Also "Play Arrangement View Selection" (42.20) |
| 60 | Continue Play from Stop Point | Shift Space | `shift+space` | 42.20 | |
| 61 | Stop Playback at End of Selection | Option Space | `opt+space` | 42.20 | **DUP:** Play from Insert Marker in Selected Clip (42.16) |
| 62 | Move Insert Marker to Beginning | Home or Function left arrow key | `home` | 42.20, 42.12 | **DUP:** in Session, Home jumps to the first track (42.15) |
| 63 | Arm Recording in Arrangement View | Shift F9 | `shift+f9` | 42.20 | |
| 64 | Back to Arrangement | F10 | `f10` | 42.20 | |
| 65 | Activate/Deactivate Track 1…8 | F1…F8 | `f1` … `f8` | 42.20 | One command with 8 presets. Latching (42.25). Mac F-keys may need Fn or the "standard function keys" setting for a person. SonicFlow posts key codes, so this is probably unaffected (unverified) |
| 66 | Toggle MIDI Map Mode | Cmd M | `cmd+m` | 42.24 | Changes mode until pressed again |

Left out on purpose: drag- and click-only items; arrow-key families whose direction the manual doesn't say (e.g. "Halve/Double Loop Length: Cmd up and down arrow keys"); Cmd X/C/V/A (generic); New/Open/Quit/Hide Live; Turn Audio Engine On/Off (`cmd+opt+shift+e`, 42.21), which silences everything, so add it only as a deliberate "panic" key.

**Problems with existing commands found while checking**
- `live-toggle-view` (`tab`): Tab switches Session/Arrangement only while Navigate > "Use Tab to Move Focus" is off. When it's on, Tab moves focus instead (42.26.1). The manual doesn't say what Live 12's default is (unverified). Add a description and a setup note.
- `live-mixer` is named "Show mixer", but the manual's action is "Hide/Show Mixer", a toggle. Rename it "Mixer on or off" to match "Metronome on or off".
- `docs/research/daw-shortcuts.md` says Bounce Track in Place replaces Freeze. The manual still lists Freeze/Unfreeze Tracks, Cmd Option Shift F (42.19), so `live-freeze` is right.

**Suggested decks (5 × 3, read left to right, top to bottom).** Existing commands are marked (E).

Deck "Arrange 5×3" (could replace the 4×3 Arrange deck as the app default; a Stream Deck MK.2 is 5×3):
| Play or stop | Continue | Arrangement record (E) | Back to arrangement | Metronome on or off (E) |
|---|---|---|---|---|
| Split clip (E) | Consolidate (E) | Duplicate time | Delete time | Crop clips |
| Loop selection (E) | Add locator (E) | Create fades (E) | Draw mode | Undo (E) |

Deck "Session":
| Insert scene | Insert MIDI clip | Stop track clips | Session record | Session or Arrangement (E) |
|---|---|---|---|---|
| Insert audio track (E) | Insert MIDI track (E) | Insert return track (E) | Arm track | Solo track |
| Launch 1/16 | Launch 1 bar | Launch quant off | MIDI map | Save Live Set (E) |

Deck "Mix and views":
| Mixer on or off (E, renamed) | Browser | Sends | Return tracks | Plug-in windows |
|---|---|---|---|---|
| Clip view | Device view | Device or clip | Info view | Full screen |
| Group tracks (E) | Ungroup tracks | Freeze track (E) | Bounce to new track (E) | Export audio (E) |
