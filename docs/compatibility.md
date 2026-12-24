# Compatibility

Which apps each starter pack drives, and the renamed menu items and controls it knows about. This page is made from the packs themselves.

**No pack has been tried in SonicFlow on a real Mac yet.** Commands were written from each app's menus and documentation. Run **Troubleshooting > Run update check** to see what works with your version: it looks for every menu item and control without clicking anything.

| Pack | App | Pack version | Commands | Renamed labels it knows | Tried on a real Mac |
| --- | --- | --- | --- | --- | --- |
| Ableton Live over OSC | Ableton Live | 1.4.0 | 28 | 0 | Not yet |
| Ableton Live starter | Ableton Live | 1.10.0 | 93 | 0 | Not yet |
| Cubase starter | Cubase | 1.0.0 | 35 | 0 | Not yet |
| Logic Pro starter | Logic Pro | 1.11.0 | 134 | 1 | Not yet |
| Nuendo starter | Nuendo | 1.0.0 | 35 | 0 | Not yet |
| Pro Tools starter | Pro Tools | 1.26.0 | 131 | 3 | Not yet |
| iZotope RX starter | iZotope RX | 1.1.0 | 75 | 0 | Not yet |
| Studio utilities | Finder and the system | 1.0.0 | 4 | 0 | Not yet |

## Renamed labels

When an app renames a menu item or control, a pack's `fixes.json` maps the old name to the new one for the versions that use it. See [Making packs](packs.md#renamed-labels).

**Logic Pro starter**

- Logic Pro <12: “Bounce or Join” is “Bounce and Join”. Logic Pro 11 calls this submenu Bounce and Join.

**Pro Tools starter**

- Pro Tools <2024.10: “plugin” is “plug-in”. Pro Tools before 2024.10 spells it plug-in.
- Pro Tools <2024.10: “multichannel plugin” is “multichannel plug-in”. Pro Tools before 2024.10 spells it plug-in.
- Pro Tools <2024.10: “multi-mono plugin” is “multi-mono plug-in”. Pro Tools before 2024.10 spells it plug-in.

Something not working with your version? Pick **Report > Send feedback about this run** on it in Troubleshooting.
