# DAW menus and default shortcuts (research, 13 December 2026)

Gathered from official documentation for the Logic Pro and Ableton Live starter packs. Shortcuts use SonicFlow notation; "delete" is the ⌫ key.

## Logic Pro

Source: Apple's Logic Pro User Guide (13.0, checked against 11.2). Key-command tables:
- Global Commands: https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac
- Main Window Tracks: https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/mac
- Main Window Tracks and Various Editors: https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/mac

Used in `Packs/logic-pro-starter`: New Tracks opt+cmd+n, New Audio Track opt+cmd+a, New Software Instrument Track opt+cmd+s, duplicate track cmd+d, Record r, Play/Stop space, Cycle c, Metronome k, Count-in shift+k, Track Record Enable ctrl+r, Solo s, Mute m, Create Marker opt+', Split at playhead cmd+t, Edit > Bounce or Join > Join, Quantize q, Normalize Region Gain ctrl+opt+g, Create Track Stack shift+cmd+d, Bounce Regions in Place ctrl+b, Bounce Track in Place ctrl+cmd+b, Bounce cmd+b, Export All Tracks shift+cmd+e, Show Mixer x, Window > Open Mixer, Show Editors e, Import Audio shift+cmd+i, Save cmd+s, Undo cmd+z.

Notes:
- Edit > "Bounce and Join" (11.x) became "Bounce or Join" (12.0 onward). The pack's fixes.json covers this.
- Between 11.2 and 13.0: Smart Controls moved from b to y (b is now Browser), Loop Regions moved from l to ctrl+l, Show/Hide Flex moved from cmd+f to f. None of the pack's commands use these.
- Apple's guide doesn't write trailing "…" in menu paths, so menu steps that open dialogs aren't used yet. Check the real titles on a Mac first.
- Freeze has no documented menu item or default key command.
- Normalize Region Gain is in the Tracks area's local menu bar, not the main menu bar.
- Defaults are the U.S. preset. Many key commands need the Tracks area focused.

## Pro Tools

Source: Avid's Pro Tools Shortcuts guide 2025.10 (REV A), https://resources.avid.com/SupportFiles/PT/Pro_Tools_Shortcuts_2025.10.pdf, Mac column. Read 13 December 2026.

Used in `Packs/pro-tools-starter` 1.7.0:
- Edit modes, page 24: Shuffle opt+1, Slip opt+2, Spot opt+3, Grid opt+4 ("F1, or Option+1 (on computer keyboard)" and so on). The Option versions are used so the function-key setting doesn't matter.
- Edit tools, pages 24 and 25: Zoomer cmd+1, Trimmer cmd+2, Selector cmd+3, Grabber cmd+4, Scrubber cmd+5, Pencil cmd+6, Smart Tool cmd+7 (F5 to F10, or F6+F7 / F7+F8 for Smart Tool). The guide notes Scrubber and Pencil need "Mac OS X Expose" off on its keys. Cycling: ' for edit modes, Esc for tools.
- Track height, page 28: "Increase or decrease the height of any lane that contains the Edit cursor or an Edit selection: Control+Up/Down Arrow". Its footnote says some of these clash with macOS shortcuts that must be turned off; Control-Up and Control-Down are Mission Control and App Exposé by default.
- Track view, page 37: "Change to previous/next Track View on all tracks included in the current selection: Control+Command+Left/Right Arrow keys". Option+Minus toggles the view on all tracks.

Not in the guide, so not built: setting a track's automation mode (Off, Read, Touch, Latch, Write), and showing only the selected tracks. Both need the Edit window's controls or the Tracks list menu, which need checking on a Mac first.

## Ableton Live 12

Source: Live 12 Reference Manual, https://www.ableton.com/en/live-manual/12/live-keyboard-shortcuts/ plus the Arrangement View and Bounce to Audio chapters.

Used in `Packs/ableton-live-starter`: Insert Audio Track cmd+t, Insert MIDI Track cmd+shift+t, Insert Return Track cmd+opt+t, Duplicate cmd+d, Group Tracks cmd+g, Consolidate cmd+j, Split cmd+e, Arrangement Record f9, Session/Arrangement tab, Metronome o, Loop Selection cmd+l, Freeze cmd+opt+shift+f, Bounce to New Track cmd+b, Create Fade In/Out cmd+opt+f, Quantize cmd+u, Insert Silence cmd+i, Mixer cmd+opt+m, Create > Add Locator, Export Audio/Video cmd+shift+r, File > Collect All and Save, Save cmd+s, Undo cmd+z.

Notes:
- Live 12's manual still lists Freeze/Unfreeze Tracks (cmd+opt+shift+f) beside Bounce Track in Place, so `live-freeze` stays. Flatten has no default shortcut, so there is no Flatten command.
- Starter 1.2 adds about 55 more shortcuts; the table and sources are in `live-key-commands.md`.
- cmd+i means Insert Scene in Session View, Insert Silence in Arrangement View and Insert Warp Markers in the Sample Editor.
- The bundle ID `com.ableton.live` still needs checking against an installed Live 12.

## iZotope RX 11: not shipped

RX 10 and 11 have no public HTML help. The RX 11 manual is a PDF over 10 MB that wasn't read. The only shortcuts found are from RX 9 (https://s3.amazonaws.com/izotopedownloads/docs/rx9/en/keyboard-shortcut-guide/index.html), such as Batch Processing cmd+b, Export cmd+e, Add Marker m, Trim to Selection cmd+t, and module open/render pairs like shift+2/cmd+2 for De-click. Check every one on RX 11 before building a pack.
