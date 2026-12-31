# Compatibility

Which apps each starter pack drives, and the renamed menu items and controls it knows about. This page is made from the packs themselves.

Commands are written from each app's menus and documentation, and the Logic Pro starter is tuned by running it in Logic Pro 13.0.1. Run **Troubleshooting > Run update check** to see what works with your version: it looks for every menu item and control without clicking anything.

| Pack | App | Pack version | Commands | Renamed labels it knows |
| --- | --- | --- | --- | --- |
| Ableton Live over OSC | Ableton Live | 1.4.0 | 28 | 0 |
| Ableton Live starter | Ableton Live | 1.10.0 | 93 | 0 |
| Cubase starter | Cubase | 1.0.0 | 35 | 0 |
| Logic Pro starter | Logic Pro | 1.14.1 | 135 | 1 |
| Nuendo starter | Nuendo | 1.0.0 | 35 | 0 |
| Pro Tools starter | Pro Tools | 1.28.0 | 132 | 3 |
| iZotope RX starter | iZotope RX | 1.1.0 | 75 | 0 |
| Studio utilities | Finder and the system | 1.0.0 | 4 | 0 |

## Renamed labels

When an app renames a menu item or control, a pack's `fixes.json` maps the old name to the new one for the versions that use it. See [Making packs](packs.md#renamed-labels).

**Logic Pro starter**

- Logic Pro <12: “Bounce or Join” is “Bounce and Join”. Logic Pro 11 calls this submenu Bounce and Join.

**Pro Tools starter**

- Pro Tools <2024.10: “plugin” is “plug-in”. Pro Tools before 2024.10 spells it plug-in.
- Pro Tools <2024.10: “multichannel plugin” is “multichannel plug-in”. Pro Tools before 2024.10 spells it plug-in.
- Pro Tools <2024.10: “multi-mono plugin” is “multi-mono plug-in”. Pro Tools before 2024.10 spells it plug-in.

Something not working with your version? Pick **Report > Send feedback about this run** on it in Troubleshooting.
