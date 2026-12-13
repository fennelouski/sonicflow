# Pro Tools Edit window: what the Accessibility tree looks like

Collected on 13 December 2026 from public SoundFlow forum scripts, SoundFlow's API reference and changelog, and AppleScript posts. None of it has been checked against a running Pro Tools yet. Check every title with Accessibility Inspector on the Pro Tools version you target before relying on it. "Inferred" marks a guess drawn from the scripts rather than something a script shows.

## Track headers

- Each visible track's header is an AXGroup and a direct child of the Edit window (the window whose title starts with `Edit: `). No "Track List" group wraps them.
- The header's title is `<name> - <Type> Track ` with a trailing space. Types seen: `Audio`, `Aux`, `MIDI`, `Inst` (not "Instrument"), `VCA`, `Master`, `Video`, `Basic Folder`, `Routing Folder`.
- Split on the last ` - ` to get the name: track names can contain ` - `.
- Hidden tracks have no header. Other groups (transport, rulers) are also children of the window, so filter on the ` Track ` ending.
- Inside a header:
  - the first AXPopUpButton is the track name control; in the Mix window its title starts with `Track name`;
  - buttons `Mute`, `Solo` and `Track Record Enable`, whose value is `on state` when on and starts with `inactive` on inactive tracks;
  - the input monitor button is titled `TrackInput Monitor` before 2024.10 and `Input monitoring enabled` or `Input monitoring disabled` from 2024.10;
  - pop-up `Track View selector`; group `Audio IO` (`Master IO` on master tracks) holding `Volume` and one or two `Pan` sliders (two means stereo);
  - groups `Inserts A-E` and `Inserts F-J`, holding buttons `Insert selector A`… and `Insert Assignment A`…. An Assignment value is one of `unassigned`, `open`, `bypassed`, `bypassed and open`, `inactive`, `inactive and open`, `inactive and bypassed`, or empty.

## Selecting tracks

- Pressing the name control with AXPress acts like a double-click and opens Rename. Scripts click it with a real mouse click near its top-left corner (5, 5) instead.
- Shift and Command only reach Pro Tools on a real mouse click, not on AXPress.
- A track scrolled out of view, or covered by a floating plug-in window, can't be clicked. Scroll it into view first.

## Reading names and selection

- The Edit window's sidebar table (inferred title `Track List`) has one AXRow per track, hidden tracks included. In each row, the button in the second cell has a title such as `Selected. <name>`; `Open. ` has also been seen as a prefix.
- SoundFlow's own header-level "is selected" check stopped working in Pro Tools 2024.10, and SoundFlow moved to the Pro Tools scripting SDK for it. Use the sidebar rows, not the headers.
- Look the tree up again after adding or renaming tracks; cached elements go stale.

## Plug-in menus

- The first level of an insert selector's menu is `plug-in`, `multichannel plug-in` or `multi-mono plug-in` before 2024.10, and `plugin`, `multichannel plugin` or `multi-mono plugin` from 2024.10. Pro Tools 2025.10 adds a level for some widths, such as `multichannel Native plugin`.
- Plug-in names end in the width, such as `EQ3 7-Band (mono)`. `no insert` removes one. Replacing a used slot asks for confirmation in a "Change" dialog.

## Version changes

- 2024.10: "Plug-in" became "Plugin" in menus and in control titles and values (for example `Elastic Audio or ARA Plugin selector`); the input monitor title changed; the Clip List pop-up became `Show Options menu`; Clip Effects moved under View > Other Displays.
- 2025.6: the Bounce Mix "Open" dialog became a sheet.

## Sources

- SoundFlow forum threads 325, 2678, 3297, 3318, 4491, 4548, 4889, 5041, 5164, 5571, 5741, 6445, 7510, 7528, 8609, 9575, 9792, 11663, 13835, 14032, 14387, 14741, 15103, 15483 and 16745, at forum.soundflow.org.
- SoundFlow API reference: AxPtTrackHeader, AxPtTrackListItem, AxPtMainWindow (soundflow.org/docs).
- SoundFlow changelog, 5.10.1 (SF-1060).
- Keyboard Maestro forum thread 30168 and MacScripter thread 71997, for the AppleScript forms.
